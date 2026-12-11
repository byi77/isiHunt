import IsiHuntCore
import SpriteKit

/// Kulisse des Stils D: Tiefseeverlauf, zwei treibende Polarlichtbaender, der
/// Weltplanet unten rechts und leuchtender Staub.
///
/// Alles ist Kulisse, kein Spielzustand: Systemzufall statt Spawn-Generator,
/// sonst geriete dessen Folge aus dem Takt. Keine Weichzeichner und kein
/// `SKEffectNode` - Unschaerfe steckt in den vorgezeichneten Verlaufstexturen,
/// weil ein Vollbild-Filter bei 120 Hz mehr kostet als die ganze Runde.
final class DeepSeaBackdrop: SKNode {
    private let size: CGSize
    private var auroras: [(sprite: SKSpriteNode, baseX: CGFloat, period: Double)] = []
    private let planet: PlanetSprite
    private var motes: [Mote] = []
    private var elapsedMs = 0.0

    private struct Mote {
        let sprite: SKSpriteNode
        /// 0 = klein und fern, 1 = gross und nah.
        let depth: Double
        var x: Double
        var y: Double
        let speed: Double
        let phase: Double
        let baseAlpha: Double
    }

    /// - Parameter showsPlanet: Das Menue zeigt den Weltplaneten gross in der
    ///   Mitte; ein zweiter unten rechts waere dort eine Dopplung.
    init(size: CGSize, palette: DeepSeaPalette, showsPlanet: Bool = true) {
        self.size = size
        let discDiameter = Double(size.width) * BackdropStyle.planetWidthFraction
        planet = PlanetSprite(
            image: palette.planet, grade: .none, discDiameter: discDiameter,
            rim: palette.auroraA, rimStrength: PlanetShading.rimStrength
        )
        super.init()

        let gradient = SKSpriteNode(texture: Textures.deepSea(palette))
        gradient.size = size
        gradient.position = CGPoint(x: size.width / 2, y: size.height / 2)
        gradient.zPosition = Depth.gradient
        addChild(gradient)

        for (index, color) in [palette.auroraA, palette.auroraB].enumerated() {
            let band = SKSpriteNode(texture: Textures.glow)
            band.size = CGSize(
                width: size.width * BackdropStyle.auroraWidthFraction,
                height: size.width * BackdropStyle.auroraHeightFraction
            )
            band.color = UIColor(hex: color)
            band.colorBlendFactor = 1
            band.blendMode = .add
            band.alpha = BackdropStyle.auroraAlpha
            band.zRotation = BackdropStyle.auroraTiltRad[index]
            let baseX = size.width / 2
            band.position = CGPoint(x: baseX, y: size.height * BackdropStyle.auroraBaseY[index])
            band.zPosition = Depth.aurora
            addChild(band)
            auroras.append((band, baseX, BackdropStyle.auroraDriftPeriodMs[index]))
        }

        let center = CGPoint(
            x: size.width * BackdropStyle.planetCenterX, y: size.height * BackdropStyle.planetCenterY
        )
        let atmosphere = SKSpriteNode(texture: Textures.glow)
        let atmosphereSide = discDiameter * BackdropStyle.atmosphereScale
        atmosphere.size = CGSize(width: atmosphereSide, height: atmosphereSide)
        atmosphere.color = UIColor(hex: palette.auroraA)
        atmosphere.colorBlendFactor = 1
        atmosphere.blendMode = .add
        atmosphere.alpha = BackdropStyle.atmosphereAlpha
        atmosphere.position = center
        atmosphere.zPosition = Depth.atmosphere

        planet.position = center
        planet.alpha = BackdropStyle.planetAlpha
        planet.zPosition = Depth.planet
        if showsPlanet {
            addChild(atmosphere)
            addChild(planet)
        }

        for _ in 0..<BackdropStyle.moteCount {
            let depth = Double.random(in: 0...1)
            let diameter = BackdropStyle.moteMinSize + (BackdropStyle.moteMaxSize - BackdropStyle.moteMinSize) * depth
            let sprite = SKSpriteNode(texture: Textures.mote)
            sprite.size = CGSize(width: diameter, height: diameter)
            sprite.color = UIColor(hex: palette.mote)
            sprite.colorBlendFactor = 1
            sprite.blendMode = .add
            sprite.zPosition = Depth.motes
            let alpha = BackdropStyle.moteMinAlpha + (BackdropStyle.moteMaxAlpha - BackdropStyle.moteMinAlpha) * depth
            sprite.alpha = alpha
            addChild(sprite)
            motes.append(Mote(
                sprite: sprite, depth: depth,
                x: .random(in: 0...Double(size.width)), y: .random(in: 0...Double(size.height)),
                speed: BackdropStyle.moteMinSpeed + (BackdropStyle.moteMaxSpeed - BackdropStyle.moteMinSpeed) * depth,
                phase: .random(in: 0...(2 * .pi)), baseAlpha: alpha
            ))
        }
        update(deltaMs: 0, parallaxX: 0, parallaxY: 0)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) { fatalError("nur aus Code") }

    /// Relativ zur Kulissenebene (`ZLayer.backdrop`).
    private enum Depth {
        static let gradient: CGFloat = 0
        static let aurora: CGFloat = 0.2
        static let atmosphere: CGFloat = 0.3
        static let planet: CGFloat = 0.4
        static let motes: CGFloat = 0.6
    }

    /// - Parameters:
    ///   - parallaxX/Y: Auslenkung der Figur aus der Bildmitte (Szenenpunkte);
    ///     nahe Staubteilchen wandern gegenlaeufig, ferne kaum.
    func update(deltaMs: Double, parallaxX: Double, parallaxY: Double) {
        elapsedMs += deltaMs
        let dtSec = deltaMs / 1000
        for (index, aurora) in auroras.enumerated() {
            let t = elapsedMs / aurora.period * 2 * .pi
            aurora.sprite.position.x = aurora.baseX + BackdropStyle.auroraDriftAmplitude * sin(t + Double(index))
            aurora.sprite.alpha = BackdropStyle.auroraAlpha * (1 + BackdropStyle.auroraBreathAmplitude * sin(t * 2))
        }
        planet.setPhase(elapsedMs / 1000 * BackdropStyle.planetSpinPerSecond)

        let width = Double(size.width), height = Double(size.height)
        let twinkleT = elapsedMs / BackdropStyle.moteTwinklePeriodMs * 2 * .pi
        for index in motes.indices {
            var mote = motes[index]
            mote.y += mote.speed * dtSec
            if mote.y > height { mote.y -= height; mote.x = .random(in: 0...width) }
            let sway = BackdropStyle.moteSwayAmplitude * sin(twinkleT * BackdropStyle.moteSwayRate + mote.phase)
            let shift = BackdropStyle.moteParallax * mote.depth
            mote.sprite.position = CGPoint(x: mote.x + sway - parallaxX * shift, y: mote.y - parallaxY * shift)
            let floor = BackdropStyle.moteTwinkleFloor
            mote.sprite.alpha = mote.baseAlpha * (floor + (1 - floor) * sin(twinkleT + mote.phase))
            motes[index] = mote
        }
    }
}
