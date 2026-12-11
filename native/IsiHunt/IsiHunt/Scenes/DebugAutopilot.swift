#if DEBUG
import Foundation
import IsiHuntCore

/// Nur im Debug-Build: steuert die Figur ohne Finger zum naechsten Relikt.
///
/// Wofuer: Endlos-Runde 2 und ein Bot-Sieg lassen sich im Simulator ohne
/// echten Finger kaum erreichen. Eingeschaltet ueber die Umgebungsvariable
/// `ISIHUNT_AUTOPILOT=1` beim Start (`SIMCTL_CHILD_ISIHUNT_AUTOPILOT=1 xcrun
/// simctl launch ...`). Ein aufgelegter Finger hat immer Vorrang. Der
/// Release-Build kennt diese Datei nicht (CLAUDE.md "Debug-Tasten").
enum DebugAutopilot {
    static let enabled = ProcessInfo.processInfo.environment["ISIHUNT_AUTOPILOT"] == "1"

    @MainActor
    static func direction(from player: GamePoint, orbs: [CollectibleNode]) -> GamePoint {
        var best: (dx: Double, dy: Double, distance: Double)?
        for orb in orbs where !orb.isExpired {
            let dx = orb.x - player.x
            let dy = orb.y - player.y
            let distance = hypot(dx, dy)
            if best == nil || distance < best!.distance { best = (dx, dy, distance) }
        }
        guard let best, best.distance > GameConfig.pointerDeadzone else { return GamePoint(x: 0, y: 0) }
        return GamePoint(x: best.dx / best.distance, y: best.dy / best.distance)
    }
}
#endif
