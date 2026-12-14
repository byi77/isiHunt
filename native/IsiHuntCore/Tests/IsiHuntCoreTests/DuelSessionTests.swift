import Foundation
import Testing
@testable import IsiHuntCore

/// Mehrere `OnlineDuelSession`s spielen gegen den nachgebauten Server:
/// Einladung, Talentphase, gemeinsamer Start, Live-Stand, Ergebnis -
/// und was passiert, wenn Verbindung, Nachrichten oder der Host wegbrechen.
@MainActor
@Suite("Online-Duell mit zwei bis vier Geraeten")
struct DuelSessionTests {
    static let start: Double = 1_797_240_600_000

    final class Device {
        let name: String
        let client: FakeDuelClient
        let service: DuelService
        let session: OnlineDuelSession
        let challenge: ChallengeSystem
        let storage = InMemorySaveStorage()

        @MainActor
        init(_ name: String, server: FakeDuelServer) {
            self.name = name
            client = server.client(name)
            let clock = server.clock
            service = DuelService(
                backend: client, storage: storage, accountId: { "acc-\(name)" },
                nowMs: { clock.now() }, pause: { _ in })
            let save = SaveSystem(storage: InMemorySaveStorage())
            challenge = ChallengeSystem(save: save, bonuses: NoChallengeBonuses())
            session = OnlineDuelSession(
                service: service, backend: client, challenge: challenge, scheduler: clock,
                playerName: { name }, isSignedIn: { true })
        }

        @MainActor var snap: DuelSessionSnapshot { session.snapshot }
    }

    let clock = ManualDuelScheduler(now: start)
    let server: FakeDuelServer

    init() { server = FakeDuelServer(clock: clock) }

    func devices(_ names: [String]) -> [Device] { names.map { Device($0, server: server) } }

    func settle(_ devices: [Device]) async {
        for _ in 0..<6 {
            for device in devices { await device.session.waitUntilIdle() }
            await Task.yield()
        }
    }

    /// Zeit in kleinen Schritten, damit Polls und Ticks wie echt verzahnt laufen.
    func advance(_ ms: Double, _ devices: [Device], step: Double = 250) async {
        var left = ms
        while left > 0 {
            let chunk = Swift.min(step, left)
            clock.advance(chunk)
            left -= chunk
            await settle(devices)
        }
    }

    /// Host laedt alle anderen ein, sie nehmen an.
    func gather(_ all: [Device]) async {
        let host = all[0]
        for device in all { device.session.openLobby(worldId: "silberhain") }
        await settle(all)
        for guest in all.dropFirst() {
            await host.session.invite(playerName: guest.name)
            await settle(all)
            // Spaetestens der naechste Einladungs-Poll findet sie.
            if guest.snap.incomingInvitation == nil { await advance(OnlineDuelConfig.invitationPollIntervalMs, all) }
            #expect(guest.snap.incomingInvitation != nil, "\(guest.name) sieht keine Einladung")
            await guest.session.acceptInvitation()
            await settle(all)
        }
        await advance(OnlineDuelConfig.startPollIntervalMs, all)
    }

    /// Talentphase oeffnen, alle bestaetigen, Start abwarten.
    func startRun(_ all: [Device]) async {
        await all[0].session.startTalentDraft()
        await settle(all)
        for device in all { await device.session.confirmTalentDraft() }
        await settle(all)
        await advance(OnlineDuelConfig.startPollIntervalMs * 2, all)
    }

    static func round(_ score: Double) -> DuelRoundResult {
        DuelRoundResult(score: score, bestCombo: 3, totalCollected: 40, durationMs: 90_000,
                        collected: ["poor": 10, "common": 30])
    }

    // MARK: - Ablauf

    @Test("Zwei Geraete: Einladung, Talentphase, gemeinsamer Start, Ergebnis")
    func twoPlayers() async {
        let all = devices(["Alice", "Bob"])
        let (alice, bob) = (all[0], all[1])
        await gather(all)
        #expect(alice.snap.phase == .roomLobby && bob.snap.phase == .roomLobby)
        #expect(alice.snap.isHost && !bob.snap.isHost)
        #expect(alice.snap.roomCode == bob.snap.roomCode)
        #expect(alice.snap.playerCount == 2 && bob.snap.playerCount == 2)
        #expect(alice.snap.playerNames[1] == "Bob" && bob.snap.playerNames[0] == "Alice")
        #expect(alice.snap.canStart && !bob.snap.canStart)
        // Beide im selben Kanal `CODE:SEED`.
        let topics = Set(all.flatMap { server.hub.channels(owner: $0.name) }.map(\.topic).filter { $0 != "duel-lobby" })
        #expect(topics.count == 1)

        await alice.session.startTalentDraft()
        await settle(all)
        #expect(bob.snap.phase == .talentDraft, "Broadcast oeffnet die Talentphase beim Gast")
        #expect(alice.session.changeTalentRank(.reach, delta: 1))
        for device in all { await device.session.confirmTalentDraft() }
        await settle(all)
        await advance(OnlineDuelConfig.startPollIntervalMs * 2, all)

        #expect(alice.snap.phase == .running && bob.snap.phase == .running)
        #expect(alice.snap.clockOffsetMs == server.serverSkewMs)
        #expect(alice.snap.startAtLocalMs != nil && alice.snap.startAtLocalMs == bob.snap.startAtLocalMs)
        #expect(server.room(alice.snap.roomCode)?.participants[0]?.draft["reach"] == .number(1))

        alice.session.updateLocalScore(500)
        bob.session.updateLocalScore(300)
        await advance(OnlineDuelConfig.scoreBroadcastIntervalMs, all)
        #expect(alice.snap.opponents[1]?.score == 300)
        #expect(bob.snap.opponents[0]?.score == 500)

        alice.session.finishRound(Self.round(1_500))
        await settle(all)
        #expect(alice.snap.phase == .awaitingResults)
        #expect(bob.snap.opponents[0]?.activity == .finished)
        bob.session.finishRound(Self.round(1_200))
        await settle(all)
        await advance(OnlineDuelConfig.resultPollIntervalMs, all)

        for device in all {
            #expect(device.snap.phase == .finished)
            #expect(device.snap.isComplete && device.snap.winnerIndex == 0)
            #expect(device.snap.canRematch)
            #expect(await device.service.pendingResultCount() == 0)
        }
    }

    @Test("Vier Geraete: Talentphase laeuft ab und wird automatisch bestaetigt")
    func fourPlayers() async {
        let all = devices(["Alice", "Bob", "Cara", "Dan"])
        await gather(all)
        for device in all { #expect(device.snap.playerCount == 4) }
        #expect(Set(all.map(\.snap.localPlayerIndex)) == [0, 1, 2, 3])

        await all[0].session.startTalentDraft()
        await settle(all)
        // Niemand bestaetigt: nach 20 s uebernimmt jeder seine Auswahl.
        await advance(Double(ChallengeConfig.duelTalentDraftDurationMs) + OnlineDuelConfig.startPollIntervalMs * 2, all)
        for device in all { #expect(device.snap.phase == .running, "\(device.name)") }

        for (offset, device) in all.enumerated() { device.session.finishRound(Self.round(Double(1_000 + offset * 100))) }
        await settle(all)
        await advance(OnlineDuelConfig.resultPollIntervalMs, all)
        for device in all {
            #expect(device.snap.isComplete)
            #expect(device.snap.winnerIndex == 3)
            #expect(!device.snap.canRematch, "Rematch nur zu zweit")
        }
    }

    // MARK: - Stoerungen

    @Test("Kurzer Abriss innerhalb der Karenz ist kein Abgang, ein langer schon")
    func connectionDrop() async {
        let all = devices(["Alice", "Bob"])
        await gather(all)
        await startRun(all)
        let bobRoom = server.hub.channels(owner: "Bob").last { $0.topic != "duel-lobby" }!

        // Live-Staende bleiben aus, damit allein Presence entscheidet.
        server.hub.setFaults([.drop(DuelEventName.live)])
        server.hub.drop(bobRoom)
        await advance(OnlineDuelConfig.presenceGraceMs - 250, all)
        server.hub.restore(bobRoom)
        await advance(OnlineDuelConfig.presenceGraceMs, all)
        #expect(all[0].snap.opponents[1]?.isGone == false)

        server.hub.drop(bobRoom)
        await advance(OnlineDuelConfig.presenceGraceMs + 250, all)
        #expect(all[0].snap.opponents[1]?.isGone == true, "Presence weg nach der Karenz")
        // Alice spielt allein weiter.
        #expect(all[0].snap.phase == .running)
    }

    @Test("Gegnerzeile erst nach dem ersten Live-Stand - keine vorgezogene Null")
    func opponentLineWaitsForFirstState() async {
        let all = devices(["Alice", "Bob"])
        await gather(all)
        // Live-Staende bis nach dem Start verschlucken: Eintrag vorhanden,
        // aber noch nichts gehoert.
        server.hub.setFaults([.drop(DuelEventName.live)])
        await startRun(all)
        #expect(all[0].snap.phase == .running)
        #expect(all[0].snap.opponents[1]?.isGone == false)
        #expect(all[0].snap.opponents[1]?.hasReported == false)
        #expect(OnlineDuelText.opponentLine(
            name: "Bob", status: all[0].snap.opponents[1] ?? DuelOpponentStatus(), ownScore: 0, index: 1) == nil)
        server.hub.setFaults([])
        all[1].session.updateLocalScore(0)
        await advance(OnlineDuelConfig.scoreBroadcastIntervalMs, all)
        #expect(all[0].snap.opponents[1]?.hasReported == true)
        #expect(OnlineDuelText.opponentLine(
            name: "Bob", status: all[0].snap.opponents[1] ?? DuelOpponentStatus(), ownScore: 0, index: 1)?.text
            == "Bob 0")
    }

    @Test("Stiller Gegner gilt nach liveStaleMs als weg, ein neuer Stand holt ihn zurueck")
    func staleOpponent() async {
        let all = devices(["Alice", "Bob"])
        await gather(all)
        await startRun(all)
        server.hub.setFaults([.drop(DuelEventName.live)])
        await advance(OnlineDuelConfig.liveStaleMs + OnlineDuelConfig.scoreBroadcastIntervalMs * 2, all)
        #expect(all[0].snap.opponents[1]?.isGone == true)
        server.hub.setFaults([])
        await advance(OnlineDuelConfig.scoreBroadcastIntervalMs, all)
        #expect(all[0].snap.opponents[1]?.isGone == false)
    }

    @Test("Funkloch beim Rundenende: Ergebnis wartet in der Outbox und kommt nach")
    func offlineAtFinish() async {
        let all = devices(["Alice", "Bob"])
        let (alice, bob) = (all[0], all[1])
        await gather(all)
        await startRun(all)
        bob.client.setOffline(true)
        alice.session.finishRound(Self.round(900))
        bob.session.finishRound(Self.round(1_100))
        await settle(all)
        #expect(await bob.service.pendingResultCount() == 1)
        // Alice hat Bobs Ergebnis ueber den Broadcast trotzdem.
        #expect(alice.snap.isComplete && alice.snap.winnerIndex == 1)
        #expect(server.room(alice.snap.roomCode)?.participants[1]?.result == nil)

        bob.client.setOffline(false)
        await bob.service.flushPendingRoundResults()
        #expect(await bob.service.pendingResultCount() == 0)
        #expect(server.room(alice.snap.roomCode)?.participants[1]?.result != nil)
    }

    @Test("Verlorener Ergebnis-Broadcast: Polling traegt")
    func droppedResultBroadcast() async {
        let all = devices(["Alice", "Bob"])
        await gather(all)
        await startRun(all)
        server.hub.setFaults([.drop(DuelEventName.roundResult)])
        all[0].session.finishRound(Self.round(700))
        all[1].session.finishRound(Self.round(800))
        await settle(all)
        #expect(!all[0].snap.isComplete)
        await advance(OnlineDuelConfig.resultPollIntervalMs, all)
        #expect(all[0].snap.isComplete && all[1].snap.isComplete)
    }

    @Test("Doppelte und verspaetete Nachrichten aendern nichts")
    func duplicateAndLateMessages() async {
        let all = devices(["Alice", "Bob"])
        let (alice, bob) = (all[0], all[1])
        await gather(all)
        server.hub.setFaults([
            .duplicate(DuelEventName.talentDraftStart), .duplicate(DuelEventName.roundResult),
            .hold(DuelEventName.start),
        ])
        await startRun(all)
        // Ohne den `start`-Broadcast holt sich der Gast die Startzeit per Poll.
        #expect(bob.snap.phase == .running)
        let startAt = bob.snap.startAtLocalMs

        // Der verspaetete `start` kommt jetzt - mit falscher Zeit waere das fatal.
        server.hub.releaseHeld()
        await settle(all)
        #expect(bob.snap.startAtLocalMs == startAt)
        #expect(bob.snap.phase == .running)

        alice.session.finishRound(Self.round(1_000))
        await settle(all)
        bob.session.finishRound(Self.round(1_000))
        await settle(all)
        await advance(OnlineDuelConfig.resultPollIntervalMs * 2, all)
        for device in all {
            #expect(device.snap.isComplete)
            #expect(device.snap.winnerIndex == nil, "Gleichstand")
            #expect(device.snap.results.compactMap { $0 }.count == 2)
        }
        #expect(alice.challenge.getState()?.rounds.count == 2)
    }

    @Test("Ein eigener Live-Stand mit eigener Position wird nie als Gegner gezeigt")
    func ownEchoIgnored() async {
        let all = devices(["Alice", "Bob"])
        await gather(all)
        await startRun(all)
        let aliceRoom = server.hub.channels(owner: "Alice").last { $0.topic != "duel-lobby" }!
        aliceRoom.deliverForced(.broadcast(event: DuelEventName.live, payload: .object([
            "playerIndex": .number(0), "score": .number(99_999), "activity": .string("playing"),
        ])))
        await settle(all)
        #expect(all[0].snap.opponents[0] == nil)
    }

    @Test("Host verlaesst die Lobby: Gast sieht es, der Raum ist zu")
    func hostLeavesLobby() async {
        let all = devices(["Alice", "Bob"])
        await gather(all)
        await all[0].session.leave()
        await advance(OnlineDuelConfig.presenceGraceMs + 250, all)
        #expect(all[0].snap.phase == .idle)
        #expect(all[1].snap.notice == .playerLeftLobby)
        #expect(server.room(all[1].snap.roomCode)?.expired == true)
        await all[0].session.startTalentDraft()
        #expect(all[0].snap.phase == .idle)
    }

    @Test("Host verlaesst die Runde: Gast spielt zu Ende, Ergebnisfrist laeuft ab")
    func hostLeavesRun() async {
        let all = devices(["Alice", "Bob"])
        await gather(all)
        await startRun(all)
        await all[0].session.leave()
        await advance(OnlineDuelConfig.presenceGraceMs + 250, all)
        let bob = all[1]
        #expect(bob.snap.phase == .running)
        #expect(bob.snap.opponents[0]?.isGone == true)
        bob.session.finishRound(Self.round(500))
        await settle(all)
        #expect(bob.snap.phase == .awaitingResults)
        await advance(OnlineDuelConfig.resultTimeoutMs + OnlineDuelConfig.resultPollIntervalMs, all, step: 1_000)
        #expect(bob.snap.resultsTimedOut)
        #expect(bob.snap.notice == .resultsMissing)
        // Abgegeben werden konnte nicht (Raum zu) - der Eintrag bleibt fuer spaeter.
        #expect(await bob.service.pendingResultCount() == 1)
    }

    // MARK: - Rematch

    @Test("Rematch: neuer Seed, neuer Kanal, Host oeffnet die Talentphase erneut")
    func rematch() async {
        let all = devices(["Alice", "Bob"])
        let (alice, bob) = (all[0], all[1])
        await gather(all)
        await startRun(all)
        alice.session.finishRound(Self.round(10))
        bob.session.finishRound(Self.round(20))
        await settle(all)
        await advance(OnlineDuelConfig.resultPollIntervalMs, all)
        let oldSeed = alice.challenge.getState()?.seed

        #expect(bob.session.changeTalentRank(.luck, delta: 1))
        await bob.session.requestRematch()
        await settle(all)
        #expect(bob.snap.phase == .rematchWaiting)
        await alice.session.requestRematch()
        await settle(all)
        await advance(OnlineDuelConfig.startPollIntervalMs * 2, all)

        for device in all {
            #expect(device.snap.phase == .roomLobby, "\(device.name)")
            #expect(device.snap.matchNumber == 2)
            #expect(device.challenge.getState()?.seed != oldSeed)
        }
        #expect(alice.challenge.getState()?.seed == bob.challenge.getState()?.seed)
        // Bobs Build aus der Anfrage ist sein Vorschlag.
        #expect(bob.snap.talentDraft.raw["luck"] == 1)

        await startRun(all)
        #expect(alice.snap.phase == .running && bob.snap.phase == .running)
        // Ein spaeter Live-Stand aus dem alten Kanal stoert nicht.
        alice.session.finishRound(Self.round(5))
        bob.session.finishRound(Self.round(1))
        await settle(all)
        await advance(OnlineDuelConfig.resultPollIntervalMs, all)
        #expect(alice.snap.winnerIndex == 0 && bob.snap.winnerIndex == 0)
    }
}

/// Bonusvergabe ist fuers Online-Duell egal.
struct NoChallengeBonuses: ChallengeBonusGranting {
    func applyDailyBonus(coins: Int, xp: Int) -> ChallengeBonusGrant { ChallengeBonusGrant(coinsGained: 0, xpGained: 0) }
    func applyBotVictoryBonus(coins: Int, xp: Int) -> ChallengeBonusGrant { ChallengeBonusGrant(coinsGained: 0, xpGained: 0) }
}
