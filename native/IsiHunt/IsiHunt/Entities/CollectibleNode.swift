import IsiHuntCore
import SpriteKit

/// Ein einsammelbares Relikt - Port von `src/entities/Collectible.ts`.
///
/// Lebenszyklus: Einblenden -> driften und an den Raendern abprallen -> in
/// den letzten `collectibleFadeOutMs` verblassen -> `isExpired`. Das Objekt
/// entfernt sich NICHT selbst, damit die Szene den Miss zaehlen kann.
final class CollectibleNode {
    let node = SKNode()
    let rarity: RarityDef
    let radius: Double
    private(set) var x: Double
    private(set) var y: Double
    private var velocityX: Double
    private var velocityY: Double
    private let lifetimeMs: Double
    private let blinking: Bool
    private var ageMs = 0.0

    private let body = SKNode()
    private let planet: PlanetSprite
    private let lifetimeArc: ArcSprite
    private let orbit = SKNode()
    private var moons: [SKSpriteNode] = []
    private var drawnLifetimeRatio = -1.0
    private var corona: SKSpriteNode?
    private let spinRate: Double
    /// Darstellungszeit (Mondumlauf, Oberflaeche, Strahlenkranz). Startet je
    /// Relikt versetzt, damit gleichzeitig erscheinende nicht im Gleichschritt
    /// drehen - Kulisse, kein Spielzustand, deshalb Systemzufall.
    private var visualMs = Double.random(in: 0...RelicStyle.moonOrbitPeriodMs)

    var isExpired: Bool { ageMs >= lifetimeMs }

    init(x: Double, y: Double, rarity: RarityDef, request: SpawnRequest?, lifetimeFactor: Double) {
        self.x = x
        self.y = y
        self.rarity = rarity
        radius = rarity.radius
        // GameScene.ts `spawnCollectible`: Spawn-Skalierung mal Endlos-Faktor.
        lifetimeMs = rarity.lifetimeMs * (request?.lifetimeScale ?? 1) * lifetimeFactor
        blinking = request?.blinking ?? false
        let driftMultiplier = request?.driftMultiplier ?? 1
        // Der Winkel kommt aus dem geteilten Generator (SpawnSystem), damit
        // beide Duellanten dieselbe Bewegung sehen (AUDIT_2026-09-05, Befund 9).
        // Ohne Spawn-Plan (nur Debug in TS) gibt es hier keinen Aufrufer.
        let angle = request?.driftAngle ?? 0
        velocityX = cos(angle) * rarity.driftSpeed * driftMultiplier
        velocityY = sin(angle) * rarity.driftSpeed * driftMultiplier

        planet = PlanetSprite(
            image: RelicPlanets.image(rarity.id), grade: RelicPlanets.grade(rarity.id),
            discDiameter: rarity.radius * 2, rim: RarityDisplay.color(rarity.id), rimStrength: PlanetShading.rimStrength
        )
        lifetimeArc = ArcSprite(
            radius: rarity.radius + RunVisuals.lifetimeArcGap,
            maxLineWidth: RunVisuals.lifetimeArcUrgentWidth, color: RarityDisplay.color(rarity.id)
        )
        spinRate = RelicStyle.surfaceSpinPerSecond + Double(rarity.id.index) * RelicStyle.surfaceSpinPerRarityStep

        buildVisuals()
        node.addChild(body)
        node.addChild(lifetimeArc)
        node.setScale(0)
        drawLifetimeArc(1)
        updateOrbit()
    }

    /// Reihenfolge innerhalb des Relikts. Die Szene ignoriert die
    /// Geschwisterreihenfolge (`ignoresSiblingOrder`), deshalb explizite,
    /// kleine z-Abstaende - sie duerfen die Ebene der Figur nicht erreichen.
    private enum Depth {
        static let glow: CGFloat = -0.4
        static let corona: CGFloat = -0.35
        static let ringBack: CGFloat = -0.3
        static let moonBack: CGFloat = -0.25
        static let planet: CGFloat = 0
        static let moonFront: CGFloat = 0.25
        static let ringFront: CGFloat = 0.3
        static let arc: CGFloat = 0.4
    }

    private func buildVisuals() {
        let color = UIColor(hex: RarityDisplay.color(rarity.id))
        // Atmosphaere in Seltenheitsfarbe: Spielrelevantes leuchtet (ART_STYLE 1).
        let glow = SKSpriteNode(texture: Textures.glow)
        let glowSize = radius * RelicStyle.glowScale
        glow.size = CGSize(width: glowSize, height: glowSize)
        glow.color = color
        glow.colorBlendFactor = 1
        glow.alpha = RelicStyle.glowAlpha * RarityDisplay.glowFactor(rarity.id)
        glow.blendMode = .add
        glow.zPosition = Depth.glow
        body.addChild(glow)

        if rarity.id == .legendary {
            let rays = SKSpriteNode(texture: Textures.corona)
            let side = radius * RelicStyle.coronaScale
            rays.size = CGSize(width: side, height: side)
            rays.color = color
            rays.colorBlendFactor = 1
            rays.alpha = RelicStyle.coronaAlpha
            rays.blendMode = .add
            rays.zPosition = Depth.corona
            body.addChild(rays)
            corona = rays
        }

        planet.zPosition = Depth.planet
        body.addChild(planet)

        // Orbit: geneigte, gestauchte Ellipse. Die obere Haelfte liegt hinter
        // dem Planeten, die untere davor - erst das macht den Ring raeumlich.
        orbit.zRotation = RelicStyle.orbitTiltRad
        let squash = SKNode()
        squash.yScale = RelicStyle.orbitSquash
        let orbitRadius = radius * RelicStyle.orbitRadiusScale
        for (texture, anchorY, depth) in [
            (Textures.ringBackHalf, 0.0, Depth.ringBack), (Textures.ringFrontHalf, 1.0, Depth.ringFront),
        ] {
            let half = SKSpriteNode(texture: texture)
            half.size = CGSize(width: orbitRadius * 2, height: orbitRadius)
            half.anchorPoint = CGPoint(x: 0.5, y: anchorY)
            half.color = color
            half.colorBlendFactor = 1
            half.alpha = RelicStyle.orbitAlpha
            half.zPosition = depth
            squash.addChild(half)
        }
        orbit.addChild(squash)

        // Monde: so viele wie die Stufe (schlicht keiner, legendaer fuenf) -
        // die Seltenheit ist damit auch ohne Farbe abzaehlbar.
        for _ in 0..<rarity.id.index {
            let moon = SKSpriteNode(texture: Textures.core)
            moon.size = CGSize(width: RelicStyle.moonDiameter, height: RelicStyle.moonDiameter)
            let halo = SKSpriteNode(texture: Textures.glow)
            halo.size = CGSize(width: RelicStyle.moonGlowDiameter, height: RelicStyle.moonGlowDiameter)
            halo.color = color
            halo.colorBlendFactor = 1
            halo.blendMode = .add
            moon.addChild(halo)
            orbit.addChild(moon)
            moons.append(moon)
        }
        body.addChild(orbit)

        lifetimeArc.zPosition = Depth.arc
    }

    /// Monde auf der Ellipse, Oberflaeche und Strahlenkranz - alles am Delta
    /// (Regel 5), damit eine Pause auch die Darstellung anhaelt.
    private func updateOrbit() {
        let orbitRadius = radius * RelicStyle.orbitRadiusScale
        let base = visualMs / RelicStyle.moonOrbitPeriodMs * 2 * .pi
        let count = Double(moons.count)
        for (index, moon) in moons.enumerated() {
            let angle = base + Double(index) / count * 2 * .pi
            let sinA = sin(angle)
            moon.position = CGPoint(x: cos(angle) * orbitRadius, y: sinA * orbitRadius * RelicStyle.orbitSquash)
            moon.zPosition = sinA > 0 ? Depth.moonBack : Depth.moonFront
        }
        planet.setPhase(visualMs / 1000 * spinRate)
        corona?.zRotation = -visualMs / 1000 * RelicStyle.coronaSpinRadPerSecond
    }

    /// Collectible.ts `tick` - Sog, Drift, Abprall, Altern, Verblassen.
    func tick(
        dtSec: Double, deltaMs: Double, bounds: PlayfieldRect,
        magnetSource: GamePoint?, magnetRadius: Double, magnetPullSpeed: Double
    ) {
        ageMs += deltaMs
        visualMs += deltaMs

        if let source = magnetSource, magnetRadius > 0 {
            let dx = source.x - x
            let dy = source.y - y
            let distance = hypot(dx, dy)
            if distance > EntityRules.magnetMinDistance && distance < magnetRadius {
                // Der Sog soll schon am aeusseren Rand spuerbar einsetzen und
                // zur Figur hin staerker werden, ohne am Rand zu springen.
                let influence = pow(1 - distance / magnetRadius, EntityRules.magnetInfluenceExponent)
                let pull = influence * magnetPullSpeed
                x += (dx / distance) * pull * dtSec
                y += (dy / distance) * pull * dtSec
            }
        }

        x += velocityX * dtSec
        y += velocityY * dtSec

        // An den Spielfeldraendern abprallen statt verschwinden.
        if x < bounds.left || x > bounds.right {
            velocityX *= -1
            x = bounds.clampX(x)
        }
        if y < bounds.top || y > bounds.bottom {
            velocityY *= -1
            y = bounds.clampY(y)
        }

        let remaining = lifetimeMs - ageMs
        let lifetimeRatio = PhaserMath.clamp(remaining / lifetimeMs, 0, 1)
        if abs(lifetimeRatio - drawnLifetimeRatio) >= RunVisuals.lifetimeArcRedrawStep {
            drawLifetimeArc(lifetimeRatio)
        }
        applyLifeVisuals(remaining: remaining)
        updateOrbit()
    }

    private func applyLifeVisuals(remaining: Double) {
        var scale = 1.0
        var alpha = 1.0
        if ageMs < RunVisuals.collectibleSpawnPopMs {
            scale = Easing.backOut(ageMs / RunVisuals.collectibleSpawnPopMs)
        }
        if remaining <= RunVisuals.collectibleFadeOutMs {
            let ratio = PhaserMath.clamp(remaining / RunVisuals.collectibleFadeOutMs, 0, 1)
            alpha = ratio
            scale = RunVisuals.collectibleFadeMinScale + ratio * (1 - RunVisuals.collectibleFadeMinScale)
        } else if blinking {
            // Nullsektor macht Relikte kurz unsichtbar, aber nicht
            // unberechenbar: der Sammelradius bleibt, der Takt ist fest.
            let phase = ageMs.truncatingRemainder(dividingBy: RunVisuals.blinkPeriodMs) / RunVisuals.blinkPeriodMs
            alpha = phase > RunVisuals.blinkHiddenFrom && phase < RunVisuals.blinkHiddenTo
                ? RunVisuals.blinkHiddenAlpha : 1
        }
        node.setScale(scale)
        node.alpha = alpha
    }

    /// Restzeitbogen: beginnt oben und leert sich im Uhrzeigersinn. Er ist
    /// Spielinformation, keine Zierde - wer mehrere Relikte sieht, weiss,
    /// welches eilt.
    private func drawLifetimeArc(_ ratio: Double) {
        drawnLifetimeRatio = ratio
        let urgent = ratio <= RunVisuals.lifetimeArcUrgentRatio
        lifetimeArc.update(
            ratio: ratio,
            lineWidth: urgent ? RunVisuals.lifetimeArcUrgentWidth : RunVisuals.lifetimeArcWidth,
            alpha: urgent ? RunVisuals.lifetimeArcUrgentAlpha : RunVisuals.lifetimeArcAlpha
        )
    }

    func syncNode(in space: GameSpace) {
        node.position = space.scenePoint(x, y)
    }

    /// Fang-Ausklang: kurz aufblaehen und verblassen, dann weg. Die Szene hat
    /// das Relikt zu diesem Zeitpunkt schon aus ihrer Liste genommen.
    func playCollectAndRemove() {
        lifetimeArc.removeFromParent()
        let duration = RunVisuals.collectAnimMs / 1000
        node.run(.sequence([
            .group([.scale(to: RunVisuals.collectAnimScale, duration: duration), .fadeOut(withDuration: duration)]),
            .removeFromParent(),
        ]))
    }
}

enum Easing {
    /// Phaser `Back.Out` mit Standard-Ueberschwung 1.70158.
    static func backOut(_ t: Double) -> Double {
        let overshoot = 1.70158
        let v = t - 1
        return v * v * ((overshoot + 1) * v + overshoot) + 1
    }
}
