import Foundation

/// Codable-Abbild von `Resources/balance-data.json` - der einzigen Quelle der
/// Balance-Zahlen; Web-Client und `balance:sync` lesen dieselbe Datei.
///
/// Die Datei bleibt die einzige Quelle der Balance-Zahlen (ADR-0043). Das Paket
/// liest eine Byte-gleiche Kopie aus `Resources/` - ein Test vergleicht beide.
/// Zahlen sind durchgehend `Double`, weil TS sie als `number` fuehrt und jede
/// abgeleitete Rechnung bitgleich bleiben soll.
public struct BalanceData: Codable, Sendable {
    public struct Run: Codable, Sendable {
        public let expectedCatches: Double
        public let economyCatches: Double
        public let referenceComboMultiplier: Double
    }

    public struct RarityBalance: Codable, Sendable {
        public let points: Double
        public let xp: Double
        public let weight: Double
    }

    /// Feste Felder statt Dictionary: Die Reihenfolge der Seltenheiten
    /// bestimmt die Summationsreihenfolge der Gewichte - und damit die
    /// letzten Bits von `EXPECTED_*`.
    public struct Rarities: Codable, Sendable {
        public let poor: RarityBalance
        public let common: RarityBalance
        public let uncommon: RarityBalance
        public let rare: RarityBalance
        public let epic: RarityBalance
        public let legendary: RarityBalance

        /// In JSON- und Anzeigereihenfolge (schlicht -> legendaer).
        public var ordered: [RarityBalance] { [poor, common, uncommon, rare, epic, legendary] }
    }

    public struct ComboTier: Codable, Sendable, Equatable {
        public let minCombo: Double
        public let multiplier: Double
    }

    public struct SeriesAgilityTier: Codable, Sendable, Equatable {
        public let minCombo: Double
        public let speedBonus: Double
        public let accelResponse: Double
    }

    public struct Score: Codable, Sendable {
        public let seriesRaisingMinRarityIndex: Int
        public let comboTiers: [ComboTier]
        public let comboMultiplierPerExtraSeries: Double
        public let seriesAgilityTiers: [SeriesAgilityTier]
    }

    /// Roh-Stufe der Abschlusspraemie; je nach Liste mit `minCount` oder `minCombo`.
    public struct RawRunBonusTier: Codable, Sendable {
        public let minCount: Double?
        public let minCombo: Double?
        public let scoreRuns: Double
        public let xpRuns: Double
    }

    public struct RunBonusCompletion: Codable, Sendable {
        public let scoreRuns: Double
        public let xpRuns: Double
    }

    public struct RunBonus: Codable, Sendable {
        public let completion: RunBonusCompletion
        public let rarityTiers: [String: [RawRunBonusTier]]
        public let seriesTiers: [RawRunBonusTier]
        public let collectionTiers: [RawRunBonusTier]
        public let maxScoreRuns: Double
        public let maxXpRuns: Double
    }

    public struct WorldReward: Codable, Sendable {
        public let scoreMultiplier: Double
        public let xpMultiplier: Double
        public let lootPromotion: Double
    }

    /// Ein Auftrag im Pool der Tagesauftraege: Metrik und Grundziel.
    public struct DailyMissionEntry: Codable, Sendable {
        public let metric: String
        public let target: Double
    }

    /// Der Server liest denselben Block (`balance_config()->'dailyMissions'`)
    /// und waehlt daraus mit derselben Rechnung - die Reihenfolge des Pools
    /// ist deshalb Teil der Auswahl.
    public struct DailyMissions: Codable, Sendable {
        public let perDay: Int
        public let pool: [DailyMissionEntry]
    }

    public struct RunsPerLevel: Codable, Sendable {
        public let start: Double
        public let settled: Double
        public let max: Double
        public let rampEnd: Double
    }

    public struct ProgressionXp: Codable, Sendable {
        public let referencePerRun: Double
        public let globalMultiplier: Double
        public let runsPerLevel: RunsPerLevel
        public let dailyCompletionRuns: Double
        public let dailyScoreTierRuns: Double
        public let botVictoryRuns: Double
    }

    public struct Progression: Codable, Sendable {
        public let maxLevel: Int
        public let xp: ProgressionXp
    }

    public struct Collection: Codable, Sendable {
        public let stepSize: Double
        public let coinsPerStep: Double
        public let maxCoins: Double
    }

    public struct RaritySources: Codable, Sendable {
        public let rareCatchesPerCoin: Double
        public let epicCatchesPerStep: Double
        public let epicCoinsPerStep: Double
        public let legendaryCoinsPerCatch: Double
    }

    public struct AchievementSource: Codable, Sendable {
        public let baseRuns: Double
        public let additionalRunsPerRank: Double
    }

    public struct DailySource: Codable, Sendable {
        public let loginRuns: Double
        public let completionRuns: Double
        public let scoreTierRuns: Double
        public let scoreTierCount: Double
    }

    /// Laeufe je Auftrag, fuer alle drei eines Tages und je Serientag.
    public struct DailyMissionSource: Codable, Sendable {
        public let missionRuns: Double
        public let allRuns: Double
        public let streakRunsPerDay: Double
        public let streakMaxDays: Int
    }

    public struct Sources: Codable, Sendable {
        public let runBaseCoins: Double
        public let levelRewardRuns: Double
        public let collection: Collection
        public let rarity: RaritySources
        public let achievement: AchievementSource
        public let daily: DailySource
        public let dailyMission: DailyMissionSource
        public let botVictoryRuns: Double
    }

    public struct Sinks: Codable, Sendable {
        public let talentCosts: [Double]
        public let talentResetRuns: Double
        public let shopPriceScale: Bool
    }

    public struct Economy: Codable, Sendable {
        public let globalMultiplier: Double
        public let referenceCoinsPerRun: Double
        public let sources: Sources
        public let sinks: Sinks
    }

    public struct Talents: Codable, Sendable {
        public let levelsPerTalentPoint: Double
        public let capstoneRankMultiplier: Double
        public let magnetRadiusCapstoneRankMultiplier: Double
        public let reachRadiusPerRank: Double
        public let swiftnessSpeedPerRank: Double
        public let magnetRadiusPerRank: Double
        public let magnetPullSpeedPerRank: Double
        public let enduranceSecondsPerRank: Double
        public let focusComboMsPerRank: Double
        public let prospectorPromotionChancePerRank: Double
        public let insightXpPerRank: Double
        public let fortuneScorePerRank: Double
        public let resonanceSeriesMultiplierPerRank: Double
        public let shieldObstacleResistancePerRank: Double
        public let baseCritChance: Double
        public let luckCritChancePerRank: Double
        public let critMultiplier: Double
        public let maxRanks: [String: Int]
    }

    public let run: Run
    public let rarities: Rarities
    public let score: Score
    public let runBonus: RunBonus
    /// Schluessel = Welt-ID. Reihenfolge liefert `Worlds.all`, nicht das Dictionary.
    public let worlds: [String: WorldReward]
    public let dailyMissions: DailyMissions
    public let progression: Progression
    public let economy: Economy
    public let talents: Talents
}

public enum BalanceDataError: Error {
    case resourceMissing
}

extension BalanceData {
    /// Ort der mitgelieferten Kopie - der Gleichheitstest liest genau diese Datei.
    public static var bundledResourceURL: URL? {
        Bundle.module.url(forResource: "balance-data", withExtension: "json")
    }

    /// Laedt die mitgelieferte Kopie aus dem Paket-Bundle.
    public static func loadBundled() throws -> BalanceData {
        guard let url = bundledResourceURL else {
            throw BalanceDataError.resourceMissing
        }
        return try JSONDecoder().decode(BalanceData.self, from: Data(contentsOf: url))
    }
}
