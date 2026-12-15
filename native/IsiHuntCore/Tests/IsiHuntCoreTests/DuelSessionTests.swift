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

        #expect(all[0].snap.departedPlayers.isEmpty, "Abriss innerhalb der Karenz ist kein Abgang")

        server.hub.drop(bobRoom)
        await advance(OnlineDuelConfig.presenceGraceMs + 250, all)
        // Presence weg nach der Karenz, Raum aber offen: Bob ist nur abwesend
        // (App-Wechsel), kein Aussteiger.
        #expect(all[0].snap.departedPlayers.isEmpty)
        #expect(all[0].snap.opponents[1]?.isGone == true)
        #expect(!all[0].session.shouldEndRoundEarly)
        // Erst der geschlossene Raum belegt den Ausstieg.
        server.closeRoom(all[0].snap.roomCode)
        await advance(OnlineDuelConfig.resultPollIntervalMs + 250, all)
        #expect(all[0].snap.departedPlayers == [1])
        #expect(all[0].snap.opponents[1]?.activity == .left)
        #expect(all[0].session.shouldEndRoundEarly)
    }

    @Test("Presence-Abgang bei offenem Raum: kein Sieg durch Aufgabe, Rueckkehr und normales Ende")
    func presenceDepartureWithOpenRoomIsNoForfeit() async {
        let all = devices(["Alice", "Bob"])
        let (alice, bob) = (all[0], all[1])
        await gather(all)
        await startRun(all)
        let bobRoom = server.hub.channels(owner: "Bob").last { $0.topic != "duel-lobby" }!
        server.hub.setFaults([.drop(DuelEventName.live)])
        server.hub.drop(bobRoom)
        await advance(OnlineDuelConfig.presenceGraceMs + OnlineDuelConfig.resultPollIntervalMs, all)
        #expect(alice.snap.departedPlayers.isEmpty)
        #expect(!alice.session.shouldEndRoundEarly)
        alice.session.finishRound(Self.round(500))
        await advance(OnlineDuelConfig.resultPollIntervalMs * 2, all)
        #expect(alice.snap.phase == .awaitingResults && !alice.snap.isComplete, "Alice wartet auf Bob")

        server.hub.setFaults([])
        server.hub.restore(bobRoom)
        bob.session.finishRound(Self.round(700))
        await settle(all)
        await advance(OnlineDuelConfig.resultPollIntervalMs, all)
        #expect(alice.snap.isComplete && alice.snap.winnerIndex == 1 && !alice.snap.wonByForfeit)
    }

    @Test("Presence-Abgang, Raum zu: Sieg durch Aufgabe")
    func presenceDepartureWithClosedRoomIsForfeit() async {
        let all = devices(["Alice", "Bob"])
        let alice = all[0]
        await gather(all)
        await startRun(all)
        let bobRoom = server.hub.channels(owner: "Bob").last { $0.topic != "duel-lobby" }!
        server.hub.setFaults([.drop(DuelEventName.live)])
        server.closeRoom(alice.snap.roomCode)
        server.hub.drop(bobRoom)
        await advance(OnlineDuelConfig.presenceGraceMs + 250, all)
        #expect(alice.snap.departedPlayers == [1])
        alice.session.finishRound(Self.round(500))
        await settle(all)
        #expect(alice.snap.isComplete && alice.snap.winnerIndex == 0 && alice.snap.wonByForfeit)
    }

    @Test("Presence-Abgang, Abfrage scheitert am Netz: kein Sieg, spaeter belegt die Wiederholung ihn")
    func presenceDepartureWithFailedQueryIsNoForfeit() async {
        let all = devices(["Alice", "Bob"])
        let alice = all[0]
        await gather(all)
        await startRun(all)
        let bobRoom = server.hub.channels(owner: "Bob").last { $0.topic != "duel-lobby" }!
        server.hub.setFaults([.drop(DuelEventName.live)])
        server.closeRoom(alice.snap.roomCode)
        alice.client.setOffline(true)
        server.hub.drop(bobRoom)
        await advance(OnlineDuelConfig.presenceGraceMs + OnlineDuelConfig.resultPollIntervalMs, all)
        #expect(alice.snap.departedPlayers.isEmpty, "Netzfehler gilt nicht als geschlossen")
        #expect(!alice.session.shouldEndRoundEarly)

        alice.client.setOffline(false)
        await advance(OnlineDuelConfig.resultPollIntervalMs + 250, all)
        #expect(alice.snap.departedPlayers == [1])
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
        // Schweigen ist kein Ausstieg - ein Funkloch kann voruebergehen.
        #expect(all[0].snap.departedPlayers.isEmpty)
        #expect(!all[0].session.shouldEndRoundEarly)
        server.hub.setFaults([])
        await advance(OnlineDuelConfig.scoreBroadcastIntervalMs, all)
        #expect(all[0].snap.opponents[1]?.isGone == false)
    }

    @Test("Stiller Gegner ohne Ausstieg: am Rundenende wird weiter auf ihn gewartet")
    func staleOpponentIsAwaited() async {
        let all = devices(["Alice", "Bob"])
        await gather(all)
        await startRun(all)
        server.hub.setFaults([.drop(DuelEventName.live)])
        await advance(OnlineDuelConfig.liveStaleMs + OnlineDuelConfig.scoreBroadcastIntervalMs * 2, all)
        #expect(all[0].snap.opponents[1]?.isGone == true)
        all[0].session.finishRound(Self.round(400))
        await advance(OnlineDuelConfig.resultPollIntervalMs, all)
        #expect(all[0].snap.phase == .awaitingResults)
        #expect(!all[0].snap.isComplete)
        // Bob war nur still und gibt noch ab.
        all[1].session.finishRound(Self.round(600))
        await settle(all)
        #expect(all[0].snap.phase == .finished && all[0].snap.winnerIndex == 1)
        #expect(!all[0].snap.wonByForfeit && all[0].snap.canRematch)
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

    @Test("Host verschwindet aus der Runde (nur Presence): Gast gewinnt durch Aufgabe, ohne zu warten")
    func hostLeavesRun() async {
        let all = devices(["Alice", "Bob"])
        await gather(all)
        await startRun(all)
        // Ohne Live-Status `left` - etwa App beendet: allein Presence meldet es.
        await all[0].session.leave()
        await advance(OnlineDuelConfig.presenceGraceMs + 250, all)
        let bob = all[1]
        #expect(bob.snap.phase == .running)
        #expect(bob.snap.departedPlayers == [0])
        #expect(bob.session.shouldEndRoundEarly)
        bob.session.finishRound(Self.round(500))
        await settle(all)
        #expect(bob.snap.phase == .finished)
        #expect(bob.snap.isComplete && bob.snap.winnerIndex == 1 && bob.snap.wonByForfeit)
        #expect(!bob.snap.resultsTimedOut && bob.snap.notice == .none)
        #expect(!bob.snap.canRematch, "Der Aussteiger hat den Raum geschlossen")
        // phase_2_46: Der Raum ist zu, das Ergebnis geht trotzdem noch rein.
        #expect(await bob.service.pendingResultCount() == 0)
        #expect(server.room(bob.snap.roomCode)?.participants[1]?.result != nil)
    }

    // MARK: - Aussteiger

    /// Geraetetest App gegen App: "Run verlassen" schickt `left` und verlaesst
    /// den Raum. Der andere sah "ausgestiegen", spielte weiter und wartete
    /// danach bis zur Ergebnisfrist auf ein Ergebnis, das nie kommen konnte.
    @Test("Zwei Geraete: Gegner steigt mitten in der Runde aus - Sieg durch Aufgabe sofort")
    func opponentAbortsRun() async {
        let all = devices(["Alice", "Bob"])
        let (alice, bob) = (all[0], all[1])
        await gather(all)
        await startRun(all)
        alice.session.updateLocalScore(320)
        bob.session.updateLocalScore(900)
        await advance(OnlineDuelConfig.scoreBroadcastIntervalMs, all)

        // GameScene.abortRun + RunView.abort.
        bob.session.setLocalActivity(.left)
        await bob.session.leave()
        await settle(all)
        #expect(alice.snap.departedPlayers == [1], "Live-Status `left` reicht - keine Karenz noetig")
        #expect(alice.snap.phase == .running)
        #expect(alice.session.shouldEndRoundEarly)

        alice.session.finishRound(Self.round(320))
        await settle(all)
        #expect(alice.snap.phase == .finished, "Kein Warten auf ein Ergebnis, das nie kommt")
        #expect(alice.snap.isComplete && alice.snap.winnerIndex == 0)
        #expect(alice.snap.wonByForfeit && DuelStandings.verdict(alice.snap) == .won)
        #expect(!alice.snap.canRematch)
        #expect(alice.snap.results[0]?.score == 320 && alice.snap.results[1] == nil)
        let standings = DuelStandings.standings(alice.snap)
        #expect(standings.map(\.index) == [0, 1])
        #expect(standings.map(\.hasLeft) == [false, true])
        #expect(DuelStandings.departedNames(alice.snap) == [alice.snap.label(for: 1)])

        // Spaeter kommt nichts mehr dazwischen - auch kein Zeitablauf.
        await advance(OnlineDuelConfig.resultTimeoutMs, all, step: 5_000)
        #expect(alice.snap.phase == .finished && !alice.snap.resultsTimedOut)
    }

    @Test("Drei Geraete: einer steigt aus - die anderen beenden normal, ohne auf ihn zu warten")
    func oneOfThreeLeaves() async {
        let all = devices(["Alice", "Bob", "Cara"])
        let (alice, bob, cara) = (all[0], all[1], all[2])
        await gather(all)
        await startRun(all)
        cara.session.setLocalActivity(.left)
        await cara.session.leave()
        await settle(all)
        for device in [alice, bob] {
            #expect(device.snap.departedPlayers == [2], "\(device.name)")
            #expect(!device.session.shouldEndRoundEarly, "Zu zweit geht es weiter")
            #expect(device.snap.phase == .running)
        }

        alice.session.finishRound(Self.round(700))
        await settle(all)
        #expect(alice.snap.phase == .awaitingResults, "Bob spielt noch")
        bob.session.finishRound(Self.round(800))
        await settle(all)
        for device in [alice, bob] {
            #expect(device.snap.phase == .finished, "\(device.name)")
            #expect(device.snap.isComplete && device.snap.winnerIndex == 1)
            #expect(!device.snap.wonByForfeit && !device.snap.canRematch)
            let standings = DuelStandings.standings(device.snap)
            #expect(standings.map(\.index) == [1, 0, 2])
            #expect(standings.map(\.place) == [1, 2, 3])
            #expect(standings.last?.hasLeft == true)
        }
    }

    @Test("Drei Geraete: beide anderen steigen aus - der Letzte gewinnt durch Aufgabe")
    func lastOneStanding() async {
        let all = devices(["Alice", "Bob", "Cara"])
        await gather(all)
        await startRun(all)
        for leaver in all.dropFirst() {
            leaver.session.setLocalActivity(.left)
            await leaver.session.leave()
            await settle(all)
        }
        let alice = all[0]
        #expect(alice.snap.departedPlayers == [1, 2])
        #expect(alice.session.shouldEndRoundEarly)
        alice.session.finishRound(Self.round(100))
        await settle(all)
        #expect(alice.snap.phase == .finished && alice.snap.wonByForfeit && alice.snap.winnerIndex == 0)
        let names = [alice.snap.label(for: 1), alice.snap.label(for: 2)]
        #expect(DuelStandings.departedNames(alice.snap) == names)
        #expect(OnlineDuelText.forfeitLine(names: names)
            == "\(names[0]) und \(names[1]) haben das Duell verlassen - du gewinnst")
    }

    @Test("Wer erst fertig meldet und dann ins Menue geht, ist kein Aussteiger")
    func finishedThenLeftIsNoForfeit() async {
        let all = devices(["Alice", "Bob"])
        let (alice, bob) = (all[0], all[1])
        await gather(all)
        await startRun(all)
        // Bobs Ergebnis-Broadcast haengt; sein `fertig` kommt an.
        server.hub.setFaults([.hold(DuelEventName.roundResult)])
        bob.session.finishRound(Self.round(900))
        await settle(all)
        #expect(alice.snap.opponents[1]?.activity == .finished)
        await bob.session.leave()
        await advance(OnlineDuelConfig.presenceGraceMs + 250, all)
        #expect(alice.snap.departedPlayers.isEmpty)
        #expect(!alice.session.shouldEndRoundEarly)
        server.hub.setFaults([])
        server.hub.releaseHeld()
        await settle(all)
        alice.session.finishRound(Self.round(500))
        await settle(all)
        #expect(alice.snap.phase == .finished && alice.snap.winnerIndex == 1 && !alice.snap.wonByForfeit)
    }

    @Test("Drei Geraete: Presence-Abgang mit Rueckkehr - wer wieder Staende schickt, wird wieder erwartet")
    func presenceDepartureRevoked() async {
        let all = devices(["Alice", "Bob", "Cara"])
        await gather(all)
        await startRun(all)
        let caraRoom = server.hub.channels(owner: "Cara").last { $0.topic != "duel-lobby" }!
        server.hub.drop(caraRoom)
        await advance(OnlineDuelConfig.presenceGraceMs + 250, all)
        #expect(all[0].snap.departedPlayers.isEmpty, "Raum offen: Cara ist nur abwesend")
        #expect(all[0].snap.opponents[2]?.isGone == true)
        server.hub.restore(caraRoom)
        await advance(OnlineDuelConfig.scoreBroadcastIntervalMs * 2, all)
        #expect(all[0].snap.departedPlayers.isEmpty)
        all[0].session.finishRound(Self.round(100))
        all[1].session.finishRound(Self.round(200))
        await settle(all)
        #expect(all[0].snap.phase == .awaitingResults, "Cara spielt wieder mit")
        all[2].session.finishRound(Self.round(300))
        await settle(all)
        #expect(all[0].snap.isComplete && all[0].snap.winnerIndex == 2)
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

    /// Geraetetest v0.1.445: A fragt zuerst und wartet, B loest den Reset aus
    /// und stand in der neuen Lobby allein da. Ohne Lobbyansicht (alter
    /// Server, gescheiterte Abfrage) bleibt nur Presence, und deren
    /// Vollabgleich im neuen Kanal kennt A erst, wenn A per Poll nachkommt.
    @Test("Rematch: wer den Reset ausloest, verliert den wartenden Mitspieler nicht aus der Liste")
    func rematchResetterKeepsWaitingPeer() async {
        server.missingFunctions = ["get_duel_lobby_state"]
        let all = devices(["Alice", "Bob"])
        let (alice, bob) = (all[0], all[1])
        await gather(all)
        await startRun(all)
        alice.session.finishRound(Self.round(20))
        bob.session.finishRound(Self.round(10))
        await settle(all)
        await advance(OnlineDuelConfig.resultPollIntervalMs, all)
        let names = bob.snap.playerNames
        #expect(names[0] != nil && names[1] != nil)

        await alice.session.requestRematch()
        await settle(all)
        #expect(alice.snap.phase == .rematchWaiting)
        await bob.session.requestRematch()
        await settle(all)
        #expect(bob.snap.phase == .roomLobby)
        #expect(alice.snap.phase == .rematchWaiting, "A ist noch nicht im neuen Kanal")
        #expect(bob.snap.playerNames == names, "B sieht A schon vor dessen Rueckkehr")

        await advance(OnlineDuelConfig.startPollIntervalMs * 2, all)
        #expect(alice.snap.phase == .roomLobby)
        #expect(bob.snap.playerNames == names)
        #expect(alice.snap.playerNames == names)
    }
}

/// Bonusvergabe ist fuers Online-Duell egal.
struct NoChallengeBonuses: ChallengeBonusGranting {
    func applyDailyBonus(coins: Int, xp: Int) -> ChallengeBonusGrant { ChallengeBonusGrant(coinsGained: 0, xpGained: 0) }
    func applyBotVictoryBonus(coins: Int, xp: Int) -> ChallengeBonusGrant { ChallengeBonusGrant(coinsGained: 0, xpGained: 0) }
}
