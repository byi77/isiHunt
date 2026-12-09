import SpriteKit
import SwiftUI

@main
struct IsiHuntSKApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

struct ContentView: View {
    @State private var scene: GameScene?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color(uiColor: Palette.backdrop).ignoresSafeArea()
                if let scene {
                    SpriteView(
                        scene: scene,
                        preferredFramesPerSecond: Config.preferredFps,
                        options: [.ignoresSiblingOrder],
                        debugOptions: [.showsFPS, .showsNodeCount, .showsDrawCount]
                    )
                    .ignoresSafeArea()
                }
            }
            .onAppear {
                // Die volle Bildschirmhoehe zaehlt, nicht nur die sichere Flaeche:
                // die Szene liegt unter Dynamic Island und Home-Leiste.
                let width = geo.size.width
                let height = geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom
                let size = CGSize(width: Config.gameWidth, height: Config.gameHeight(forAspect: height / width))
                let newScene = GameScene(size: size)
                newScene.scaleMode = .aspectFit
                scene = newScene
            }
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }
}
