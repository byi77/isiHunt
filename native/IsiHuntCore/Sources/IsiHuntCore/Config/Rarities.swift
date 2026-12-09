import Foundation

/// Seltenheitsstufen - Port von `src/config/rarities.ts`.
///
/// Alles (Punkte, XP, Spawn-Haeufigkeit, Tempo, Lebensdauer) skaliert entlang
/// dieser Achse: seltener = wertvoller = schneller = kuerzer sichtbar.
public enum RarityId: String, Codable, CaseIterable, Sendable, CodingKeyRepresentable {
    case poor, common, uncommon, rare, epic, legendary

    /// Position in `RarityId.allCases` - die Achse, auf der `SERIES_RAISING_MIN_RARITY_INDEX` zaehlt.
    public var index: Int { RarityId.allCases.firstIndex(of: self)! }
}

public struct RarityDef: Sendable, Equatable {
    public let id: RarityId
    /// Anzeigename im HUD und in der Ergebnisliste.
    public let label: String
    /// Tint-Farbe (WoW-Item-Qualitaet) - Texturen sind weiss und werden getintet.
    public let color: UInt32
    /// Basispunkte vor Combo-Multiplikator.
    public let points: Double
    /// Erfahrungspunkte fuer das Charakterlevel.
    public let xp: Double
    /// Relatives Spawn-Gewicht.
    public let weight: Double
    /// Wie lange das Objekt sichtbar bleibt, bevor es verblasst.
    public let lifetimeMs: Double
    /// Driftgeschwindigkeit in Pixel/Sekunde.
    public let driftSpeed: Double
    /// Trefferradius in Pixeln.
    public let radius: Double
}

public enum Rarities {
    private static func make(
        _ id: RarityId, _ label: String, _ color: UInt32,
        _ balance: BalanceData.RarityBalance,
        lifetimeMs: Double, driftSpeed: Double, radius: Double
    ) -> RarityDef {
        RarityDef(
            id: id, label: label, color: color,
            points: balance.points, xp: balance.xp, weight: balance.weight,
            lifetimeMs: lifetimeMs, driftSpeed: driftSpeed, radius: radius
        )
    }

    /// In Anzeigereihenfolge (schlicht -> legendaer). Die Reihenfolge ist
    /// Regel: `rollRarity` zieht die Gewichte genau in dieser Folge ab.
    public static let all: [RarityDef] = {
        let b = Balance.shared.data.rarities
        return [
            make(.poor, "Schlicht", 0x9d9d9d, b.poor, lifetimeMs: 5200, driftSpeed: 30, radius: 30),
            make(.common, "Gew\u{00F6}hnlich", 0xffffff, b.common, lifetimeMs: 4600, driftSpeed: 45, radius: 30),
            make(.uncommon, "Ungew\u{00F6}hnlich", 0x1eff00, b.uncommon, lifetimeMs: 3800, driftSpeed: 70, radius: 32),
            make(.rare, "Selten", 0x0070dd, b.rare, lifetimeMs: 3000, driftSpeed: 105, radius: 34),
            make(.epic, "Episch", 0xa335ee, b.epic, lifetimeMs: 2400, driftSpeed: 140, radius: 38),
            make(.legendary, "Legend\u{00E4}r", 0xff8000, b.legendary, lifetimeMs: 2000, driftSpeed: 190, radius: 44),
        ]
    }()

    public static func byId(_ id: RarityId) -> RarityDef {
        all[id.index]
    }

    public static var ids: [RarityId] { RarityId.allCases }

    /// Blau beginnt bei `rare`; Gruen (`uncommon`) bleibt ohne Vorwarnung.
    public static func hasRareSpawnWarning(_ id: RarityId) -> Bool {
        id.index >= RarityId.rare.index
    }

    /// Zieht eine Seltenheit anhand der Gewichte - genau ein `frac()`.
    public static func rollRarity(_ rng: RandomDataGenerator) -> RarityDef {
        let total = all.reduce(0.0) { $0 + $1.weight }
        var ticket = rng.frac() * total
        for rarity in all {
            ticket -= rarity.weight
            if ticket <= 0 { return rarity }
        }
        // Nur bei Fliesskomma-Rundung am Rand erreichbar.
        return all[0]
    }
}

/// Zaehler je Seltenheit - TS `Record<RarityId, number>`, gleiche JSON-Schluessel.
public struct RarityCounts: Codable, Sendable, Equatable {
    public var poor: Int
    public var common: Int
    public var uncommon: Int
    public var rare: Int
    public var epic: Int
    public var legendary: Int

    public init(poor: Int = 0, common: Int = 0, uncommon: Int = 0, rare: Int = 0, epic: Int = 0, legendary: Int = 0) {
        self.poor = poor
        self.common = common
        self.uncommon = uncommon
        self.rare = rare
        self.epic = epic
        self.legendary = legendary
    }

    /// Leerer Zaehler - Basis fuer Run- und Gesamtstatistik.
    public static let empty = RarityCounts()

    public subscript(id: RarityId) -> Int {
        get {
            switch id {
            case .poor: poor
            case .common: common
            case .uncommon: uncommon
            case .rare: rare
            case .epic: epic
            case .legendary: legendary
            }
        }
        set {
            switch id {
            case .poor: poor = newValue
            case .common: common = newValue
            case .uncommon: uncommon = newValue
            case .rare: rare = newValue
            case .epic: epic = newValue
            case .legendary: legendary = newValue
            }
        }
    }

    public var total: Int { poor + common + uncommon + rare + epic + legendary }

    // Fehlende Schluessel ergeben 0 statt eines Fehlers: Ein Import soll an
    // einem unvollstaendigen Zaehler nicht scheitern. Das eigentliche
    // Auffuellen eines Spielstands bleibt Sache des SaveSystem-Ports.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        poor = try c.decodeIfPresent(Int.self, forKey: .poor) ?? 0
        common = try c.decodeIfPresent(Int.self, forKey: .common) ?? 0
        uncommon = try c.decodeIfPresent(Int.self, forKey: .uncommon) ?? 0
        rare = try c.decodeIfPresent(Int.self, forKey: .rare) ?? 0
        epic = try c.decodeIfPresent(Int.self, forKey: .epic) ?? 0
        legendary = try c.decodeIfPresent(Int.self, forKey: .legendary) ?? 0
    }
}
