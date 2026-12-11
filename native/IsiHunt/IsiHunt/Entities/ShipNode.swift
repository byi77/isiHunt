import IsiHuntCore
import ModelIO
import SceneKit
import SceneKit.ModelIO
import SpriteKit

/// Wie das Schiff eines Spielstands aussieht - aus Shop-Auswahl und Welt.
struct ShipLook: Equatable {
    /// Nummer des CC0-Modells `ship1...ship9.obj`.
    let model: Int
    let hullTint: UInt32
    let glow: UInt32

    /// Die Formen `cc0-3d-ship-N` tragen ihr Modell im Shop (`threeDAssetId`).
    /// Alle anderen Formen sind in der Web-Version 2D-Zeichnungen; sie fliegen
    /// hier mit dem ersten Modell, bis die Formen nativ nachgebaut sind.
    static func of(save: SaveData, worldStyle: WorldStyle) -> ShipLook {
        let shape = Shop.shape(save.shipShape)
        let prefix = modelPrefix
        var model = ShipStyle.fallbackModel
        if let asset = shape.threeDAssetId, asset.hasPrefix(prefix),
           let number = Int(asset.dropFirst(prefix.count)), (1...ShipStyle.modelCount).contains(number) {
            model = number
        }
        // Rumpf nach `shipHullTint`, nicht nach der Weltfarbe: Ein tuerkis
        // eingefaerbtes Modell verschwamm vor dem tuerkisen Polarlicht zu einer
        // flachen Silhouette. Die Weltfarbe traegt der Schein darunter.
        let tint = Shop.shipHullTint(shipColor: save.shipColor, ownedShipColors: save.ownedShipColors)
        return ShipLook(model: model, hullTint: tint, glow: worldStyle.deep.auroraA)
    }

    /// Duell: Grundform, ungefaerbt, Schein in der Weltfarbe - wie
    /// `versteckeKosmetik` in GameScene.ts.
    static func neutral(worldStyle: WorldStyle) -> ShipLook {
        ShipLook(model: ShipStyle.fallbackModel, hullTint: ShipStyle.neutralHullTint, glow: worldStyle.deep.auroraA)
    }

    /// Anprobe im Shop: Form und Farbe ohne Besitzpruefung - man soll auch
    /// sehen koennen, was man noch nicht hat.
    static func preview(shapeId: String, colorId: String, worldStyle: WorldStyle) -> ShipLook {
        var trial = SaveData()
        trial.shipShape = shapeId
        trial.shipColor = colorId
        trial.ownedShipColors = [colorId]
        return of(save: trial, worldStyle: worldStyle)
    }

    /// Ob die Form ein eigenes 3D-Modell traegt. Die uebrigen Formen sind im
    /// Web 2D-Zeichnungen und fliegen hier vorerst mit dem Ersatzmodell.
    static func hasOwnModel(shapeId: String) -> Bool {
        Shop.shape(shapeId).threeDAssetId?.hasPrefix(modelPrefix) ?? false
    }

    /// Name der Form, deren Modell als Ersatz fliegt.
    static var fallbackShapeName: String {
        let asset = "\(modelPrefix)\(ShipStyle.fallbackModel)"
        return (Shop.shapes.first { $0.threeDAssetId == asset } ?? Shop.shape(Shop.defaultShipShape)).name
    }

    private static let modelPrefix = "cc0-3d-ship-"
}

/// Das Schiff als echtes 3D-Modell in SpriteKit (`SK3DNode`), dazu Leuchten,
/// Triebwerksflamme und Lichtspur.
///
/// Warum 3D statt Vorschaubild: Erst Rollen und Nicken lassen die Steuerung
/// spueren, was die Regeln rechnen (Traegheit, Serien-Beweglichkeit). Der Kurs
/// dreht das Modell in der 3D-Szene, nicht das Bild in SpriteKit - so bleibt
/// das Licht fest, und die Schattenseite zeigt, wohin das Schiff kippt.
final class ShipNode: SKNode {
    private let glow = SKSpriteNode(texture: Textures.glow)
    /// Dreht mit dem Kurs: Flamme und Spurquelle sitzen am Heck.
    private let mount = SKNode()
    private let flame = SKSpriteNode(texture: Textures.flameFrames.first)
    private let trail = SKEmitterNode()
    private let view3D: SK3DNode
    private let yawNode = SCNNode()
    private let attitudeNode = SCNNode()

    private var heading = 0.0
    private var bank = 0.0
    private var pitch = 0.0
    private var flameMs = 0.0
    private var flameFrame = 0
    private var trailTier: SeriesTrailTier?
    private var trailInitialized = false

    /// - Parameter renderOversample: Das Menue zeigt das Schiff vergroessert
    ///   und braucht dafuer mehr Renderaufloesung als die Runde.
    init(look: ShipLook, renderOversample: Double = ShipStyle.renderOversample) {
        // Die SK3DNode rendert ihren Viewport in Punkten der Szene. Die Szene
        // ist auf dem Handy kleiner als der Bildschirm in Pixeln (720 Spielpixel
        // auf ~1200 Geraetepixel) - in 1:1 gerendert wurde das Schiff
        // hochgezogen und weich. Deshalb groesser rendern und herunterskalieren.
        let side = ShipStyle.viewSize * renderOversample
        view3D = SK3DNode(viewportSize: CGSize(width: side, height: side))
        super.init()

        glow.size = CGSize(width: ShipStyle.glowDiameter, height: ShipStyle.glowDiameter)
        glow.color = UIColor(hex: look.glow)
        glow.colorBlendFactor = 1
        glow.alpha = ShipStyle.glowAlpha
        glow.blendMode = .add
        glow.zPosition = Depth.glow
        addChild(glow)

        // Die Bilder zeigen die Flammenspitze nach oben; um 180 Grad gedreht
        // zeigt sie vom Heck weg. Der Anker liegt am Flammenfuss.
        flame.anchorPoint = CGPoint(x: 0.5, y: 0.1)
        flame.zRotation = .pi
        flame.size = CGSize(width: ShipStyle.flameWidth, height: ShipStyle.flameLength)
        flame.position = CGPoint(x: 0, y: -ShipStyle.flameOffset)
        flame.color = UIColor(hex: ShipStyle.flameColor)
        flame.colorBlendFactor = 1
        flame.blendMode = .add
        flame.alpha = ShipStyle.flameAlpha
        flame.zPosition = Depth.flame
        mount.addChild(flame)

        configureTrail()
        trail.position = CGPoint(x: 0, y: -ShipStyle.flameOffset)
        mount.addChild(trail)
        addChild(mount)

        view3D.scnScene = Self.makeScene(look: look, yawNode: yawNode, attitudeNode: attitudeNode)
        view3D.pointOfView = view3D.scnScene?.rootNode.childNode(withName: Self.cameraName, recursively: false)
        view3D.autoenablesDefaultLighting = false
        view3D.isPlaying = true
        view3D.zPosition = Depth.hull
        view3D.setScale(1 / renderOversample)
        addChild(view3D)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) { fatalError("nur aus Code") }

    /// Tauscht Rumpf und Farben im laufenden Knoten. Warum nicht einfach ein
    /// neuer `ShipNode`: Jede `SK3DNode` richtet beim ersten Bild ihren
    /// eigenen SceneKit-Renderer ein - im Shop hing dadurch jedes Antippen
    /// einer Anprobe spuerbar.
    func apply(look: ShipLook) {
        glow.color = UIColor(hex: look.glow)
        view3D.scnScene?.rootNode.childNode(withName: Self.rimLightName, recursively: false)?
            .light?.color = UIColor(hex: look.glow)
        for child in attitudeNode.childNodes { child.removeFromParentNode() }
        if let hull = ShipModels.hull(look.model, tint: look.hullTint) {
            attitudeNode.addChildNode(hull)
        }
    }

    /// Reihenfolge innerhalb der Figur (`ignoresSiblingOrder`).
    private enum Depth {
        static let glow: CGFloat = -0.4
        static let flame: CGFloat = -0.2
        static let hull: CGFloat = 0.2
        /// Spurpartikel leben in der Welt-Node, unter den Relikten.
        static let trail: CGFloat = ZLayer.obstacle - 0.5
    }

    /// Partikel bleiben in der Welt liegen, statt mit dem Schiff zu wandern -
    /// erst dann ist es eine Spur.
    func setTrailTarget(_ target: SKNode) {
        trail.targetNode = target
    }

    private func configureTrail() {
        trail.particleTexture = Textures.glow
        trail.particleBirthRate = 0
        trail.particleSize = CGSize(width: ShipStyle.trailParticleSize, height: ShipStyle.trailParticleSize)
        trail.particleColorBlendFactor = 1
        trail.particleBlendMode = .add
        trail.particleZPosition = Depth.trail
        trail.emissionAngleRange = 2 * .pi
        trail.particleSpeed = 0
        let spread = ShipStyle.trailParticleSize * ShipStyle.trailSpreadFraction
        trail.particlePositionRange = CGVector(dx: spread, dy: spread)
        applyTrailTier(nil)
    }

    /// Serienstufe faerbt und verlaengert die Spur (`SERIES_TRAIL_TIERS`).
    private func applyTrailTier(_ tier: SeriesTrailTier?) {
        let lifetime = (tier?.lifespanMs ?? ShipStyle.trailBaseLifespanMs) / 1000
        let alpha = tier?.alpha ?? ShipStyle.trailBaseAlpha
        let scale = tier?.scale ?? 1
        trail.particleLifetime = lifetime
        trail.particleAlpha = alpha
        trail.particleAlphaSpeed = -alpha / lifetime
        trail.particleScale = scale
        trail.particleScaleSpeed = -scale / lifetime
        trail.particleColor = UIColor(hex: tier?.color ?? ShipStyle.trailBaseColor)
    }

    /// Je Frame: Kurs, Rollen, Nicken, Flamme und Spur - alles am Delta.
    func update(dtSec: Double, velocityX: Double, velocityY: Double, series: Int) {
        // Spielkoordinaten haben y nach unten, der Bildschirm hier nach oben.
        let vx = velocityX
        let vy = -velocityY
        let speed = hypot(vx, vy)
        if speed > ShipStyle.headingMinSpeed {
            let target = atan2(-vx, vy)
            var diff = target - heading
            diff = atan2(sin(diff), cos(diff))
            heading += diff * (1 - exp(-ShipStyle.headingRate * dtSec))
        }
        let forwardX = -sin(heading), forwardY = cos(heading)
        let lateral = vx * forwardY - vy * forwardX
        let forward = vx * forwardX + vy * forwardY
        let base = GameConfig.playerBaseSpeed
        let targetBank = -PhaserMath.clamp(lateral / base * ShipStyle.bankPerLateral, -ShipStyle.bankMax, ShipStyle.bankMax)
        let targetPitch = -max(0, forward) / base * ShipStyle.pitchPerForward
        let attitudeBlend = 1 - exp(-ShipStyle.attitudeRate * dtSec)
        bank += (targetBank - bank) * attitudeBlend
        pitch += (targetPitch - pitch) * attitudeBlend

        yawNode.eulerAngles = SCNVector3(0, Float(heading), 0)
        attitudeNode.eulerAngles = SCNVector3(Float(pitch), 0, Float(bank))
        mount.zRotation = heading

        // Flamme: Bildfolge am Delta, Laenge mit dem Vorwaertstempo.
        flameMs += dtSec * 1000
        if flameMs >= ShipStyle.flameFrameMs, !Textures.flameFrames.isEmpty {
            flameMs = flameMs.truncatingRemainder(dividingBy: ShipStyle.flameFrameMs)
            flameFrame = (flameFrame + 1) % Textures.flameFrames.count
            flame.texture = Textures.flameFrames[flameFrame]
        }
        let thrust = PhaserMath.clamp(speed / base, 0, 1)
        flame.yScale = ShipStyle.flameIdleScale + (1 - ShipStyle.flameIdleScale) * thrust

        let tier = ScoreRules.trailTierForSeries(series)
        if tier != trailTier || !trailInitialized {
            trailTier = tier
            trailInitialized = true
            applyTrailTier(tier)
        }
        let frequency = tier?.frequencyMs ?? ShipStyle.trailBaseFrequencyMs
        trail.particleBirthRate = speed > ShipStyle.trailMinSpeed ? 1000 / frequency : 0
    }

    // MARK: 3D-Szene

    private static let cameraName = "camera"
    private static let rimLightName = "rimLight"

    private static func makeScene(look: ShipLook, yawNode: SCNNode, attitudeNode: SCNNode) -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = UIColor.clear

        let camera = SCNCamera()
        camera.usesOrthographicProjection = true
        camera.orthographicScale = ShipStyle.orthographicScale
        camera.zNear = ShipStyle.cameraNear
        camera.zFar = ShipStyle.cameraHeight * 2
        let cameraNode = SCNNode()
        cameraNode.name = cameraName
        cameraNode.camera = camera
        // Senkrecht von oben; der Bildschirm-"oben" ist damit -Z, die Nase
        // der Modelle.
        cameraNode.position = SCNVector3(0, Float(ShipStyle.cameraHeight), 0)
        cameraNode.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
        scene.rootNode.addChildNode(cameraNode)

        // Drei Lichter wie im Studio: Fuehrungslicht links oben (dieselbe Seite
        // wie das Licht der Planeten, PlanetShading), ein schwaches kuehles
        // Fuelllicht von rechts unten und ein flaches Randlicht in Weltfarbe -
        // es zeichnet die Kanten nach, ohne den Rumpf einzufaerben.
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = CGFloat(ShipStyle.ambientLevel * ShipStyle.lightIntensityUnit)
        scene.rootNode.addChildNode(ambient)
        scene.rootNode.addChildNode(directional(at: ShipStyle.keyLightPosition, level: ShipStyle.keyLightLevel,
                                                color: UIColor(hex: ShipStyle.keyLightColor)))
        scene.rootNode.addChildNode(directional(at: ShipStyle.fillLightPosition, level: ShipStyle.fillLightLevel,
                                                color: UIColor(hex: ShipStyle.fillLightColor)))
        let rim = directional(at: ShipStyle.rimLightPosition, level: ShipStyle.rimLightLevel,
                              color: UIColor(hex: look.glow))
        rim.name = rimLightName
        scene.rootNode.addChildNode(rim)

        scene.rootNode.addChildNode(yawNode)
        yawNode.addChildNode(attitudeNode)
        if let hull = ShipModels.hull(look.model, tint: look.hullTint) {
            attitudeNode.addChildNode(hull)
        }
        return scene
    }

    /// Richtungslicht, das von `position` auf den Ursprung zeigt. Kamera-
    /// Koordinaten: x rechts, y zur Kamera, -z Bildschirm-oben.
    private static func directional(at position: [Double], level: Double, color: UIColor) -> SCNNode {
        let node = SCNNode()
        node.light = SCNLight()
        node.light?.type = .directional
        node.light?.color = color
        node.light?.intensity = CGFloat(level * ShipStyle.lightIntensityUnit)
        node.position = SCNVector3(Float(position[0]), Float(position[1]), Float(position[2]))
        node.look(at: SCNVector3(0, 0, 0))
        return node
    }
}

/// Laedt die OBJ-Modelle einmal und gibt Kopien heraus.
enum ShipModels {
    private static let targetLength = Float(ShipStyle.modelLength)
    @MainActor private static var cache: [Int: SCNNode] = [:]

    @MainActor
    static func hull(_ model: Int, tint: UInt32) -> SCNNode? {
        guard let template = template(model) else { return nil }
        // `clone()` teilt Geometrie; die Materialien werden pro Schiff kopiert,
        // damit die Lackfarbe nicht ins zwischengespeicherte Vorbild faerbt.
        let copy = template.clone()
        let tintColor = UIColor(hex: tint)
        copy.enumerateHierarchy { node, _ in
            guard let geometry = node.geometry?.copy() as? SCNGeometry else { return }
            geometry.materials = geometry.materials.map { source in
                // Lackfarbe aus der MTL-Datei (Kd), nur leicht in Richtung der
                // Shop-Farbe gezogen - Weiss laesst das Metallgrau stehen.
                let base = (source.diffuse.contents as? UIColor) ?? UIColor(white: ShipStyle.hullGrey, alpha: 1)
                let material = SCNMaterial()
                material.lightingModel = .blinn
                material.diffuse.contents = mix(base, multiply(base, tintColor), ShipStyle.hullTintMix)
                // MTL `Ka 1.0` hiesse: Umgebungslicht trifft voll - das macht
                // den Rumpf flach. Der Umgebungsanteil folgt dem Lack.
                material.locksAmbientWithDiffuse = true
                material.specular.contents = UIColor(white: ShipStyle.hullSpecular, alpha: 1)
                material.shininess = ShipStyle.hullShininess
                material.emission.contents = UIColor.black
                return material
            }
            node.geometry = geometry
        }
        return copy
    }

    @MainActor
    private static func template(_ model: Int) -> SCNNode? {
        if let cached = cache[model] { return cached }
        guard let url = Bundle.main.url(forResource: "ship\(model)", withExtension: "obj") else { return nil }
        let asset = MDLAsset(url: url)
        // Die OBJ-Dateien bringen Flaechennormalen mit (`f v//n`). Fehlten sie,
        // saehe alles gleich hell aus - dann hier nachrechnen.
        for case let mesh as MDLMesh in (0..<asset.count).map({ asset.object(at: $0) })
        where mesh.vertexAttributeData(forAttributeNamed: MDLVertexAttributeNormal) == nil {
            mesh.addNormals(withAttributeNamed: MDLVertexAttributeNormal, creaseThreshold: Float(ShipStyle.normalCreaseThreshold))
        }
        let scene = SCNScene(mdlAsset: asset)
        let container = SCNNode()
        for child in scene.rootNode.childNodes {
            container.addChildNode(child)
        }
        let (minV, maxV) = container.boundingBox
        let center = SCNVector3((minV.x + maxV.x) / 2, (minV.y + maxV.y) / 2, (minV.z + maxV.z) / 2)
        let length = max(maxV.x - minV.x, maxV.z - minV.z)
        let scale = length > 0 ? targetLength / length : 1
        let wrapper = SCNNode()
        container.position = SCNVector3(-center.x, -center.y, -center.z)
        wrapper.addChildNode(container)
        wrapper.scale = SCNVector3(scale, scale, scale)
        cache[model] = wrapper
        return wrapper
    }

    private static func multiply(_ a: UIColor, _ b: UIColor) -> UIColor {
        var ar: CGFloat = 0, ag: CGFloat = 0, ab: CGFloat = 0, aa: CGFloat = 0
        var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
        a.getRed(&ar, green: &ag, blue: &ab, alpha: &aa)
        b.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        return UIColor(red: ar * br, green: ag * bg, blue: ab * bb, alpha: 1)
    }

    private static func mix(_ a: UIColor, _ b: UIColor, _ t: Double) -> UIColor {
        var ar: CGFloat = 0, ag: CGFloat = 0, ab: CGFloat = 0, aa: CGFloat = 0
        var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
        a.getRed(&ar, green: &ag, blue: &ab, alpha: &aa)
        b.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        let k = CGFloat(t)
        return UIColor(red: ar + (br - ar) * k, green: ag + (bg - ag) * k, blue: ab + (bb - ab) * k, alpha: 1)
    }
}
