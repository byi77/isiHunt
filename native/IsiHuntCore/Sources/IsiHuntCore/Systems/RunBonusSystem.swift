import Foundation

/// Abschlusspraemien eines Runs - Port von `src/systems/RunBonusSystem.ts`.
///
/// Waehrend des Runs zaehlt jeder Fang einzeln. Am Ende kommt die Frage dazu,
/// was aus der Summe geworden ist - viele Seltene, eine lange Kette, eine
/// grosse Menge. Der Ergebnisbildschirm zerlegt das in benannte Posten.
///
/// Dieselben Regeln laufen serverseitig in `submit_progress_event` noch einmal.
/// Weichen beide ab, sieht ein angemeldeter Spieler eine Zahl, die sein Konto
/// nie erreicht.
///
/// Bedingungen duerfen nur aus dem lesen, was auch beim Server ankommt:
/// `collected`, `bestCombo` und `worldId`.
public enum RunBonusSystem {
    private static func label(_ id: RarityId) -> String {
        switch id {
        case .rare: "Seltene Beute"
        case .epic: "Epische Beute"
        case .legendary: "Legendaere Beute"
        default: id.rawValue
        }
    }

    /// Die hoechste erreichte Stufe, nicht die Summe aller erreichten.
    ///
    /// Gestaffelte Stufen bauen aufeinander auf: Wer die dritte schafft, hat die
    /// ersten beiden zwangslaeufig auch erfuellt. Aufsummiert zahlte dieselbe
    /// Leistung dreimal.
    private static func highestTier(_ tiers: [Balance.RunBonusTier], _ value: Double) -> Balance.RunBonusTier? {
        var best: Balance.RunBonusTier?
        for tier in tiers where value >= tier.minCount { best = tier }
        return best
    }

    private static func safeCount(_ value: Double?) -> Double {
        guard let value, value.isFinite else { return 0 }
        return Swift.max(0, value.rounded(.down))
    }

    /// Rechnet die Abschlusspraemien eines Runs aus.
    ///
    /// Der Deckel begrenzt die Summe, nicht die einzelnen Posten. Gerechnet
    /// wird in Run-Anteilen, gerundet genau einmal - sonst weicht die Summe von
    /// der serverseitigen Rechnung ab, und bei der XP entscheidet der Server.
    public static func calculate(collected: RarityCounts, bestCombo: Int) -> RunBonusSummary {
        var counts: [RarityId: Double] = [:]
        for id in RarityId.allCases { counts[id] = Double(collected[id]) }
        return calculate(collected: counts, bestCombo: Double(bestCombo))
    }

    /// Fassung mit Zahlen statt Zaehlern: Spielstaende koennen NaN oder
    /// Unendliches tragen, und `safeCount` muss das abfangen.
    public static func calculate(collected: [RarityId: Double], bestCombo: Double) -> RunBonusSummary {
        let balance = Balance.shared
        var entries: [RunBonusEntrySummary] = []
        var scoreRuns = 0.0
        var xpRuns = 0.0
        let total = collected.values.reduce(0.0) { $0 + safeCount($1) }

        func erfasse(_ tier: Balance.RunBonusTier, id: String, label: String, detail: String) {
            scoreRuns += tier.scoreRuns
            xpRuns += tier.xpRuns
            entries.append(RunBonusEntrySummary(
                id: id, label: label, detail: detail,
                score: balance.scoreForRuns(tier.scoreRuns),
                xp: balance.xpForRuns(tier.xpRuns)
            ))
        }

        // Ein abgeschlossener, echter Lauf soll immer sichtbar belohnt werden.
        // Die weiteren Gruppen bleiben leistungsabhaengige Zuschlaege darauf.
        if total > 0 {
            erfasse(balance.runBonusCompletion, id: "completion", label: "Run abgeschlossen",
                    detail: "\(Int(total)) Relikte")
        }

        for rarityId in balance.runBonusRarityTierIds {
            let count = safeCount(collected[rarityId])
            guard let tier = highestTier(balance.runBonusRarityTiers(rarityId), count) else { continue }
            erfasse(tier, id: "rarity:\(rarityId.rawValue)", label: label(rarityId),
                    detail: "\(Int(count)) Stueck")
        }

        let best = safeCount(bestCombo)
        if let tier = highestTier(balance.runBonusSeriesTiers, best) {
            erfasse(tier, id: "series", label: "Serienbonus", detail: "Kette \(Int(best))")
        }

        if let tier = highestTier(balance.runBonusCollectionTiers, total) {
            erfasse(tier, id: "collection", label: "Sammelbonus", detail: "\(Int(total)) Relikte")
        }

        return RunBonusSummary(
            entries: entries,
            score: balance.scoreForRuns(Swift.min(scoreRuns, balance.runBonusMaxScoreRuns)),
            xp: balance.xpForRuns(Swift.min(xpRuns, balance.runBonusMaxXpRuns)),
            capped: scoreRuns > balance.runBonusMaxScoreRuns || xpRuns > balance.runBonusMaxXpRuns
        )
    }
}
