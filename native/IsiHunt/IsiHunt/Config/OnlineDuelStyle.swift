import Foundation

/// Zahlen der Online-Duell-Seiten im Stil D (Phase 5b): Lobby, Raum,
/// Talentphase, Warten, Ergebnis. Glas, Schrift und Knoepfe kommen aus
/// `MenuStyle`/`PageStyle`/`ModeStyle`; hier steht nur, was diese Seiten
/// zusaetzlich brauchen (CLAUDE.md Regel 1).
enum OnlineDuelStyle {
    /// Sekunden-Countdown beim Warten auf den per Mitteilung Eingeladenen -
    /// gross, weil er das Einzige ist, was waehrenddessen geschieht.
    static let pushCountdownSize: Double = 44
    /// Spielerzeile in Lobby und Einladeliste.
    static let playerRowSpacing: Double = 8
    static let playerNameSize: Double = 16
    static let playerBadgeSize: Double = 10.5
    static let playerBadgeKern: Double = 1.2
    /// Platz im Raum: Nummer, Name, Zustand.
    static let slotRowSpacing: Double = 10
    static let slotTextSize: Double = 15
    static let slotIconSize: Double = 15
    /// Ein freier Platz ist da, aber nicht besetzt - lesbar, klar leer.
    static let freeSlotAlpha: Double = 0.55
    /// Statuszeile unter dem Kopf.
    static let statusTextSize: Double = 13.5
    /// Einladung: Karte ueber abgedunkelter Kulisse.
    static let invitationMaxWidth: Double = 360
    static let invitationBodySize: Double = 16
    static let invitationIconSize: Double = 34
    /// Ergebnisliste: Platz, Name, Punkte.
    static let placeWidth: Double = 34
    static let placeTextSize: Double = 20
    static let standingNameSize: Double = 15
    static let standingDetailSize: Double = 11.5
    static let standingScoreSize: Double = 18
    static let standingSpacing: Double = 8
    /// Die eigene Zeile hebt sich ab, ohne mit dem Sieger zu konkurrieren.
    static let localFillAlpha: Double = 0.1
    /// Warten auf Ergebnisse: Fortschrittsanzeige neben dem Text.
    static let waitingIndicatorScale: Double = 1.2
}

/// Live-Zeilen der Gegner im Runden-HUD (HudScene.ts `renderOpponentLive`),
/// in Spielkoordinaten wie `HudLayout`.
enum DuelHudStyle {
    /// Unter der Modus-Zeile (`HudCaptionStyle.y` 162) - oben im Spielfeld,
    /// wie im Web; Relikte ziehen darueber hinweg.
    static let firstLineY: Double = 192
    static let lineSpacing: Double = 26
    static let fontSize: Double = 17
    static let textAlpha: Double = 0.85
    /// So oft werden die Zeilen neu berechnet. Der Stand kommt im 400-ms-Takt
    /// (`OnlineDuelConfig.scoreBroadcastIntervalMs`); jeder Frame waere
    /// Arbeit ohne sichtbaren Unterschied.
    static let refreshMs: Double = 100
}
