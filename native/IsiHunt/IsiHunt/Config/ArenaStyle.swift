import IsiHuntCore

/// Darstellung der Arena: die eine Kulisse, vor der Menue, Ergebnis, Duell
/// und Runde spielen (ADR-0052, Schritt 5).
///
/// Bis zum Arena-Umbau hatte jede Welt ihre eigene Kulisse. Seit die Stufe
/// nur noch Schwierigkeit, Hindernis und Faktoren festlegt, wuerde eine
/// wechselnde Kulisse eine Eigenheit versprechen, die es nicht mehr gibt.
/// Die Farben sind die der frueheren Startwelt - die abgenommene Referenz
/// des Stils D.
struct ArenaStyle {
    /// Stil D: Tiefsee-Verlauf (oben, Mitte, unten), zwei Polarlichtfarben,
    /// Leuchtstaub und der Planet der Kulisse.
    let deep: DeepSeaPalette

    static let arena = ArenaStyle(
        deep: DeepSeaPalette(top: 0x0d3346, mid: 0x061b2a, bottom: 0x020b13,
                             auroraA: 0x2fd6a8, auroraB: 0x23b7c4, mote: 0x8ff5ff, planet: .sternenweide))

    /// Kennfarbe je Stufe - nur fuer Marken und Listenzeilen, damit sich
    /// Stufen auf einen Blick unterscheiden. Die Werte sind die Polarlicht-
    /// farben der frueheren Weltkulissen; nach Welt-ID, weil Bestenlisten und
    /// Spielstaende die Stufe als Welt-ID tragen. Eine unbekannte ID faellt
    /// sichtbar auf die Arenafarbe zurueck.
    private static let stageAccentById: [String: UInt32] = [
        "silberhain": 0x2fd6a8,
        "frostzinne": 0x5ab8ff,
        "glutmark": 0xfb923c,
        Worlds.leerenbluteId: 0xc084fc,
        "sonnenhort": 0xfcd34d,
        "mondschmiede": 0x818cf8,
        "kristallbruch": 0x22d3ee,
        "sturmgrenze": 0xe879f9,
        "lichtkern": 0xfbbf24,
        "horizonttor": 0xa78bfa,
    ]

    static func stageAccent(worldId: String) -> UInt32 {
        stageAccentById[worldId] ?? arena.deep.auroraA
    }
}

/// Kulissenfarben des Stils D (Vorschau "D - Tiefsee mit echten Planeten");
/// sie bleiben unter 25 % Helligkeit (ART_STYLE 2.2).
struct DeepSeaPalette {
    let top: UInt32
    let mid: UInt32
    let bottom: UInt32
    let auroraA: UInt32
    let auroraB: UInt32
    let mote: UInt32
    let planet: PlanetImage
}

/// Farben aus `src/ui/theme.ts` (Palette), soweit die Runde sie braucht.
enum PaletteHex {
    static let ink: UInt32 = 0xeef2ff
    static let inkDim: UInt32 = 0xd1d8ef
    static let gold: UInt32 = 0xffe59b
    static let danger: UInt32 = 0xff6b6b
    static let success: UInt32 = 0x7ee787
    static let obstacleBrake: UInt32 = 0xa9bfd6
    static let obstaclePenalty: UInt32 = 0xff6b6b
    static let obstacleBody: UInt32 = 0x0a0e18
    static let panel: UInt32 = 0x101830
    static let buttonSurface: UInt32 = 0x202b48
    /// `SERIES_HOLD_VISUALS.color`.
    static let seriesHold: UInt32 = 0xffffff
    /// `Palette.daily` - Tageslauf und geschuetzte Serie.
    static let daily: UInt32 = 0x46d7c3
}
