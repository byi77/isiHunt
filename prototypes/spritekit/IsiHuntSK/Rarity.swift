import UIKit

struct Rarity {
    let name: String
    let color: UIColor
    let points: Int
    let weight: Double
    let lifetimeMs: Double
    let drift: CGFloat
    let radius: CGFloat
}

enum Rarities {
    static let all: [Rarity] = [
        Rarity(name: "Schlicht", color: UIColor(hex: 0x9d9d9d), points: 5, weight: 34, lifetimeMs: 5200, drift: 30, radius: 30),
        Rarity(name: "Gewoehnlich", color: UIColor(hex: 0xffffff), points: 10, weight: 28, lifetimeMs: 4600, drift: 45, radius: 30),
        Rarity(name: "Ungewoehnlich", color: UIColor(hex: 0x1eff00), points: 25, weight: 20, lifetimeMs: 3800, drift: 70, radius: 32),
        Rarity(name: "Selten", color: UIColor(hex: 0x0070dd), points: 60, weight: 11, lifetimeMs: 3000, drift: 105, radius: 34),
        Rarity(name: "Episch", color: UIColor(hex: 0xa335ee), points: 150, weight: 5.5, lifetimeMs: 2400, drift: 140, radius: 38),
        Rarity(name: "Legendaer", color: UIColor(hex: 0xff8000), points: 400, weight: 1.5, lifetimeMs: 2000, drift: 190, radius: 44),
    ]

    private static let totalWeight = all.reduce(0) { $0 + $1.weight }

    /// Gleiches Verfahren wie rarities.ts: Gewichte der Reihe nach vom Los abziehen.
    static func roll(_ unit: Double) -> Int {
        var ticket = unit * totalWeight
        for (index, rarity) in all.enumerated() {
            ticket -= rarity.weight
            if ticket <= 0 { return index }
        }
        return all.count - 1
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xff) / 255,
            green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255,
            alpha: 1)
    }
}
