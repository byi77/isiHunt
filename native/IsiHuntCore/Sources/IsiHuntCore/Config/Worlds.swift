import Foundation

/// Welten - Port der Regeldaten aus `src/config/worlds.ts`.
///
/// Farben, Stimmungstexte und Raumkomposition fehlen bewusst: Sie sind
/// Darstellung und gehoeren in die App. Der Name bleibt, weil Erfolgstexte ihn nennen.
public enum WorldModifier: String, Codable, Sendable {
    case none
    case inertia
    case shortLived = "short_lived"
    case blink
    case rareBonus = "rare_bonus"
}

/// Hindernisse bremsen zuerst und bestrafen spaeter.
public enum ObstacleMode: String, Codable, Sendable {
    case none, brake, penalty
}

public struct WorldDef: Sendable, Equatable {
    public let id: String
    public let name: String
    /// Charakterlevel, ab dem die Welt spielbar ist.
    public let unlockLevel: Int
    /// Fruehere Eigenheit der Welt. Seit Schritt 2 des Arena-Umbaus bestimmt
    /// `ArenaRule` die Eigenheit einer Runde; der Wert bleibt, weil die
    /// eingefrorenen Referenzdaten (`Fixtures/config.json`) ihn pruefen und
    /// Tests damit das Altverhalten explizit nachstellen.
    public let modifier: WorldModifier
    public let obstacleMode: ObstacleMode
    /// Skaliert die Hindernis-Chance (nur mit Hindernissen) und kuerzt ueber
    /// `GameConfig.worldLifetimeScalePerDifficulty` jedes Sichtfenster.
    public let difficultyScale: Double
    /// Punktebonus als Gegenleistung fuer die Erschwernis.
    public let scoreMultiplier: Double
    /// XP wachsen flacher als Punkte, damit das Endgame nicht davonrast.
    public let xpMultiplier: Double
    /// Chance, ein Relikt um eine Stufe anzuheben - zusaetzlich zur Regel
    /// `rare_bonus`, falls sie in der Runde gilt.
    public let lootPromotion: Double
}

public enum Worlds {
    /// ID der vierten Welt. Der Platzhaltername mit Umlaut ist echt - so
    /// steht er in `worlds.ts` und `balance-data.json` -, hier nur maskiert,
    /// weil Quelldateien keine Umlaute tragen sollen.
    public static let leerenbluteId = "__LEERENBL\u{00DC}TE__"

    private static func make(
        _ id: String, _ name: String, unlockLevel: Int, modifier: WorldModifier,
        obstacleMode: ObstacleMode, difficultyScale: Double
    ) -> WorldDef {
        guard let reward = Balance.shared.worldReward(id) else {
            fatalError("balance-data.json kennt die Welt \(id) nicht")
        }
        return WorldDef(
            id: id, name: name, unlockLevel: unlockLevel, modifier: modifier,
            obstacleMode: obstacleMode, difficultyScale: difficultyScale,
            scoreMultiplier: reward.scoreMultiplier, xpMultiplier: reward.xpMultiplier,
            lootPromotion: reward.lootPromotion
        )
    }

    /// In Freischaltreihenfolge; dieselbe Reihenfolge wie in `balance-data.json`.
    public static let all: [WorldDef] = [
        make("silberhain", "Sternenweide", unlockLevel: 1, modifier: .none, obstacleMode: .none, difficultyScale: 1),
        make("frostzinne", "Eisring", unlockLevel: 3, modifier: .inertia, obstacleMode: .brake, difficultyScale: 1.03),
        make("glutmark", "Glutnebel", unlockLevel: 6, modifier: .shortLived, obstacleMode: .brake, difficultyScale: 1.06),
        make(leerenbluteId, "Nullsektor", unlockLevel: 10, modifier: .blink, obstacleMode: .penalty, difficultyScale: 1.09),
        make("sonnenhort", "Sonnenkrone", unlockLevel: 15, modifier: .rareBonus, obstacleMode: .penalty, difficultyScale: 1.12),
        make("mondschmiede", "Mondschmiede", unlockLevel: 22, modifier: .inertia, obstacleMode: .penalty, difficultyScale: 1.16),
        make("kristallbruch", "Kristallbruch", unlockLevel: 30, modifier: .shortLived, obstacleMode: .penalty, difficultyScale: 1.28),
        make("sturmgrenze", "Sturmgrenze", unlockLevel: 40, modifier: .blink, obstacleMode: .penalty, difficultyScale: 1.42),
        make("lichtkern", "Lichtkern", unlockLevel: 55, modifier: .rareBonus, obstacleMode: .penalty, difficultyScale: 1.56),
        make("horizonttor", "Horizonttor", unlockLevel: 75, modifier: .shortLived, obstacleMode: .penalty, difficultyScale: 1.7),
    ]

    public static var defaultWorldId: String { all[0].id }

    /// Unbekannte IDs fallen wie in TS auf die Startwelt zurueck.
    public static func get(_ id: String) -> WorldDef {
        all.first { $0.id == id } ?? all[0]
    }

    /// Gesamte Aufwertungschance, wie der Spieler sie erlebt. `rare_bonus`
    /// zaehlt nach der Regel der Runde (`ArenaRule`), nicht nach der Welt -
    /// die Weltbeute bleibt an der Stufe.
    public static func lootPromotion(_ world: WorldDef, rule: WorldModifier) -> Double {
        world.lootPromotion + (rule == .rareBonus ? GameConfig.worldRarePromotionChance : 0)
    }

    public static func unlocked(level: Int) -> [WorldDef] {
        all.filter { $0.unlockLevel <= level }
    }
}
