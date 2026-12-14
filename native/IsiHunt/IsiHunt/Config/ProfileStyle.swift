import Foundation

/// Zahlen der Profilseite (Phase 4c) im Stil D. Glas, Farben und Schrift
/// kommen aus `MenuStyle`/`PageStyle`/`AccountStyle` (CLAUDE.md Regel 1).
enum ProfileStyle {
    /// Name und Level oben in der Profilkarte.
    static let nameSize: Double = 24
    static let levelSize: Double = 15
    static let levelKern: Double = 2
    static let summarySize: Double = 13.5
    /// Zwei Spalten wie im Web (STATISTIKEN).
    static let statColumns = 2
    static let statLabelSize: Double = 10.5
    static let statLabelKern: Double = 1
    static let statValueSize: Double = 17
    static let statSpacing: Double = 14
}
