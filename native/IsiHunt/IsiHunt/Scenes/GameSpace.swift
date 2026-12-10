import CoreGraphics
import Foundation
import IsiHuntCore

/// Ein Punkt in Spielkoordinaten - y waechst nach UNTEN, wie in Phaser.
///
/// Warum nicht SpriteKits y-nach-oben: Alle Regeln aus IsiHuntCore (Spielfeld,
/// Spawn-Positionen, Abstaende) sind in TS-Koordinaten gerechnet. Liefe die
/// Simulation gespiegelt, muesste jede portierte Regel mitgespiegelt werden -
/// und ein Duell-Seed ergaebe oben/unten vertauschte Spawns. Gespiegelt wird
/// deshalb nur an genau einer Stelle: beim Setzen der Node-Position.
struct GamePoint: Equatable {
    var x: Double
    var y: Double
}

/// Die interne Hochformat-Aufloesung eines Geraets.
struct GameSpace {
    let width: Double
    let height: Double

    /// GameConfig.ts `configureGameHeight`: Breite fest, Hoehe waechst mit
    /// dem Seitenverhaeltnis, nie unter die Referenzhoehe.
    init(viewSize: CGSize) {
        width = GameConfig.gameWidth
        let aspect = viewSize.width > 0 ? Double(viewSize.height / viewSize.width) : 0
        height = Swift.max(
            GameConfig.designGameHeight,
            Double(JS.roundToInt(aspect * GameConfig.gameWidth))
        )
    }

    var size: CGSize { CGSize(width: width, height: height) }

    /// GameScene.ts `create`: das Rechteck, in dem gespawnt und bewegt wird.
    var playfield: PlayfieldRect {
        PlayfieldRect(
            x: GameConfig.playfieldPaddingX,
            y: GameConfig.playfieldPaddingTop,
            width: width - GameConfig.playfieldPaddingX * 2,
            height: height - GameConfig.playfieldPaddingTop - GameConfig.playfieldPaddingBottom
        )
    }

    /// Spielkoordinate -> SpriteKit-Szenenkoordinate.
    func scenePoint(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: x, y: height - y)
    }

    func scenePoint(_ point: GamePoint) -> CGPoint {
        scenePoint(point.x, point.y)
    }

    /// SpriteKit-Szenenkoordinate -> Spielkoordinate.
    func gamePoint(_ point: CGPoint) -> GamePoint {
        GamePoint(x: Double(point.x), y: height - Double(point.y))
    }
}

extension PlayfieldRect {
    func clampX(_ x: Double) -> Double { PhaserMath.clamp(x, left, right) }
    func clampY(_ y: Double) -> Double { PhaserMath.clamp(y, top, bottom) }
}
