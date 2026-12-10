import IsiHuntCore
import SpriteKit
import SwiftUI

/// Bruecke zwischen Szene und SwiftUI: haelt die Szene und den Pausenzustand.
@MainActor
final class RunController: ObservableObject, GameSceneDelegate {
    @Published private(set) var pauseReason: GameScene.PauseReason?
    private(set) var scene: GameScene?
    var onFinished: ((RunSummary) -> Void)?
    var onAborted: (() -> Void)?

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
    func runFinished(_ summary: RunSummary) { onFinished?(summary) }
    func runAborted() { onAborted?() }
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
                    controller.onFinished = { model.showResult($0) }
                    controller.onAborted = { model.backToLauncher() }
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
                    onResume: { controller.scene?.resume() },
                    onQuit: { controller.scene?.abortRun() }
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
    let onResume: () -> Void
    let onQuit: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.72).ignoresSafeArea()
            VStack(spacing: 14) {
                Text(reason == .interrupted ? "ANGEHALTEN" : "PAUSE")
                    .font(.title.weight(.heavy))
                    .foregroundStyle(Color(hex: PaletteHex.ink))
                if reason == .interrupted {
                    Text("Die App war kurz im Hintergrund.")
                        .font(.subheadline)
                        .foregroundStyle(Color(hex: PaletteHex.inkDim))
                }
                if !talentLines.isEmpty {
                    Text("DEINE TALENTE")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color(hex: PaletteHex.ink))
                    // Zwei Spalten statt Fliesstext: Zahlen vergleicht man senkrecht.
                    VStack(spacing: 4) {
                        ForEach(talentLines, id: \.name) { line in
                            HStack {
                                Text("\(line.name) \(line.rank)")
                                Spacer()
                                Text(line.effect).monospacedDigit()
                            }
                            .font(.footnote)
                            .foregroundStyle(Color(hex: PaletteHex.inkDim))
                        }
                    }
                }
                Button(action: onResume) {
                    Text("Weiter").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(hex: PaletteHex.gold))
                .foregroundStyle(Color.black)
                Button(action: onQuit) {
                    Text("Run verlassen").font(.subheadline).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .tint(Color(hex: PaletteHex.ink))
                Text("Ein abgebrochener Run wird nicht gewertet.")
                    .font(.caption)
                    .foregroundStyle(Color(hex: PaletteHex.danger))
            }
            .padding(24)
            .background(
                RoundedRectangle(cornerRadius: 18).fill(Color(hex: PaletteHex.panel))
            )
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(hex: PaletteHex.gold), lineWidth: 1.5))
            .padding(.horizontal, 32)
        }
    }
}
