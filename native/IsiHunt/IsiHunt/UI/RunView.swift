import IsiHuntCore
import SpriteKit
import SwiftUI

/// Bruecke zwischen Szene und SwiftUI: haelt die Szene und den Pausenzustand.
@MainActor
final class RunController: ObservableObject, GameSceneDelegate {
    @Published private(set) var pauseReason: GameScene.PauseReason?
    /// Endlos: Runde geschafft - der Checkpoint steht ueber der Szene.
    @Published private(set) var checkpoint: EndlessRoundResult?
    private(set) var scene: GameScene?
    var onFinished: ((RunOutcome) -> Void)?
    var onAborted: (() -> Void)?
    var onStartRefused: (() -> Void)?
    /// Jedes Rundenende hat Fortschritt eingereiht - auch eine bestandene
    /// Endlos-Runde, die erst am Checkpoint stehen bleibt.
    var onProgressQueued: (() -> Void)?

    func makeScene(viewSize: CGSize, setup: RunSetup) {
        guard scene == nil else { return }
        let space = GameSpace(viewSize: viewSize)
        let scene = GameScene(space: space, setup: setup)
        scene.runDelegate = self
        self.scene = scene
        objectWillChange.send()
    }

    func runPaused(reason: GameScene.PauseReason) { pauseReason = reason }
    func runResumed() { pauseReason = nil }

    func runFinished(_ outcome: RunOutcome) {
        // Duell und Tageslauf koennen enden, waehrend ihr Pausenbildschirm
        // steht - die Simulation lief darunter weiter.
        pauseReason = nil
        onProgressQueued?()
        if case let .endless(result) = outcome, result.passed {
            checkpoint = result
            return
        }
        onFinished?(outcome)
    }

    func runAborted() { onAborted?() }
    func runStartRefused() { onStartRefused?() }
}

/// Der Run auf dem Bildschirm: Szene, Pausenknopf, Pausenbildschirm.
struct RunView: View {
    let setup: RunSetup
    @EnvironmentObject private var model: AppModel
    @StateObject private var controller = RunController()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            // Ueber der Szene liegt oben die dunkle HUD-Blende; die sichere
            // Zone darueber nimmt deshalb den dunkelsten Ton der Welt, sonst
            // stuende ein heller Streifen ueber der Kopfzeile.
            Color(hex: setup.style.deep.bottom).ignoresSafeArea()
            // Wie die Web-Version (`#game` mit padding-top = safe-area-inset-top,
            // padding-bottom 0): Der Spielbereich beginnt unter der Dynamic
            // Island und reicht bis zum unteren Displayrand.
            GeometryReader { geo in
                ZStack(alignment: .top) {
                    if let scene = controller.scene {
                        SpriteView(
                            scene: scene,
                            preferredFramesPerSecond: RunVisuals.preferredFramesPerSecond,
                            options: [.ignoresSiblingOrder],
                            debugOptions: debugOptions
                        )
                    }
                    pauseButton
                }
                .onAppear {
                    controller.onFinished = { outcome in
                        switch outcome {
                        case let .solo(summary): model.showResult(summary)
                        case let .endless(result): model.finishEndless(result.summary)
                        case let .challenge(summary): model.showChallengeResult(summary)
                        case .online: model.showOnlineDuel()
                        case let .boosted(outcome): model.showBoostedResult(outcome)
                        }
                    }
                    controller.onAborted = { abort() }
                    controller.onStartRefused = { model.backToMenu(notice: BoostedRunText.startNotSecured) }
                    controller.onProgressQueued = { model.progressQueued() }
                    // Texturen erst auf die GPU, dann die Szene: Der erste Fang
                    // einer Seltenheit soll nicht ruckeln (Stil D, ARCHITECTURE 7).
                    let size = geo.size
                    Textures.preloadRun(world: setup.style) {
                        controller.makeScene(viewSize: size, setup: setup)
                    }
                }
            }
            .ignoresSafeArea(edges: .bottom)

            if let reason = controller.pauseReason {
                PauseOverlay(
                    reason: reason,
                    talentLines: setup.activeTalentLines,
                    effects: setup.boost?.effects,
                    rule: setup.rule,
                    mode: setup.mode,
                    tint: setup.style.deep.bottom,
                    onResume: { controller.scene?.resume() },
                    onQuit: { controller.scene?.abortRun() }
                )
            }
            if let checkpoint = controller.checkpoint {
                EndlessCheckpointView(
                    result: checkpoint,
                    onContinue: { model.startEndlessRound($0) },
                    onExit: { model.finishEndless(checkpoint.summary) }
                )
            }
        }
        // GameScene.ts `onVisibilityChange`: Unterbrechung durch das Geraet.
        // Schon `inactive` haelt an - Anruf und Kontrollzentrum verdecken die
        // Runde, und fortgesetzt wird ohnehin nur von Hand.
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { controller.scene?.pauseForInterruption() }
        }
    }

    /// GameScene.ts `abortRun`: zurueck ins Menue. Endlos: Die abgebrochene
    /// Runde zaehlt nicht, die schon verbuchten Runden aber - sie stehen
    /// laengst im Spielstand, also auch im Rekord.
    private func abort() {
        switch setup.mode {
        case let .endless(state) where state.round > 1:
            var completed = state
            completed.round = state.round - 1
            model.endlessRecord.offer(completed)
            model.backToMenu()
        case .bot, .daily:
            model.leaveChallenge()
        case .online:
            // GameScene.ts `abortRun`: Raum verlassen, Duell verwerfen - ohne
            // den Durchgang des Aussteigers gibt es nichts zu vergleichen.
            model.leaveOnlineDuel()
        default:
            model.backToMenu()
        }
    }

    /// SpriteKits Zaehler nur im Debug-Build - im Release misst die Runde selbst.
    private var debugOptions: SpriteView.DebugOptions {
        #if DEBUG
        [.showsFPS, .showsNodeCount, .showsDrawCount]
        #else
        []
        #endif
    }

    private var pauseButton: some View {
        Button {
            controller.scene?.togglePause()
        } label: {
            // Stil D: rundes Glas statt dunkler Scheibe - der Knopf soll
            // da sein, aber nicht mit dem HUD um Aufmerksamkeit konkurrieren.
            Image(systemName: "pause.fill")
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundStyle(Color(hex: PaletteHex.ink).opacity(HudStyle.textAlpha))
                .frame(width: HudStyle.pauseButtonSize, height: HudStyle.pauseButtonSize)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().stroke(Color.white.opacity(HudStyle.pauseButtonStrokeAlpha), lineWidth: 1))
        }
        .padding(.top, 4)
        .accessibilityLabel("Pause")
    }
}

/// HudScene.ts `showPauseOverlay`, Solo-Fassung.
struct PauseOverlay: View {
    let reason: GameScene.PauseReason
    let talentLines: [ActiveTalentLine]
    /// Laufeffekte vom Server - sie stecken in den Werten, sind aber kein Talent.
    let effects: IsiHuntCore.RunEffects?
    /// Regel der Runde - wer pausiert, soll nachlesen koennen, was gerade gilt.
    let rule: WorldModifier
    let mode: RunMode
    /// Weltfarbe der laufenden Runde fuer das Glas.
    let tint: UInt32
    let onResume: () -> Void
    let onQuit: () -> Void
    /// HudScene.ts `quitArmed`: Im Endlosmodus kostet ein Fehltipp die ganze
    /// Serie - der erste Tipp fragt nur nach.
    @State private var quitArmed = false

    private var isEndless: Bool {
        if case .endless = mode { return true }
        return false
    }

    /// Duell und Tageslauf halten unter dem Bildschirm nicht an.
    private var keepsRunning: Bool {
        switch mode {
        case .daily, .bot, .online: true
        default: false
        }
    }

    var body: some View {
        ZStack {
            RunOverlayShade()
            VStack(spacing: ModeStyle.checkpointSpacing) {
                VStack(spacing: MenuStyle.lineSpacing) {
                    Text(reason == .interrupted ? "ANGEHALTEN" : "PAUSE")
                        .font(.system(size: ResultStyle.overlayTitleSize, weight: .heavy, design: .rounded))
                        .kerning(ResultStyle.overlayTitleKern)
                        .foregroundStyle(Color(hex: PaletteHex.ink))
                        .accessibilityAddTraits(.isHeader)
                    if reason == .interrupted {
                        Text("Die App war kurz im Hintergrund.")
                            .font(.system(size: PageStyle.cardBodySize, design: .rounded))
                            .foregroundStyle(Color(hex: PaletteHex.inkDim))
                    }
                    ResultPill(text: RuleText.round(rule), icon: "sparkles", color: Color(hex: PaletteHex.gold))
                        .accessibilityIdentifier("pauseRule")
                    if let effects {
                        ResultPill(text: BoostedRunText.effectsLine(effects), icon: "bolt.fill",
                                   color: Color(hex: PaletteHex.gold), glowing: true)
                    }
                    if keepsRunning {
                        ResultPill(text: "Die Runde l\u{00E4}uft weiter.", icon: "clock.fill",
                                   color: Color(hex: PaletteHex.gold), glowing: true)
                    }
                }
                if !talentLines.isEmpty {
                    // Zwei Spalten statt Fliesstext: Zahlen vergleicht man senkrecht.
                    VStack(alignment: .leading, spacing: MenuStyle.lineSpacing) {
                        EyebrowText("DEINE TALENTE", color: Color(hex: PaletteHex.gold))
                        ForEach(talentLines, id: \.name) { line in
                            HStack {
                                Text("\(line.name) \(line.rank)")
                                    .foregroundStyle(Color(hex: PaletteHex.ink))
                                Spacer()
                                Text(line.effect).monospacedDigit()
                                    .foregroundStyle(Color(hex: PaletteHex.inkDim))
                            }
                            .font(.system(size: ResultStyle.pauseTalentSize, weight: .medium, design: .rounded))
                        }
                    }
                    .padding(ResultStyle.tilePadding)
                    .background(RoundedRectangle(cornerRadius: ResultStyle.tileCornerRadius, style: .continuous)
                        .fill(.white.opacity(ResultStyle.tileFillAlpha)))
                }
                GoldButton(title: "WEITER", icon: "play.fill", action: onResume)
                VStack(spacing: MenuStyle.chipStackSpacing) {
                    QuietButton(title: quitArmed ? "WIRKLICH VERLASSEN?" : "Run verlassen",
                                icon: "rectangle.portrait.and.arrow.right",
                                color: quitArmed ? Color(hex: PaletteHex.danger) : Color(hex: PaletteHex.inkDim),
                                tint: tint) {
                        if isEndless && !quitArmed {
                            withAnimation(.spring(duration: MenuStyle.pressSpring)) { quitArmed = true }
                            return
                        }
                        onQuit()
                    }
                    Text(isEndless
                        ? "Die Serie endet, diese Runde wird nicht gewertet."
                        : "Ein abgebrochener Run wird nicht gewertet.")
                        .font(.system(size: PageStyle.cardMetaSize, weight: .medium, design: .rounded))
                        .foregroundStyle(Color(hex: PaletteHex.danger).opacity(MenuStyle.subtitleAlpha))
                        .multilineTextAlignment(.center)
                }
            }
            .padding(PageStyle.dialogPadding)
            .frame(maxWidth: ResultStyle.overlayMaxWidth)
            .glassPanel(tint: tint)
            .padding(.horizontal, MenuStyle.horizontalPadding)
        }
    }
}
