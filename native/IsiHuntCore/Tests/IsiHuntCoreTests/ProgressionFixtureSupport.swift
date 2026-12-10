import Foundation
@testable import IsiHuntCore

/// `progression.json`, in die Swift-Typen dekodiert. Einmal geladen; ein
/// Dekodierfehler heisst, dass TS-Daten in Swift nicht lesbar sind.
struct ProgressionFixture: Decodable {
    struct Step: Decodable {
        let op: String
        let run: RunStats?
        let coins: Double?
        let xp: Double?
        let count: Double?
        let id: String?
        let shape: String?
        let color: String?
        let aura: String?
        let preview: [String]?
        let coinsForRun: Int?
        let runResult: ProgressionResult?
        let bonusResult: BonusGrantResult?
        let ok: Bool?
        let save: SaveData
        let progress: LevelProgress

        private enum CodingKeys: String, CodingKey {
            case op, run, coins, xp, count, id, shape, color, aura, preview, coinsForRun, result, ok, save, progress
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            op = try c.decode(String.self, forKey: .op)
            run = try c.decodeIfPresent(RunStats.self, forKey: .run)
            coins = try c.decodeIfPresent(Double.self, forKey: .coins)
            xp = try c.decodeIfPresent(Double.self, forKey: .xp)
            count = try c.decodeIfPresent(Double.self, forKey: .count)
            id = try c.decodeIfPresent(String.self, forKey: .id)
            shape = try c.decodeIfPresent(String.self, forKey: .shape)
            color = try c.decodeIfPresent(String.self, forKey: .color)
            aura = try c.decodeIfPresent(String.self, forKey: .aura)
            preview = try c.decodeIfPresent([String].self, forKey: .preview)
            coinsForRun = try c.decodeIfPresent(Int.self, forKey: .coinsForRun)
            ok = try c.decodeIfPresent(Bool.self, forKey: .ok)
            save = try c.decode(SaveData.self, forKey: .save)
            progress = try c.decode(LevelProgress.self, forKey: .progress)
            if op == "run" {
                runResult = try c.decode(ProgressionResult.self, forKey: .result)
                bonusResult = nil
            } else if op == "daily" || op == "bot" {
                bonusResult = try c.decode(BonusGrantResult.self, forKey: .result)
                runResult = nil
            } else {
                runResult = nil
                bonusResult = nil
            }
        }
    }

    struct Scenario: Decodable {
        let name: String
        let initial: SaveData
        let steps: [Step]
    }

    struct CoinCase: Decodable {
        let run: RunStats
        let coins: Int
    }

    struct AchievementCase: Decodable {
        let save: SaveData
        let progress: [AchievementProgressEntry]
        let filters: [String: [String]]
        let next: String?
    }

    struct AchievementProgressEntry: Decodable {
        let id: String
        let category: AchievementCategory
        let current: Int
        let target: Int
        let unit: String
        let trackable: Bool
        let label: String
    }

    struct CategoryEntry: Decodable {
        let id: String
        let category: AchievementCategory
    }

    struct CategoryLabel: Decodable {
        let label: String
        let icon: String
    }

    struct AchievementPart: Decodable {
        let cases: [AchievementCase]
        let categories: [CategoryEntry]
        let categoryLabels: [String: CategoryLabel]
    }

    struct NextGoalCase: Decodable {
        let save: SaveData
        let goal: NextGoal
    }

    struct NextGoalPart: Decodable {
        let shapes: [ShapeOffer]
        let cases: [NextGoalCase]
    }

    struct RewardConstants: Decodable {
        let maxCoins: Int
        let maxLevel: Int
        let maxBoostApplications: Int
        let xpFactors: [Double]
    }

    struct RewardCase: Decodable {
        let input: PackageJSON
        let result: JSONValue
    }

    struct RewardPart: Decodable {
        let constants: RewardConstants
        let cases: [RewardCase]
    }

    let now: String
    let maxLevel: Int
    let scenarios: [Scenario]
    let coinCases: [CoinCase]
    let achievementProgress: AchievementPart
    let nextGoal: NextGoalPart
    let rewardPackage: RewardPart

    static let shared: ProgressionFixture = {
        do {
            return try JSONDecoder().decode(ProgressionFixture.self, from: Fixtures.data("progression"))
        } catch {
            fatalError("progression.json nicht in Swift-Typen lesbar: \(error)")
        }
    }()

    /// Der Stand eines frischen Spielers - das TS-`createDefaultSave()`.
    static var freshSave: SaveData { shared.scenarios[0].initial }

    static var nowDate: Date {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: shared.now)!
    }
}
