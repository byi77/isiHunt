import Foundation

/// Abgeleitete Balance-Werte - Port von `src/config/balance.ts`.
///
/// `balance-data.json` enthaelt die Rohwerte, hier entstehen daraus XP, Coins
/// und Punkte. Zielwerte stehen in Runs statt in Waehrungszahlen, damit eine
/// Aenderung der Einnahmen Kosten und Belohnungen automatisch mitzieht.
///
/// Jede Rechnung behaelt die Operandenreihenfolge der TS-Fassung: Doubles sind
/// nicht assoziativ, und `Math.round` an einer Kante kippt sonst um eine Zahl.
public final class Balance: Sendable {
    /// Die mitgelieferte Kopie von `balance-data.json`.
    public static let shared: Balance = {
        do {
            return Balance(data: try BalanceData.loadBundled())
        } catch {
            // Ohne Balance-Daten gibt es kein Spiel - ein Weiterlaufen mit
            // Ersatzwerten wuerde nur falsche Fortschritte speichern.
            fatalError("balance-data.json nicht ladbar: \(error)")
        }
    }()

    /// Eingefrorene Bezugsgroessen fuer die relative Skalierung.
    ///
    /// Keine Messwerte, sondern die stabile Referenz aus vier simulierten
    /// Startwelt-Runs vor der Zentralisierung (2026-08-19). Wechselt nur nach
    /// einer bewusst dokumentierten Neumessung.
    public enum Baselines {
        public static let capturedAt = "2026-08-19"
        public static let source = "Vier simulierte Startwelt-Runs vor der Zentralisierung"
        public static let expectedXpPerRun = 1_883.985
        public static let expectedCoinsPerRun = 52.186
        public static let expectedScorePerRun = 1_499.07625
    }

    /// Punkte, die `scoreForRuns(1)` vor der Skalierung bedeutet (TS: Literal 1_500).
    public static let scorePerRunReference: Double = 1_500
    /// Veraltete Umrechnung fuer Spielstaende aus der Talentpunkt-Phase.
    public static let coinsPerExtraTalentPoint = 10

    public let data: BalanceData

    public let rarityWeightTotal: Double
    public let expectedPointsPerCatch: Double
    public let expectedXpPerCatch: Double
    public let expectedXpPerRun: Double
    public let expectedCoinsPerRun: Double
    public let expectedScorePerRun: Double
    /// Was der Basis-Gluecktreffer im Mittel auf jeden Fang aufschlaegt - nur
    /// die Grundchance, damit der Massstab nicht an der Talentwahl haengt.
    public let critScoreFactor: Double

    private let xpRunScale: Double
    private let coinRunScale: Double
    private let scoreRunScale: Double

    public init(data: BalanceData) {
        self.data = data
        let rarities = data.rarities.ordered
        let total = rarities.reduce(0.0) { $0 + $1.weight }
        rarityWeightTotal = total
        expectedPointsPerCatch = rarities.reduce(0.0) { $0 + ($1.weight / total) * $1.points }
        expectedXpPerCatch = rarities.reduce(0.0) { $0 + ($1.weight / total) * $1.xp }

        expectedXpPerRun = expectedXpPerCatch * data.run.expectedCatches
            * data.progression.xp.globalMultiplier

        let economy = data.economy
        let sources = economy.sources
        let catches = data.run.economyCatches
        let collectionCoins = Swift.min(
            sources.collection.maxCoins,
            (catches / sources.collection.stepSize) * sources.collection.coinsPerStep
        )
        let rareCoins = (catches * data.rarities.rare.weight) / total / sources.rarity.rareCatchesPerCoin
        let epicCoins = ((catches * data.rarities.epic.weight) / total / sources.rarity.epicCatchesPerStep)
            * sources.rarity.epicCoinsPerStep
        let legendaryCoins = ((catches * data.rarities.legendary.weight) / total)
            * sources.rarity.legendaryCoinsPerCatch
        let coinSum = sources.runBaseCoins + collectionCoins + rareCoins + epicCoins + legendaryCoins
        expectedCoinsPerRun = economy.globalMultiplier * coinSum

        critScoreFactor = 1 + data.talents.baseCritChance * (data.talents.critMultiplier - 1)
        expectedScorePerRun = expectedPointsPerCatch * catches * data.run.referenceComboMultiplier
            * critScoreFactor

        xpRunScale = expectedXpPerRun / Baselines.expectedXpPerRun
        coinRunScale = expectedCoinsPerRun / Baselines.expectedCoinsPerRun
        scoreRunScale = expectedScorePerRun / Baselines.expectedScorePerRun
    }

    // MARK: - Umrechnung Runs -> Zahlen

    public func xpForRuns(_ runs: Double) -> Int {
        Swift.max(0, JS.roundToInt(runs * data.progression.xp.referencePerRun * xpRunScale))
    }

    public func coinsForRuns(_ runs: Double) -> Int {
        Swift.max(0, JS.roundToInt(runs * data.economy.referenceCoinsPerRun * coinRunScale))
    }

    /// Skaliert einen bestehenden Coin-Preis mit der aktuellen Einnahmenrate.
    public func balancedCoinCost(_ referenceCost: Double) -> Int {
        Swift.max(0, JS.roundToInt(referenceCost * coinRunScale))
    }

    public func scoreForRuns(_ runs: Double) -> Int {
        Swift.max(0, JS.roundToInt(runs * Self.scorePerRunReference * scoreRunScale))
    }

    // MARK: - Level

    public var maxLevel: Int { data.progression.maxLevel }

    /// XP fuer den Aufstieg von `level` auf `level + 1`; auf Maximalstufe 0.
    public func xpForLevel(_ level: Int) -> Int {
        if level >= maxLevel { return 0 }
        let curve = data.progression.xp.runsPerLevel
        let l = Double(level)
        let runs: Double
        if l <= curve.rampEnd {
            runs = curve.start + ((curve.settled - curve.start) * (l - 1)) / (curve.rampEnd - 1)
        } else {
            runs = curve.settled + ((curve.max - curve.settled) * (l - curve.rampEnd))
                / (Double(maxLevel) - 1 - curve.rampEnd)
        }
        return xpForRuns(runs)
    }

    /// Gesamt-XP bis zum Beginn eines Levels. Der Admin-Boost im Backend
    /// nutzt denselben Anker in SQL - beide muessen gleich rechnen.
    public func totalXpForLevel(_ level: Int) -> Int {
        let target = Swift.max(1, Swift.min(maxLevel, level))
        var sum = 0
        var current = 1
        while current < target {
            sum += xpForLevel(current)
            current += 1
        }
        return sum
    }

    public var xpPerRunReference: Int { xpForRuns(1) }
    public var xpGlobalMultiplier: Double { data.progression.xp.globalMultiplier }

    // MARK: - Coins und Tagesboni

    private func scaledCoins(_ value: Double) -> Int {
        JS.roundToInt(value * data.economy.globalMultiplier)
    }

    public var coinsPerRun: Int { scaledCoins(data.economy.sources.runBaseCoins) }
    public var coinsPerCollectionStep: Int { scaledCoins(data.economy.sources.collection.coinsPerStep) }
    public var collectionStepSize: Double { data.economy.sources.collection.stepSize }
    public var maxCollectionBonusCoins: Int { scaledCoins(data.economy.sources.collection.maxCoins) }
    public var rareCatchesPerBonusCoin: Double { data.economy.sources.rarity.rareCatchesPerCoin }
    public var epicCatchesPerBonusStep: Double { data.economy.sources.rarity.epicCatchesPerStep }
    public var epicBonusCoinsPerStep: Int { scaledCoins(data.economy.sources.rarity.epicCoinsPerStep) }
    public var legendaryBonusCoins: Int { scaledCoins(data.economy.sources.rarity.legendaryCoinsPerCatch) }
    public var coinsPerLevel: Int { coinsForRuns(data.economy.sources.levelRewardRuns) }
    public var coinsPerAchievement: Int { coinsForRuns(data.economy.sources.achievement.baseRuns) }
    public var achievementCoinsPerRank: Int {
        coinsForRuns(data.economy.sources.achievement.additionalRunsPerRank)
    }
    public var talentResetCost: Int { coinsForRuns(data.economy.sinks.talentResetRuns) }
    public var dailyLoginBonusCoins: Int { coinsForRuns(data.economy.sources.daily.loginRuns) }
    public var dailyCompletionBonusCoins: Int { coinsForRuns(data.economy.sources.daily.completionRuns) }
    public var dailyCompletionBonusXp: Int { xpForRuns(data.progression.xp.dailyCompletionRuns) }
    public var dailyScoreBonusStep: Int { scoreForRuns(1) }
    public var dailyScoreBonusCoins: Int { coinsForRuns(data.economy.sources.daily.scoreTierRuns) }
    public var dailyScoreBonusXp: Int { xpForRuns(data.progression.xp.dailyScoreTierRuns) }
    public var dailyScoreBonusMaxTiers: Int { Int(data.economy.sources.daily.scoreTierCount) }
    /// Bonus fuer einen gewonnenen Bot-Durchgang, ohne normale Run-Progression.
    public var botVictoryBonusXp: Int { xpForRuns(data.progression.xp.botVictoryRuns) }
    public var botVictoryBonusCoins: Int { coinsForRuns(data.economy.sources.botVictoryRuns) }

    public func achievementCoinReward(_ rank: Int) -> Int {
        Swift.max(0, coinsPerAchievement + Swift.max(0, rank - 1) * achievementCoinsPerRank)
    }

    // MARK: - Abschlusspraemien

    /// Stufe mit ihrem Anteil an einem Run. Gerundet wird einmal auf der
    /// Summe, wie `run_bonus()` auf dem Server - sonst nennt der
    /// Ergebnisbildschirm eine andere XP als die, die das Konto bekommt.
    public struct RunBonusTier: Sendable, Equatable {
        public let minCount: Double
        public let scoreRuns: Double
        public let xpRuns: Double
    }

    private static func tiers(_ raw: [BalanceData.RawRunBonusTier]) -> [RunBonusTier] {
        raw.map { RunBonusTier(minCount: $0.minCount ?? $0.minCombo ?? 0, scoreRuns: $0.scoreRuns, xpRuns: $0.xpRuns) }
    }

    public func runBonusRarityTiers(_ rarity: RarityId) -> [RunBonusTier] {
        Self.tiers(data.runBonus.rarityTiers[rarity.rawValue] ?? [])
    }

    /// Alle Seltenheiten, fuer die die Rohdaten Stufen nennen.
    public var runBonusRarityTierIds: [RarityId] {
        RarityId.allCases.filter { data.runBonus.rarityTiers[$0.rawValue] != nil }
    }

    public var runBonusCompletion: RunBonusTier {
        RunBonusTier(minCount: 0, scoreRuns: data.runBonus.completion.scoreRuns, xpRuns: data.runBonus.completion.xpRuns)
    }

    public var runBonusSeriesTiers: [RunBonusTier] { Self.tiers(data.runBonus.seriesTiers) }
    public var runBonusCollectionTiers: [RunBonusTier] { Self.tiers(data.runBonus.collectionTiers) }
    public var runBonusMaxScoreRuns: Double { data.runBonus.maxScoreRuns }
    public var runBonusMaxXpRuns: Double { data.runBonus.maxXpRuns }
    public var runBonusMaxScore: Int { scoreForRuns(data.runBonus.maxScoreRuns) }
    public var runBonusMaxXp: Int { xpForRuns(data.runBonus.maxXpRuns) }

    // MARK: - Talente, Serie, Welten

    /// Nach wie vielen Leveln ein weiterer kostenloser Talentpunkt entsteht.
    public var levelsPerTalentPoint: Int {
        Swift.max(1, Int(data.talents.levelsPerTalentPoint.rounded(.down)))
    }

    /// Verdiente Talentpunkte bis zum angegebenen Level, Level 1 beginnt bei 0.
    public func talentPointsEarnedByLevel(_ level: Int) -> Int {
        Swift.max(0, Swift.max(0, level - 1) / levelsPerTalentPoint)
    }

    /// Gesamtzahl der verteilbaren Talentraenge im aktuellen Talentbaum.
    public var totalTalentRanks: Int { data.talents.maxRanks.values.reduce(0, +) }

    public var comboTiers: [BalanceData.ComboTier] { data.score.comboTiers }
    public var comboMultiplierPerExtraSeries: Double { data.score.comboMultiplierPerExtraSeries }
    public var seriesRaisingMinRarityIndex: Int { data.score.seriesRaisingMinRarityIndex }
    public var seriesAgilityTiers: [BalanceData.SeriesAgilityTier] { data.score.seriesAgilityTiers }
    /// Was ein Gluecktreffer aus einem fertig gewerteten Fang macht.
    public var critMultiplier: Double { data.talents.critMultiplier }
    /// Gluecktreffer-Chance, die jeder Spieler ohne Talent schon hat.
    public var baseCritChance: Double { data.talents.baseCritChance }

    public func worldReward(_ worldId: String) -> BalanceData.WorldReward? {
        data.worlds[worldId]
    }

    // MARK: - Bericht

    public struct Snapshot: Sendable, Equatable {
        public let expectedPointsPerCatch: Double
        public let expectedXpPerCatch: Double
        public let expectedXpPerRun: Double
        public let expectedCoinsPerRun: Double
        public let expectedScorePerRun: Double
        public let xpToMaxLevel: Int
        public let runsToMaxLevel: Double
        public let totalTalentCost: Double
        public let runsToMaxTalents: Double
        public let talentRanks: Int
        public let talentPointsAtMaxLevel: Int
    }

    public var snapshot: Snapshot {
        let xpToMaxLevel = totalXpForLevel(maxLevel)
        let totalTalentCost = 0.0
        return Snapshot(
            expectedPointsPerCatch: expectedPointsPerCatch,
            expectedXpPerCatch: expectedXpPerCatch,
            expectedXpPerRun: expectedXpPerRun,
            expectedCoinsPerRun: expectedCoinsPerRun,
            expectedScorePerRun: expectedScorePerRun,
            xpToMaxLevel: xpToMaxLevel,
            runsToMaxLevel: Double(xpToMaxLevel) / Swift.max(1, expectedXpPerRun),
            totalTalentCost: totalTalentCost,
            runsToMaxTalents: totalTalentCost / Swift.max(1, expectedCoinsPerRun),
            talentRanks: totalTalentRanks,
            talentPointsAtMaxLevel: talentPointsEarnedByLevel(maxLevel)
        )
    }
}
