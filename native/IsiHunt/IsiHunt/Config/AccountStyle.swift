import Foundation

/// Zahlen des Konto-Bildschirms (Phase 4a) im Stil D.
///
/// Glas, Farben und Schrift kommen aus `MenuStyle`/`PageStyle`, damit die
/// Anmeldung wie der Vorraum des Menues wirkt und nicht wie ein
/// Systemformular (CLAUDE.md Regel 1).
enum AccountStyle {
    /// Planet und Schiff ueber der Karte - Anteil der Bildschirmhoehe. Auf
    /// kleinen Geraeten schrumpft er, damit das Formular ohne Scrollen passt.
    static let heroFraction: Double = 0.17
    static let compactHeroFraction: Double = 0.1
    static let welcomeSize: Double = 15
    static let welcomeMaxWidth: Double = 320

    // Eingabefelder
    static let fieldHeight: Double = 52
    static let fieldCornerRadius: Double = 16
    static let fieldTextSize: Double = 17
    static let fieldIconSize: Double = 16
    static let fieldIconBox: Double = 22
    static let fieldSpacing: Double = 10
    static let fieldFocusStrokeAlpha: Double = 0.85
    static let fieldIdleStrokeAlpha: Double = 0.0
    static let placeholderAlpha: Double = 0.55
    /// Abstand der PIN-Punkte - sechs Ziffern sollen als Gruppe lesbar sein.
    static let pinKerning: Double = 4

    // Karte
    static let cardSpacing: Double = 14
    static let ruleTextSize: Double = 12
    static let cardMaxWidth: Double = 440

    // Statuszeile unter der Karte
    static let statusTextSize: Double = 13.5
    static let statusIconSize: Double = 15
    static let statusPadding: Double = 14
    static let statusCornerRadius: Double = 18

    /// Ladezustand im goldenen Knopf: Inhalt gedimmt, Kreisel darueber.
    static let busyContentAlpha: Double = 0.35

    // Optionen: Kontozeile
    static let accountNameSize: Double = 17

    // Apple und Google (SOCIAL_LOGIN_PLAN.md)
    /// Hoeher als Googles 40 pt: Apple verlangt, dass sein Knopf nicht
    /// kleiner wirkt als andere Anmeldeknoepfe (HIG), und 44 pt ist die
    /// kleinste Tippflaeche.
    static let socialButtonHeight: Double = 44
    static let socialButtonCornerRadius: Double = 12
    /// Platz ueber der Karte des Namensschritts - dort schwebt das Schiff.
    static let nameStepTopSpace: Double = 120
}
