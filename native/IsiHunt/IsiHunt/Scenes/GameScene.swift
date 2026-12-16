import IsiHuntCore
import SpriteKit

/// Was die SwiftUI-Huelle von der Runde erfaehrt.
@MainActor
protocol GameSceneDelegate: AnyObject {
    func runPaused(reason: GameScene.PauseReason)
    func runResumed()
    func runFinished(_ outcome: RunOutcome)
    func runAborted()
    /// Der Bonusstart liess sich am Ende des Countdowns nicht sichern.
    func runStartRefused()
}

/// Die Simulation eines Runs - Port von `src/scenes/GameScene.ts`. Solo,
/// Endlos-Runde, Tageslauf und Bot-Duell teilen dieselbe Simulation; was sie
/// unterscheidet, steht in `RunSetup` und `RunFinisher`.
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
    /// Endlos: spaete Runden zeigen Relikte kuerzer. Sonst 1.
    var lifetimeFactor: Double { setup.lifetimeFactor }
    /// Endlos: Die Wiedergeburt gilt fuer die ganze Sitzung, nicht je Runde.
    var rescueUsedThisRound = false
    /// Ring um die Figur, solange die mitgenommene Serie geschuetzt ist.
    var shieldRing: SKShapeNode?
    var shieldElapsedMs = 0.0

    private var clock = FrameClock()
    private(set) var runPaused = false
    /// Duell und Tageslauf: Der Pausenbildschirm steht, die Runde laeuft weiter.
    private var pauseOverlayOnly = false
    private var countdownStep = GameConfig.countdownSteps
    private var countdownElapsedMs = 0.0
    /// Online-Duell: Zeit seit dem letzten Neuzeichnen der Gegnerzeilen.
    var duelHudElapsedMs = 0.0
    /// Nach dem Rundenende: Restzeit bis zum Ergebnis, und was es zeigt.
    var lingerRemainingMs = 0.0
    var finishedOutcome: RunOutcome?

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
        hud = HudNode(space: space, accent: setup.style.deep.auroraA, caption: setup.hudCaption)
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
        hud.setScore(setup.scoreOffset)
        addChild(hud)
        showCarriedSeries()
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
        if let startAt = setup.onlineStartAtLocalMs { countdownStep = Self.onlineCountdownStep(startAt: startAt) }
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
        if let startAt = setup.onlineStartAtLocalMs {
            advanceOnlineCountdown(startAt: startAt)
            return
        }
        countdownElapsedMs += deltaMs
        while countdownElapsedMs >= GameConfig.countdownStepMs && phase == .countdown {
            countdownElapsedMs -= GameConfig.countdownStepMs
            countdownStep -= 1
            showCountdownStep()
            if countdownStep <= 0 { startRun() }
        }
    }

    /// GameScene.ts `runOnlineCountdown`: bis zur gemeinsamen Startzeit an der
    /// Wanduhr, nicht am Spieltakt - sonst liefe jedes Geraet nach seiner
    /// eigenen Bildrate los. Die Ansage kommt nur beim Wechsel der Sekunde.
    private func advanceOnlineCountdown(startAt: Double) {
        let step = Self.onlineCountdownStep(startAt: startAt)
        if step != countdownStep {
            countdownStep = step
            showCountdownStep()
        }
        if step <= 0 { startRun() }
    }

    /// Verbleibende ganze Sekunden, mindestens 1 - und 0 erst ab der Startzeit.
    private static func onlineCountdownStep(startAt: Double) -> Int {
        let msPerSecond = 1000.0
        let remainingMs = startAt - Date().timeIntervalSince1970 * msPerSecond
        guard remainingMs > 0 else { return 0 }
        return Swift.max(1, Int((remainingMs / msPerSecond).rounded(.up)))
    }

    /// GameScene.ts `startRun`: Spawns, Timer und Wertung beginnen erst jetzt.
    private func startRun() {
        guard phase == .countdown else { return }
        // GameScene.ts `startRun`: Laufeffekte werden erst jetzt verbraucht.
        // Scheitert das (Konto gewechselt, Ablage nicht loeschbar), laeuft
        // die Runde nicht ohne gesicherten Bonus los.
        if let boost = setup.boost, !boost.mayStart(worldId: setup.world.id) {
            phase = .ended
            clearPendingCollectibles()
            // Anders als das Web: Die Bonusrunde wird abgemeldet, statt bis
            // zur Serverfrist aktiv zu bleiben und jeden neuen Start mit
            // `conflict` abzuweisen.
            boost.abandonRun()
            runDelegate?.runStartRefused()
            return
        }
        phase = .running
        spawner.reset()
        announceCarriedSeries()
    }

    // MARK: Frame

    override func update(_ currentTime: TimeInterval) {
        if runPaused { return }
        guard let frame = clock.tick(currentTime) else { return }
        let delta = frame.smoothed

        updatePresentation(deltaMs: delta)
        // Zeitraffer der UI-Tests (nur Debug): mehrere gleich grosse Schritte
        // statt eines grossen Deltas - so bleiben Kollision und Spawns
        // dieselben wie bei normaler Bildrate (Regel 5).
        for _ in 0..<DebugTimeScale.substeps {
            if advanceRules(deltaMs: delta, rawMs: frame.raw) { return }
        }
    }

    /// Ein Regelschritt. - Returns: true, wenn die Runde hier abgebrochen wurde.
    private func advanceRules(deltaMs delta: Double, rawMs: Double) -> Bool {
        let dtSec = delta / 1000
        switch phase {
        case .countdown:
            // Bewegung ist schon im Countdown aktiv, damit er nicht wie ein
            // kaputter Touch-Start wirkt (GameScene.ts update).
            updatePlayer(dtSec: dtSec)
            // Der Ring steht schon im Countdown: Man soll sehen, dass die
            // Serie geschuetzt in die Runde geht, bevor sie laeuft.
            updateShieldRing(deltaMs: 0)
            updateDuelLive(deltaMs: delta)
            advanceCountdown(delta)
        case .running:
            // Reihenfolge wie GameScene.ts update() - sie ist Regel: Der Fang
            // im selben Frame wie das Ablaufen zaehlt als verpasst, und ein
            // Spawn sieht die Figur schon an ihrer neuen Stelle.
            updatePlayer(dtSec: dtSec)
            updateCombo(deltaMs: delta)
            updateShieldRing(deltaMs: delta)
            updatePendingCollectibles(deltaMs: delta)
            updateCollectibles(dtSec: dtSec, deltaMs: delta)
            player.updateComboRing(ratio: scoring.comboTimerRatio)
            updateObstacles(deltaMs: delta)
            updateSpawning(deltaMs: delta)
            frameStats.record(rawMs: rawMs)
            updateDuelLive(deltaMs: delta)
            if endRunIfOpponentsLeft() { return true }
            updateTimer(deltaMs: delta)
        case .ended:
            updateLinger(deltaMs: delta)
        }
        return false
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
        if runPaused || pauseOverlayOnly { resume() } else { pause(.manual) }
    }

    /// GameScene.ts `pauseForInterruption`: pausiert nur, setzt nie fort.
    /// Wer aus einem Anruf zurueckkommt, hat den Finger noch nicht auf dem
    /// Glas - fortgesetzt wird ueber den Knopf im Pausenbildschirm.
    func pauseForInterruption() {
        guard phase == .running, !runPaused, !pauseOverlayOnly else { return }
        pause(.interrupted)
    }

    private func pause(_ reason: PauseReason) {
        // GameScene.ts `togglePause`: Im Duell und Tageslauf wird nur der
        // Bildschirm gezeigt - die Simulation laeuft weiter (Fairness).
        guard setup.pausesSimulation else {
            pauseOverlayOnly = true
            // Der Gegner soll sehen, dass hier gerade niemand hinschaut -
            // die Punktzahl steigt derweil weiter (GameScene.ts `togglePause`).
            setup.onlineSession?.setLocalActivity(.away)
            runDelegate?.runPaused(reason: reason)
            return
        }
        sound.paused(manual: reason == .manual)
        runPaused = true
        isPaused = true
        runDelegate?.runPaused(reason: reason)
    }

    func resume() {
        if pauseOverlayOnly {
            pauseOverlayOnly = false
            setup.onlineSession?.setLocalActivity(.playing)
            runDelegate?.runResumed()
            return
        }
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
        // Vor `ended`: Der Gegner soll den Ausstieg sofort sehen, nicht erst
        // nach der Stille-Frist als "offline" (GameScene.ts `abortRun`).
        setup.onlineSession?.setLocalActivity(.left)
        // GameScene.ts `abortRun`: Die Bonusrunde ist verbraucht, auch bei
        // Abbruch - der Server erfaehrt es sofort.
        setup.boost?.abandonRun()
        phase = .ended
        clearPendingCollectibles()
        runPaused = false
        pauseOverlayOnly = false
        isPaused = false
        runDelegate?.runAborted()
    }
}
