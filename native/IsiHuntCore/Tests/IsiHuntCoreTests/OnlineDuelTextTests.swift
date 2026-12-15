import Foundation
import Testing
@testable import IsiHuntCore

/// Live-Zeile im HUD (`HudScene.renderOpponentLive`) und Platzierung im
/// Duellergebnis.
@Suite("Online-Duell: Live-Zeile und Platzierung")
struct OnlineDuelTextTests {
    private func line(_ name: String?, _ status: DuelOpponentStatus, own: Double = 0, index: Int = 1) -> DuelHudLine? {
        OnlineDuelText.opponentLine(name: name, status: status, ownScore: own, index: index)
    }

    @Test("Vorsprung, Rueckstand und Gleichstand wie im Web")
    func lead() {
        let reported = DuelOpponentStatus(score: 1_250, activity: .playing, hasReported: true)
        #expect(line("Mira", reported, own: 1_000)?.text == "Mira 1.250 \u{00B7} 250 vorn")
        #expect(line("Mira", reported, own: 1_300)?.text == "Mira 1.250 \u{00B7} 50 hinten")
        #expect(line("Mira", reported, own: 1_250)?.text == "Mira 1.250")
        #expect(line("Mira", reported)?.isWarning == false)
    }

    @Test("Zustaende: fertig, abwesend, ausgestiegen, offline")
    func activities() {
        func status(_ activity: DuelActivity, gone: Bool = false) -> DuelOpponentStatus {
            DuelOpponentStatus(score: 90, activity: activity, isGone: gone, hasReported: true)
        }
        #expect(line("Ole", status(.finished)) == DuelHudLine(text: "Ole 90 \u{00B7} fertig", isWarning: false))
        #expect(line("Ole", status(.away)) == DuelHudLine(text: "Ole 90 \u{00B7} abwesend", isWarning: false))
        #expect(line("Ole", status(.left)) == DuelHudLine(text: "Ole ausgestiegen", isWarning: true))
        #expect(line("Ole", status(.playing, gone: true)) == DuelHudLine(text: "Ole 90 \u{00B7} offline", isWarning: true))
        // Ein Verbindungsverlust zeigt die Zeile auch ohne vorherigen Stand.
        #expect(line("Ole", DuelOpponentStatus(isGone: true))?.text == "Ole 0 \u{00B7} offline")
    }

    @Test("Ohne Namen Spielernummer, lange Namen gekuerzt")
    func names() {
        let reported = DuelOpponentStatus(score: 0, hasReported: true)
        #expect(line(nil, reported, index: 2)?.text == "Spieler 3 0")
        #expect(line("   ", reported, index: 0)?.text == "Spieler 1 0")
        #expect(line("Abcdefghijklmn", reported)?.text == "Abcdefghijklmn 0")
        #expect(line("Abcdefghijklmno", reported)?.text == "Abcdefghijklm\u{2026} 0")
    }

    @Test("Restzeit der Talentphase in aufgerundeten Sekunden")
    func draftCountdown() {
        #expect(OnlineDuelText.draftCountdown(remainingMs: 20_000) == "20 Sekunden zur Talentvergabe")
        #expect(OnlineDuelText.draftCountdown(remainingMs: 1) == "1 Sekunden zur Talentvergabe")
        #expect(OnlineDuelText.draftCountdown(remainingMs: 0).hasPrefix("Talentvergabe beendet"))
    }

    private func snapshot(_ scores: [Double?], local: Int, winner: Int?) -> DuelSessionSnapshot {
        var snapshot = DuelSessionSnapshot()
        snapshot.localPlayerIndex = local
        snapshot.playerCount = scores.count
        snapshot.results = scores.map { $0.map { DuelRoundResult(score: $0, bestCombo: 1, totalCollected: 1) } }
        snapshot.winnerIndex = winner
        snapshot.isComplete = !scores.contains(nil)
        return snapshot
    }

    @Test("Platzierung: absteigend, Gleichstand teilt den Platz")
    func standings() {
        let result = DuelStandings.standings(snapshot([300, 500, 300, 100], local: 2, winner: 1))
        #expect(result.map(\.index) == [1, 0, 2, 3])
        #expect(result.map(\.place) == [1, 2, 2, 4])
        #expect(result.first { $0.isLocal }?.index == 2)
        #expect(result.filter(\.isWinner).map(\.index) == [1])
        #expect(DuelStandings.scoreGap(snapshot([300, 500, 300, 100], local: 2, winner: 1)) == 400)
    }

    @Test("Aufgabe: Aussteiger teilen sich den letzten Platz, Text nennt sie")
    func forfeit() {
        var snap = snapshot([300, nil, 500, nil], local: 0, winner: 2)
        snap.departedPlayers = [1, 3]
        let result = DuelStandings.standings(snap)
        #expect(result.map(\.index) == [2, 0, 1, 3])
        #expect(result.map(\.place) == [1, 2, 3, 3])
        #expect(result.map(\.hasLeft) == [false, false, true, true])
        #expect(!snap.opponentsAllDeparted)
        #expect(OnlineDuelText.forfeitLine(names: ["Mira"]) == "Mira hat das Duell verlassen - du gewinnst")
        #expect(OnlineDuelText.forfeitLine(names: ["Mira", "Tobi", "Ole"])
            == "Mira, Tobi und Ole haben das Duell verlassen - du gewinnst")
    }

    @Test("Urteil: Sieg, Niederlage, geteilter erster Platz")
    func verdict() {
        #expect(DuelStandings.verdict(snapshot([500, 300], local: 0, winner: 0)) == .won)
        #expect(DuelStandings.verdict(snapshot([500, 300], local: 1, winner: 0)) == .lost)
        #expect(DuelStandings.verdict(snapshot([500, 500, 100], local: 1, winner: nil)) == .draw)
        #expect(DuelStandings.verdict(snapshot([500, 500, 100], local: 2, winner: nil)) == .lost)
    }
}

@Suite("Online-Duell: Rundenergebnis aus dem Lauf")
struct DuelRoundResultFromStatsTests {
    @Test("Punkte, Dauer und Fang je Seltenheit wie GameScene.ts endRun")
    func fromStats() {
        let stats = RunStats(
            worldId: "silberhain", score: 4_321, bestCombo: 7, bestMultiplier: 2,
            collected: RarityCounts(poor: 3, common: 5, legendary: 1), totalCollected: 9, missed: 2, xpGained: 50,
            durationMs: 90_000)
        let result = DuelRoundResult(stats: stats)
        #expect(result.score == 4_321 && result.bestCombo == 7 && result.totalCollected == 9)
        #expect(result.durationMs == 90_000)
        #expect(result.collected?["poor"] == 3 && result.collected?["legendary"] == 1)
        #expect(result.collected?["epic"] == 0 && result.collected?.count == RarityId.allCases.count)
        // Was die Outbox speichern wuerde, besteht ihre eigene Pruefung.
        #expect(DuelRules.isValidStoredResult(.object(result.json)))
    }
}

@Suite("Online-Duell: Raumzeilen")
struct OnlineDuelSlotTextTests {
    @Test("Platz ab 1, eigener Name mit (Du)")
    func slotLine() {
        #expect(OnlineDuelText.slotLine(index: 0, name: "Mira", isLocal: false) == "1. Mira")
        #expect(OnlineDuelText.slotLine(index: 2, name: "Nina", isLocal: true) == "3. Nina (Du)")
        #expect(OnlineDuelText.connectedHeading(count: -1, max: 4) == "0/4 SPIELER VERBUNDEN")
    }
}
