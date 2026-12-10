import IsiHuntCore
import SwiftUI

@main
struct IsiHuntApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
        }
    }
}

/// Welcher Bildschirm gerade steht. Phase 3 ersetzt den Starter durch die
/// echten Menues; der Weg Run -> Ergebnis -> zurueck bleibt.
enum Screen {
    case launcher
    case run(RunSetup, id: UUID)
    case result(RunSummary)
}

@MainActor
final class AppModel: ObservableObject {
    @Published var screen = Screen.launcher
    /// Der Spielstand fuer die Anzeige. Geschrieben wird nur am Rundenende
    /// (`RunFinisher`) - hier wird nur nachgeladen.
    @Published private(set) var save: SaveData

    init() {
        save = SaveSystem.shared.load()
    }

    func startRun(worldId: String) {
        save = SaveSystem.shared.load()
        screen = .run(RunSetup.solo(worldId: worldId, save: save), id: UUID())
    }

    func showResult(_ summary: RunSummary) {
        save = SaveSystem.shared.load()
        screen = .result(summary)
    }

    func backToLauncher() {
        SoundPlayer.shared.suspend()
        save = SaveSystem.shared.load()
        screen = .launcher
    }
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ZStack {
            Color(hex: PaletteHex.panel).ignoresSafeArea()
            switch model.screen {
            case .launcher:
                LauncherView()
            case let .run(setup, id):
                RunView(setup: setup).id(id)
            case let .result(summary):
                ResultView(summary: summary)
            }
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
    }
}
