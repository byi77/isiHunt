import IsiHuntCore

/// Darstellung einer Welt - die Farben aus `src/config/worlds.ts`.
///
/// Das Paket traegt nur die Regeldaten einer Welt (`Worlds.swift` sagt:
/// "Farben ... sind Darstellung und gehoeren in die App"). Hier stehen sie,
/// nach Welt-ID, damit eine neue Welt im Paket sofort auffaellt: Ohne
/// Eintrag faellt sie sichtbar auf die Startwelt-Farben zurueck.
struct WorldStyle {
    let bgTop: UInt32
    let bgBottom: UInt32
    let accent: UInt32
    /// Stil D: Tiefsee-Verlauf (oben, Mitte, unten), zwei Polarlichtfarben,
    /// Leuchtstaub und der Weltplanet der Kulisse.
    let deep: DeepSeaPalette

    private static let byId: [String: WorldStyle] = [
        "silberhain": WorldStyle(
            bgTop: 0x123021, bgBottom: 0x061410, accent: 0x4ade80,
            deep: DeepSeaPalette(top: 0x0d3346, mid: 0x061b2a, bottom: 0x020b13,
                                 auroraA: 0x2fd6a8, auroraB: 0x23b7c4, mote: 0x8ff5ff, planet: .sternenweide)),
        "frostzinne": WorldStyle(
            bgTop: 0x11294d, bgBottom: 0x050d1c, accent: 0x7dd3fc,
            deep: DeepSeaPalette(top: 0x0e2a52, mid: 0x071731, bottom: 0x020812,
                                 auroraA: 0x5ab8ff, auroraB: 0x7dd3fc, mote: 0xcfeeff, planet: .eisring)),
        "glutmark": WorldStyle(
            bgTop: 0x431407, bgBottom: 0x1a0703, accent: 0xfb923c,
            deep: DeepSeaPalette(top: 0x3a160a, mid: 0x1d0a05, bottom: 0x0a0302,
                                 auroraA: 0xfb923c, auroraB: 0xf5603c, mote: 0xffc999, planet: .glutnebel)),
        Worlds.leerenbluteId: WorldStyle(
            bgTop: 0x2e1065, bgBottom: 0x0f0524, accent: 0xc084fc,
            deep: DeepSeaPalette(top: 0x241046, mid: 0x12082a, bottom: 0x050210,
                                 auroraA: 0xc084fc, auroraB: 0x8b5cf6, mote: 0xe3c9ff, planet: .nullsektor)),
        "sonnenhort": WorldStyle(
            bgTop: 0x4a3308, bgBottom: 0x1a1103, accent: 0xfcd34d,
            deep: DeepSeaPalette(top: 0x3a2a08, mid: 0x1c1404, bottom: 0x0a0702,
                                 auroraA: 0xfcd34d, auroraB: 0xf59e0b, mote: 0xfff1b8, planet: .sonnenkrone)),
        // Ab hier wiederholen sich die fuenf Planeten wie im Web
        // (`planetTextureForVariant`: spaceVariant % 5).
        "mondschmiede": WorldStyle(
            bgTop: 0x172554, bgBottom: 0x080f2e, accent: 0x818cf8,
            deep: DeepSeaPalette(top: 0x1a2456, mid: 0x0c122e, bottom: 0x040612,
                                 auroraA: 0x818cf8, auroraB: 0x6366f1, mote: 0xd6dbff, planet: .sternenweide)),
        "kristallbruch": WorldStyle(
            bgTop: 0x164e63, bgBottom: 0x082f49, accent: 0x22d3ee,
            deep: DeepSeaPalette(top: 0x0f3a4a, mid: 0x07202c, bottom: 0x020b11,
                                 auroraA: 0x22d3ee, auroraB: 0x2dd4bf, mote: 0xa5f3fc, planet: .eisring)),
        "sturmgrenze": WorldStyle(
            bgTop: 0x3b0764, bgBottom: 0x160b2b, accent: 0xe879f9,
            deep: DeepSeaPalette(top: 0x34104f, mid: 0x180828, bottom: 0x07020f,
                                 auroraA: 0xe879f9, auroraB: 0xa855f7, mote: 0xf5d0fe, planet: .glutnebel)),
        "lichtkern": WorldStyle(
            bgTop: 0x713f12, bgBottom: 0x271100, accent: 0xfbbf24,
            deep: DeepSeaPalette(top: 0x3d2a0a, mid: 0x1e1305, bottom: 0x0b0602,
                                 auroraA: 0xfbbf24, auroraB: 0xfb923c, mote: 0xfde68a, planet: .nullsektor)),
        "horizonttor": WorldStyle(
            bgTop: 0x312e81, bgBottom: 0x110b39, accent: 0xa78bfa,
            deep: DeepSeaPalette(top: 0x25205e, mid: 0x110d33, bottom: 0x050414,
                                 auroraA: 0xa78bfa, auroraB: 0x818cf8, mote: 0xddd6fe, planet: .sonnenkrone)),
    ]

    static func of(_ worldId: String) -> WorldStyle {
        byId[worldId] ?? byId[Worlds.defaultWorldId]!
    }

    /// Die eine Kulisse der Arena im Menue (N-16, Schritt 1). Bis es eigene
    /// Arena-Grafik gibt, steht dort die Startwelt; die Runde zeigt weiter
    /// die Kulisse ihrer Stufe.
    static var arena: WorldStyle { of(Worlds.defaultWorldId) }
}

/// Kulissenfarben des Stils D. Sternenweide ist die abgenommene Referenz
/// (Vorschau "D - Tiefsee mit echten Planeten"); die anderen Welten leiten
/// sich aus ihrer Weltfarbe ab und bleiben unter 25 % Helligkeit (ART_STYLE 2.2).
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
