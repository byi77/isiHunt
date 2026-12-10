import IsiHuntCore
import SpriteKit

/// Was die SwiftUI-Huelle von der Runde erfaehrt.
@MainActor
protocol GameSceneDelegate: AnyObject {
    func runPaused(reason: GameScene.PauseReason)
    func runResumed()
    func runFinished(_ summary: RunSummary)
    func runAborted()
}

/// Die Simulation eines Solo-Runs - Port von `src/scenes/GameScene.ts`.
///
/// Verantwortung wie in TS strikt begrenzt: Spielfeld aufbauen, Objekte
/// bewegen, Treffer erkennen, Zeit herunterzaehlen. Punkte und Serie liegen in
/// `ScoreSystem`, Spawns in `SpawnSystem`, Level/XP in `ProgressionSystem`
/// (alle IsiHuntCore). Die Regel-Schritte je Frame stehen in
/// `GameScene+Rules.swift`.
final class GameScene: SKScene, SKSceneLocating {
    enum Phase { case countdown, running, ended }
    enum PauseReason { case manual, interrupted }

    weak var runDelegate: GameSceneDelegate?

    let setup: RunSetup
    let space: GameSpace
    let playfield: PlayfieldRect

    let player: PlayerNode
    let scoring: ScoreSystem
    let spawner: SpawnSystem
    let hud: HudNode
    let haptics: Haptics
    let sound = SoundPlayer.shared
    /// Alles Spielbare liegt hier drin - das Kamerawackeln verschiebt nur
    /// diese Node, HUD und Kulisse stehen still.
    let world = SKNode()
    private let overlay = SKNode()
    private(set) lazy var effects = RunEffects(world: world, overlay: overlay, sceneSize: space.size)
    private var backdrop: DeepSeaBackdrop?
    private(set) lazy var input = InputController(space: space, scene: self)

    var collectibles: [CollectibleNode] = []
    var pendingCollectibles: [PendingSpawn] = []
    var obstacles: [ObstacleNode] = []

    var phase = Phase.countdown
    var remainingMs: Double
    let totalMs: Double
    /// Zuletzt gemeldeter Stand des Serienfensters - haelt die HUD-Arbeit knapp.
    var lastComboWindowRatio = 0.0
    var frameStats = FrameStats()
    /// Endlos: spaete Runden zeigen Relikte kuerzer. Solo immer 1.
    let lifetimeFactor = 1.0

    private var clock = FrameClock()
    private(set) var runPaused = false
    private var countdownStep = GameConfig.countdownSteps
    private var countdownElapsedMs = 0.0
    /// Nach dem Rundenende: Restzeit bis zum Ergebnis, und was es zeigt.
    var lingerRemainingMs = 0.0
    var finishedSummary: RunSummary?

    private let countdownLabel = RoundedText.label()
    private let countdownGlow = SKSpriteNode(texture: Textures.glow)
    private var hintLabel: SKLabelNode?

    init(space: GameSpace, setup: RunSetup) {
        self.space = space
        self.setup = setup
        playfield = space.playfield
        totalMs = setup.totalMs
        remainingMs = setup.totalMs
        player = PlayerNode(
            x: space.width / 2, y: space.playfield.centerY, stats: setup.stats, look: setup.ship
        )
        scoring = setup.makeScoring()
        spawner = setup.makeSpawner(playfield: space.playfield)
        hud = HudNode(space: space, accent: setup.style.deep.auroraA)
        haptics = Haptics(enabled: setup.hapticsEnabled)
        super.init(size: space.size)
        scaleMode = .aspectFit
        backgroundColor = UIColor(hex: setup.style.deep.bottom)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) { fatalError("nur aus Code") }

    // MARK: Aufbau

    override func didMove(to view: SKView) {
        view.isMultipleTouchEnabled = true
        addBackdrop()
        addChild(world)
        addChild(overlay)
        _ = effects
        player.setWorldInertia(setup.inertiaFactor)
        player.node.zPosition = ZLayer.player
        player.syncNode(in: space)
        player.ship.setTrailTarget(world)
        world.addChild(player.node)
        hud.zPosition = ZLayer.hud
        hud.setTimer(remainingMs: remainingMs, totalMs: totalMs)
        addChild(hud)
        haptics.prepare()
        sound.prepare(enabled: setup.soundEnabled)
        startCountdown()
    }

    private func addBackdrop() {
        let backdrop = DeepSeaBackdrop(size: size, palette: setup.style.deep)
        backdrop.zPosition = ZLayer.backdrop
        addChild(backdrop)
        self.backdrop = backdrop

        // Dunkle Blende hinter dem HUD: Die Kopfzeile bleibt auf jedem
        // Weltplaneten und jedem Polarlicht lesbar.
        let fade = SKSpriteNode(texture: Textures.topFade)
        fade.anchorPoint = CGPoint(x: 0.5, y: 1)
        fade.size = CGSize(width: size.width, height: BackdropStyle.hudFadeHeight)
        fade.position = CGPoint(x: size.width / 2, y: size.height)
        fade.alpha = BackdropStyle.hudFadeAlpha
        fade.zPosition = ZLayer.hudFade
        addChild(fade)
    }

    // MARK: Countdown (GameScene.ts runCountdown)

    private func startCountdown() {
        countdownLabel.position = space.scenePoint(space.width / 2, space.height / 2)
        countdownLabel.zPosition = ZLayer.overlay
        countdownGlow.size = CGSize(
            width: HudLayout.countdownFontSize * HudStyle.countdownGlowWidthScale,
            height: HudLayout.countdownFontSize * HudStyle.countdownGlowHeightScale
        )
        countdownGlow.color = UIColor(hex: setup.style.deep.auroraA)
        countdownGlow.colorBlendFactor = 1
        countdownGlow.blendMode = .add
        countdownGlow.alpha = HudStyle.seriesGlowAlpha
        // Hinter der Zahl, die selbst Kind-Ebene 0 hat.
        countdownGlow.zPosition = -0.1
        countdownLabel.addChild(countdownGlow)
        addChild(countdownLabel)

        if setup.isFirstRun {
            let hint = RoundedText.label()
            RoundedText.set(hint, EntityRules.firstHuntHint, size: HudLayout.hintFontSize, weight: .medium,
                            color: UIColor(hex: PaletteHex.ink))
            hint.position = space.scenePoint(space.width / 2, space.height / 2 + HudLayout.hintOffsetY)
            hint.zPosition = ZLayer.overlay
            addChild(hint)
            hintLabel = hint
        }
        showCountdownStep()
    }

    private func showCountdownStep() {
        let isGo = countdownStep <= 0
        RoundedText.set(
            countdownLabel, isGo ? EntityRules.countdownGoLabel : String(countdownStep),
            size: isGo ? HudLayout.countdownGoFontSize : HudLayout.countdownFontSize, weight: .light,
            color: UIColor(hex: PaletteHex.ink)
        )
        sound.countdown(step: Swift.max(0, countdownStep))
        countdownLabel.alpha = 1
        countdownLabel.setScale(RunVisuals.countdownPopScale)
        countdownLabel.removeAllActions()
        let pop = SKAction.scale(to: 1, duration: RunVisuals.countdownPopMs / 1000)
        pop.timingMode = .easeOut
        if isGo {
            countdownLabel.run(.group([
                pop,
                .sequence([
                    .wait(forDuration: RunVisuals.countdownFadeDelayMs / 1000),
                    .fadeOut(withDuration: RunVisuals.countdownFadeMs / 1000),
                ]),
            ]))
            hintLabel?.run(.sequence([.fadeOut(withDuration: HudLayout.hintFadeMs / 1000), .removeFromParent()]))
        } else {
            countdownLabel.run(pop)
        }
    }

    /// Der Countdown laeuft am Spieltakt (Phaser `delayedCall`), nicht an der
    /// Wanduhr - steht der Takt, steht auch er.
    private func advanceCountdown(_ deltaMs: Double) {
        countdownElapsedMs += deltaMs
        while countdownElapsedMs >= GameConfig.countdownStepMs && phase == .countdown {
            countdownElapsedMs -= GameConfig.countdownStepMs
            countdownStep -= 1
            showCountdownStep()
            if countdownStep <= 0 { startRun() }
        }
    }

    /// GameScene.ts `startRun`: Spawns, Timer und Wertung beginnen erst jetzt.
    private func startRun() {
        guard phase == .countdown else { return }
        phase = .running
        spawner.reset()
    }

    // MARK: Frame

    override func update(_ currentTime: TimeInterval) {
        if runPaused { return }
        guard let frame = clock.tick(currentTime) else { return }
        let delta = frame.smoothed
        let dtSec = delta / 1000

        updatePresentation(deltaMs: delta)
        switch phase {
        case .countdown:
            // Bewegung ist schon im Countdown aktiv, damit er nicht wie ein
            // kaputter Touch-Start wirkt (GameScene.ts update).
            updatePlayer(dtSec: dtSec)
            advanceCountdown(delta)
        case .running:
            // Reihenfolge wie GameScene.ts update() - sie ist Regel: Der Fang
            // im selben Frame wie das Ablaufen zaehlt als verpasst, und ein
            // Spawn sieht die Figur schon an ihrer neuen Stelle.
            updatePlayer(dtSec: dtSec)
            updateCombo(deltaMs: delta)
            updatePendingCollectibles(deltaMs: delta)
            updateCollectibles(dtSec: dtSec, deltaMs: delta)
            player.updateComboRing(ratio: scoring.comboTimerRatio)
            updateObstacles(deltaMs: delta)
            updateSpawning(deltaMs: delta)
            frameStats.record(rawMs: frame.raw)
            updateTimer(deltaMs: delta)
        case .ended:
            updateLinger(deltaMs: delta)
        }
    }

    /// Reine Darstellung je Frame: Kulisse, Schiff, Wackeln, Vignette. Laeuft
    /// auch im Countdown und im Ausklang, haengt aber am selben Delta.
    private func updatePresentation(deltaMs: Double) {
        let dtSec = deltaMs / 1000
        backdrop?.update(
            deltaMs: deltaMs, parallaxX: player.x - space.width / 2, parallaxY: space.playfield.centerY - player.y
        )
        player.animate(dtSec: dtSec, series: scoring.currentCombo)
        for obstacle in obstacles { obstacle.animate(deltaMs: deltaMs) }
        effects.update(deltaMs: deltaMs, finalPhase: phase == .running && remainingMs <= RunVisuals.finalSecondsMs)
    }

    // MARK: Eingabe

    func locate(_ touch: UITouch) -> CGPoint {
        touch.location(in: self)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        input.began(touches)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        input.ended(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        input.ended(touches)
    }

    // MARK: Pause und Abbruch

    /// GameScene.ts `togglePause`: im Countdown gibt es nichts anzuhalten,
    /// nach dem Ende ist die Szene schon auf dem Weg zum Ergebnis.
    func togglePause() {
        guard phase == .running else { return }
        if runPaused { resume() } else { pause(.manual) }
    }

    /// GameScene.ts `pauseForInterruption`: pausiert nur, setzt nie fort.
    /// Wer aus einem Anruf zurueckkommt, hat den Finger noch nicht auf dem
    /// Glas - fortgesetzt wird ueber den Knopf im Pausenbildschirm.
    func pauseForInterruption() {
        guard phase == .running, !runPaused else { return }
        pause(.interrupted)
    }

    private func pause(_ reason: PauseReason) {
        sound.paused(manual: reason == .manual)
        runPaused = true
        isPaused = true
        runDelegate?.runPaused(reason: reason)
    }

    func resume() {
        guard runPaused else { return }
        runPaused = false
        isPaused = false
        // Die Pausendauer ist kein Frame.
        clock.reset()
        sound.resumed()
        runDelegate?.runResumed()
    }

    /// GameScene.ts `abortRun`: kein XP, kein Bestwert, kein Erfolg. Wer bei
    /// schlechtem Lauf abbrechen und dennoch gewertet werden koennte, haette
    /// einen Grund, jeden mittelmaessigen Run wegzuwerfen.
    func abortRun() {
        guard phase != .ended else { return }
        phase = .ended
        clearPendingCollectibles()
        runPaused = false
        isPaused = false
        runDelegate?.runAborted()
    }
}
