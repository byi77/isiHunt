import Foundation
import Testing
@testable import IsiHuntCore

/// Ersatz fuer `ProgressionSystem` ohne Levelaufstiege - nur fuer den Test, der
/// zeigt, dass die Naht austauschbar ist. Alle anderen Tests laufen ueber die
/// echte Progression (`ProgressionChallengeBonuses`), wie TS es tut.
private struct DirectBonuses: ChallengeBonusGranting {
    let save: SaveSystem

    func applyDailyBonus(coins: Int, xp: Int) -> ChallengeBonusGrant {
        save.update { data in
            data.coins += coins
            data.xp += xp
            data.totalCoinsEarned += coins
        }
        return ChallengeBonusGrant(coinsGained: coins, xpGained: xp)
    }

    func applyBotVictoryBonus(coins: Int, xp: Int) -> ChallengeBonusGrant {
        applyDailyBonus(coins: coins, xp: xp)
    }
}

private final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var stored = false
    var value: Bool {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }
}

private func makeChallenge(
    save: SaveSystem? = nil, signedIn: Flag = Flag(), seeds: [String] = [], direct: Bool = false
) -> (ChallengeSystem, SaveSystem) {
    let saveSystem = save ?? makeTestSaveSystem().0
    let queue = SeedQueue(seeds)
    let challenge = ChallengeSystem(
        save: saveSystem,
        bonuses: direct ? DirectBonuses(save: saveSystem) : ProgressionChallengeBonuses(save: saveSystem),
        isSignedIn: { signedIn.value },
        makeSeed: { queue.next() ?? ChallengeSystem.randomSeed() })
    return (challenge, saveSystem)
}

private final class SeedQueue: @unchecked Sendable {
    private let lock = NSLock()
    private var seeds: [String]
    init(_ seeds: [String]) { self.seeds = seeds }
    func next() -> String? { lock.withLock { seeds.isEmpty ? nil : seeds.removeFirst() } }
}

/// Ein beendeter Durchgang; nur `score` ist fuer den Vergleich entscheidend.
private func createRun(_ score: Int, bestCombo: Int = 0, totalCollected: Int = 0) -> RunStats {
    RunStats(
        worldId: Worlds.defaultWorldId, score: score, bestCombo: bestCombo, bestMultiplier: 1,
        collected: .empty, totalCollected: totalCollected, missed: 0, xpGained: 0)
}

private let defaultWorld = Worlds.defaultWorldId
private let playerCount = ChallengeConfig.defaultPlayerCount

private func playRounds(_ challenge: ChallengeSystem, _ scores: [Int]) {
    challenge.start(defaultWorld)
    for score in scores { challenge.submitRound(createRun(score)) }
}

private let sampleRound = ChallengeRound(score: 1, bestCombo: 1, totalCollected: 1)

@Suite("start und clear")
struct ChallengeStartTests {
    @Test("legt ein Duell ohne gespielte Runden an")
    func startsEmpty() {
        let (challenge, _) = makeChallenge()
        let state = challenge.start(defaultWorld)

        #expect(state.worldId == defaultWorld)
        #expect(state.rounds.isEmpty)
        #expect(state.seed != "")
    }

    @Test("gibt den Zustand frei")
    func clears() {
        let (challenge, _) = makeChallenge()
        challenge.start(defaultWorld)
        challenge.clear()

        #expect(challenge.getState() == nil)
    }

    @Test("liefert vor dem Start keinen Zustand")
    func noStateBeforeStart() {
        #expect(makeChallenge().0.getState() == nil)
    }

    @Test("vergibt fuer jedes Duell einen eigenen Seed")
    func distinctSeeds() {
        // Fairness-Regel 1: beide Spieler EINES Duells teilen den Seed, zwei
        // aufeinanderfolgende Duelle duerfen ihn nicht teilen.
        let (challenge, _) = makeChallenge()
        let first = challenge.start(defaultWorld).seed
        let second = challenge.start(defaultWorld).seed

        #expect(second != first)
    }

    @Test("der Standard-Seed hat die Form Zeit-Zufall in Basis 36")
    func seedShape() {
        let seed = ChallengeSystem.randomSeed()
        let parts = seed.split(separator: "-", omittingEmptySubsequences: false)

        #expect(parts.count == 2)
        #expect(parts[1].count == 6)
        #expect(seed.unicodeScalars.allSatisfy { $0 == "-" || "0123456789abcdefghijklmnopqrstuvwxyz".unicodeScalars.contains($0) })
    }

    @Test("verwirft die Runden des vorigen Duells beim Neustart")
    func discardsOldRounds() {
        let (challenge, _) = makeChallenge()
        playRounds(challenge, [100])

        #expect(challenge.start(defaultWorld).rounds.isEmpty)
    }

    @Test("uebernimmt den letzten Talent-Build als Rematch-Vorschlag")
    func rematchKeepsBuild() {
        let (challenge, _) = makeChallenge()
        let first = challenge.start(defaultWorld, suggestedDrafts: [[.reach: 3], [.fortune: 2]])
        #expect(challenge.duelTalentDraft(for: 0) == [.reach: 3])

        challenge.changeDuelTalentRank(0, talentId: .reach, delta: -1, budget: 10)
        let second = challenge.rematch()

        #expect(second.duelTalentDrafts == [[.reach: 2], [.fortune: 2]])
        #expect(second.seed != first.seed)
    }
}

@Suite("rematch")
struct ChallengeRematchTests {
    @Test("behaelt die Welt und wechselt den Seed")
    func keepsWorld() {
        let (challenge, _) = makeChallenge()
        let other = Worlds.all.first { $0.id != defaultWorld } ?? Worlds.all[0]
        let first = challenge.start(other.id)

        challenge.submitRound(createRun(100))
        let second = challenge.rematch()

        #expect(second.worldId == other.id)
        #expect(second.seed != first.seed)
        #expect(second.rounds.isEmpty)
    }

    @Test("stuerzt nicht ab, wenn nie ein Duell lief")
    func withoutDuel() {
        #expect(makeChallenge().0.rematch().rounds.isEmpty)
    }
}

@Suite("Rundenablauf")
struct ChallengeRoundTests {
    @Test("nennt vor dem Start Spieler 1 als naechsten")
    func firstPlayer() {
        #expect(makeChallenge().0.currentPlayerIndex() == 0)
    }

    @Test("rueckt mit jedem eingetragenen Durchgang einen Spieler weiter")
    func advances() {
        let (challenge, _) = makeChallenge()
        challenge.start(defaultWorld)
        #expect(challenge.currentPlayerIndex() == 0)

        challenge.submitRound(createRun(100))
        #expect(challenge.currentPlayerIndex() == 1)
    }

    @Test("uebernimmt Punkte, Combo und Fangzahl des Durchgangs")
    func takesValues() {
        let (challenge, _) = makeChallenge()
        challenge.start(defaultWorld)
        challenge.submitRound(createRun(420, bestCombo: 17, totalCollected: 33))

        #expect(challenge.getState()?.rounds.first == ChallengeRound(score: 420, bestCombo: 17, totalCollected: 33))
    }

    @Test("ignoriert Durchgaenge ohne laufendes Duell")
    func ignoresWithoutDuel() {
        let (challenge, _) = makeChallenge()
        challenge.submitRound(createRun(100))

        #expect(challenge.getState() == nil)
    }

    @Test("nimmt nach dem letzten Spieler keine weiteren Durchgaenge an")
    func stopsAfterLastPlayer() {
        let (challenge, _) = makeChallenge()
        playRounds(challenge, Array(repeating: 100, count: playerCount))
        challenge.submitRound(createRun(999))

        #expect(challenge.getState()?.rounds.count == playerCount)
    }

    @Test("gilt erst als beendet, wenn alle Spieler gespielt haben")
    func completesAfterAll() {
        let (challenge, _) = makeChallenge()
        challenge.start(defaultWorld)

        for _ in 1..<playerCount {
            challenge.submitRound(createRun(100))
            #expect(!challenge.isComplete())
        }

        challenge.submitRound(createRun(100))
        #expect(challenge.isComplete())
    }

    @Test("unterstuetzt bis zu vier lokale Spieler")
    func fourPlayers() {
        let (challenge, _) = makeChallenge()
        challenge.start(defaultWorld, playerCount: ChallengeConfig.maxPlayerCount)

        #expect(challenge.getState()?.playerCount == ChallengeConfig.maxPlayerCount)
        #expect(challenge.getState()?.duelTalentDrafts?.count == ChallengeConfig.maxPlayerCount)

        for score in [100, 200, 300, 400] { challenge.submitRound(createRun(score)) }

        #expect(challenge.isComplete())
        #expect(challenge.winnerIndex() == 3)
    }

    @Test("klemmt die Spielerzahl auf den erlaubten Bereich")
    func clampsPlayerCount() {
        let (challenge, _) = makeChallenge()
        #expect(challenge.start(defaultWorld, playerCount: 99).playerCount == ChallengeConfig.maxPlayerCount)
        #expect(challenge.start(defaultWorld, playerCount: -3).playerCount == ChallengeConfig.minPlayerCount)
    }

    @Test("ist ohne laufendes Duell nicht beendet")
    func notCompleteWithoutDuel() {
        #expect(!makeChallenge().0.isComplete())
    }
}

@Suite("scoreToBeat")
struct ChallengeScoreToBeatTests {
    @Test("gibt dem ersten Spieler keine Vorgabe")
    func noTargetForFirst() {
        let (challenge, _) = makeChallenge()
        challenge.start(defaultWorld)

        #expect(challenge.scoreToBeat() == nil)
    }

    @Test("zeigt dem naechsten Spieler die hoechste bisherige Punktzahl")
    func showsBest() {
        let (challenge, _) = makeChallenge()
        challenge.start(defaultWorld)
        challenge.submitRound(createRun(250))

        #expect(challenge.scoreToBeat() == 250)
    }

    @Test("liefert ohne laufendes Duell nichts")
    func nothingWithoutDuel() {
        #expect(makeChallenge().0.scoreToBeat() == nil)
    }
}

@Suite("winnerIndex")
struct ChallengeWinnerTests {
    @Test("kuert niemanden, solange das Duell laeuft")
    func noWinnerWhileRunning() {
        let (challenge, _) = makeChallenge()
        challenge.start(defaultWorld)
        challenge.submitRound(createRun(500))

        #expect(challenge.winnerIndex() == nil)
    }

    @Test("kuert den Spieler mit der hoechsten Punktzahl")
    func highestWins() {
        let (challenge, _) = makeChallenge()
        playRounds(challenge, [100, 300])
        #expect(challenge.winnerIndex() == 1)

        playRounds(challenge, [300, 100])
        #expect(challenge.winnerIndex() == 0)
    }

    @Test("meldet bei Gleichstand keinen Sieger")
    func tie() {
        let (challenge, _) = makeChallenge()
        playRounds(challenge, [200, 200])

        #expect(challenge.winnerIndex() == nil)
    }

    @Test("meldet auch bei einem Duell ohne Punkte einen Gleichstand")
    func tieWithoutPoints() {
        let (challenge, _) = makeChallenge()
        playRounds(challenge, [0, 0])

        #expect(challenge.winnerIndex() == nil)
    }
}

@Suite("challengePlayerLabel")
struct ChallengePlayerLabelTests {
    @Test("benennt jeden regulaeren Spieler")
    func regular() {
        for index in 0..<playerCount {
            #expect(ChallengeConfig.playerLabel(index) == "Spieler \(index + 1)")
        }
    }

    @Test("faellt fuer unbekannte Indizes auf einen erzeugten Namen zurueck")
    func fallback() {
        #expect(ChallengeConfig.playerLabel(playerCount + 5) == "Spieler \(playerCount + 6)")
    }
}

@Suite("Bot-Duell")
struct ChallengeBotTests {
    @Test("schiebt bei einer eingetragenen Runde zwei Eintraege (Spieler + Bot)")
    func twoEntries() {
        let (challenge, _) = makeChallenge()
        challenge.startBot(defaultWorld, difficulty: .normal)
        challenge.submitRound(createRun(200, bestCombo: 10, totalCollected: 40))

        // docs/AUDIT_2026-08-17.md Abschnitt 5.3: der Bot haengt eine zweite,
        // synthetische Runde an - isComplete() prueft nur >= 1.
        #expect(challenge.getState()?.rounds.count == 2)
        #expect(challenge.isComplete())
    }

    @Test("haelt den Spielerindex im Bot-Modus konstant bei 0")
    func indexStaysZero() {
        let (challenge, _) = makeChallenge()
        challenge.startBot(defaultWorld, difficulty: .normal)
        #expect(challenge.currentPlayerIndex() == 0)

        challenge.submitRound(createRun(200))
        // Der Mensch spielt im Bot-Modus immer zuerst.
        #expect(challenge.currentPlayerIndex() == 0)
    }

    @Test("bewertet den Bot proportional zur Spielerleistung, nie negativ")
    func neverNegative() throws {
        let (challenge, _) = makeChallenge()
        challenge.startBot(defaultWorld, difficulty: .easy)
        challenge.submitRound(createRun(1000, bestCombo: 20, totalCollected: 80))

        let bot = try #require(challenge.getState()?.rounds[1])
        #expect(bot.score >= 0)
        #expect(bot.bestCombo >= 0)
        #expect(bot.totalCollected >= 0)
    }

    @Test("kuert einen Sieger zwischen Spieler und Bot")
    func hasWinner() {
        let (challenge, _) = makeChallenge()
        challenge.startBot(defaultWorld, difficulty: .easy)
        challenge.submitRound(createRun(1000))

        // 'easy' hat den niedrigsten Faktor (0.72 +/- Rauschen): Der Bot bleibt
        // hinter einem hohen Score, es gibt keinen Gleichstand.
        #expect(challenge.winnerIndex() != nil)
    }

    @Test("vergibt den Siegbonus genau einmal, wenn der Spieler den Bot besiegt")
    func awardsOnce() throws {
        let (challenge, save) = makeChallenge()
        challenge.startBot(defaultWorld, difficulty: .easy)
        challenge.submitRound(createRun(1000))

        let reward = try #require(challenge.awardBotVictory())
        let coinsAfterFirst = save.load().coins

        #expect(reward.xp == Balance.shared.botVictoryBonusXp)
        #expect(reward.coins >= Balance.shared.botVictoryBonusCoins)
        #expect(challenge.awardBotVictory() == reward)
        #expect(save.load().coins == coinsAfterFirst, "zweiter Aufruf bucht nicht erneut")
    }

    @Test("vergibt keinen Bonus, wenn der Bot gewinnt")
    func noBonusOnLoss() {
        let (challenge, _) = makeChallenge()
        challenge.startBot(defaultWorld, difficulty: .hard)
        challenge.submitRound(createRun(0))

        #expect(challenge.awardBotVictory() == nil)
    }

    @Test("uebernimmt fuer die Serverbuchung nur eine ausgestellte Match-ID")
    func takesMatchId() {
        let (challenge, _) = makeChallenge()
        challenge.startBot(defaultWorld, difficulty: .easy, botMatchId: "server-match-1")
        challenge.submitRound(createRun(1000))

        #expect(challenge.awardBotVictory()?.matchId == "server-match-1")
    }

    @Test("wechselt bei einem Rematch die Schwierigkeit nicht, aber den Seed")
    func rematchKeepsDifficulty() {
        let (challenge, _) = makeChallenge()
        challenge.startBot(defaultWorld, difficulty: .hard)
        let firstSeed = challenge.getState()!.seed
        challenge.submitRound(createRun(100))

        let second = challenge.rematch()

        #expect(second.kind == .bot)
        #expect(second.botDifficulty == .hard)
        #expect(second.seed != firstSeed)
        #expect(second.rounds.isEmpty)
    }
}

/// AUDIT_2026-09-05_REAUDIT, Befund 4: Der Anmeldestatus entscheidet, ob eine
/// Bot-Siegpraemie gesichert ist oder nur lokal steht.
@Suite("Nicht gesicherte Bot-Siegpraemie")
struct ChallengeBotRewardTests {
    @Test("markiert die Praemie als nur lokal, wenn ein angemeldeter Spieler ohne Match-ID gewinnt")
    func localOnlyWithoutMatchId() throws {
        let signedIn = Flag()
        signedIn.value = true
        let (challenge, _) = makeChallenge(signedIn: signedIn)
        // So sieht ein fehlgeschlagener `start_bot_match()` aus: Das Duell
        // startet trotzdem, aber es gibt keine serverseitige Berechtigung.
        challenge.startBot(defaultWorld, difficulty: .easy)
        challenge.submitRound(createRun(1000))

        let reward = try #require(challenge.awardBotVictory())

        #expect(reward.matchId == nil)
        // Ohne diese Kennzeichnung versprach der Ergebnisbildschirm eine
        // gesicherte Praemie, die der naechste Profilabgleich wieder loeschte.
        #expect(reward.localOnly == true)
    }

    @Test("markiert eine serverseitig gestartete Praemie nicht als lokal")
    func serverBackedIsNotLocal() {
        let signedIn = Flag()
        signedIn.value = true
        let (challenge, _) = makeChallenge(signedIn: signedIn)
        challenge.startBot(defaultWorld, difficulty: .easy, botMatchId: "server-match-1")
        challenge.submitRound(createRun(1000))

        let reward = challenge.awardBotVictory()

        #expect(reward?.matchId == "server-match-1")
        #expect(reward?.localOnly == nil)
    }

    @Test("markiert die Praemie eines abgemeldeten Spielers nicht als lokal")
    func signedOutIsNotLocal() {
        // Ohne Konto gibt es keinen Serverstand, der die lokale Gutschrift
        // ueberschreiben koennte - sie ist dauerhaft.
        let (challenge, _) = makeChallenge()
        challenge.startBot(defaultWorld, difficulty: .easy)
        challenge.submitRound(createRun(1000))

        #expect(challenge.awardBotVictory()?.localOnly == nil)
    }
}

@Suite("Netzwerk-Duell")
struct ChallengeOnlineTests {
    private func start(_ challenge: ChallengeSystem, index: Int = 0, count: Int = 2, drafts: [TalentRanks]? = nil, token: String = "") -> ChallengeState {
        challenge.startOnline(
            defaultWorld, seed: "seed-abc", roomCode: "CODE01", localPlayerIndex: index,
            participantToken: token, suggestedDrafts: drafts, playerCount: count)
    }

    @Test("legt den Zustand mit dem uebergebenen Seed und Raum-Code an")
    func createsState() {
        let (challenge, _) = makeChallenge()
        let state = start(challenge)

        #expect(state.kind == .duelOnline)
        #expect(state.seed == "seed-abc")
        #expect(state.online?.roomCode == "CODE01")
        #expect(state.online?.localPlayerIndex == 0)
        #expect(state.rounds.isEmpty)
    }

    @Test("zeigt im Netzwerk-Duell die Namen an fester Spielerposition")
    func namesAtFixedSlots() {
        let (challenge, _) = makeChallenge()
        _ = start(challenge)
        challenge.updateOnlinePlayerNames(["Alice", "Bob"])

        #expect(challenge.playerLabel(0) == "Alice")
        #expect(challenge.playerLabel(1) == "Bob")
    }

    @Test("nutzt den localPlayerIndex als currentPlayerIndex, unabhaengig von gespielten Runden")
    func usesLocalIndex() {
        let (challenge, _) = makeChallenge()
        _ = start(challenge, index: 1)

        #expect(challenge.currentPlayerIndex() == 1)
    }

    @Test("ist erst vollstaendig, wenn beide Positionen gesetzt sind")
    func completeWhenBoth() {
        let (challenge, _) = makeChallenge()
        _ = start(challenge)
        #expect(!challenge.isComplete())

        challenge.submitOnlineRound(0, ChallengeRound(score: 100, bestCombo: 5, totalCollected: 20))
        #expect(!challenge.isComplete())

        challenge.submitOnlineRound(1, ChallengeRound(score: 200, bestCombo: 8, totalCollected: 30))
        #expect(challenge.isComplete())
    }

    @Test("unterstuetzt vier Online-Spieler mit fester Slot-Zuordnung")
    func fourPlayers() {
        let (challenge, _) = makeChallenge()
        _ = start(challenge, index: 3, count: 4)
        challenge.updateOnlinePlayerNames(["Alice", "Bob", "Cara", "Dora"])

        #expect(challenge.getState()?.playerCount == 4)
        #expect(challenge.playerLabel(0) == "Alice")
        #expect(challenge.playerLabel(3) == "Dora")

        for (index, score) in [(2, 300), (0, 100), (3, 400)] {
            challenge.submitOnlineRound(index, ChallengeRound(score: score, bestCombo: 1, totalCollected: 1))
        }
        #expect(!challenge.isComplete())

        challenge.submitOnlineRound(1, ChallengeRound(score: 200, bestCombo: 1, totalCollected: 1))

        #expect(challenge.isComplete())
        #expect(challenge.getState()?.rounds.map(\.score) == [100, 200, 300, 400])
        #expect(challenge.winnerIndex() == 3)
    }

    @Test("loescht bei einem vollstaendigen Presence-Stand verlassene Namen")
    func removesLeftNames() {
        let (challenge, _) = makeChallenge()
        _ = start(challenge)
        challenge.updateOnlinePlayerNames(["Alice", "Bob", "Cara", nil])
        challenge.updateOnlinePlayerNames(["Alice", nil, "Cara", nil], replaceExisting: true)

        #expect(challenge.playerLabel(1) == "Spieler 2")
        #expect(challenge.playerLabel(2) == "Cara")
    }

    @Test("uebernimmt den eigenen Namen aus dem Spielstand, bereinigt")
    func ownNameFromSave() {
        let (saveSystem, _) = makeTestSaveSystem()
        saveSystem.setPlayerName("max_1234")
        let (challenge, _) = makeChallenge(save: saveSystem)
        _ = start(challenge, index: 1)

        #expect(challenge.playerLabel(1) == "Max1234")
        #expect(challenge.playerLabel(0) == "Spieler 1")
    }

    @Test("ordnet Ergebnisse der festen Position zu, nicht der Ankunftsreihenfolge")
    func fixedPosition() {
        // Regressionsfall: Das Gegnerergebnis (Index 1) trifft zuerst ein, das
        // eigene (Index 0) danach. Ein simples push() legte das erste
        // eingetroffene Ergebnis an Position 0, egal von wem es stammt.
        let (challenge, _) = makeChallenge()
        _ = start(challenge)

        challenge.submitOnlineRound(1, ChallengeRound(score: 999, bestCombo: 1, totalCollected: 1))
        challenge.submitOnlineRound(0, ChallengeRound(score: 50, bestCombo: 1, totalCollected: 1))

        let rounds = challenge.getState()?.rounds
        #expect(rounds?[0] == ChallengeRound(score: 50, bestCombo: 1, totalCollected: 1))
        #expect(rounds?[1] == ChallengeRound(score: 999, bestCombo: 1, totalCollected: 1))
    }

    @Test("erlaubt winnerIndex() unveraendert zu funktionieren, sobald beide Ergebnisse da sind")
    func winnerAfterBoth() {
        let (challenge, _) = makeChallenge()
        _ = start(challenge)
        challenge.submitOnlineRound(1, ChallengeRound(score: 999, bestCombo: 1, totalCollected: 1))
        challenge.submitOnlineRound(0, ChallengeRound(score: 50, bestCombo: 1, totalCollected: 1))

        #expect(challenge.winnerIndex() == 1)
    }

    @Test("ignoriert Positionen ausserhalb der Spielerzahl")
    func ignoresOutOfRange() {
        let (challenge, _) = makeChallenge()
        _ = start(challenge)
        challenge.submitOnlineRound(2, sampleRound)
        challenge.submitOnlineRound(-1, sampleRound)

        #expect(challenge.getState()?.onlineRounds == [nil, nil])
    }

    @Test("ignoriert submitOnlineRound ohne laufendes Netzwerk-Duell")
    func ignoresLocalDuel() {
        let (challenge, _) = makeChallenge()
        challenge.start(defaultWorld)
        challenge.submitOnlineRound(0, ChallengeRound(score: 50, bestCombo: 1, totalCollected: 1))

        // Ein lokales Duell darf durch einen Fehlaufruf nicht veraendert werden.
        #expect(challenge.getState()?.rounds.isEmpty == true)
    }

    @Test("ignoriert submitRound (das lokale Pendant) bei einem Netzwerk-Duell")
    func ignoresSubmitRound() {
        let (challenge, _) = makeChallenge()
        _ = start(challenge)
        challenge.submitRound(createRun(100))

        #expect(challenge.getState()?.rounds.isEmpty == true)
    }

    @Test("aktualisiert den Uhr-Offset und die Startzeit")
    func updatesSync() {
        let (challenge, _) = makeChallenge()
        _ = start(challenge)
        challenge.updateOnlineSync(clockOffsetMs: 120, startAtServerMs: 1_700_000_000_000)

        let online = challenge.getState()?.online
        #expect(online?.clockOffsetMs == 120)
        #expect(online?.startAtServerMs == 1_700_000_000_000)
    }

    @Test("ignoriert updateOnlineSync ohne laufendes Netzwerk-Duell")
    func ignoresSyncWithoutOnline() {
        let (challenge, _) = makeChallenge()
        challenge.start(defaultWorld)
        challenge.updateOnlineSync(clockOffsetMs: 120, startAtServerMs: 1_700_000_000_000)

        #expect(challenge.getState()?.online == nil)
    }

    @Test("behaelt beim Netzwerk-Rematch Raum und Spielerposition")
    func rematchKeepsRoom() {
        let (challenge, _) = makeChallenge()
        let first = start(challenge, drafts: [[.reach: 2], [.fortune: 3]], token: String(repeating: "a", count: 64))
        let second = challenge.rematch()

        #expect(second == first)
        #expect(second.kind == .duelOnline)
        #expect(second.online?.roomCode == "CODE01")

        challenge.resetOnlineMatch(seed: "seed-rematch", matchNumber: 2)
        #expect(challenge.getState()?.seed == "seed-rematch")
        #expect(challenge.getState()?.duelMatchNumber == 2)
        #expect(challenge.getState()?.duelTalentDrafts == [[.reach: 2], [.fortune: 3]])
    }

    @Test("ein Rematch loescht Ergebnisse und Startzeit, behaelt aber den Uhr-Offset")
    func rematchResetsRounds() {
        let (challenge, _) = makeChallenge()
        _ = start(challenge)
        challenge.updateOnlineSync(clockOffsetMs: 40, startAtServerMs: 5)
        challenge.submitOnlineRound(0, sampleRound)
        challenge.submitOnlineRound(1, sampleRound)

        challenge.resetOnlineMatch(seed: "neu", matchNumber: 3)

        let state = challenge.getState()
        #expect(state?.rounds.isEmpty == true)
        // Wie TS: `onlineRounds` bleibt als Positionsliste erhalten.
        #expect(state?.onlineRounds?.count == 2)
        #expect(state?.online?.startAtServerMs == nil)
        #expect(state?.online?.clockOffsetMs == 40)
    }

    @Test("resetOnlineMatch greift nur im Netzwerk-Duell")
    func rematchOnlyOnline() {
        let (challenge, _) = makeChallenge()
        challenge.start(defaultWorld)

        #expect(challenge.resetOnlineMatch(seed: "x", matchNumber: 2) == nil)
    }

    @Test("klemmt einen ungueltigen Spielerindex auf 0")
    func clampsIndex() {
        let (challenge, _) = makeChallenge()
        #expect(start(challenge, index: 9).online?.localPlayerIndex == 0)
        #expect(start(challenge, index: -1).online?.localPlayerIndex == 0)
    }
}

/// Wie `ChallengeSystem.test.ts`: das Modul wird vor jedem Test frisch geladen,
/// weil SaveSystem einen Cache haelt - hier ein neues SaveSystem.
@Suite("Tages-Herausforderung")
struct ChallengeDailyTests {
    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    @Test("bildet lokale Kalenderdaten reproduzierbar als Tagesschluessel ab")
    func dailyKeys() {
        let (challenge, _) = makeChallenge()
        let local = date(2026, 8, 17, 23, 59)

        #expect(challenge.dailyKey(for: local) == "2026-08-17")
        #expect(challenge.dailyKeyForToday(local) == "2026-08-17")
    }

    @Test("akzeptiert im Client-Fenster nur Vortag, heute und Folgetag")
    func clientWindow() {
        let (challenge, _) = makeChallenge()
        let now = date(2026, 8, 17)

        #expect(challenge.isDailyKeyWithinClientWindow("2026-08-16", now: now))
        #expect(challenge.isDailyKeyWithinClientWindow("2026-08-17", now: now))
        #expect(challenge.isDailyKeyWithinClientWindow("2026-08-18", now: now))
        #expect(!challenge.isDailyKeyWithinClientWindow("2026-08-15", now: now))
        #expect(!challenge.isDailyKeyWithinClientWindow("kein-datum", now: now))
        #expect(!challenge.isDailyKeyWithinClientWindow("2026-02-30", now: now))
    }

    @Test("markiert den heutigen Tageslauf als noch nicht abgeschlossen")
    func notCompletedYet() {
        let (challenge, _) = makeChallenge()
        let state = challenge.startDaily(defaultWorld)

        #expect(state.kind == .daily)
        #expect(state.dailyCompleted == false)
    }

    @Test("vergibt Coins und XP genau einmal pro Tagesschluessel")
    func awardsOncePerKey() throws {
        let (challenge, save) = makeChallenge()
        challenge.startDaily(defaultWorld)
        let before = save.load()

        let reward = try #require(challenge.completeDaily(createRun(500)))

        #expect(reward.coins >= Balance.shared.dailyCompletionBonusCoins)
        #expect(reward.xp >= Balance.shared.dailyCompletionBonusXp)

        let after = save.load()
        #expect(after.totalDailyRuns == before.totalDailyRuns + 1)
        #expect(after.lastDailyKey == challenge.dailyKeyForToday())
    }

    @Test("verweigert einen zweiten Abschluss desselben Tages (Idempotenz-Guard)")
    func secondCompletionRefused() {
        let (challenge, save) = makeChallenge()
        challenge.startDaily(defaultWorld)
        challenge.completeDaily(createRun(500))
        let afterFirst = save.load()

        // Neuer Zustand mit demselben dailyKey, wie ihn ein zweiter Aufruf am
        // selben Tag (etwa nach einem Rematch) erzeugen wuerde.
        challenge.startDaily(defaultWorld)
        let second = challenge.completeDaily(createRun(999))
        let afterSecond = save.load()

        #expect(second == nil)
        #expect(afterSecond.coins == afterFirst.coins)
        #expect(afterSecond.totalDailyRuns == afterFirst.totalDailyRuns)
    }

    @Test("merkt den Tageslauf bereits als abgeschlossen, wenn lastDailyKey vom heutigen Tag stammt")
    func rememberedAsCompleted() {
        let (challenge, _) = makeChallenge()
        challenge.startDaily(defaultWorld)
        challenge.completeDaily(createRun(500))

        #expect(challenge.startDaily(defaultWorld).dailyCompleted == true)
    }

    @Test("vermerkt keinen Cloud-Nachtrag ohne Event-ID")
    func noPendingWithoutEvent() {
        let (challenge, save) = makeChallenge()
        challenge.startDaily(defaultWorld)
        challenge.completeDaily(createRun(500), eventId: nil)

        let data = save.load()
        #expect(data.pendingDailyKey == nil)
        #expect(data.pendingDailyEventId == nil)
        #expect(data.pendingDailyCoins == 0)
    }

    @Test("vermerkt einen Cloud-Nachtrag, wenn eine Event-ID uebergeben wird")
    func pendingWithEvent() {
        let (challenge, save) = makeChallenge()
        challenge.startDaily(defaultWorld)
        challenge.completeDaily(createRun(500), eventId: "event-123")

        let data = save.load()
        #expect(data.pendingDailyKey == challenge.dailyKeyForToday())
        #expect(data.pendingDailyEventId == "event-123")
        #expect(data.pendingDailyCoins > 0)
    }

    @Test("die Bonus-Naht ist austauschbar")
    func bonusSeamIsSwappable() {
        let (challenge, save) = makeChallenge(direct: true)
        challenge.startDaily(defaultWorld)
        let reward = challenge.completeDaily(createRun(500))

        #expect(save.load().coins == reward?.coins)
    }

    @Test("liefert ausserhalb des Tagesmodus keine Belohnung")
    func noRewardOutsideDaily() {
        let (challenge, _) = makeChallenge()
        challenge.start(defaultWorld)

        #expect(challenge.completeDaily(createRun(500)) == nil)
    }

    @Test("staffelt die Belohnung nach Punkteschwelle (performanceTier)")
    func tiers() {
        let (challenge, _) = makeChallenge()
        challenge.startDaily(defaultWorld)

        #expect(challenge.completeDaily(createRun(0))?.performanceTier == 0)
    }

    @Test("wechselt bei einem Rematch im Tagesmodus den Seed nicht, behaelt aber den Tagesschluessel")
    func dailyRematch() {
        let (challenge, _) = makeChallenge()
        let first = challenge.startDaily(defaultWorld)
        let second = challenge.rematch()

        #expect(second.kind == .daily)
        #expect(second.dailyKey == first.dailyKey)
    }

    @Test("der Tageslauf-Seed haengt nur von Welt und Tag ab")
    func dailySeedIsDeterministic() {
        let (challenge, _) = makeChallenge()
        let state = challenge.startDaily("frostzinne")

        #expect(state.seed == "daily-\(challenge.dailyKeyForToday())-frostzinne")
    }
}

// MARK: - Gegen TypeScript

@Suite("Duell gegen TypeScript")
struct ChallengeFixtureTests {
    private let fixture = SaveFixtures.all["challenge"]

    @Test("Bot-Runden aus Seed und Schwierigkeit entsprechen TypeScript")
    func botRounds() {
        let cases = fixture["botRounds"].array
        #expect(cases.count > 40)
        for entry in cases {
            let seed = entry["seed"].string
            let difficulty = BotDifficulty(rawValue: entry["difficulty"].string)!
            for round in entry["rounds"].array {
                let player = round["player"]
                let (challenge, _) = makeChallenge(seeds: [seed])
                challenge.startBot(defaultWorld, difficulty: difficulty)
                challenge.submitRound(createRun(
                    player["score"].int, bestCombo: player["bestCombo"].int,
                    totalCollected: player["totalCollected"].int))
                let bot = challenge.getState()!.rounds[1]
                let want = round["bot"]
                let label = "Seed \(seed) \(difficulty) Score \(player["score"].int)"
                #expect(bot.score == want["score"].int, "\(label) score")
                #expect(bot.bestCombo == want["bestCombo"].int, "\(label) combo")
                #expect(bot.totalCollected == want["totalCollected"].int, "\(label) collected")
            }
        }
    }

    @Test("Tagesschluessel und Client-Fenster entsprechen TypeScript")
    func dailyKeys() {
        let (challenge, _) = makeChallenge()
        let daily = fixture["daily"]

        func date(_ parts: JSONValue) -> Date {
            Calendar.current.date(from: DateComponents(
                year: parts["y"].int, month: parts["m"].int, day: parts["d"].int,
                hour: parts["h"].int, minute: parts["mi"].int))!
        }

        for entry in daily["keys"].array {
            #expect(challenge.dailyKey(for: date(entry["date"])) == entry["key"].string)
        }
        let windows = daily["windows"].array
        #expect(windows.count > 150)
        for entry in windows {
            let key = entry["key"].string
            #expect(
                challenge.isDailyKeyWithinClientWindow(key, now: date(entry["now"])) == entry["within"].bool,
                "Schluessel '\(key)' gegen \(entry["now"])")
        }
    }

    @Test("Tageslauf-Belohnungen entsprechen TypeScript")
    func dailyRewards() {
        for entry in fixture["dailyRewards"].array {
            let (challenge, save) = makeChallenge()
            challenge.startDaily(defaultWorld)
            let eventId = entry["eventId"].optionalString
            let reward = challenge.completeDaily(createRun(entry["score"].int), eventId: eventId)
            let label = "Score \(entry["score"].int) Event \(eventId ?? "-")"
            let want = entry["reward"]

            #expect(reward?.coins == want["coins"].int, "\(label) coins")
            #expect(reward?.xp == want["xp"].int, "\(label) xp")
            #expect(reward?.performanceTier == want["performanceTier"].int, "\(label) tier")

            let data = save.load()
            // Die Fixture haelt den Tagesschluessel ihres Erzeugungstages fest. Verglichen
            // wird deshalb, ob ein Schluessel gesetzt ist und ob er auf den Testtag zeigt -
            // sonst wird der Test am Tag nach dem Erzeugen rot (2026-12-10 so passiert).
            let today = challenge.dailyKeyForToday()
            func onTestDay(_ fixtureKey: String?) -> String? { fixtureKey == nil ? nil : today }
            #expect(data.lastDailyKey == onTestDay(entry["lastDailyKey"].optionalString), "\(label)")
            #expect(data.dailyBestScore == entry["dailyBestScore"].int, "\(label)")
            #expect(data.totalDailyRuns == entry["totalDailyRuns"].int, "\(label)")
            #expect(data.pendingDailyKey == onTestDay(entry["pendingDailyKey"].optionalString), "\(label)")
            #expect(data.pendingDailyEventId == entry["pendingDailyEventId"].optionalString, "\(label)")
            #expect(data.pendingDailyScore == entry["pendingDailyScore"].int, "\(label)")
            // Mit der echten Progression stimmen auch die Level-Coins.
            #expect(data.pendingDailyCoins == entry["pendingDailyCoins"].int, "\(label) pending coins")
            #expect(challenge.getState()?.dailyRewardCoins == entry["dailyRewardCoins"].int, "\(label)")
            #expect(data.coins == entry["coins"].int, "\(label) coins")
            #expect(data.level == entry["level"].int, "\(label) level")
            #expect(challenge.getState()?.dailyRewardXp == entry["dailyRewardXp"].int, "\(label)")
            #expect(challenge.getState()?.dailyPerformanceTier == entry["tier"].int, "\(label)")
        }
    }

    @Test("Tageslauf-Seeds entsprechen TypeScript")
    func dailySeeds() {
        let (challenge, _) = makeChallenge()
        for entry in fixture["dailySeeds"].array {
            let state = challenge.startDaily(entry["worldId"].string)
            #expect(state.seed.hasPrefix("daily-"))
            #expect(state.seed.hasSuffix("-\(entry["worldId"].string)"))
            // Das Datum der Fixture ist der Tag der Erzeugung, nicht heute:
            // Nur Form und Schluessel-Zuordnung sind vergleichbar.
            #expect(entry["seed"].string == "daily-\(entry["dailyKey"].string)-\(entry["worldId"].string)")
        }
    }
}
