import Foundation

/// Talente - Port von `src/config/talents.ts`.
///
/// Dauerhafte Upgrades, gekauft mit kostenlosen Punkten aus Leveln.
public enum TalentId: String, Codable, CaseIterable, Sendable, CodingKeyRepresentable {
    case reach, swiftness, magnetism, endurance, focus, prospector, insight, fortune, resonance, shield, luck
}

public enum TalentGroup: String, Codable, Sendable {
    case movement = "BEWEGUNG"
    case collecting = "SAMMELN"
    case yield = "ERTRAG"
}

public struct TalentDef: Sendable, Equatable {
    public let id: TalentId
    public let group: TalentGroup
    public let name: String
    public let description: String
    public let maxRank: Int
    /// Zuwachs pro Rang, als Text fuers UI.
    public let perRank: String
}

/// TS `Partial<Record<TalentId, number>>`.
///
/// Speichert die Rohwerte als `[String: Double]`, damit ein Web-Spielstand
/// mit unbekannten Talent-IDs oder krummen Werten verlustfrei durchgeht -
/// begrenzt wird erst in `Talents.resolveStats`, genau wie in TS.
public struct TalentRanks: Codable, Sendable, Equatable, ExpressibleByDictionaryLiteral {
    public var raw: [String: Double]

    public init(raw: [String: Double] = [:]) {
        self.raw = raw
    }

    public init(dictionaryLiteral elements: (TalentId, Int)...) {
        raw = [:]
        for (id, rank) in elements { raw[id.rawValue] = Double(rank) }
    }

    /// Rang als ganze Zahl; `nil`, wenn nicht gesetzt.
    public subscript(id: TalentId) -> Int? {
        get { raw[id.rawValue].flatMap { Int(exactly: $0.rounded(.down)) } }
        set { raw[id.rawValue] = newValue.map(Double.init) }
    }

    public init(from decoder: Decoder) throws {
        raw = try decoder.singleValueContainer().decode([String: Double].self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(raw)
    }
}

/// Effektive Werte einer Figur. Alles, was ein Talent beeinflussen kann -
/// Szenen lesen nur diese Struktur, nie einzelne Talente.
public struct PlayerStats: Sendable, Equatable {
    /// Aufgeloeste, begrenzte Raenge.
    public let talentRanks: [TalentId: Int]
    public let moveSpeed: Double
    public let collectRadius: Double
    public let magnetRadius: Double
    public let magnetPullSpeed: Double
    public let runDurationMs: Double
    public let comboGraceMs: Double
    public let rarityPromotionChance: Double
    public let xpMultiplier: Double
    public let scoreMultiplier: Double
    public let seriesMultiplierBonus: Double
    public let obstacleResistance: Double
    /// Wahrscheinlichkeit eines Gluecktreffers, 0 bis 1.
    public let critChance: Double
}

public enum Talents {
    private static let msPerSecond: Double = 1000

    public static let all: [TalentDef] = {
        let max = Balance.shared.data.talents.maxRanks
        func m(_ id: TalentId) -> Int { max[id.rawValue] ?? 0 }
        return [
            TalentDef(id: .reach, group: .collecting, name: "Reichweite",
                      description: "Vergr\u{00F6}\u{00DF}ert den Radius, in dem du Relikte einsammelst.",
                      maxRank: m(.reach), perRank: "+5 Sammelradius"),
            TalentDef(id: .swiftness, group: .movement, name: "Flinkheit",
                      description: "Deine Figur bewegt sich schneller.",
                      maxRank: m(.swiftness), perRank: "+5% Tempo"),
            TalentDef(id: .magnetism, group: .collecting, name: "Magnetismus",
                      description: "Relikte in der N\u{00E4}he werden zu dir gezogen.",
                      maxRank: m(.magnetism), perRank: "+45 Sogreichweite"),
            TalentDef(id: .endurance, group: .movement, name: "Ausdauer",
                      description: "Verl\u{00E4}ngert die Dauer eines Runs.",
                      maxRank: m(.endurance), perRank: "+3 Sekunden"),
            TalentDef(id: .focus, group: .movement, name: "Fokus",
                      description: "Deine Combo h\u{00E4}lt l\u{00E4}nger, bevor sie zerf\u{00E4}llt.",
                      maxRank: m(.focus), perRank: "+100 ms Combo-Fenster"),
            TalentDef(id: .prospector, group: .yield, name: "Sp\u{00FC}rsinn",
                      description: "Erh\u{00F6}ht leicht die Chance, dass ein Relikt seltener wird.",
                      maxRank: m(.prospector), perRank: "+3% Aufstiegschance"),
            TalentDef(id: .insight, group: .yield, name: "Erkenntnis",
                      description: "Du erh\u{00E4}ltst mehr Erfahrung pro Relikt.",
                      maxRank: m(.insight), perRank: "+5% XP"),
            TalentDef(id: .fortune, group: .yield, name: "Gunst",
                      description: "Du erh\u{00E4}ltst mehr Punkte pro Relikt.",
                      maxRank: m(.fortune), perRank: "+5% Punkte"),
            TalentDef(id: .resonance, group: .yield, name: "Resonanz",
                      description: "Verst\u{00E4}rkt deinen Serienbonus, sobald die Serie aktiv ist.",
                      maxRank: m(.resonance), perRank: "+0,05x Serienbonus"),
            TalentDef(id: .shield, group: .movement, name: "Schutzfeld",
                      description: "Schw\u{00E4}cht die Wirkung von Hindernissen ab.",
                      maxRank: m(.shield), perRank: "-8% Hinderniswirkung"),
            TalentDef(id: .luck, group: .yield, name: "Gl\u{00FC}ckstreffer",
                      description: "L\u{00E4}sst deutlich h\u{00E4}ufiger einen Fang das Dreifache bringen.",
                      maxRank: m(.luck), perRank: "+2% Chance auf \u{00D7}3"),
        ]
    }()

    public static func def(_ id: TalentId) -> TalentDef? {
        all.first { $0.id == id }
    }

    public static func maxRank(_ id: TalentId) -> Int {
        def(id)?.maxRank ?? 0
    }

    /// Begrenzter Rang wie `rank()` in TS: abgerundet, 0...maxRank, Unendliches wird 0.
    public static func rank(_ ranks: TalentRanks, _ id: TalentId) -> Int {
        guard let def = def(id) else { return 0 }
        let value = ranks.raw[id.rawValue] ?? 0
        guard value.isFinite else { return 0 }
        // Erst in Double begrenzen, dann wandeln - `Int(1e300)` wuerde abstuerzen.
        return Int(Swift.min(Double(def.maxRank), Swift.max(0, value.rounded(.down))))
    }

    /// Bonus mit staerkerem letztem Rang. Der Capstone gilt nur bei exakt
    /// erreichtem Maximalrang - Zwischenraenge bleiben linear, der letzte
    /// Kauf fuehlt sich als Abschluss an.
    static func talentBonus(
        _ currentRank: Int, _ maxRank: Int, _ perRank: Double,
        _ capstoneMultiplier: Double = Balance.shared.data.talents.capstoneRankMultiplier
    ) -> Double {
        let hasCapstone = currentRank > 0 && currentRank == maxRank
        let regularRanks = Swift.max(0, currentRank - (hasCapstone ? 1 : 0))
        return perRank * (Double(regularRanks) + (hasCapstone ? capstoneMultiplier : 0))
    }

    /// Rechnet Talentraenge in konkrete Spielwerte um. Reine Funktion.
    public static func resolveStats(_ ranks: TalentRanks) -> PlayerStats {
        let t = Balance.shared.data.talents
        var resolved: [TalentId: Int] = [:]
        for id in TalentId.allCases { resolved[id] = rank(ranks, id) }
        func bonus(_ id: TalentId, _ perRank: Double) -> Double {
            talentBonus(resolved[id]!, t.maxRanks[id.rawValue] ?? 0, perRank)
        }

        let reachBonus = bonus(.reach, t.reachRadiusPerRank)
        let swiftnessBonus = bonus(.swiftness, t.swiftnessSpeedPerRank)
        let magnetRadiusBonus = talentBonus(
            resolved[.magnetism]!, t.maxRanks[TalentId.magnetism.rawValue] ?? 0,
            t.magnetRadiusPerRank, t.magnetRadiusCapstoneRankMultiplier
        )
        let magnetPullBonus = bonus(.magnetism, t.magnetPullSpeedPerRank)
        let enduranceBonus = bonus(.endurance, t.enduranceSecondsPerRank)
        let focusBonus = bonus(.focus, t.focusComboMsPerRank)
        let prospectorBonus = bonus(.prospector, t.prospectorPromotionChancePerRank)
        let insightBonus = bonus(.insight, t.insightXpPerRank)
        let fortuneBonus = bonus(.fortune, t.fortuneScorePerRank)
        let resonanceBonus = bonus(.resonance, t.resonanceSeriesMultiplierPerRank)
        let shieldBonus = bonus(.shield, t.shieldObstacleResistancePerRank)
        let luckBonus = bonus(.luck, t.luckCritChancePerRank)

        return PlayerStats(
            talentRanks: resolved,
            moveSpeed: GameConfig.playerBaseSpeed * (1 + swiftnessBonus),
            collectRadius: GameConfig.playerBaseCollectRadius + reachBonus,
            magnetRadius: magnetRadiusBonus,
            magnetPullSpeed: resolved[.magnetism]! > 0 ? GameConfig.magnetPullSpeed * (1 + magnetPullBonus) : 0,
            runDurationMs: GameConfig.runDurationMs + enduranceBonus * msPerSecond,
            comboGraceMs: GameConfig.comboGraceMs + focusBonus,
            rarityPromotionChance: prospectorBonus,
            xpMultiplier: 1 + insightBonus,
            scoreMultiplier: 1 + fortuneBonus,
            seriesMultiplierBonus: resonanceBonus,
            obstacleResistance: shieldBonus,
            // Grundchance plus Talent an genau einer Stelle - der Duell-Bot
            // bekommt sie dadurch ohne Zutun mit.
            critChance: t.baseCritChance + luckBonus
        )
    }
}
