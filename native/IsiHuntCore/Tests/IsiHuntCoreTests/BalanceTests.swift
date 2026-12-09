import Foundation
import Testing
@testable import IsiHuntCore

@Suite("Balance-Daten und Ableitungen")
struct BalanceTests {
    static let fixture = Fixtures.config["balance"]
    let balance = Balance.shared

    /// Repo-Wurzel aus dem Pfad dieser Datei: Tests/IsiHuntCoreTests -> native/IsiHuntCore -> Repo.
    static let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent() // IsiHuntCoreTests
        .deletingLastPathComponent() // Tests
        .deletingLastPathComponent() // IsiHuntCore
        .deletingLastPathComponent() // native
        .deletingLastPathComponent()

    @Test("Ressource ist Byte fuer Byte das Original aus src/config")
    func resourceMatchesOriginal() throws {
        let original = try Data(contentsOf: Self.repoRoot.appendingPathComponent("src/config/balance-data.json"))
        let bundled = try #require(BalanceData.bundledResourceURL)
        #expect(try Data(contentsOf: bundled) == original)
    }

    @Test("Alle numerischen Exporte von balance.ts")
    func numericExports() {
        let b = balance
        let swift: [String: Double] = [
            "EXPECTED_POINTS_PER_CATCH": b.expectedPointsPerCatch,
            "EXPECTED_XP_PER_CATCH": b.expectedXpPerCatch,
            "EXPECTED_XP_PER_RUN": b.expectedXpPerRun,
            "EXPECTED_COINS_PER_RUN": b.expectedCoinsPerRun,
            "EXPECTED_SCORE_PER_RUN": b.expectedScorePerRun,
            "MAX_LEVEL": Double(b.maxLevel),
            "XP_PER_RUN_REFERENCE": Double(b.xpPerRunReference),
            "XP_GLOBAL_MULTIPLIER": b.xpGlobalMultiplier,
            "COINS_PER_RUN": Double(b.coinsPerRun),
            "COINS_PER_COLLECTION_STEP": Double(b.coinsPerCollectionStep),
            "COLLECTION_STEP_SIZE": b.collectionStepSize,
            "MAX_COLLECTION_BONUS_COINS": Double(b.maxCollectionBonusCoins),
            "RARE_CATCHES_PER_BONUS_COIN": b.rareCatchesPerBonusCoin,
            "EPIC_CATCHES_PER_BONUS_STEP": b.epicCatchesPerBonusStep,
            "EPIC_BONUS_COINS_PER_STEP": Double(b.epicBonusCoinsPerStep),
            "LEGENDARY_BONUS_COINS": Double(b.legendaryBonusCoins),
            "COINS_PER_LEVEL": Double(b.coinsPerLevel),
            "COINS_PER_ACHIEVEMENT": Double(b.coinsPerAchievement),
            "ACHIEVEMENT_COINS_PER_RANK": Double(b.achievementCoinsPerRank),
            "TALENT_RESET_COST": Double(b.talentResetCost),
            "DAILY_LOGIN_BONUS_COINS": Double(b.dailyLoginBonusCoins),
            "DAILY_COMPLETION_BONUS_COINS": Double(b.dailyCompletionBonusCoins),
            "DAILY_COMPLETION_BONUS_XP": Double(b.dailyCompletionBonusXp),
            "DAILY_SCORE_BONUS_STEP": Double(b.dailyScoreBonusStep),
            "DAILY_SCORE_BONUS_COINS": Double(b.dailyScoreBonusCoins),
            "DAILY_SCORE_BONUS_XP": Double(b.dailyScoreBonusXp),
            "DAILY_SCORE_BONUS_MAX_TIERS": Double(b.dailyScoreBonusMaxTiers),
            "BOT_VICTORY_BONUS_XP": Double(b.botVictoryBonusXp),
            "BOT_VICTORY_BONUS_COINS": Double(b.botVictoryBonusCoins),
            "RUN_BONUS_MAX_SCORE_RUNS": b.runBonusMaxScoreRuns,
            "RUN_BONUS_MAX_XP_RUNS": b.runBonusMaxXpRuns,
            "RUN_BONUS_MAX_SCORE": Double(b.runBonusMaxScore),
            "RUN_BONUS_MAX_XP": Double(b.runBonusMaxXp),
            "LEVELS_PER_TALENT_POINT": Double(b.levelsPerTalentPoint),
            "COINS_PER_EXTRA_TALENT_POINT": Double(Balance.coinsPerExtraTalentPoint),
            "COMBO_MULTIPLIER_PER_EXTRA_SERIES": b.comboMultiplierPerExtraSeries,
            "CRIT_MULTIPLIER": b.critMultiplier,
            "BASE_CRIT_CHANCE": b.baseCritChance,
            "SERIES_RAISING_MIN_RARITY_INDEX": Double(b.seriesRaisingMinRarityIndex),
            "TOTAL_TALENT_RANKS": Double(b.totalTalentRanks),
        ]
        let expected = Self.fixture["numbers"].object
        // Ein neuer Export in balance.ts soll hier auffallen, nicht still fehlen.
        #expect(Set(expected.keys) == Set(swift.keys))
        for (key, value) in expected {
            #expect(swift[key] == value.double, "\(key)")
        }
        #expect(b.rarityWeightTotal == Self.fixture["rarityWeightTotal"].double)
    }

    @Test("Levelkurve, Talentpunkte, Erfolgspraemien")
    func curves() {
        let levels = 0..<Self.fixture["xpForLevel"].array.count
        #expect(levels.map { Double(balance.xpForLevel($0)) } == Self.fixture["xpForLevel"].doubles)
        #expect(levels.map { Double(balance.totalXpForLevel($0)) } == Self.fixture["totalXpForLevel"].doubles)
        #expect(levels.map { Double(balance.talentPointsEarnedByLevel($0)) }
            == Self.fixture["talentPointsEarnedByLevel"].doubles)
        let ranks = 0..<Self.fixture["achievementCoinReward"].array.count
        #expect(ranks.map { Double(balance.achievementCoinReward($0)) } == Self.fixture["achievementCoinReward"].doubles)
    }

    @Test("Umrechnung Runs -> XP, Coins, Punkte")
    func runConversions() {
        for entry in Self.fixture["runs"].array {
            let runs = entry["runs"].double
            #expect(Double(balance.xpForRuns(runs)) == entry["xp"].double, "xp \(runs)")
            #expect(Double(balance.coinsForRuns(runs)) == entry["coins"].double, "coins \(runs)")
            #expect(Double(balance.scoreForRuns(runs)) == entry["score"].double, "score \(runs)")
            #expect(Double(balance.balancedCoinCost(runs * 100)) == entry["balancedCoinCost"].double, "cost \(runs)")
        }
    }

    static func tiers(_ value: JSONValue) -> [Balance.RunBonusTier] {
        value.array.map {
            Balance.RunBonusTier(minCount: $0["minCount"].double, scoreRuns: $0["scoreRuns"].double, xpRuns: $0["xpRuns"].double)
        }
    }

    @Test("Abschlusspraemien-Stufen")
    func runBonusTiers() {
        let rarity = Self.fixture["runBonusRarityTiers"].object
        #expect(Set(rarity.keys) == Set(balance.runBonusRarityTierIds.map(\.rawValue)))
        for (key, value) in rarity {
            #expect(balance.runBonusRarityTiers(RarityId(rawValue: key)!) == Self.tiers(value), "\(key)")
        }
        #expect(balance.runBonusSeriesTiers == Self.tiers(Self.fixture["runBonusSeriesTiers"]))
        #expect(balance.runBonusCollectionTiers == Self.tiers(Self.fixture["runBonusCollectionTiers"]))
        #expect([balance.runBonusCompletion] == Self.tiers(.array([Self.fixture["runBonusCompletion"]])))
    }

    @Test("Balance-Snapshot")
    func snapshot() {
        let s = balance.snapshot
        let f = Self.fixture["snapshot"]
        #expect(s.expectedPointsPerCatch == f["expectedPointsPerCatch"].double)
        #expect(s.expectedXpPerCatch == f["expectedXpPerCatch"].double)
        #expect(s.expectedXpPerRun == f["expectedXpPerRun"].double)
        #expect(s.expectedCoinsPerRun == f["expectedCoinsPerRun"].double)
        #expect(s.expectedScorePerRun == f["expectedScorePerRun"].double)
        #expect(Double(s.xpToMaxLevel) == f["xpToMaxLevel"].double)
        #expect(s.runsToMaxLevel == f["runsToMaxLevel"].double)
        #expect(s.totalTalentCost == f["totalTalentCost"].double)
        #expect(s.runsToMaxTalents == f["runsToMaxTalents"].double)
        #expect(Double(s.talentRanks) == f["talentRanks"].double)
        #expect(Double(s.talentPointsAtMaxLevel) == f["talentPointsAtMaxLevel"].double)
    }
}
