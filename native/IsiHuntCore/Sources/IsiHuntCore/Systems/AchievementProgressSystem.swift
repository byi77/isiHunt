import Foundation

/// Zentrale Kategorien und Fortschrittswerte fuer die Erfolgsanzeige - Port
/// von `src/systems/AchievementProgressSystem.ts`.

public enum AchievementCategory: String, Codable, Sendable, CaseIterable {
    case combo, collection, score, worlds, playtime, talents, daily, special
}

public enum AchievementFilter: Equatable, Sendable {
    case all, near, open, unlocked
    case category(AchievementCategory)

    /// Die Schluessel der TS-Fassung (`'all' | 'near' | ... | AchievementCategory`).
    public init?(rawValue: String) {
        switch rawValue {
        case "all": self = .all
        case "near": self = .near
        case "open": self = .open
        case "unlocked": self = .unlocked
        default:
            guard let category = AchievementCategory(rawValue: rawValue) else { return nil }
            self = .category(category)
        }
    }
}

public struct AchievementProgress: Codable, Sendable, Equatable {
    public let category: AchievementCategory
    public let current: Int
    public let target: Int
    public let unit: String
    /// Run-only-Achievements haben ohne einen laufenden Run keinen falschen Wert.
    public let trackable: Bool
    public let label: String
}

public enum AchievementProgressSystem {
    // Anzeigeziele, die von der ID-Zahl abweichen. Wie in TS hier und nicht in
    // `Config/`: Es sind Anzeigewerte, keine Balance; die Freischaltung
    // bleibt in `Achievements`.
    private static let scoreTargets: [String: Double] = [
        "score_1000": 1_000,
        "score_5000": 3_000,
        "score_15000": 6_000,
        "score_30000": 10_000,
        "score_60000": 16_000,
        "score_100000": 24_000,
        "score_150000": 35_000,
    ]

    /// Minuten.
    private static let playtimeTargets: [String: Double] = [
        "playtime_hour": 60,
        "playtime_five_hours": 300,
        "playtime_ten_hours": 600,
    ]

    private static let msPerMinute: Double = 60_000
    private static let defaultPlaytimeTargetMinutes: Double = 60
    private static let dailyWeekTarget: Double = 7
    private static let dailyMonthTarget: Double = 30
    private static let legendaryRunTarget: Double = 3
    private static let defaultWorldTravellerTarget: Double = 3
    /// Ab diesem Anteil gilt ein Ziel als "fast erreicht".
    private static let nearRatio = 0.75

    private struct Raw {
        var current: Double
        var target: Double
        var unit: String
        var trackable: Bool
    }

    /// Wie `id.match(/_(\d+)$/)`: ASCII-Ziffern hinter dem letzten Unterstrich.
    private static func numberSuffix(_ id: String, fallback: Double) -> Double {
        guard let underscore = id.lastIndex(of: "_") else { return fallback }
        let digits = id[id.index(after: underscore)...]
        guard !digits.isEmpty, digits.allSatisfy({ $0.isASCII && $0.isNumber }), let value = Double(digits) else {
            return fallback
        }
        return value
    }

    /// Obergrenze, die ein Double noch exakt als Int darstellt; `Int(1e300)`
    /// wuerde abstuerzen, JS rechnet dort einfach weiter.
    private static let maxExactDouble: Double = 9_007_199_254_740_992

    private static func clampedInt(_ value: Double) -> Int {
        Int(Swift.min(maxExactDouble, value))
    }

    private static func totalRelics(_ save: SaveData) -> Double {
        Double(save.collected.total)
    }

    private static func totalTalentRanks(_ save: SaveData) -> Double {
        save.talents.raw.values.reduce(0, +)
    }

    /// IDs, deren historische Namen nicht zu ihrer fachlichen Kategorie passen.
    public static func achievementCategory(_ achievement: AchievementDef) -> AchievementCategory {
        let id = achievement.id
        if id == "combo_125" || id == "combo_150" { return .daily }
        if id.hasPrefix("combo_") { return .combo }
        if id.hasPrefix("score_") { return .score }
        if id.hasPrefix("rare_") || id.hasPrefix("epic_") || id.hasPrefix("legendary_")
            || id.hasPrefix("collector_")
        {
            return id == "legendary_3_run" ? .special : .collection
        }
        if id.hasPrefix("level_") || id.hasPrefix("world_traveller") || id.hasPrefix("star_") {
            return .worlds
        }
        if id.hasPrefix("playtime_") { return .playtime }
        if id.hasPrefix("talents_") { return .talents }
        return .special
    }

    public static func achievementCategoryLabel(_ category: AchievementCategory) -> String {
        switch category {
        case .combo: "KOMBO"
        case .collection: "SAMMLUNG"
        case .score: "PUNKTE"
        case .worlds: "WELTEN"
        case .playtime: "SPIELZEIT"
        case .talents: "TALENTE"
        case .daily: "TAGESZIEL"
        case .special: "SPEZIAL"
        }
    }

    /// Als Unicode-Escapes, damit die Quelle ASCII bleibt.
    public static func achievementCategoryIcon(_ category: AchievementCategory) -> String {
        switch category {
        case .combo: "\u{2726}"
        case .collection: "\u{25C6}"
        case .score: "\u{2605}"
        case .worlds: "\u{25C9}"
        case .playtime: "\u{25F7}"
        case .talents: "\u{2B21}"
        case .daily: "\u{2600}"
        case .special: "\u{2727}"
        }
    }

    /// Filtert nur die Anzeige; IDs und gespeicherte Freischaltungen bleiben gleich.
    public static func filterAchievements(
        _ achievements: [AchievementDef], _ save: SaveData, _ filter: AchievementFilter
    ) -> [AchievementDef] {
        achievements.filter { achievement in
            let unlocked = save.unlockedAchievements.contains(achievement.id)
            switch filter {
            case .all: return true
            case .open: return !unlocked
            case .unlocked: return unlocked
            case .near:
                let progress = getAchievementProgress(achievement, save)
                return !unlocked && progress.trackable
                    && Double(progress.current) / Double(progress.target) >= nearRatio
            case .category(let category):
                return getAchievementProgress(achievement, save).category == category
            }
        }
    }

    /// Liefert das noch gesperrte Ziel mit dem kleinsten verbleibenden Anteil.
    public static func getNextAchievement(_ achievements: [AchievementDef], _ save: SaveData) -> AchievementDef? {
        var best: (achievement: AchievementDef, remaining: Double)?
        for achievement in achievements where !save.unlockedAchievements.contains(achievement.id) {
            let progress = getAchievementProgress(achievement, save)
            let remaining = progress.trackable
                ? Swift.max(0, Double(progress.target - progress.current)) / Double(progress.target)
                : 1
            // Strikt kleiner: Bei Gleichstand gewinnt die fruehere Position,
            // wie bei der stabilen Sortierung in TS.
            if best == nil || remaining < best!.remaining { best = (achievement, remaining) }
        }
        return best?.achievement
    }

    private static func progressFor(_ achievement: AchievementDef, _ save: SaveData) -> Raw {
        let id = achievement.id

        if id == "first_hunt" {
            return Raw(current: Double(save.totalRuns), target: 1, unit: "Runs", trackable: true)
        }

        if id.hasPrefix("combo_") && id != "combo_125" && id != "combo_150" {
            return Raw(
                current: Double(save.bestCombo), target: numberSuffix(id, fallback: 1), unit: "Combo", trackable: true)
        }

        if id == "combo_125" || id == "combo_150" {
            let target = id == "combo_125" ? dailyWeekTarget : dailyMonthTarget
            return Raw(current: Double(save.totalDailyRuns), target: target, unit: "Tagesl\u{E4}ufe", trackable: true)
        }

        if id.hasPrefix("score_") {
            return Raw(
                current: Double(save.bestScore),
                target: scoreTargets[id] ?? numberSuffix(id, fallback: 1),
                unit: "Punkte",
                trackable: true
            )
        }

        if id.hasPrefix("rare_") || id.hasPrefix("epic_") || id.hasPrefix("legendary_") {
            let rarity: RarityId = id.hasPrefix("rare_") ? .rare : id.hasPrefix("epic_") ? .epic : .legendary
            let target = id == "legendary_3_run"
                ? legendaryRunTarget : id.hasSuffix("_first") ? 1 : numberSuffix(id, fallback: 1)
            return Raw(
                current: Double(save.collected[rarity]),
                target: target,
                unit: id == "legendary_3_run" ? "legend\u{E4}re in einem Run" : "\(rarity.rawValue) Relikte",
                trackable: id != "legendary_3_run"
            )
        }

        if id.hasPrefix("collector_") {
            return Raw(
                current: totalRelics(save), target: numberSuffix(id, fallback: 1), unit: "Relikte", trackable: true)
        }

        if id.hasPrefix("level_") {
            return Raw(
                current: Double(save.level), target: numberSuffix(id, fallback: 1), unit: "Level", trackable: true)
        }

        if id.hasPrefix("world_traveller") {
            return Raw(
                current: Double(Worlds.unlocked(level: save.level).count),
                target: numberSuffix(id, fallback: defaultWorldTravellerTarget),
                unit: "Welten",
                trackable: true
            )
        }

        // Sterne haengen an einem einzelnen Run; der Spielstand kennt keinen
        // Fortschritt dorthin, nur das Ziel.
        if let worldStar = WorldStars.parseAchievementId(id) {
            let def = worldStar.def
            if worldStar.star == 3 {
                return Raw(
                    current: 0, target: def.goalTarget, unit: WorldStars.goalUnit(def.goalMetric), trackable: false)
            }
            let target = worldStar.star == 1 ? def.scores.0 : def.scores.1
            return Raw(current: 0, target: target, unit: "Punkte", trackable: false)
        }

        if id.hasPrefix("playtime_") {
            return Raw(
                current: (save.totalPlayTimeMs / msPerMinute).rounded(.down),
                target: playtimeTargets[id] ?? defaultPlaytimeTargetMinutes,
                unit: "Minuten",
                trackable: true
            )
        }

        if id.hasPrefix("talents_") {
            return Raw(
                current: totalTalentRanks(save), target: numberSuffix(id, fallback: 1), unit: "R\u{E4}nge",
                trackable: true)
        }

        if id.hasPrefix("runs_") {
            return Raw(
                current: Double(save.totalRuns), target: numberSuffix(id, fallback: 1), unit: "Runs", trackable: true)
        }

        if id.hasPrefix("clean_run_") {
            return Raw(
                current: 0, target: numberSuffix(id, fallback: 1), unit: "Relikte in einem Run", trackable: false)
        }

        return Raw(current: 0, target: 1, unit: "Ziel", trackable: false)
    }

    public static func getAchievementProgress(_ achievement: AchievementDef, _ save: SaveData) -> AchievementProgress {
        let category = achievementCategory(achievement)
        let raw = progressFor(achievement, save)
        let current = clampedInt(Swift.max(0, raw.current.rounded(.down)))
        let target = clampedInt(Swift.max(1, raw.target.rounded(.down)))
        func format(_ value: Int) -> String { Achievements.formatGerman(Double(value)) }
        let value = raw.trackable
            ? "\(format(Swift.min(current, target))) / \(format(target))"
            : "Ziel: \(format(target))"

        return AchievementProgress(
            category: category,
            current: current,
            target: target,
            unit: raw.unit,
            trackable: raw.trackable,
            label: "\(value) \(raw.unit)"
        )
    }
}
