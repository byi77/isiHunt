import SpriteKit
import UIKit

enum Palette {
    static let backdrop = UIColor(hex: 0x0b1020)
    static let ink = UIColor(white: 0.95, alpha: 1)
    static let inkDim = UIColor(white: 0.7, alpha: 1)
    static let player = UIColor(hex: 0x6fc2ff)
    static let warning = UIColor(hex: 0xff5a5a)
}

/// Weisse Texturen, einmal erzeugt und per Farbe getintet - dasselbe Prinzip
/// wie in der Web-Version, damit die Seltenheitsfarben allein entscheiden.
enum Textures {
    static let core = disc(size: 128, softness: 0.18)
    static let glow = disc(size: 128, softness: 1.0)

    private static func disc(size: CGFloat, softness: CGFloat) -> SKTexture {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        let image = renderer.image { ctx in
            let colors = [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0).cgColor] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [1 - softness, 1])!
            let center = CGPoint(x: size / 2, y: size / 2)
            ctx.cgContext.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: size / 2, options: [])
        }
        return SKTexture(image: image)
    }
}

private final class Relic {
    let node = SKNode()
    let arc = SKShapeNode()
    let rarityIndex: Int
    var velocity: CGVector
    var ageMs: Double = 0
    var collecting = false
    var rarity: Rarity { Rarities.all[rarityIndex] }

    init(rarityIndex: Int, position: CGPoint) {
        self.rarityIndex = rarityIndex
        let rarity = Rarities.all[rarityIndex]
        let angle = CGFloat.random(in: 0..<(2 * .pi))
        velocity = CGVector(dx: cos(angle) * rarity.drift, dy: sin(angle) * rarity.drift)
        node.position = position

        let glow = SKSpriteNode(texture: Textures.glow)
        glow.size = CGSize(width: rarity.radius * 3.4, height: rarity.radius * 3.4)
        glow.color = rarity.color
        glow.colorBlendFactor = 1
        glow.alpha = 0.55
        glow.blendMode = .add
        node.addChild(glow)

        let core = SKSpriteNode(texture: Textures.core)
        core.size = CGSize(width: rarity.radius * 2, height: rarity.radius * 2)
        core.color = rarity.color
        core.colorBlendFactor = 1
        node.addChild(core)

        arc.strokeColor = rarity.color
        arc.lineCap = .round
        node.addChild(arc)
    }
}

private struct PendingSpawn {
    let position: CGPoint
    let rarityIndex: Int
    var delayMs: Double
    let marker: SKNode
}

final class GameScene: SKScene {
    private enum Phase { case ready, countdown, running, over }

    private var phase = Phase.ready
    private var field = CGRect.zero

    private let player = SKNode()
    private var playerVelocity = CGVector.zero
    private var speedFactor: CGFloat = 1
    private var accelResponse = Config.playerAccelResponse
    private var touchTarget: CGPoint?
    private var activeTouches = Set<UITouch>()

    private var relics: [Relic] = []
    private var pending: [PendingSpawn] = []
    private var spawnTimerMs: Double = 0
    private var remainingMs = Config.runDurationMs
    private var countdownMs: Double = 0
    private var overSinceMs: Double = 0
    private var score = ScoreModel()

    private let scoreLabel = SKLabelNode(fontNamed: "AvenirNext-Bold")
    private let seriesLabel = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
    private let timerLabel = SKLabelNode(fontNamed: "AvenirNext-Bold")
    private let centerLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
    private let resultLabel = SKLabelNode(fontNamed: "AvenirNext-DemiBold")

    private let lightHaptic = UIImpactFeedbackGenerator(style: .light)
    private let strongHaptic = UIImpactFeedbackGenerator(style: .medium)

    private var lastUpdate: TimeInterval?
    private var frameDurationsMs: [Double] = []

    // MARK: Aufbau

    override func didMove(to view: SKView) {
        backgroundColor = Palette.backdrop
        view.isMultipleTouchEnabled = true
        // SpriteKit-Koordinaten wachsen nach oben: der HUD-Rand liegt deshalb oben = maxY.
        field = CGRect(
            x: Config.paddingSide,
            y: Config.paddingBottom,
            width: size.width - 2 * Config.paddingSide,
            height: size.height - Config.paddingTop - Config.paddingBottom)
        addStars()
        addPlayer()
        addHud()
        showReady()
    }

    private func addStars() {
        for _ in 0..<Config.backgroundStarCount {
            let star = SKSpriteNode(texture: Textures.core)
            let diameter = CGFloat.random(in: 2...5)
            star.size = CGSize(width: diameter, height: diameter)
            star.alpha = CGFloat.random(in: 0.25...0.8)
            star.position = CGPoint(x: .random(in: 0...size.width), y: .random(in: 0...size.height))
            star.zPosition = -10
            addChild(star)
        }
    }

    private func addPlayer() {
        let halo = SKShapeNode(circleOfRadius: Config.playerCollectRadius)
        halo.strokeColor = Palette.player.withAlphaComponent(0.35)
        halo.lineWidth = 2
        halo.fillColor = .clear
        player.addChild(halo)

        let glow = SKSpriteNode(texture: Textures.glow)
        glow.size = CGSize(width: Config.playerBodyRadius * 5, height: Config.playerBodyRadius * 5)
        glow.color = Palette.player
        glow.colorBlendFactor = 1
        glow.blendMode = .add
        player.addChild(glow)

        let body = SKSpriteNode(texture: Textures.core)
        body.size = CGSize(width: Config.playerBodyRadius * 2, height: Config.playerBodyRadius * 2)
        player.addChild(body)

        player.zPosition = 10
        addChild(player)
    }

    private func addHud() {
        let hudY = size.height - Config.paddingTop + 40
        scoreLabel.fontSize = 44
        scoreLabel.horizontalAlignmentMode = .left
        scoreLabel.position = CGPoint(x: Config.paddingSide, y: hudY)
        timerLabel.fontSize = 44
        timerLabel.horizontalAlignmentMode = .right
        timerLabel.position = CGPoint(x: size.width - Config.paddingSide, y: hudY)
        seriesLabel.fontSize = 30
        seriesLabel.fontColor = Palette.inkDim
        seriesLabel.position = CGPoint(x: size.width / 2, y: hudY)
        centerLabel.fontSize = 72
        centerLabel.position = CGPoint(x: size.width / 2, y: size.height / 2)
        resultLabel.fontSize = 34
        resultLabel.numberOfLines = 0
        resultLabel.verticalAlignmentMode = .center
        resultLabel.position = CGPoint(x: size.width / 2, y: size.height / 2)
        for label in [scoreLabel, timerLabel, seriesLabel, centerLabel, resultLabel] {
            label.zPosition = 100
            addChild(label)
        }
    }

    // MARK: Phasen

    private func showReady() {
        phase = .ready
        resultLabel.text = nil
        centerLabel.fontSize = 48
        centerLabel.text = "Tippen zum Starten"
        player.position = CGPoint(x: size.width / 2, y: field.midY)
        updateHud()
    }

    private func startCountdown() {
        relics.forEach { $0.node.removeFromParent() }
        pending.forEach { $0.marker.removeFromParent() }
        relics.removeAll()
        pending.removeAll()
        score = ScoreModel()
        remainingMs = Config.runDurationMs
        spawnTimerMs = 0
        playerVelocity = .zero
        speedFactor = 1
        accelResponse = Config.playerAccelResponse
        player.position = CGPoint(x: size.width / 2, y: field.midY)
        frameDurationsMs.removeAll(keepingCapacity: true)
        resultLabel.text = nil
        centerLabel.fontSize = 120
        countdownMs = 0
        phase = .countdown
        showCountdownStep(0)
        lightHaptic.prepare()
        strongHaptic.prepare()
    }

    private func showCountdownStep(_ step: Int) {
        centerLabel.text = step < Config.countdownSteps ? "\(Config.countdownSteps - step)" : "LOS GEHT'S!"
        centerLabel.fontSize = step < Config.countdownSteps ? 120 : 80
        centerLabel.alpha = 1
        centerLabel.setScale(Config.countdownPopScale)
        centerLabel.run(.scale(to: 1, duration: Config.countdownPopMs / 1000))
    }

    private func finishRun() {
        phase = .over
        overSinceMs = 0
        touchTarget = nil
        centerLabel.text = nil
        let stats = frameStats()
        resultLabel.text = """
            Punkte \(score.score)
            Beste Serie \(score.bestSeries) · verpasst \(score.missed)

            \(stats)

            Tippen fuer neue Runde
            """
    }

    /// Dieselben Kennzahlen wie PerformanceSystem.ts, damit beide Engines vergleichbar sind.
    private func frameStats() -> String {
        guard !frameDurationsMs.isEmpty else { return "keine Frames gemessen" }
        let sorted = frameDurationsMs.sorted()
        let p95 = sorted[min(sorted.count - 1, Int(Double(sorted.count) * 0.95))]
        let median = sorted[sorted.count / 2]
        let hitches = frameDurationsMs.filter { $0 > median * Config.hitchFactor }.count
        let avgFps = 1000 / (frameDurationsMs.reduce(0, +) / Double(frameDurationsMs.count))
        return String(
            format: "%.0f fps · P95 %.1f ms · Ruckler %.1f %%",
            avgFps, p95, Double(hitches) / Double(frameDurationsMs.count) * 100)
    }

    // MARK: Eingabe

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        switch phase {
        case .ready:
            startCountdown()
        case .over where overSinceMs >= Config.resultTapLockMs:
            startCountdown()
        default:
            break
        }
        activeTouches.formUnion(touches)
        touchTarget = touches.first?.location(in: self)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchTarget = touches.first?.location(in: self)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        activeTouches.subtract(touches)
        touchTarget = activeTouches.first?.location(in: self)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }

    // MARK: Frame

    override func update(_ currentTime: TimeInterval) {
        defer { lastUpdate = currentTime }
        guard let last = lastUpdate else { return }
        let rawDt = currentTime - last
        let dt = min(rawDt, Config.maxFrameDtSeconds)
        let dtMs = dt * 1000

        switch phase {
        case .ready:
            break
        case .countdown:
            let before = Int(countdownMs / Config.countdownStepMs)
            countdownMs += dtMs
            let after = Int(countdownMs / Config.countdownStepMs)
            if after != before {
                if after <= Config.countdownSteps { showCountdownStep(after) }
                if after == Config.countdownSteps { phase = .running }
            }
        case .running:
            frameDurationsMs.append(rawDt * 1000)
            if countdownMs < Double(Config.countdownSteps + 1) * Config.countdownStepMs {
                countdownMs += dtMs
                if countdownMs >= Double(Config.countdownSteps + 1) * Config.countdownStepMs {
                    centerLabel.run(.fadeOut(withDuration: 0.2))
                }
            }
            score.tick(dtMs: dtMs)
            updatePending(dtMs: dtMs)
            movePlayer(dt: CGFloat(dt))
            updateRelics(dtMs: dtMs)
            updateSpawning(dtMs: dtMs)
            remainingMs -= dtMs
            if remainingMs <= 0 {
                remainingMs = 0
                finishRun()
            }
        case .over:
            overSinceMs += dtMs
        }
        updateHud()
    }

    private func movePlayer(dt: CGFloat) {
        var direction = CGVector.zero
        if let target = touchTarget {
            let dx = target.x - player.position.x
            let dy = target.y - player.position.y
            let distance = hypot(dx, dy)
            if distance > Config.pointerDeadzone {
                // Gedrosselt kurz vor dem Finger: die Figur laeuft hin, klebt aber nicht.
                let throttle = min(max(distance / Config.pointerThrottleDistance, Config.pointerThrottleMin), 1)
                direction = CGVector(dx: dx / distance * throttle, dy: dy / distance * throttle)
            }
        }

        let agility = Config.agility.first { score.series >= $0.minSeries }
        let blend = CGFloat(1 - exp(-Double(dt) * 1000 * Config.agilityBlendRate / Config.agilityBlendMs))
        speedFactor += ((agility?.speed ?? 1) - speedFactor) * blend
        accelResponse += ((agility?.accel ?? Config.playerAccelResponse) - accelResponse) * blend

        let speed = Config.playerBaseSpeed * speedFactor
        let t = 1 - exp(-accelResponse * dt)
        playerVelocity.dx += (direction.dx * speed - playerVelocity.dx) * t
        playerVelocity.dy += (direction.dy * speed - playerVelocity.dy) * t
        player.position = CGPoint(
            x: min(max(player.position.x + playerVelocity.dx * dt, field.minX), field.maxX),
            y: min(max(player.position.y + playerVelocity.dy * dt, field.minY), field.maxY))
    }

    private func updateRelics(dtMs: Double) {
        let dt = CGFloat(dtMs / 1000)
        var index = 0
        while index < relics.count {
            let relic = relics[index]
            if relic.collecting {
                index += 1
                continue
            }
            relic.ageMs += dtMs
            let lifetime = relic.rarity.lifetimeMs
            if relic.ageMs >= lifetime {
                score.registerMiss()
                relic.node.removeFromParent()
                relics.remove(at: index)
                continue
            }

            var position = relic.node.position
            position.x += relic.velocity.dx * dt
            position.y += relic.velocity.dy * dt
            if position.x < field.minX || position.x > field.maxX { relic.velocity.dx *= -1 }
            if position.y < field.minY || position.y > field.maxY { relic.velocity.dy *= -1 }
            position.x = min(max(position.x, field.minX), field.maxX)
            position.y = min(max(position.y, field.minY), field.maxY)
            relic.node.position = position

            let remaining = lifetime - relic.ageMs
            var scale: CGFloat = 1
            var alpha: CGFloat = 1
            if relic.ageMs < Config.spawnPopMs {
                scale = easeOutBack(CGFloat(relic.ageMs / Config.spawnPopMs))
            } else if remaining < Config.fadeOutMs {
                let ratio = CGFloat(remaining / Config.fadeOutMs)
                alpha = ratio
                scale = Config.fadeMinScale + (1 - Config.fadeMinScale) * ratio
            }
            relic.node.setScale(scale)
            relic.node.alpha = alpha
            updateArc(relic, remainingRatio: remaining / lifetime)

            let reach = Config.playerCollectRadius + relic.rarity.radius
            let dx = position.x - player.position.x
            let dy = position.y - player.position.y
            if dx * dx + dy * dy <= reach * reach {
                collect(relic)
            }
            index += 1
        }
        relics.removeAll { $0.collecting && $0.node.parent == nil }
    }

    private func updateArc(_ relic: Relic, remainingRatio: Double) {
        let urgent = remainingRatio < Config.arcUrgentRatio
        relic.arc.lineWidth = urgent ? 3 : 2
        relic.arc.alpha = urgent ? 0.9 : 0.55
        let start = CGFloat.pi / 2
        let path = CGMutablePath()
        path.addArc(
            center: .zero, radius: relic.rarity.radius + Config.arcGap,
            startAngle: start, endAngle: start - 2 * .pi * CGFloat(remainingRatio), clockwise: true)
        relic.arc.path = path
    }

    private func collect(_ relic: Relic) {
        relic.collecting = true
        let crit = Double.random(in: 0..<1) < Config.critChance
        let points = score.registerCatch(rarityIndex: relic.rarityIndex, crit: crit)
        let strong = relic.rarityIndex >= Config.strongHapticMinRarity
        (strong ? strongHaptic : lightHaptic).impactOccurred()

        relic.arc.removeFromParent()
        let duration = Config.collectAnimMs / 1000
        relic.node.run(.sequence([
            .group([.scale(to: Config.collectAnimScale, duration: duration), .fadeOut(withDuration: duration)]),
            .removeFromParent(),
        ]))

        let label = SKLabelNode(fontNamed: "AvenirNext-Bold")
        label.text = crit ? "+\(points)!" : "+\(points)"
        label.fontSize = crit ? 44 : 32
        label.fontColor = relic.rarity.color
        label.position = relic.node.position
        label.zPosition = 50
        addChild(label)
        label.run(.sequence([
            .group([.moveBy(x: 0, y: 60, duration: 0.6), .fadeOut(withDuration: 0.6)]),
            .removeFromParent(),
        ]))
    }

    private func updatePending(dtMs: Double) {
        var index = 0
        while index < pending.count {
            pending[index].delayMs -= dtMs
            if pending[index].delayMs <= 0 {
                let spawn = pending.remove(at: index)
                spawn.marker.removeFromParent()
                addRelic(rarityIndex: spawn.rarityIndex, position: spawn.position)
            } else {
                index += 1
            }
        }
    }

    private func updateSpawning(dtMs: Double) {
        spawnTimerMs -= dtMs
        while spawnTimerMs <= 0 {
            let progress = 1 - remainingMs / Config.runDurationMs
            let ramp = 1 + (Config.spawnRampFactor - 1) * progress
            // Den Rest verrechnen statt neu setzen: so bleibt der Takt framerate-unabhaengig.
            spawnTimerMs += Config.spawnIntervalMs * ramp * Double.random(in: Config.spawnJitter)
            trySpawn(dtMs: dtMs)
        }
    }

    private func trySpawn(dtMs: Double) {
        let active = relics.filter { !$0.collecting }.count + pending.count
        guard active < Config.maxActive else { return }

        var position = CGPoint.zero
        for _ in 0..<Config.spawnCandidates {
            position = CGPoint(
                x: CGFloat.random(in: field.minX...field.maxX).rounded(),
                y: CGFloat.random(in: field.minY...field.maxY).rounded())
            if hypot(position.x - player.position.x, position.y - player.position.y) >= Config.spawnMinDistance { break }
        }

        let rarityIndex = Rarities.roll(Double.random(in: 0..<1))
        let lead = min(Config.telegraphMs, max(0, remainingMs - dtMs - Config.telegraphTailMs))
        if rarityIndex >= Config.telegraphMinRarity && lead > 0 {
            pending.append(PendingSpawn(position: position, rarityIndex: rarityIndex, delayMs: lead, marker: telegraphMarker(rarityIndex, at: position)))
        } else {
            addRelic(rarityIndex: rarityIndex, position: position)
        }
    }

    private func telegraphMarker(_ rarityIndex: Int, at position: CGPoint) -> SKNode {
        let rarity = Rarities.all[rarityIndex]
        let marker = SKNode()
        marker.position = position
        let ring = SKShapeNode(circleOfRadius: rarity.radius)
        ring.strokeColor = rarity.color.withAlphaComponent(0.7)
        ring.lineWidth = 2
        marker.addChild(ring)
        let star = SKSpriteNode(texture: Textures.core)
        star.size = CGSize(width: 12, height: 12)
        star.color = rarity.color
        star.colorBlendFactor = 1
        marker.addChild(star)
        marker.setScale(0.4)
        marker.run(.scale(to: 1, duration: Config.telegraphMs / 1000))
        addChild(marker)
        return marker
    }

    private func addRelic(rarityIndex: Int, position: CGPoint) {
        let relic = Relic(rarityIndex: rarityIndex, position: position)
        relic.node.setScale(0)
        addChild(relic.node)
        relics.append(relic)
    }

    private func updateHud() {
        let active = phase == .running || phase == .over
        scoreLabel.text = active ? "\(score.score)" : nil
        let seconds = Int(ceil(remainingMs / 1000))
        timerLabel.text = active ? "\(seconds)" : nil
        timerLabel.fontColor = seconds <= 10 ? Palette.warning : Palette.ink
        if active && (score.series > 0 || score.holdProgress > 0) {
            let shown = Double(score.series) + Double(score.holdProgress) / Double(Config.seriesHoldCatchesPerStep)
            seriesLabel.text = String(format: "Serie %.1f · x%.1f", shown, score.multiplier)
        } else {
            seriesLabel.text = nil
        }
    }

    private func easeOutBack(_ x: CGFloat) -> CGFloat {
        let c1: CGFloat = 1.70158
        let c3 = c1 + 1
        return 1 + c3 * pow(x - 1, 3) + c1 * pow(x - 1, 2)
    }
}
