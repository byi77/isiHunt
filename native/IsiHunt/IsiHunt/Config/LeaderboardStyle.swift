import Foundation

/// Zahlen der Ranglisten-Seite im Stil D.
///
/// Glas, Schrift und Seitenkopf kommen aus `MenuStyle`/`PageStyle`; hier steht
/// nur, was die Liste eigens braucht (CLAUDE.md Regel 1).
enum LeaderboardStyle {
    // Kopf je Wertung (Titel und Untertitel)
    static let introTitleSize: Double = 16
    static let introHintSize: Double = 11.5
    // Stufenmarke "S1" ... "S10" in den Zeilen
    /// Schrift der Stufenmarke im Verhaeltnis zu ihrem Durchmesser - "S10"
    /// muss in den kleinen Kreis passen.
    static let stageBadgeTextRatio: Double = 0.4
    static let stageBadgeFillAlpha: Double = 0.22
    static let stageBadgeStrokeAlpha: Double = 0.7
    static let stageBadgeStrokeWidth: Double = 1.2

    // Zeilen
    static let rowSpacing: Double = 8
    static let rowPadding: Double = 12
    static let rowMinHeight: Double = 56
    static let rankWidth: Double = 30
    static let rankSize: Double = 17
    static let nameSize: Double = 16
    static let detailSize: Double = 10.5
    static let detailKern: Double = 0.6
    static let valueSize: Double = 17
    static let worldIconSize: Double = 22
    /// Eigene Zeile: goldene Flaeche wie `createPanel(..., Palette.goldHex,
    /// { alpha: 0.4 })` im Web, auf Glas etwas zurueckgenommen.
    static let ownFillAlpha: Double = 0.16
    static let ownStrokeAlpha: Double = 0.75

    // Leer-, Lade- und Fehlerkarte
    static let stateIconSize: Double = 72
    static let stateMinHeight: Double = 220
    static let stateSpacing: Double = 14
    static let stateTextSize: Double = 14
    static let statusTextSize: Double = 12
}
