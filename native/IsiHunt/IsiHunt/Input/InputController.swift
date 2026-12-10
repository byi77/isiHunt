import IsiHuntCore
import UIKit

/// Port von `src/input/InputController.ts` (nur Touch - die Tastatur war in
/// TS fuer den Test am Rechner da).
///
/// Finger irgendwo auflegen und ziehen - die Figur laeuft zum Finger. Bewusst
/// KEIN "Figur klebt am Finger": So verdeckt die Hand nie das Ziel, und der
/// Sammelradius bleibt sichtbar.
final class InputController {
    /// Aufgelegte Finger in Auflege-Reihenfolge. Der zuletzt aufgesetzte
    /// fuehrt - wie Phasers `activePointer`, das TS zuerst fragt.
    private var touches: [UITouch] = []
    private let space: GameSpace
    private weak var scene: SKSceneLocating?

    init(space: GameSpace, scene: SKSceneLocating) {
        self.space = space
        self.scene = scene
    }

    func began(_ new: Set<UITouch>) {
        touches.append(contentsOf: new)
    }

    func ended(_ gone: Set<UITouch>) {
        touches.removeAll { gone.contains($0) }
    }

    /// Ein Finger, der waehrend einer Pause liegen blieb, darf die Figur
    /// danach nicht losziehen lassen.
    func reset() {
        touches.removeAll()
    }

    /// Bewegungsrichtung mit Laenge 0...1 (`readPointer` in TS).
    func direction(fromX: Double, fromY: Double) -> GamePoint {
        guard let touch = touches.last, let scene else { return GamePoint(x: 0, y: 0) }
        let target = space.gamePoint(scene.locate(touch))
        let dx = target.x - fromX
        let dy = target.y - fromY
        let distance = hypot(dx, dy)

        if distance <= GameConfig.pointerDeadzone { return GamePoint(x: 0, y: 0) }

        // Nahe am Ziel wird abgebremst - verhindert Ueberschwingen am Finger.
        let throttle = PhaserMath.clamp(
            distance / GameConfig.pointerThrottleDistance, GameConfig.pointerThrottleMin, 1
        )
        return GamePoint(x: (dx / distance) * throttle, y: (dy / distance) * throttle)
    }
}

/// Die Szene, gegen die ein Finger gemessen wird. Als Protokoll, damit die
/// Eingabe nicht die ganze `GameScene` kennen muss.
protocol SKSceneLocating: AnyObject {
    func locate(_ touch: UITouch) -> CGPoint
}
