import Foundation

/// Fester Tag fuer die Tagesauftraege - nur fuer die UI-Tests.
///
/// Wofuer: Der Spielstand im Simulator ueberlebt jeden Testlauf. Wer am
/// selben Tag schon gejagt hat, hat die Auftraege des Tages womoeglich alle
/// erledigt, und ein Test koennte nicht mehr zeigen, dass eine Jagd einen
/// Auftrag erledigt. Mit `ISIHUNT_MISSION_DAY=<JJJJ-MM-TT>` gelten Menue,
/// Jagd, Tageslauf und Demo-Server als an diesem Tag - der Test waehlt je
/// Lauf einen unverbrauchten. Die Tagesregel und der Tageslauf selbst
/// bleiben am echten Tag.
///
/// Der Release-Build kennt den Schalter nicht (CLAUDE.md "Debug-Tasten").
enum DebugMissionDay {
    #if DEBUG
    static let override: String? = {
        let value = ProcessInfo.processInfo.environment["ISIHUNT_MISSION_DAY"] ?? ""
        return value.isEmpty ? nil : value
    }()
    #else
    static let override: String? = nil
    #endif

    /// Tag, fuer den Tagesauftraege gelten.
    static func key(today: String) -> String { override ?? today }
}
