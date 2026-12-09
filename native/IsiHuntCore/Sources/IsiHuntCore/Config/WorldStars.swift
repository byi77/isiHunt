import Foundation

/// Drei Sterne je Welt - Port von `src/config/worldStars.ts`.
///
/// Zwei Punkteschwellen und der Weltauftrag. Gespeichert als Erfolge, damit
/// Server, Coins und Geraeteabgleich den bestehenden Weg nehmen. Die Zahlen
/// stehen in `balance-data.json`, weil der Server dieselben Werte liest.
public enum WorldGoalMetric: String, Codable, Sendable {
    case collected, rarePlus, epicPlus, combo, score
}

public struct WorldStarDef: Sendable, Equatable {
    public let worldId: String
    /// ASCII-Kurzname fuer die Erfolgs-ID - Welt-IDs koennen Umlaute tragen.
    public let slug: String
    /// Punkte fuer den ersten und zweiten Stern.
    public let scores: (Double, Double)
    public let goalMetric: WorldGoalMetric
    public let goalTarget: Double
    /// Hebt den Erfolgsrang und damit die Coin-Praemie spaeter Welten an.
    public let rankOffset: Int

    public static func == (lhs: WorldStarDef, rhs: WorldStarDef) -> Bool {
        lhs.worldId == rhs.worldId && lhs.slug == rhs.slug && lhs.scores == rhs.scores
            && lhs.goalMetric == rhs.goalMetric && lhs.goalTarget == rhs.goalTarget
            && lhs.rankOffset == rhs.rankOffset
    }
}

public enum WorldStars {
    public static let starsPerWorld = 3
    private static let filledStar = "\u{2605}"
    private static let emptyStar = "\u{2606}"
    private static let achievementPrefix = "star_"

    /// In Weltreihenfolge. TS nimmt die Schluesselreihenfolge der JSON-Datei;
    /// ein Fixture-Test belegt, dass beide gleich sind.
    public static let all: [WorldStarDef] = {
        let entries = Balance.shared.data.worldStars
        return Worlds.all.compactMap { world in
            guard let entry = entries[world.id] else { return nil }
            guard let metric = WorldGoalMetric(rawValue: entry.goal.metric), entry.scores.count >= 2 else {
                fatalError("worldStars.\(world.id) in balance-data.json ist unvollstaendig")
            }
            return WorldStarDef(
                worldId: world.id, slug: entry.slug, scores: (entry.scores[0], entry.scores[1]),
                goalMetric: metric, goalTarget: entry.goal.target, rankOffset: entry.rankOffset
            )
        }
    }()

    public static func forWorld(_ worldId: String) -> WorldStarDef? {
        all.first { $0.worldId == worldId }
    }

    /// Anzeige des Weltauftrags; Weltauftrag und dritter Stern teilen den Text.
    public static func goalUnit(_ metric: WorldGoalMetric) -> String {
        switch metric {
        case .collected: "Relikte"
        case .rarePlus: "seltene Funde"
        case .epicPlus: "epische Funde"
        case .combo: "Serie"
        case .score: "Punkte"
        }
    }

    public static func describeGoal(_ metric: WorldGoalMetric, _ target: String) -> String {
        switch metric {
        case .collected: "Fange \(target) Relikte in einer Jagd."
        case .rarePlus: "Fange \(target) seltene oder bessere Relikte."
        case .epicPlus: "Fange \(target) epische oder bessere Relikte."
        case .combo: "Erreiche eine Serie von \(target)."
        case .score: "Erreiche \(target) Punkte in einer Jagd."
        }
    }

    /// `star_<slug>_<1..3>`.
    public static func achievementId(_ def: WorldStarDef, star: Int) -> String {
        "\(achievementPrefix)\(def.slug)_\(star)"
    }

    /// Umkehrung von `achievementId` - wie `/^star_([a-z]+)_([1-3])$/` in TS.
    public static func parseAchievementId(_ id: String) -> (def: WorldStarDef, star: Int)? {
        guard id.hasPrefix(achievementPrefix) else { return nil }
        let rest = id.dropFirst(achievementPrefix.count)
        guard let underscore = rest.lastIndex(of: "_") else { return nil }
        let slug = rest[rest.startIndex..<underscore]
        let starText = rest[rest.index(after: underscore)...]
        guard !slug.isEmpty, slug.allSatisfy({ ("a"..."z").contains($0) }),
              starText.count == 1, let star = Int(starText), (1...starsPerWorld).contains(star),
              let def = all.first(where: { $0.slug == slug })
        else { return nil }
        return (def, star)
    }

    /// Stand des Weltauftrags in einem Run. Punkte zaehlen ohne
    /// Abschlusspraemie, damit der Auftrag an der Jagd haengt.
    public static func goalValue(_ metric: WorldGoalMetric, _ run: RunStats) -> Double {
        switch metric {
        case .collected: Double(run.totalCollected)
        case .rarePlus: Double(run.collected.rare + run.collected.epic + run.collected.legendary)
        case .epicPlus: Double(run.collected.epic + run.collected.legendary)
        case .combo: Double(run.bestCombo)
        case .score: Double(run.score - (run.bonus?.score ?? 0))
        }
    }

    /// Ob ein Run den Stern verdient. Endlos-Runden zaehlen nicht - der
    /// Server nimmt sie ueber `submit_endless_round`, das keine Sterne kennt.
    public static func earns(_ def: WorldStarDef, star: Int, _ run: RunStats) -> Bool {
        if run.worldId != def.worldId || run.endlessRound != nil { return false }
        switch star {
        case 1: return Double(run.score) >= def.scores.0
        case 2: return Double(run.score) >= def.scores.1
        case 3: return goalValue(def.goalMetric, run) >= def.goalTarget
        default: return false
        }
    }

    /// Wie viele der drei Sterne einer Welt freigeschaltet sind.
    public static func count(unlockedAchievements: [String], worldId: String) -> Int {
        guard let def = forWorld(worldId) else { return 0 }
        return (1...starsPerWorld).filter { unlockedAchievements.contains(achievementId(def, star: $0)) }.count
    }

    /// Zeile wie "**-" (gefuellte und leere Sterne) fuer Menue und Sammlung.
    public static func label(_ count: Int) -> String {
        let filled = Swift.max(0, Swift.min(starsPerWorld, count))
        return String(repeating: filledStar, count: filled) + String(repeating: emptyStar, count: starsPerWorld - filled)
    }
}
