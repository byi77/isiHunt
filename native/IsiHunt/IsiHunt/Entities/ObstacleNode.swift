import IsiHuntCore
import SpriteKit

/// Hindernis der spaeteren Welten - Port von `src/entities/Obstacle.ts`.
///
/// Keine Physik: Ein Kreis-Distanztest ist billig, deterministisch und passt
/// zum Sammelsystem. Hindernisse bewegen sich nicht und verfallen nicht; sie
/// zaehlen bis zum Treffer gegen die Feldkapazitaet (GameScene.ts
/// `updateSpawning`).
///
/// Stil D: dunkle Zackentruemmer mit Glut in der Farbe der Hindernisart
/// (Strafe rot, Bremse bernstein). Der Koerper bleibt Schatten, nur Kontur und
/// Glut leuchten - und das Glimmen pulsiert, statt ruhig zu strahlen wie ein
/// Relikt (ART_STYLE 1 und 2.1, "Nativer Stil D").
final class ObstacleNode {
    let node = SKNode()
    let mode: ObstacleMode
    let radius = EntityRules.obstacleRadius
    private(set) var x: Double
    private(set) var y: Double
    private var hitCooldownMs = 0.0
    private let spinner = SKNode()
    private let glow = SKSpriteNode(texture: Textures.glow)
    private var visualMs = Double.random(in: 0...ObstacleStyle.pulsePeriodMs)

    init(x: Double, y: Double, mode: ObstacleMode) {
        self.x = x
        self.y = y
        self.mode = mode
        buildVisuals()
    }

    /// Feste Reihenfolge innerhalb des Hindernisses (`ignoresSiblingOrder`).
    private enum Depth {
        static let glow: CGFloat = -0.2
        static let outline: CGFloat = 0.1
    }

    static func color(_ mode: ObstacleMode) -> UInt32 {
        mode == .penalty ? ObstacleStyle.penaltyGlow : ObstacleStyle.brakeGlow
    }

    private func buildVisuals() {
        let color = UIColor(hex: Self.color(mode))
        let glowSide = radius * ObstacleStyle.glowScale
        glow.size = CGSize(width: glowSide, height: glowSide)
        glow.color = color
        glow.colorBlendFactor = 1
        glow.alpha = ObstacleStyle.glowAlpha
        glow.blendMode = .add
        glow.zPosition = Depth.glow
        node.addChild(glow)

        let side = radius * 2
        let body = SKSpriteNode(texture: Textures.mineBody)
        body.size = CGSize(width: side, height: side)
        spinner.addChild(body)
        let outline = SKSpriteNode(texture: mode == .penalty ? Textures.mineOutlinePenalty : Textures.mineOutlineBrake)
        outline.size = CGSize(width: side, height: side)
        outline.color = color
        outline.colorBlendFactor = 1
        outline.zPosition = Depth.outline
        spinner.addChild(outline)
        node.addChild(spinner)
    }

    /// Drehen und Glimmen - reine Darstellung, am Delta (Regel 5).
    func animate(deltaMs: Double) {
        visualMs += deltaMs
        spinner.zRotation = -visualMs / 1000 * ObstacleStyle.spinRadPerSecond
        let pulse = sin(visualMs / ObstacleStyle.pulsePeriodMs * 2 * .pi)
        glow.alpha = ObstacleStyle.glowAlpha * (1 + ObstacleStyle.pulseAmplitude * pulse)
    }

    /// Obstacle.ts `tick`: Sperrzeit abbauen, im Feld halten.
    func tick(deltaMs: Double, bounds: PlayfieldRect) {
        hitCooldownMs = Swift.max(0, hitCooldownMs - deltaMs)
        x = bounds.clampX(x)
        y = bounds.clampY(y)
    }

    var canHit: Bool { hitCooldownMs <= 0 }

    func markHit() {
        hitCooldownMs = GameConfig.worldObstacleHitCooldownMs
    }

    func syncNode(in space: GameSpace) {
        node.position = space.scenePoint(x, y)
    }
}

/// Vorwarnung fuer seltene Relikte (GameScene.ts `pendingCollectibles`,
/// `playRareSpawnWarning`): Ab "selten" kuendigt ein Ring den Ort an, bevor
/// das Relikt erscheint - sonst waere ein schnelles Legendaeres reines Glueck.
final class PendingSpawn {
    let request: SpawnRequest
    var remainingMs: Double
    let marker = SKNode()

    init(request: SpawnRequest, leadMs: Double, at position: CGPoint) {
        self.request = request
        remainingMs = leadMs
        let color = UIColor(hex: RarityDisplay.color(request.rarity.id))
        let ring = SKSpriteNode(texture: Textures.ring)
        let side = request.rarity.radius * 2
        ring.size = CGSize(width: side, height: side)
        ring.color = color
        ring.colorBlendFactor = 1
        ring.alpha = RunVisuals.rareWarningRingAlpha
        marker.addChild(ring)
        let star = SKSpriteNode(texture: Textures.star)
        star.size = CGSize(width: RunVisuals.rareWarningStarSize, height: RunVisuals.rareWarningStarSize)
        star.color = color
        star.colorBlendFactor = 1
        star.blendMode = .add
        marker.addChild(star)
        marker.position = position
        marker.setScale(RunVisuals.rareWarningStartScale)
        marker.run(.scale(to: 1, duration: leadMs / 1000))
    }
}
