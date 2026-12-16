import Foundation

/// Zahlen der Ranglisten-Seite im Stil D.
///
/// Glas, Schrift und Seitenkopf kommen aus `MenuStyle`/`PageStyle`; hier steht
/// nur, was die Liste eigens braucht (CLAUDE.md Regel 1).
enum LeaderboardStyle {
    // Stufenfilter (`buildWorldTabs` im Web: Stern fuer alle, dann je Welt
    // ein Planet; seit dem Arena-Umbau je Stufe eine Marke "S1" ... "S10")
    /// Volle Daumenflaeche je Punkt (ART_STYLE.md 8) - im Web wurden die
    /// kleinen Punkte erst nach Vergroesserung der Trefferflaeche treffbar.
    static let filterHitSize: Double = 44
    static let filterIconSize: Double = 26
    static let filterSelectedIconSize: Double = 34
    static let filterSpacing: Double = 6
    static let filterUnselectedAlpha: Double = 0.55
    static let filterLockedAlpha: Double = 0.2
    static let filterStarSize: Double = 17
    static let filterStarSelectedSize: Double = 23
    static let filterTitleSize: Double = 16
    static let filterHintSize: Double = 11.5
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
