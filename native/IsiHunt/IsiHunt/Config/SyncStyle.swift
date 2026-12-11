import Foundation

/// Zahlen der Upload-Anzeige (Phase 4b) im Stil D.
///
/// Die Kapsel ist bewusst klein und leise: Sie erscheint nur, solange etwas
/// wartet oder unterwegs ist. "Alles aktuell" braucht keinen Platz im Menue -
/// das steht in den Optionen (CLAUDE.md Regel 1).
enum SyncStyle {
    static let badgeTextSize: Double = 12
    static let badgeIconSize: Double = 11
    static let badgeHeight: Double = 26
    static let badgePaddingH: Double = 11
    static let badgeSpacing: Double = 6
    /// Abstand unter dem Schriftzug; die Kapsel schwebt ueber der Kulisse und
    /// verschiebt nichts im Menue.
    static let badgeOffsetY: Double = 18
}
