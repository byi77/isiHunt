import SpriteKit
import UIKit

/// SF Pro Rounded fuer SpriteKit-Beschriftungen.
///
/// `SKLabelNode(fontNamed:)` findet die Systemschrift in ihrer runden Fassung
/// nicht ueber einen Namen; sie kommt nur ueber den Font-Deskriptor. Deshalb
/// laeuft der Text als `attributedText`. Schriften werden je Groesse und
/// Gewicht einmal erzeugt.
@MainActor
enum RoundedText {
    private static var fonts: [String: UIFont] = [:]

    static func font(size: Double, weight: UIFont.Weight) -> UIFont {
        let key = "\(size)|\(weight.rawValue)"
        if let cached = fonts[key] { return cached }
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        let font = base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? base
        fonts[key] = font
        return font
    }

    static func set(
        _ label: SKLabelNode, _ text: String, size: Double, weight: UIFont.Weight, color: UIColor,
        kern: Double = 0
    ) {
        label.attributedText = NSAttributedString(string: text, attributes: [
            .font: font(size: size, weight: weight),
            .foregroundColor: color,
            .kern: kern,
        ])
    }

    static func label() -> SKLabelNode {
        let label = SKLabelNode()
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        return label
    }
}
