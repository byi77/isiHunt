import IsiHuntCore
import SpriteKit

/// Die lebende Kulisse hinter dem SwiftUI-Hauptmenue: dieselbe Tiefsee wie in
/// der Runde, davor gross der Planet der gewaehlten Welt und das 3D-Schiff des
/// Spielers.
///
/// Warum SpriteKit hinter SwiftUI statt einer gemalten Grafik: Kulisse,
/// Planetenshader und Schiff sind dieselben Bausteine wie in der Runde. Das
/// Menue zeigt damit genau das, was der Spieler gleich fliegt - und eine
/// Aenderung an Stil D wirkt an beiden Stellen zugleich.
///
/// Wo der Planet steht, bestimmt SwiftUI: Die View meldet den freien Bereich
/// (`layoutHero`), die Szene rechnet ihn in Szenenkoordinaten um.
final class MenuScene: SKScene {
    /// Szenengroesse: Spielbreite wie in der Runde (Staub, Schiff und Schein
    /// sind in Spielpixeln abgestimmt), Hoehe exakt nach dem Seitenverhaeltnis
    /// der View - anders als `GameSpace` ohne Mindesthoehe, damit die
    /// Umrechnung aus SwiftUI-Punkten ein einziger Faktor bleibt.
    private let sceneWidth: Double
    private let sceneHeight: Double
    /// Szenenpunkte je Punkt der SwiftUI-View.
    private let viewToScene: Double
    private var world: WorldStyle
    private var look: ShipLook

    private var layer: WorldLayer
    /// Freier Bereich fuer Planet und Schiff in Szenenkoordinaten (y nach oben).
    private var heroCenter: CGPoint
    private var heroSide: Double
    /// Unterseiten mit Listen blenden Planet und Schiff aus (`setHeroVisible`).
    private var heroVisible = true

    /// Spurpartikel leben hier; der Knoten wandert nach unten, damit die Spur
    /// wie hinter einem fliegenden Schiff zurueckbleibt, obwohl es am Platz
    /// steht.
    private let stream = SKNode()
    private var clock = FrameClock()
    private var elapsedMs = 0.0

    init(viewSize: CGSize, world: WorldStyle, look: ShipLook) {
        sceneWidth = GameConfig.gameWidth
        viewToScene = viewSize.width > 0 ? sceneWidth / Double(viewSize.width) : 1
        sceneHeight = Double(viewSize.height) * viewToScene
        let sceneSize = CGSize(width: sceneWidth, height: sceneHeight)
        self.world = world
        self.look = look
        heroCenter = CGPoint(x: sceneWidth / 2, y: sceneHeight / 2)
        heroSide = sceneWidth * MenuSceneStyle.planetMaxWidthFraction
        layer = WorldLayer(size: sceneSize, world: world, look: look)
        super.init(size: sceneSize)
        scaleMode = .aspectFill
        backgroundColor = UIColor(hex: world.deep.bottom)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) { fatalError("nur aus Code") }

    private enum Depth {
        static let world: CGFloat = 0
        static let stream: CGFloat = 4
        static let vignette: CGFloat = 20
    }

    override func didMove(to view: SKView) {
        // SwiftUI praesentiert dieselbe Szene erneut, wenn die Kulisse nach
        // einem Bildschirmwechsel (Duell-Rematch) eine neue SKView bekommt.
        // Ein zweites addChild desselben Knotens wirft eine NSException.
        guard stream.parent == nil else { return }
        addChild(stream)
        stream.zPosition = Depth.stream
        let vignette = SKSpriteNode(texture: Textures.vignette)
        vignette.size = size
        vignette.position = CGPoint(x: size.width / 2, y: size.height / 2)
        vignette.color = .black
        vignette.colorBlendFactor = 1
        vignette.alpha = MenuSceneStyle.vignetteAlpha
        vignette.zPosition = Depth.vignette
        addChild(vignette)
        attach(layer)
        place(layer)
    }

    // MARK: Von SwiftUI

    /// - Parameter frame: freier Bereich in Punkten der View (y nach unten).
    /// - Parameter animated: Wechselt die Flaeche merklich (Menue -> Shop),
    ///   blendet der Planet am neuen Ort ein, statt dorthin zu springen.
    func layoutHero(frame: CGRect, animated: Bool) {
        guard frame.width > 0, frame.height > 0 else { return }
        let center = CGPoint(
            x: Double(frame.midX) * viewToScene,
            y: sceneHeight - Double(frame.midY) * viewToScene
        )
        let side = Double(min(frame.width, frame.height)) * viewToScene
        let moved = hypot(center.x - heroCenter.x, center.y - heroCenter.y) > MenuSceneStyle.heroRelayoutThreshold
            || abs(side - heroSide) > MenuSceneStyle.heroRelayoutThreshold
        heroCenter = center
        heroSide = side
        place(layer)
        if animated, moved, heroVisible {
            layer.fadeHero(in: true, from: 0, duration: MenuSceneStyle.heroFadeSec)
        }
    }

    /// Tauscht nur das Schiff - die Welt bleibt stehen (Anprobe im Shop).
    func setLook(_ newLook: ShipLook) {
        guard newLook != look else { return }
        look = newLook
        layer.ship.apply(look: newLook)
    }

    func setHeroVisible(_ visible: Bool) {
        guard visible != heroVisible else { return }
        heroVisible = visible
        layer.fadeHero(in: visible, from: nil, duration: MenuSceneStyle.heroFadeSec)
    }

    /// Weltwechsel: neue Ebene einblenden, alte ausblenden.
    func show(world newWorld: WorldStyle, look newLook: ShipLook) {
        world = newWorld
        look = newLook
        let old = layer
        let fresh = WorldLayer(size: size, world: newWorld, look: newLook)
        layer = fresh
        attach(fresh)
        place(fresh)
        if !heroVisible { fresh.fadeHero(in: false, from: nil, duration: 0) }
        fresh.alpha = 0
        fresh.hero.setScale(MenuSceneStyle.worldPlanetStartScale)
        let fade = MenuSceneStyle.worldFadeSec
        fresh.run(.fadeIn(withDuration: fade))
        let grow = SKAction.scale(to: 1, duration: fade)
        grow.timingMode = .easeOut
        fresh.hero.run(grow)
        old.run(.sequence([.fadeOut(withDuration: fade), .removeFromParent()]))
        backgroundColor = UIColor(hex: newWorld.deep.bottom)
    }

    private func attach(_ layer: WorldLayer) {
        layer.zPosition = Depth.world
        layer.ship.setTrailTarget(stream)
        addChild(layer)
    }

    private func place(_ layer: WorldLayer) {
        let diameter = min(
            heroSide * MenuSceneStyle.planetFillFraction,
            sceneWidth * MenuSceneStyle.planetMaxWidthFraction
        )
        layer.layout(center: heroCenter, diameter: diameter)
    }

    // MARK: Frame

    override func update(_ currentTime: TimeInterval) {
        guard let frame = clock.tick(currentTime) else { return }
        let deltaMs = frame.smoothed
        elapsedMs += deltaMs
        stream.position.y -= MenuSceneStyle.shipCruiseSpeed * MenuSceneStyle.trailDriftFactor * deltaMs / 1000
        for case let child as WorldLayer in children {
            child.update(deltaMs: deltaMs, elapsedMs: elapsedMs)
        }
    }
}

/// Alles, was zu einer Welt gehoert - so laesst sich beim Wechsel die ganze
/// Ebene ueberblenden statt jedes Teil einzeln.
private final class WorldLayer: SKNode {
    let backdrop: DeepSeaBackdrop
    /// Planet, Schein und Ring - waechst beim Weltwechsel ein.
    let hero = SKNode()
    let ship: ShipNode
    private let planet: PlanetSprite
    private let atmosphere = SKSpriteNode(texture: Textures.glow)
    private let halo = SKSpriteNode(texture: Textures.glow)
    private let orbit = SKNode()
    private let orbitSquash = SKNode()
    private var orbitHalves: [SKSpriteNode] = []
    private var diameter = 0.0
    private var shipBase = CGPoint.zero

    private enum Depth {
        static let backdrop: CGFloat = 0
        static let halo: CGFloat = 1
        static let atmosphere: CGFloat = 1.2
        static let ringBack: CGFloat = 1.4
        static let planet: CGFloat = 1.6
        static let ringFront: CGFloat = 1.8
        static let ship: CGFloat = 6
    }

    init(size: CGSize, world: WorldStyle, look: ShipLook) {
        backdrop = DeepSeaBackdrop(size: size, palette: world.deep, showsPlanet: false)
        planet = PlanetSprite(
            image: world.deep.planet, grade: .none, discDiameter: 1,
            rim: world.deep.auroraA, rimStrength: PlanetShading.rimStrength
        )
        ship = ShipNode(look: look, renderOversample: MenuSceneStyle.shipRenderOversample)
        super.init()

        backdrop.zPosition = Depth.backdrop
        addChild(backdrop)

        for (sprite, alpha, depth) in [
            (halo, MenuSceneStyle.haloAlpha, Depth.halo),
            (atmosphere, MenuSceneStyle.atmosphereAlpha, Depth.atmosphere),
        ] {
            sprite.color = UIColor(hex: world.deep.auroraA)
            sprite.colorBlendFactor = 1
            sprite.blendMode = .add
            sprite.alpha = alpha
            sprite.zPosition = depth
            hero.addChild(sprite)
        }

        planet.alpha = MenuSceneStyle.planetAlpha
        planet.zPosition = Depth.planet
        hero.addChild(planet)

        orbit.zRotation = MenuSceneStyle.orbitTiltRad
        orbitSquash.yScale = MenuSceneStyle.orbitSquash
        for (texture, anchorY, depth) in [
            (Textures.ringBackHalf, 0.0, Depth.ringBack), (Textures.ringFrontHalf, 1.0, Depth.ringFront),
        ] {
            let half = SKSpriteNode(texture: texture)
            half.anchorPoint = CGPoint(x: 0.5, y: anchorY)
            half.color = UIColor(hex: world.deep.auroraB)
            half.colorBlendFactor = 1
            half.blendMode = .add
            half.alpha = MenuSceneStyle.orbitAlpha
            half.zPosition = depth
            orbitSquash.addChild(half)
            orbitHalves.append(half)
        }
        orbit.addChild(orbitSquash)
        hero.addChild(orbit)
        addChild(hero)

        ship.setScale(MenuSceneStyle.shipScale)
        ship.zPosition = Depth.ship
        addChild(ship)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) { fatalError("nur aus Code") }

    func layout(center: CGPoint, diameter: Double) {
        self.diameter = diameter
        hero.position = center
        planet.size = CGSize(width: diameter, height: diameter)
        let atmosphereSide = diameter * MenuSceneStyle.atmosphereScale
        atmosphere.size = CGSize(width: atmosphereSide, height: atmosphereSide)
        let haloSide = diameter * MenuSceneStyle.haloScale
        halo.size = CGSize(width: haloSide, height: haloSide)
        let orbitDiameter = diameter * MenuSceneStyle.orbitScale
        for half in orbitHalves {
            half.size = CGSize(width: orbitDiameter, height: orbitDiameter / 2)
        }
        // Spielkoordinaten zeigen nach unten, die Szene nach oben.
        shipBase = CGPoint(x: center.x, y: center.y - diameter * MenuSceneStyle.shipOffsetY)
        ship.position = shipBase
    }

    /// Planet und Schiff gemeinsam ein- oder ausblenden; die Kulisse bleibt.
    func fadeHero(in visible: Bool, from start: Double?, duration: Double) {
        for node in [hero, ship] {
            node.removeAction(forKey: Self.fadeKey)
            if let start { node.alpha = start }
            if duration <= 0 {
                node.alpha = visible ? 1 : 0
            } else {
                node.run(.fadeAlpha(to: visible ? 1 : 0, duration: duration), withKey: Self.fadeKey)
            }
        }
    }

    private static let fadeKey = "heroFade"

    func update(deltaMs: Double, elapsedMs: Double) {
        backdrop.update(deltaMs: deltaMs, parallaxX: 0, parallaxY: 0)
        planet.setPhase(elapsedMs / 1000 * MenuSceneStyle.planetSpinPerSecond)

        let weave = elapsedMs / MenuSceneStyle.shipWeavePeriodMs * 2 * .pi
        let bob = elapsedMs / MenuSceneStyle.shipBobPeriodMs * 2 * .pi
        ship.position = CGPoint(
            x: shipBase.x - cos(weave) * MenuSceneStyle.shipSwayDistance,
            y: shipBase.y + sin(bob) * MenuSceneStyle.shipBobDistance
        )
        // Spielkoordinaten: negatives y heisst vorwaerts (nach oben).
        ship.update(
            dtSec: deltaMs / 1000,
            velocityX: sin(weave) * MenuSceneStyle.shipWeaveSpeed,
            velocityY: -MenuSceneStyle.shipCruiseSpeed,
            series: 0
        )
    }
}
