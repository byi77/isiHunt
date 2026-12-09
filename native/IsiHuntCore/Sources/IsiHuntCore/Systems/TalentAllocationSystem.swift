import Foundation

/// Gemeinsame Rangvergabe fuer Talente - Port von `TalentAllocationSystem.ts`.
///
/// Die Funktionen kennen weder Darstellung noch Spielstand. Dadurch kann der
/// temporaere Duell-Build dieselbe Plus-/Minus-Logik wie der normale
/// Talentbaum nutzen, ohne dass eine Oberflaeche eigene Rangregeln erfindet.
public enum TalentAllocationSystem {
    /// Zaehlt nur bekannte, positive und ganzzahlige Talentraenge.
    public static func talentPointsSpent(_ ranks: TalentRanks) -> Int {
        Talents.all.reduce(0) { sum, talent in
            guard let value = ranks.raw[talent.id.rawValue], value.isFinite else { return sum }
            return sum + Reconcile.saturatingInt(Swift.max(0, value.rounded(.down)))
        }
    }

    /// Bereinigt eine Rangliste und begrenzt sie auf das bekannte Talentinventar.
    /// Ein Budget wird von der Reihenfolge der Talentdefinitionen ausgehend
    /// eingehalten; normale UI-Eingaben erreichen diesen Korrekturpfad nicht,
    /// aber Netzwerk- und alte lokale Daten bleiben damit defensiv behandelbar.
    public static func normalizeTalentRanks(
        _ ranks: TalentRanks, budget: Double = .infinity
    ) -> TalentRanks {
        var remaining = Swift.max(0, budget.rounded(.down))
        var normalized = TalentRanks()
        for talent in Talents.all {
            let raw = ranks.raw[talent.id.rawValue]
            let requested = raw.flatMap { $0.isFinite ? Swift.max(0, $0.rounded(.down)) : nil } ?? 0
            let rank = Swift.min(Double(talent.maxRank), requested, remaining)
            if rank > 0 { normalized.raw[talent.id.rawValue] = rank }
            remaining -= rank
        }
        return normalized
    }

    public static func normalizeTalentRanks(_ ranks: TalentRanks, budget: Int) -> TalentRanks {
        normalizeTalentRanks(ranks, budget: Double(budget))
    }

    /// Veraendert genau einen Rang. `nil` heisst: wegen Budget oder
    /// Maximalrang nicht moeglich.
    public static func changeTalentRank(
        _ ranks: TalentRanks, talentId: TalentId, delta: Int, budget: Double = .infinity
    ) -> TalentRanks? {
        let normalized = normalizeTalentRanks(ranks, budget: budget)
        guard let talent = Talents.def(talentId) else { return nil }

        let currentRank = Int(normalized.raw[talentId.rawValue] ?? 0)
        let nextRank = currentRank + delta
        if nextRank < 0 || nextRank > talent.maxRank { return nil }
        if delta > 0 && Double(talentPointsSpent(normalized)) >= budget { return nil }

        var next = normalized
        if nextRank == 0 {
            next.raw[talentId.rawValue] = nil
        } else {
            next.raw[talentId.rawValue] = Double(nextRank)
        }
        return next
    }

    public static func changeTalentRank(
        _ ranks: TalentRanks, talentId: TalentId, delta: Int, budget: Int
    ) -> TalentRanks? {
        changeTalentRank(ranks, talentId: talentId, delta: delta, budget: Double(budget))
    }
}
