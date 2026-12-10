import IsiHuntCore
import UIKit

/// Spuerbare Rueckmeldung im Run. Drei Staerken, damit das Gefuehl die
/// Bedeutung traegt: ein normaler Fang tippt, ein epischer klopft, ein
/// Hindernis stoesst.
@MainActor
final class Haptics {
    private let catchLight = UIImpactFeedbackGenerator(style: .light)
    private let catchStrong = UIImpactFeedbackGenerator(style: .medium)
    private let obstacle = UIImpactFeedbackGenerator(style: .heavy)
    /// `SaveData.hapticsEnabled` - der Schalter aus den Einstellungen gilt auch hier.
    private let enabled: Bool

    init(enabled: Bool) {
        self.enabled = enabled
    }

    /// Vorwaermen, damit der erste Fang nicht verzoegert ankommt.
    func prepare() {
        guard enabled else { return }
        catchLight.prepare()
        catchStrong.prepare()
        obstacle.prepare()
    }

    /// Ab "episch" kraeftiger - dieselbe Schwelle, ab der die Web-Version
    /// Kameraruckler und doppelte Splitter zeigt (`RARITY_IMPACT_MIN_POINTS`).
    func caught(_ rarity: RarityId) {
        guard enabled else { return }
        (rarity.index >= RarityId.epic.index ? catchStrong : catchLight).impactOccurred()
    }

    func obstacleHit() {
        guard enabled else { return }
        obstacle.impactOccurred()
    }
}
