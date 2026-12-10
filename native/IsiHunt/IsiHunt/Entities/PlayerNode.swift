import IsiHuntCore
import SpriteKit

/// Die Spielfigur - Bewegungsmodell aus `src/entities/Player.ts` (`move`,
/// `applySlow`, `setWorldInertia`, `setSeriesAgility`).
///
/// Position und Geschwindigkeit liegen in Spielkoordinaten (y nach unten);
/// die Node folgt nur. Darstellung: 3D-Schiff (`ShipNode`), Sammelradius als
/// Ring, Serienfenster als Bogen.
final class PlayerNode {
    let node = SKNode()
    private(set) var x: Double
    private(set) var y: Double
    private(set) var velocityX = 0.0
    private(set) var velocityY = 0.0

    private var stats: PlayerStats
    private var slowRemainingMs = 0.0
    private var slowFactor = 1.0
    private var inertiaFactor = 1.0
    private var seriesTarget = ScoreRules.agilityForSeries(0)
    // Als zwei Zahlen statt `SeriesAgility`: Der Initialisierer der
    // Paketstruktur ist nicht oeffentlich (Luecke im Bericht zu Phase 2a).
    private var agilitySpeedFactor = ScoreRules.agilityForSeries(0).speedFactor
    private var agilityAccelResponse = ScoreRules.agilityForSeries(0).accelResponse

    let ship: ShipNode
    private let comboRing: ArcSprite
    private var drawnComboRatio = -1.0

    var collectRadius: Double { stats.collectRadius }

    init(x: Double, y: Double, stats: PlayerStats, look: ShipLook) {
        self.x = x
        self.y = y
        self.stats = stats
        ship = ShipNode(look: look)
        comboRing = ArcSprite(
            radius: stats.collectRadius + RunVisuals.comboRingOffset,
            maxLineWidth: RunVisuals.comboRingWidth, color: RunVisuals.comboRingColor
        )

        // Der Ring hat exakt den Sammelradius - das Feedback muss ehrlich
        // sein (ART_STYLE 3).
        let radiusRing = SKSpriteNode(texture: Textures.ring)
        let side = stats.collectRadius * 2
        radiusRing.size = CGSize(width: side, height: side)
        radiusRing.color = UIColor(hex: look.glow)
        radiusRing.colorBlendFactor = 1
        radiusRing.alpha = RunVisuals.playerRadiusRingAlpha
        node.addChild(radiusRing)
        node.addChild(ship)
        comboRing.update(ratio: 0, lineWidth: RunVisuals.comboRingWidth, alpha: RunVisuals.comboRingAlpha)
        node.addChild(comboRing)
    }

    /// Player.ts `setWorldInertia`: Eisring und Mondschmiede machen die
    /// Figur traeger, aber nie unsteuerbar.
    func setWorldInertia(_ factor: Double) {
        inertiaFactor = PhaserMath.clamp(factor, EntityRules.inertiaFactorMin, 1)
    }

    /// Die Blende in `move` laesst den Bonus auslaufen, statt ihn abzuschneiden.
    func setSeriesAgility(_ agility: SeriesAgility) {
        seriesTarget = agility
    }

    /// Player.ts `applySlow`: der laengere und staerkere von zwei Effekten gilt.
    func applySlow(durationMs: Double, factor: Double) {
        slowRemainingMs = Swift.max(slowRemainingMs, durationMs)
        slowFactor = Swift.min(slowFactor, PhaserMath.clamp(factor, EntityRules.slowFactorMin, 1))
    }

    /// Player.ts `move` - Rechnung und Reihenfolge unveraendert (Regel 5:
    /// alles haengt an `dtSec`).
    func move(dtSec: Double, direction: GamePoint, bounds: PlayfieldRect) {
        slowRemainingMs = Swift.max(0, slowRemainingMs - dtSec * 1000)
        if slowRemainingMs == 0 { slowFactor = 1 }

        // Exponentielle Blende statt hartem Wechsel: ein Sprung der
        // Reaktionsschaerfe liest sich als Ruckler (GameConfig SERIES_AGILITY_BLEND_MS).
        let blend = 1 - exp((-dtSec * 1000 * EntityRules.agilityBlendRate) / GameConfig.seriesAgilityBlendMs)
        agilitySpeedFactor = PhaserMath.linear(agilitySpeedFactor, seriesTarget.speedFactor, blend)
        agilityAccelResponse = PhaserMath.linear(agilityAccelResponse, seriesTarget.accelResponse, blend)

        let desiredSpeed = stats.moveSpeed * slowFactor * agilitySpeedFactor
        let desiredX = direction.x * desiredSpeed
        let desiredY = direction.y * desiredSpeed

        let t = 1 - exp(-agilityAccelResponse * inertiaFactor * dtSec)
        velocityX += (desiredX - velocityX) * t
        velocityY += (desiredY - velocityY) * t

        x = bounds.clampX(x + velocityX * dtSec)
        y = bounds.clampY(y + velocityY * dtSec)
    }

    /// Serienfenster als Bogen um die Figur (Player.ts `updateTalentVisuals`,
    /// Fokusring). Nur bei sichtbarer Aenderung neu gesetzt.
    func updateComboRing(ratio: Double) {
        let clamped = PhaserMath.clamp(ratio, 0, 1)
        if abs(clamped - drawnComboRatio) < RunVisuals.lifetimeArcRedrawStep && !(clamped == 0 && drawnComboRatio != 0) {
            return
        }
        drawnComboRatio = clamped
        comboRing.update(ratio: clamped, lineWidth: RunVisuals.comboRingWidth, alpha: RunVisuals.comboRingAlpha)
    }

    /// Schiff, Flamme und Spur - Darstellung, am Delta.
    func animate(dtSec: Double, series: Int) {
        ship.update(dtSec: dtSec, velocityX: velocityX, velocityY: velocityY, series: series)
    }

    func syncNode(in space: GameSpace) {
        node.position = space.scenePoint(x, y)
    }
}
