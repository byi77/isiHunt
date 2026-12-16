import Foundation

/// Zahlen des Wartungsbereichs im Stil D. Glas, Farben und Schrift kommen aus
/// `MenuStyle`/`PageStyle` (CLAUDE.md Regel 1).
enum AdminStyle {
    /// Dreimal auf die Versionsnummer in den Optionen tippen oeffnet die
    /// Wartung - wie die Geste im Web (`installAdminLongPress`), ohne den
    /// langen Druck: Den belegt in der App schon das Kopieren der Nummer.
    static let versionTapCount = 3

    /// Kennzahlen der Statistik: zwei Spalten wie die Profilseite; die vier
    /// Spalten des Webs werden auf dem Handy zu schmal fuer "IN TASCHEN".
    static let summaryColumns = 2
    static let summaryLabelSize: Double = 10.5
    static let summaryLabelKern: Double = 1
    static let summaryValueSize: Double = 17
    static let summarySpacing: Double = 12

    /// Profilzeilen der Statistik.
    static let userNameSize: Double = 16
    static let userDetailSize: Double = 12

    /// Vorlagen der Codes: Haken bei der gewaehlten.
    static let presetIconSize: Double = 18
    static let presetSelectedAlpha: Double = 0.22

    /// Erzeugte Codes: Monospace, damit Vierergruppen untereinander stehen.
    static let codeTextSize: Double = 15
}
