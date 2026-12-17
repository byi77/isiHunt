import Foundation

/// Der Laden - Regelteil von `src/config/shop.ts`: Ids, Preise, Freischaltung.
///
/// Bewusst nicht uebernommen: Beschreibungstexte der Ladenkarten, die nur die
/// Darstellung brauchen. `skinIndex` und `animIndex` bleiben, weil sie nie
/// wechseln duerfen - sonst traegt eine gekaufte Form ploetzlich eine andere
/// Zeichnung. Die Preise gehen wie in TS durch `balancedCoinCost`, damit sie
/// mit der Einnahmenrate mitwandern.
///
/// Abweichung: Zwei Auren-Namen (wingbeat, singularity) stehen im TS-Quelltext
/// als Mojibake (UTF-8 als Latin-1 gelesen); hier stehen die gemeinten Umlaute.

/// Eine kaufbare Schiffsform. Die Reihenfolge ist die Anzeigereihenfolge.
public struct ShipShapeDef: Sendable, Equatable {
    public let id: String
    public let name: String
    /// Preis in Muenzen nach `balancedCoinCost`. 0 = von Anfang an dabei.
    public let cost: Int
    /// Index der prozeduralen Zeichnung.
    public let skinIndex: Int
    /// Schluessel eines externen 2D-Assets.
    public let assetId: String?
    /// Schluessel eines lazy geladenen 3D-Modells.
    public let threeDAssetId: String?

    init(id: String, name: String, referenceCost: Double, skinIndex: Int,
         assetId: String? = nil, threeDAssetId: String? = nil) {
        self.id = id
        self.name = name
        self.cost = Balance.shared.balancedCoinCost(referenceCost)
        self.skinIndex = skinIndex
        self.assetId = assetId
        self.threeDAssetId = threeDAssetId
    }
}

/// Eine kaufbare Farbe fuer Schiff, Aura und Halo.
public struct ShipColorDef: Sendable, Equatable {
    public let id: String
    public let name: String
    public let cost: Int
    /// `nil` = keine eigene Farbe: heller Rumpf (`shipHullTint`).
    public let color: UInt32?

    init(id: String, name: String, referenceCost: Double, color: UInt32?) {
        self.id = id
        self.name = name
        self.cost = Balance.shared.balancedCoinCost(referenceCost)
        self.color = color
    }
}

/// Eine kaufbare Aura - die dritte Kategorie neben Form und Farbe.
public struct ShipAuraDef: Sendable, Equatable {
    public let id: String
    public let name: String
    public let cost: Int
    /// Index der Bewegung, `nil` fuer "keine Aura". Darf sich nie aendern.
    public let animIndex: Int?
    /// Mindestlevel zum Kauf; 0 = keine Bedingung.
    public let minLevel: Int
    /// Schluessel eines externen Aura-Overlays.
    public let assetId: String?

    init(id: String, name: String, referenceCost: Double, animIndex: Int?, minLevel: Int,
         assetId: String? = nil) {
        self.id = id
        self.name = name
        self.cost = Balance.shared.balancedCoinCost(referenceCost)
        self.animIndex = animIndex
        self.minLevel = minLevel
        self.assetId = assetId
    }
}

public enum Shop {
    public static let defaultShipShape = "arrow"
    public static let defaultShipColor = "world"
    public static let defaultShipAura = "none"

    /// Die 3D-Piloten stehen bewusst ganz oben: Sie sind die aktuelle
    /// Erweiterung und sollen nicht erst nach 25 2D-Eintraegen gefunden werden.
    public static let shapes: [ShipShapeDef] = {
        let reference = shapesReference
        return reference.filter { $0.threeDAssetId != nil } + reference.filter { $0.threeDAssetId == nil }
    }()

    public static let colors: [ShipColorDef] = [
        // Die ID "world" bleibt, der Server prueft sie (phase_2_12). Der Name
        // folgt der Arena (ADR-0052): Es gibt keine Weltfarbe mehr, die die
        // Farbe tragen koennte - in der App ist sie der stahlgraue Grundrumpf
        // (`defaultHullTint`).
        ShipColorDef(id: "world", name: "Standard", referenceCost: 0, color: nil),
        ShipColorDef(id: "gold", name: "Gold", referenceCost: 200, color: 0xFFD479),
        ShipColorDef(id: "ember", name: "Glut", referenceCost: 300, color: 0xFF7A3C),
        ShipColorDef(id: "crimson", name: "Karmin", referenceCost: 300, color: 0xFF4D5E),
        ShipColorDef(id: "ice", name: "Eis", referenceCost: 200, color: 0x8FE3FF),
        ShipColorDef(id: "azure", name: "Azur", referenceCost: 250, color: 0x4AA3FF),
        ShipColorDef(id: "teal", name: "Petrol", referenceCost: 250, color: 0x35D6C3),
        ShipColorDef(id: "forest", name: "Waldgr\u{00FC}n", referenceCost: 250, color: 0x4FAF5C),
        ShipColorDef(id: "violet", name: "Violett", referenceCost: 350, color: 0xC084FC),
        ShipColorDef(id: "ruby", name: "Rubin", referenceCost: 700, color: 0xFF2F5E),
        ShipColorDef(id: "snow", name: "Schnee", referenceCost: 300, color: 0xFFFFFF),
        ShipColorDef(id: "onyx", name: "Onyx", referenceCost: 500, color: 0x3A3F52),
        ShipColorDef(id: "platinum", name: "Platin", referenceCost: 900, color: 0xE6F0FF),
    ]

    public static let auras: [ShipAuraDef] = [
        ShipAuraDef(id: "none", name: "Keine", referenceCost: 0, animIndex: nil, minLevel: 0),
        ShipAuraDef(id: "prismasurge", name: "Prismaflut", referenceCost: 25000, animIndex: 8, minLevel: 50, assetId: "cc0-kenney-flame"),
        ShipAuraDef(id: "wingbeat", name: "Fl\u{00FC}gelschlag", referenceCost: 4000, animIndex: 0, minLevel: 0),
        ShipAuraDef(id: "heartbeat", name: "Herzschlag", referenceCost: 4500, animIndex: 3, minLevel: 0),
        ShipAuraDef(id: "tumble", name: "Taumel", referenceCost: 5000, animIndex: 5, minLevel: 0),
        ShipAuraDef(id: "spin", name: "Kreisel", referenceCost: 6000, animIndex: 1, minLevel: 0),
        ShipAuraDef(id: "phantom", name: "Phantom", referenceCost: 6500, animIndex: 4, minLevel: 0),
        ShipAuraDef(id: "prism", name: "Prisma", referenceCost: 7500, animIndex: 2, minLevel: 0),
        ShipAuraDef(id: "starfire", name: "Sternenbrand", referenceCost: 9000, animIndex: 6, minLevel: 0),
        ShipAuraDef(id: "singularity", name: "Singularit\u{00E4}t", referenceCost: 10000, animIndex: 7, minLevel: 0),
    ]

    private static let shapesReference: [ShipShapeDef] = [
        ShipShapeDef(id: "arrow", name: "Pfeil", referenceCost: 0, skinIndex: 0),
        ShipShapeDef(id: "delta", name: "Delta", referenceCost: 300, skinIndex: 1),
        ShipShapeDef(id: "sickle", name: "Sichel", referenceCost: 500, skinIndex: 2),
        ShipShapeDef(id: "ring", name: "Ringj\u{00E4}ger", referenceCost: 700, skinIndex: 3),
        ShipShapeDef(id: "star", name: "Sternenkreuzer", referenceCost: 1100, skinIndex: 5),
        ShipShapeDef(id: "wedge", name: "Keilkreuzer", referenceCost: 1900, skinIndex: 9),
        ShipShapeDef(id: "saucer", name: "Scheibenfrachter", referenceCost: 2100, skinIndex: 10),
        ShipShapeDef(id: "probe", name: "Sonde", referenceCost: 2300, skinIndex: 11),
        ShipShapeDef(id: "glider", name: "Gleitschirm", referenceCost: 600, skinIndex: 18),
        ShipShapeDef(id: "jet", name: "D\u{00FC}senjet", referenceCost: 800, skinIndex: 13),
        ShipShapeDef(id: "prop", name: "Propellermaschine", referenceCost: 1000, skinIndex: 14),
        ShipShapeDef(id: "biplane", name: "Doppeldecker", referenceCost: 1200, skinIndex: 15),
        ShipShapeDef(id: "rocket", name: "Rakete", referenceCost: 1400, skinIndex: 17),
        ShipShapeDef(id: "flyingwing", name: "Nurfl\u{00FC}gler", referenceCost: 1600, skinIndex: 16),
        ShipShapeDef(id: "astronaut", name: "Astronaut", referenceCost: 1800, skinIndex: 20),
        ShipShapeDef(id: "hero", name: "Held", referenceCost: 2000, skinIndex: 19),
        ShipShapeDef(id: "caped", name: "Umhangflieger", referenceCost: 2200, skinIndex: 21),
        ShipShapeDef(id: "winged", name: "Fl\u{00FC}gelwesen", referenceCost: 2400, skinIndex: 22),
        ShipShapeDef(id: "jetpack", name: "D\u{00FC}senrucksack", referenceCost: 2600, skinIndex: 23),
        ShipShapeDef(id: "swallow", name: "Schwalbe", referenceCost: 900, skinIndex: 25),
        ShipShapeDef(id: "eagle", name: "Adler", referenceCost: 1000, skinIndex: 24),
        ShipShapeDef(id: "dragonfly", name: "Libelle", referenceCost: 1300, skinIndex: 27),
        ShipShapeDef(id: "bat", name: "Fledermaus", referenceCost: 1500, skinIndex: 26),
        ShipShapeDef(id: "quadcopter", name: "Quadrokopter", referenceCost: 1100, skinIndex: 28),
        ShipShapeDef(id: "hexacopter", name: "Hexakopter", referenceCost: 1700, skinIndex: 29),
        ShipShapeDef(id: "cc0-scout", name: "CC0-Surveyor", referenceCost: 2200, skinIndex: 100, assetId: "cc0-scout"),
        ShipShapeDef(id: "cc0-3d-ship-1", name: "Orbital-01", referenceCost: 2400, skinIndex: 101, threeDAssetId: "cc0-3d-ship-1"),
        ShipShapeDef(id: "cc0-3d-ship-2", name: "Orbital-02", referenceCost: 2450, skinIndex: 102, threeDAssetId: "cc0-3d-ship-2"),
        ShipShapeDef(id: "cc0-3d-ship-3", name: "Orbital-03", referenceCost: 2500, skinIndex: 103, threeDAssetId: "cc0-3d-ship-3"),
        ShipShapeDef(id: "cc0-3d-ship-4", name: "Orbital-04", referenceCost: 2550, skinIndex: 104, threeDAssetId: "cc0-3d-ship-4"),
        ShipShapeDef(id: "cc0-3d-ship-5", name: "Orbital-05", referenceCost: 2600, skinIndex: 105, threeDAssetId: "cc0-3d-ship-5"),
        ShipShapeDef(id: "cc0-3d-ship-6", name: "Orbital-06", referenceCost: 2650, skinIndex: 106, threeDAssetId: "cc0-3d-ship-6"),
        ShipShapeDef(id: "cc0-3d-ship-7", name: "Orbital-07", referenceCost: 2700, skinIndex: 107, threeDAssetId: "cc0-3d-ship-7"),
        ShipShapeDef(id: "cc0-3d-ship-8", name: "Orbital-08", referenceCost: 2750, skinIndex: 108, threeDAssetId: "cc0-3d-ship-8"),
        ShipShapeDef(id: "cc0-3d-ship-9", name: "Orbital-09", referenceCost: 2800, skinIndex: 109, threeDAssetId: "cc0-3d-ship-9"),
    ]

    public static func shape(_ id: String) -> ShipShapeDef {
        shapes.first { $0.id == id } ?? shapes.first { $0.id == defaultShipShape } ?? shapes[0]
    }

    public static func color(_ id: String) -> ShipColorDef {
        colors.first { $0.id == id } ?? colors[0]
    }

    public static func aura(_ id: String) -> ShipAuraDef {
        auras.first { $0.id == id } ?? auras[0]
    }

    /// Ob das Level fuer diese Aura reicht - getrennt vom Guthaben gefragt,
    /// weil der Laden beides verschieden anzeigt.
    public static func auraLevelReached(_ aura: ShipAuraDef, level: Int) -> Bool {
        level >= aura.minLevel
    }

    /// Die getragene Bewegung - nur, wenn die Aura auch gekauft wurde.
    public static func shipAuraIndex(shipAura: String, ownedShipAuras: [String]) -> Int? {
        guard ownedShipAuras.contains(shipAura) else { return nil }
        return aura(shipAura).animIndex
    }

    public static func shipAuraAssetId(shipAura: String, ownedShipAuras: [String]) -> String? {
        guard ownedShipAuras.contains(shipAura) else { return nil }
        return aura(shipAura).assetId
    }

    /// Welche Formen ein Spielstand ueber sein altes Level bereits verdient
    /// hatte. Nur fuer die einmalige Migration auf SAVE_VERSION 8.
    public static func shapesEarnedByLegacyLevel(_ level: Int) -> [String] {
        legacyShapeThresholds.filter { level >= $0.minLevel }.map(\.id)
    }

    /// Schwellen der frueheren `playerTextureForLevel()`.
    private static let legacyShapeThresholds: [(minLevel: Int, id: String)] = [
        (1, "arrow"), (5, "delta"), (15, "sickle"), (30, "ring"),
        (50, "twin"), (75, "star"), (100, "crown"),
    ]

    /// Tint von Aura und Halo; die uebergebene Akzentfarbe ist der Rueckfall.
    public static func shipTint(shipColor: String, ownedShipColors: [String], worldAccent: UInt32) -> UInt32 {
        guard ownedShipColors.contains(shipColor) else { return worldAccent }
        return color(shipColor).color ?? worldAccent
    }

    /// Rumpffarbe: "Standard" traegt einen eigenen Stahlton. Weiss sah genau
    /// aus wie die gekaufte Farbe "Schnee" (Kauf ohne sichtbaren Unterschied),
    /// und ein Arena-Tuerkis verschwamm vor dem tuerkisen Polarlicht.
    public static func shipHullTint(shipColor: String, ownedShipColors: [String]) -> UInt32 {
        guard ownedShipColors.contains(shipColor) else { return defaultHullTint }
        return color(shipColor).color ?? defaultHullTint
    }

    /// Stahlgrau: hell genug fuer den dunklen Grund, deutlich dunkler als
    /// Schnee (0xFFFFFF) und Platin (0xE6F0FF), heller als Onyx (0x3A3F52).
    public static let defaultHullTint: UInt32 = 0x9FB0C4
}
