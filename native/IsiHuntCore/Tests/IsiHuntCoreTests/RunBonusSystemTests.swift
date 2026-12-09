import Foundation
import Testing
@testable import IsiHuntCore

private let balance = Balance.shared

/// Die Mengen eines durchschnittlichen Runs, aus den Gewichten gerechnet.
///
/// Nicht von Hand eingetragen: Eine Aenderung der Seltenheitsgewichte soll den
/// Test mitziehen, statt ihn gegen einen veralteten Durchschnitt pruefen zu lassen.
private func durchschnittlicheAusbeute() -> RarityCounts {
    var result = RarityCounts.empty
    let all = balance.data.rarities.ordered
    let weightSum = all.reduce(0.0) { $0 + $1.weight }
    for (id, entry) in zip(RarityId.allCases, all) {
        result[id] = JS.roundToInt((balance.data.run.economyCatches * entry.weight) / weightSum)
    }
    return result
}

private func collected(_ partial: [RarityId: Int]) -> RarityCounts {
    var result = RarityCounts.empty
    for (id, count) in partial { result[id] = count }
    return result
}

@Suite("calculateRunBonus")
struct RunBonusTests {
    @Test("gibt einem leeren Run nichts")
    func empty() {
        let bonus = RunBonusSystem.calculate(collected: .empty, bestCombo: 0)
        #expect(bonus.entries.isEmpty)
        #expect(bonus.score == 0)
        #expect(bonus.xp == 0)
    }

    @Test("vergibt fuer jeden echten Run den sichtbaren Abschlussbonus")
    func completion() {
        let bonus = RunBonusSystem.calculate(
            collected: durchschnittlicheAusbeute(),
            bestCombo: Int(balance.comboTiers[3].minCombo)
        )
        let ids = bonus.entries.map(\.id)
        #expect(ids.contains("completion"))
        #expect(bonus.entries.first { $0.id == "completion" }?.score == balance.scoreForRuns(balance.data.runBonus.completion.scoreRuns))
        #expect(!ids.contains("rarity:rare"))
        #expect(!ids.contains("rarity:epic"))
    }

    @Test("zahlt je Gruppe nur die hoechste Stufe, nicht alle erreichten")
    func highestOnly() {
        let stufen = balance.runBonusRarityTiers(.rare)
        let hoechste = stufen.last!
        let bonus = RunBonusSystem.calculate(collected: collected([.rare: Int(hoechste.minCount)]), bestCombo: 0)
        let posten = bonus.entries.first { $0.id == "rarity:rare" }
        #expect(posten?.score == balance.scoreForRuns(hoechste.scoreRuns))
        // Aufsummiert waere es die Summe aller Stufen - das waere zu viel.
        #expect(posten!.score < balance.scoreForRuns(stufen.reduce(0.0) { $0 + $1.scoreRuns }))
    }

    @Test("deckelt die Summe und sagt es")
    func capped() {
        let bonus = RunBonusSystem.calculate(
            collected: collected([.poor: 200, .rare: 99, .epic: 99, .legendary: 99]), bestCombo: 400
        )
        #expect(bonus.capped == true)
        #expect(bonus.score == balance.scoreForRuns(5.14))
        #expect(bonus.xp == balance.runBonusMaxXp)
        // Nur die XP-Summe wird gekuerzt; die Punkte bleiben unter ihrem eigenen, hoeheren Deckel.
        #expect(bonus.entries.reduce(0) { $0 + $1.xp } > bonus.xp)
    }

    @Test("wendet den erhoehten Leistungsbonus auf den Referenzlauf an")
    func referenceRun() {
        let bonus = RunBonusSystem.calculate(
            collected: RarityCounts(poor: 76, common: 42, uncommon: 49, rare: 18, epic: 19, legendary: 3),
            bestCombo: 69
        )
        #expect(bonus.score == 19_312)
        #expect(bonus.xp == 3_541)
        #expect(bonus.capped == false)
    }

    @Test("nennt zu jedem Posten die Menge, die ihn ausgeloest hat")
    func detail() {
        let stufe = balance.runBonusRarityTiers(.legendary)[0]
        let bonus = RunBonusSystem.calculate(collected: collected([.legendary: Int(stufe.minCount)]), bestCombo: 0)
        #expect(bonus.entries[0].detail.contains(String(Int(stufe.minCount))))
    }

    /// Der Kern der Client-Server-Gleichheit: `run_bonus()` in SQL summiert die
    /// Run-Anteile und rundet genau einmal. Rundet der Client je Stufe, laeuft
    /// seine Summe ein bis zwei Punkte daneben - bei der XP entscheidet der Server.
    @Test("rundet wie die serverseitige Rechnung: einmal auf der Summe")
    func roundsOnce() {
        let faelle: [(RarityCounts, Int)] = [
            (collected([.rare: 19, .epic: 9, .legendary: 3, .poor: 45, .common: 37]), 20),
            (collected([.rare: 25, .epic: 14, .legendary: 5, .poor: 50, .common: 40]), 28),
            (collected([.rare: 32, .epic: 18, .legendary: 8]), 16),
        ]
        for (counts, bestCombo) in faelle {
            let bonus = RunBonusSystem.calculate(collected: counts, bestCombo: bestCombo)
            var scoreRuns = 0.0
            var xpRuns = 0.0
            for id in balance.runBonusRarityTierIds {
                var treffer: Balance.RunBonusTier?
                for tier in balance.runBonusRarityTiers(id) where Double(counts[id]) >= tier.minCount { treffer = tier }
                if let t = treffer { scoreRuns += t.scoreRuns; xpRuns += t.xpRuns }
            }
            var serie: Balance.RunBonusTier?
            for tier in balance.runBonusSeriesTiers where Double(bestCombo) >= tier.minCount { serie = tier }
            if let t = serie { scoreRuns += t.scoreRuns; xpRuns += t.xpRuns }
            let gesamt = counts.total
            var menge: Balance.RunBonusTier?
            for tier in balance.runBonusCollectionTiers where Double(gesamt) >= tier.minCount { menge = tier }
            if let t = menge { scoreRuns += t.scoreRuns; xpRuns += t.xpRuns }
            if gesamt > 0 {
                scoreRuns += balance.data.runBonus.completion.scoreRuns
                xpRuns += balance.data.runBonus.completion.xpRuns
            }
            #expect(bonus.score == balance.scoreForRuns(Swift.min(scoreRuns, balance.runBonusMaxScoreRuns)))
            #expect(bonus.xp == balance.xpForRuns(Swift.min(xpRuns, balance.runBonusMaxXpRuns)))
        }
    }

    /// Unfug im Spielstand darf keine Praemie erzeugen: `safeCount` haelt
    /// negative und nicht-endliche Werte ab, bevor sie eine Stufe erreichen.
    @Test("behandelt kaputte Mengen als null")
    func brokenCounts() {
        let bonus = RunBonusSystem.calculate(
            collected: [.rare: .nan, .epic: -50],
            bestCombo: .infinity
        )
        #expect(bonus.score == 0)
        #expect(bonus.entries.isEmpty)
    }
}

@Suite("RunBonusSystem gegen TypeScript")
struct RunBonusGoldenTests {
    @Test("Posten, Summen und Deckel stimmen fuer alle Faelle")
    func allCases() {
        let cases = RunFixture.json["runBonus"]["cases"].array
        #expect(cases.count > 300)
        var mismatches: [String] = []
        for c in cases {
            var counts = RarityCounts.empty
            for id in RarityId.allCases { counts[id] = c["collected"][id.rawValue].int }
            let actual = RunBonusSystem.calculate(collected: counts, bestCombo: c["bestCombo"].int)
            let r = c["result"]
            let expected = RunBonusSummary(
                entries: r["entries"].array.map {
                    RunBonusEntrySummary(id: $0["id"].string, label: $0["label"].string, detail: $0["detail"].string,
                                         score: $0["score"].int, xp: $0["xp"].int)
                },
                score: r["score"].int, xp: r["xp"].int, capped: r["capped"].bool
            )
            if actual != expected { mismatches.append("\(counts) combo \(c["bestCombo"].int): \(actual) statt \(expected)") }
        }
        #expect(mismatches.isEmpty, "\(mismatches.prefix(2))")
    }
}
