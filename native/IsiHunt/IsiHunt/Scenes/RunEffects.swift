import IsiHuntCore
import SpriteKit

/// Rueckmeldungen der Runde: Fangexplosion, Ringblitz, Schwebezahlen,
/// Kamerawackeln, Wiedergeburts- und Trefferblitz, Schlussphasen-Vignette.
///
/// Alles kommt aus vorab angelegten Pools: Ein Fang legt keine Node an,
/// sondern nimmt die naechste freie aus dem Ring. Die Kurzanimationen laufen
/// als `SKAction` - sie stehen mit der pausierten Szene still wie die Tweens
/// in Phaser. Was dauerhaft laeuft (Wackeln, Vignette), rechnet am Delta.
@MainActor
final class RunEffects {
    private let world: SKNode
    private let overlay: SKNode
    private let sceneSize: CGSize

    private var bursts: [SKEmitterNode] = []
    private var nextBurst = 0
    private var rings: [SKSpriteNode] = []
    private var nextRing = 0
    private var floats: [FloatingLabel] = []
    private var nextFloat = 0

    private let vignette = SKSpriteNode(texture: Textures.vignette)
    private let flash = SKSpriteNode(texture: Textures.vignette)
    private let rescueStar = SKSpriteNode(texture: Textures.star)

    private var shakeAmplitude = 0.0
    private var shakeMs = 0.0
    private var vignetteMs = 0.0

    /// - Parameters:
    ///   - world: wackelt; Explosionen und Zahlen liegen darin.
    ///   - overlay: steht fest (Vignette, Blitze) - ueber der Welt, unter dem HUD.
    init(world: SKNode, overlay: SKNode, sceneSize: CGSize) {
        self.world = world
        self.overlay = overlay
        self.sceneSize = sceneSize
        buildPools()
    }

    private func buildPools() {
        for _ in 0..<EffectStyle.burstPoolSize {
            let emitter = SKEmitterNode()
            emitter.particleTexture = Textures.glow
            emitter.particleBirthRate = 0
            emitter.particleLifetime = EffectStyle.burstLifetimeMs / 1000
            emitter.particleSpeed = EffectStyle.burstSpeed
            emitter.particleSpeedRange = EffectStyle.burstSpeedRange
            emitter.emissionAngleRange = 2 * .pi
            emitter.particleSize = CGSize(width: EffectStyle.burstParticleSize, height: EffectStyle.burstParticleSize)
            emitter.particleAlpha = 1
            emitter.particleAlphaSpeed = -1000 / EffectStyle.burstLifetimeMs
            emitter.particleScaleSpeed = -1000 / EffectStyle.burstLifetimeMs
            emitter.particleColorBlendFactor = 1
            emitter.particleBlendMode = .add
            emitter.zPosition = ZLayer.floating - 1
            emitter.targetNode = world
            world.addChild(emitter)
            bursts.append(emitter)
        }
        for _ in 0..<EffectStyle.ringFlashPoolSize {
            let ring = SKSpriteNode(texture: Textures.ring)
            ring.colorBlendFactor = 1
            ring.blendMode = .add
            ring.isHidden = true
            ring.zPosition = ZLayer.floating - 2
            world.addChild(ring)
            rings.append(ring)
        }
        for _ in 0..<EffectStyle.floatingPoolSize {
            let label = FloatingLabel()
            label.node.isHidden = true
            label.node.zPosition = ZLayer.floating
            world.addChild(label.node)
            floats.append(label)
        }
        for sprite in [vignette, flash] {
            sprite.size = sceneSize
            sprite.position = CGPoint(x: sceneSize.width / 2, y: sceneSize.height / 2)
            sprite.colorBlendFactor = 1
            sprite.alpha = 0
            sprite.zPosition = ZLayer.overlay - 10
            overlay.addChild(sprite)
        }
        vignette.color = UIColor(hex: EffectStyle.finalVignetteColor)
        rescueStar.size = CGSize(width: EffectStyle.rescueStarDiameter, height: EffectStyle.rescueStarDiameter)
        rescueStar.color = UIColor(hex: EffectStyle.rescueColor)
        rescueStar.colorBlendFactor = 1
        rescueStar.blendMode = .add
        rescueStar.isHidden = true
        rescueStar.zPosition = ZLayer.floating - 1
        world.addChild(rescueStar)
    }

    // MARK: Fang

    /// Explosion in Seltenheitsfarbe plus Ringblitz; ab episch wackelt das
    /// Bild (`RARITY_IMPACT_MIN_POINTS` in der Web-Version).
    func catchBurst(at position: CGPoint, rarity: RarityDef) {
        let emitter = bursts[nextBurst]
        nextBurst = (nextBurst + 1) % bursts.count
        emitter.particleColor = UIColor(hex: RarityDisplay.color(rarity.id))
        emitter.position = position
        emitter.resetSimulation()
        let count = EffectStyle.burstBaseParticles + EffectStyle.burstParticlesPerRarity * rarity.id.index
        emitter.numParticlesToEmit = count
        // Alle Teilchen im ersten Frame - eine Explosion, kein Strahl.
        emitter.particleBirthRate = CGFloat(count) * 1000

        let epic = rarity.id.index >= RarityId.epic.index
        ringFlash(at: position, radius: rarity.radius, color: RarityDisplay.color(rarity.id),
                  growth: epic ? EffectStyle.ringFlashEpicGrowth : EffectStyle.ringFlashGrowth)
        if epic {
            shake(rarity.id == .legendary ? EffectStyle.shakeLegendaryAmplitude : EffectStyle.shakeAmplitude)
        }
    }

    func ringFlash(at position: CGPoint, radius: Double, color: UInt32, growth: Double) {
        let ring = rings[nextRing]
        nextRing = (nextRing + 1) % rings.count
        let side = radius * EffectStyle.ringFlashStartScale
        ring.removeAllActions()
        ring.size = CGSize(width: side, height: side)
        ring.position = position
        ring.color = UIColor(hex: color)
        ring.setScale(1)
        ring.alpha = 1
        ring.isHidden = false
        let duration = EffectStyle.ringFlashMs / 1000
        let grow = SKAction.scale(to: growth, duration: duration)
        grow.timingMode = .easeOut
        ring.run(.sequence([.group([grow, .fadeOut(withDuration: duration)]), .hide()]))
    }

    func shake(_ amplitude: Double) {
        shakeAmplitude = max(shakeAmplitude, amplitude)
    }

    // MARK: Schwebezahlen

    /// Steigt auf und verblasst; Glueckstreffer groesser und golden.
    func floatingText(at position: CGPoint, text: String, color: UInt32, size: Double, crit: Bool = false) {
        let label = floats[nextFloat]
        nextFloat = (nextFloat + 1) % floats.count
        label.show(
            at: position, text: text, color: crit ? EffectStyle.critColor : color,
            size: crit ? HudLayout.floatingCritFontSize : size
        )
    }

    // MARK: Blitze

    /// Wiedergeburt: goldener Stern an der Figur und ein weicher Randblitz.
    func rescueFlash(at position: CGPoint) {
        rescueStar.removeAllActions()
        rescueStar.position = position
        rescueStar.setScale(EffectStyle.rescueStarStartScale)
        rescueStar.alpha = 1
        rescueStar.isHidden = false
        let duration = EffectStyle.rescueFlashMs / 1000
        rescueStar.run(.sequence([
            .group([.scale(to: 1, duration: duration), .rotate(byAngle: EffectStyle.rescueStarSpinRad, duration: duration),
                    .fadeOut(withDuration: duration)]),
            .hide(),
        ]))
        screenFlash(color: EffectStyle.rescueColor, alpha: EffectStyle.rescueFlashAlpha, ms: EffectStyle.rescueFlashMs)
    }

    func obstacleHit(at position: CGPoint, color: UInt32) {
        ringFlash(at: position, radius: EntityRules.obstacleRadius, color: color, growth: EffectStyle.ringFlashGrowth)
        screenFlash(color: color, alpha: EffectStyle.obstacleFlashAlpha, ms: EffectStyle.obstacleFlashMs)
        shake(EffectStyle.shakeAmplitude)
    }

    private func screenFlash(color: UInt32, alpha: Double, ms: Double) {
        flash.removeAllActions()
        flash.color = UIColor(hex: color)
        flash.alpha = alpha
        flash.run(.fadeOut(withDuration: ms / 1000))
    }

    // MARK: Je Frame

    /// Wackeln klingt exponentiell ab; die Schlussphasen-Vignette pulsiert.
    func update(deltaMs: Double, finalPhase: Bool) {
        if shakeAmplitude > EffectStyle.shakeStopBelow {
            shakeMs += deltaMs
            shakeAmplitude *= exp(-EffectStyle.shakeDecayRate * deltaMs / 1000)
            let t = shakeMs / 1000 * EffectStyle.shakeFrequencyHz * 2 * .pi
            world.position = CGPoint(x: shakeAmplitude * sin(t), y: shakeAmplitude * cos(t * EffectStyle.shakeVerticalDetune))
        } else if shakeAmplitude != 0 {
            shakeAmplitude = 0
            world.position = .zero
        }

        if finalPhase {
            vignetteMs += deltaMs
            let wave = 0.5 + 0.5 * sin(vignetteMs / EffectStyle.finalVignettePeriodMs * 2 * .pi)
            vignette.alpha = EffectStyle.finalVignetteMinAlpha
                + (EffectStyle.finalVignetteMaxAlpha - EffectStyle.finalVignetteMinAlpha) * wave
        } else if vignette.alpha != 0 {
            vignette.alpha = 0
            vignetteMs = 0
        }
    }
}

/// Eine wiederverwendbare Schwebezahl: Schrift mit weichem Schein dahinter.
/// Ein `SKEffectNode` mit Weichzeichner saehe weicher aus, kostet aber je
/// Zahl einen eigenen Zeichendurchgang.
@MainActor
private final class FloatingLabel {
    let node = SKNode()
    private let glow = SKSpriteNode(texture: Textures.glow)
    private let label = RoundedText.label()
    private static let rise: SKAction = {
        let duration = RunVisuals.floatingMs / 1000
        let move = SKAction.moveBy(x: 0, y: RunVisuals.floatingRise, duration: duration)
        move.timingMode = .easeOut
        let fade = SKAction.sequence([
            .wait(forDuration: duration * EffectStyle.floatingHoldShare),
            .fadeOut(withDuration: duration * (1 - EffectStyle.floatingHoldShare)),
        ])
        return .sequence([.group([move, fade]), .hide()])
    }()

    init() {
        glow.colorBlendFactor = 1
        glow.blendMode = .add
        glow.alpha = EffectStyle.floatingGlowAlpha
        node.addChild(glow)
        // Ueber dem eigenen Schein (`ignoresSiblingOrder`).
        label.zPosition = 0.1
        node.addChild(label)
    }

    func show(at position: CGPoint, text: String, color: UInt32, size: Double) {
        node.removeAllActions()
        let tint = UIColor(hex: color)
        RoundedText.set(label, text, size: size, weight: .semibold, color: tint)
        glow.color = tint
        let scale = size / HudLayout.floatingFontSize
        glow.size = CGSize(
            width: EffectStyle.floatingGlowWidthPerChar * Double(text.count) * scale,
            height: EffectStyle.floatingGlowHeight * scale
        )
        node.position = position
        node.alpha = 1
        node.isHidden = false
        node.run(Self.rise)
    }
}
