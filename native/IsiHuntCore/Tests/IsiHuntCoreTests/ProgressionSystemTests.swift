import Foundation
import Testing
@testable import IsiHuntCore

/// Ein Run ohne Besonderheiten; einzelne Werte je Test ueberschreiben.
private func createRun(
    worldId: String = Worlds.defaultWorldId, score: Int = 0, bestCombo: Int = 0,
    collected: RarityCounts = .empty, totalCollected: Int = 0, xpGained: Int = 0,
    completedAt: String? = nil, durationMs: Double? = nil
) -> RunStats {
    RunStats(
        worldId: worldId, score: score, bestCombo: bestCombo, bestMultiplier: 1, collected: collected,
        totalCollected: totalCollected, missed: 0, xpGained: xpGained, durationMs: durationMs,
        completedAt: completedAt)
}

private func fresh() -> SaveData { ProgressionFixture.freshSave }

@discardableResult
private func apply(_ run: RunStats, _ save: inout SaveData) -> ProgressionResult {
    ProgressionSystem.applyRun(run, to: &save, now: ProgressionFixture.nowDate)
}

private let balance = Balance.shared

// MARK: - Portierte Vitest-Faelle (ProgressionSystem.test.ts, ProgressionInvariant.test.ts)

@Suite("ProgressionSystem: getLevelProgress")
struct LevelProgressTests {
    @Test("meldet den Fortschritt innerhalb des aktuellen Levels")
    func withinLevel() {
        var save = fresh()
        let needed = balance.xpForLevel(1)
        save.level = 1
        save.xp = needed / 2
        let progress = ProgressionSystem.getLevelProgress(save)
        #expect(progress.level == 1)
        #expect(progress.xpNeeded == needed)
        #expect(abs(progress.ratio - 0.5) < 0.05)
    }

    @Test("meldet auf Maximalstufe eine volle Leiste ohne Restbedarf")
    func atMax() {
        var save = fresh()
        save.level = balance.maxLevel
        save.xp = 0
        let progress = ProgressionSystem.getLevelProgress(save)
        #expect(progress.ratio == 1)
        #expect(progress.xpNeeded == 0)
    }
}

@Suite("ProgressionSystem: applyRun Statistik")
struct ApplyRunStatsTests {
    @Test("schreibt Bestwerte nur nach oben")
    func bestValuesOnlyUp() {
        var save = fresh()
        apply(createRun(score: 500, bestCombo: 12), &save)
        apply(createRun(score: 100, bestCombo: 3), &save)
        #expect(save.bestScore == 500)
        #expect(save.bestCombo == 12)
    }

    @Test("summiert Runs, Punkte und Faenge ueber mehrere Runs")
    func sums() {
        var save = fresh()
        let collected = RarityCounts(rare: 2)
        apply(createRun(score: 100, collected: collected), &save)
        apply(createRun(score: 250, collected: collected), &save)
        #expect(save.totalRuns == 2)
        #expect(save.totalScore == 350)
        #expect(save.collected.rare == 4)
    }

    @Test("meldet einen neuen Bestwert nur, wenn er wirklich uebertroffen wurde")
    func newBestOnlyWhenBeaten() {
        var save = fresh()
        #expect(apply(createRun(score: 100), &save).isNewBestScore)
        // Punktgleich ist kein neuer Bestwert.
        #expect(!apply(createRun(score: 100), &save).isNewBestScore)
        #expect(apply(createRun(score: 101), &save).isNewBestScore)
    }

    @Test("merkt sich die zuletzt gespielte Welt")
    func lastWorld() {
        var save = fresh()
        let other = Worlds.all.first { $0.id != Worlds.defaultWorldId } ?? Worlds.all[0]
        apply(createRun(worldId: other.id), &save)
        #expect(save.lastWorldId == other.id)
    }

    @Test("bewahrt den Zeitpunkt eines neuen Bestwerts")
    func recordTime() {
        var save = fresh()
        let recordTime = "2026-08-16T12:34:56.000Z"
        apply(createRun(score: 500, completedAt: recordTime), &save)
        apply(createRun(score: 100, completedAt: "2026-08-17T12:34:56.000Z"), &save)
        #expect(save.bestScoreRecordedAt == recordTime)
    }

    @Test("vergibt Coins fuer eingesammelte Relikte")
    func coinsForRelics() {
        var save = fresh()
        let result = apply(createRun(totalCollected: 7), &save)
        #expect(result.coinsGained >= 20)
        #expect(save.coins == result.coinsGained)
    }
}

@Suite("ProgressionSystem: applyRun Levelaufstieg")
struct ApplyRunLevelTests {
    @Test("steigt nicht auf, solange die XP nicht reichen")
    func belowThreshold() {
        var save = fresh()
        let result = apply(createRun(xpGained: balance.xpForLevel(1) - 1), &save)
        #expect(result.levelsGained == 0)
        #expect(result.newLevel == 1)
        #expect(save.xp == balance.xpForLevel(1) - 1)
    }

    @Test("steigt bei genau erreichter Schwelle auf und faengt bei 0 XP an")
    func exactThreshold() {
        var save = fresh()
        let result = apply(createRun(xpGained: balance.xpForLevel(1)), &save)
        #expect(result.levelsGained == 1)
        #expect(result.newLevel == 2)
        #expect(save.xp == 0)
    }

    @Test("nimmt den XP-Ueberschuss ins naechste Level mit")
    func surplus() {
        var save = fresh()
        apply(createRun(xpGained: balance.xpForLevel(1) + 25), &save)
        #expect(save.xp == 25)
    }

    @Test("erlaubt mehrere Levelaufstiege in einem einzigen Run")
    func multipleLevels() {
        var save = fresh()
        let xp = balance.xpForLevel(1) + balance.xpForLevel(2) + balance.xpForLevel(3)
        let result = apply(createRun(xpGained: xp), &save)
        #expect(result.levelsGained == 3)
        #expect(result.newLevel == 4)
    }

    @Test("vergibt pro Levelaufstieg Coins")
    func coinsPerLevel() {
        var save = fresh()
        let result = apply(createRun(xpGained: balance.xpForLevel(1) + balance.xpForLevel(2)), &save)
        #expect(result.talentPointsGained == 1)
        #expect(result.coinsGained >= 2 * balance.coinsPerLevel)
        #expect(save.coins == result.coinsGained)
    }

    @Test("haelt auf Maximalstufe an und sammelt keine XP mehr an")
    func capsAtMax() {
        var save = fresh()
        save.level = balance.maxLevel
        save.xp = 0
        let result = apply(createRun(xpGained: 999_999), &save)
        #expect(result.newLevel == balance.maxLevel)
        #expect(result.levelsGained == 0)
        #expect(save.xp == 0)
    }
}

@Suite("ProgressionSystem: applyRun Weltenfreischaltung")
struct ApplyRunWorldTests {
    @Test("meldet eine Welt genau in dem Run, der ihr Level erreicht")
    func worldInExactRun() throws {
        var save = fresh()
        let locked = try #require(
            Worlds.all.filter { $0.unlockLevel > 1 }.sorted { $0.unlockLevel < $1.unlockLevel }.first)
        let previousLevel = locked.unlockLevel - 1
        save.level = previousLevel
        save.xp = 0

        let result = apply(createRun(xpGained: balance.xpForLevel(previousLevel)), &save)
        #expect(result.newLevel == locked.unlockLevel)
        #expect(result.unlockedWorldIds.contains(locked.id))

        // Im naechsten Run darf dieselbe Welt nicht erneut gemeldet werden.
        let again = apply(createRun(), &save)
        #expect(!again.unlockedWorldIds.contains(locked.id))
    }

    @Test("meldet mehrere Welten, wenn ein Run ueber mehrere Schwellen traegt")
    func severalWorlds() throws {
        var save = fresh()
        let thresholds = Set(Worlds.all.map(\.unlockLevel)).filter { $0 > 1 }.sorted()
        try #require(thresholds.count >= 2)
        let target = thresholds[1]
        var xp = 0
        for level in 1..<target { xp += balance.xpForLevel(level) }

        let result = apply(createRun(xpGained: xp), &save)
        #expect(result.newLevel == target)
        for world in Worlds.all where world.unlockLevel > 1 && world.unlockLevel <= target {
            #expect(result.unlockedWorldIds.contains(world.id))
        }
    }
}

@Suite("ProgressionSystem: applyRun Achievements")
struct ApplyRunAchievementTests {
    @Test("schaltet ein Achievement nur einmal frei")
    func onlyOnce() {
        var save = fresh()
        let run = createRun(score: 5_000, totalCollected: 50, xpGained: 500)
        let first = apply(run, &save)
        let second = apply(run, &save)
        for id in first.unlockedAchievementIds {
            #expect(!second.unlockedAchievementIds.contains(id))
        }
    }

    @Test("schreibt freigeschaltete Achievements in den Spielstand")
    func persisted() {
        var save = fresh()
        let result = apply(createRun(score: 5_000, totalCollected: 50, xpGained: 500), &save)
        #expect(!result.unlockedAchievementIds.isEmpty)
        for id in result.unlockedAchievementIds {
            #expect(save.unlockedAchievements.contains(id))
        }
    }

    @Test("vergibt fuer hoehere Erfolgsraenge eine hoehere Coin-Belohnung")
    func rankReward() throws {
        var save = fresh()
        let result = apply(createRun(bestCombo: 25), &save)
        let achievementCoins = result.unlockedAchievementIds.reduce(0) {
            $0 + (Achievements.byId[$1]?.coinReward ?? 0)
        }
        #expect(result.unlockedAchievementIds.contains("combo_25"))
        let combo25 = try #require(Achievements.byId["combo_25"])
        #expect(achievementCoins > combo25.coinReward)
        #expect(result.coinsGained >= achievementCoins)
    }
}

@Suite("ProgressionSystem: grantLevels")
struct GrantLevelsTests {
    @Test("hebt das Level und vergibt die zugehoerigen Coins")
    func raises() {
        var save = fresh()
        ProgressionSystem.grantLevels(3, to: &save)
        #expect(save.level == 4)
        #expect(save.coins == 3 * balance.coinsPerLevel)
        #expect(save.talentPoints == 1)
    }

    @Test("geht nie ueber die Maximalstufe hinaus")
    func capped() {
        var save = fresh()
        ProgressionSystem.grantLevels(balance.maxLevel + 50, to: &save)
        #expect(save.level == balance.maxLevel)
    }

    @Test("ignoriert negative Werte, statt Level zu verlieren")
    func negative() {
        var save = fresh()
        ProgressionSystem.grantLevels(5, to: &save)
        ProgressionSystem.grantLevels(-3, to: &save)
        #expect(save.level == 6)
    }
}

@Suite("ProgressionSystem: Talentkaeufe")
struct TalentPurchaseTests {
    @Test("kauft Raenge mit Talentpunkten und setzt sie kostenlos zurueck")
    func buyAndReset() {
        var save = fresh()
        save.talentPoints = 2
        save.coins = 1400

        #expect(ProgressionSystem.purchaseTalent(.reach, in: &save))
        #expect(ProgressionSystem.purchaseTalent(.reach, in: &save))
        #expect(save.talents[.reach] == 2)
        #expect(save.talentPoints == 0)
        #expect(save.coins == 1400)

        #expect(ProgressionSystem.resetTalents(in: &save))
        #expect(save.talents[.reach] == nil)
        #expect(save.talentPoints == 2)
        #expect(save.coins == 1400)
    }

    @Test("verweigert Kaeufe ohne Talentpunkt und Reset ohne Raenge")
    func refused() {
        var save = fresh()
        #expect(!ProgressionSystem.purchaseTalent(.reach, in: &save))
        #expect(!ProgressionSystem.resetTalents(in: &save))
    }

    @Test("laesst Talente und Coins unberuehrt, wenn nichts zu erstatten ist")
    func untouchedOnRefusedReset() {
        var save = fresh()
        save.coins = 0
        save.talentPoints = 2
        let before = save
        #expect(!ProgressionSystem.resetTalents(in: &save))
        #expect(save == before)
        #expect(save.coinsSpent == 0)
    }

    @Test("verweigert einen Kauf ueber den Maximalrang hinaus")
    func maxRank() {
        var save = fresh()
        save.talentPoints = 4
        save.coins = 0
        for _ in 0..<4 { #expect(ProgressionSystem.purchaseTalent(.magnetism, in: &save)) }
        #expect(save.talents[.magnetism] == 4)

        let coinsBefore = save.coins
        #expect(!ProgressionSystem.purchaseTalent(.magnetism, in: &save))
        // Ein verweigerter Kauf darf weder Coins abziehen noch den Rang erhoehen.
        #expect(save.talents[.magnetism] == 4)
        #expect(save.talentPoints == 0)
        #expect(save.coins == coinsBefore)
    }
}

@Suite("ProgressionSystem: Invarianten")
struct ProgressionInvariantTests {
    @Test("laesst keine negativen Run-Werte in Coins, XP, Score oder Sammelstatistik durch")
    func noNegatives() {
        var save = fresh()
        let before = save
        var run = createRun(score: -500, bestCombo: -4, collected: RarityCounts(rare: -10, epic: -7, legendary: -2),
                            totalCollected: -50, xpGained: -10_000, durationMs: -90_000)
        run.missed = -3

        #expect(ProgressionSystem.coinsForRun(run) >= 0)
        apply(run, &save)

        #expect(save.coins >= before.coins)
        #expect(save.xp >= 0)
        #expect(save.totalScore >= before.totalScore)
        #expect(RarityId.allCases.allSatisfy { save.collected[$0] >= 0 })
        #expect(save.totalPlayTimeMs == before.totalPlayTimeMs)
    }

    @Test("nicht endliche Dauer zaehlt als 0 (Swift-Ersatz fuer den NaN-Fall)")
    func nonFiniteDuration() {
        var save = fresh()
        apply(createRun(durationMs: .nan), &save)
        apply(createRun(durationMs: .infinity), &save)
        #expect(save.totalPlayTimeMs == 0)
    }

    @Test("beendet XP-Fortschritt auf Maximalstufe ohne Rest-XP")
    func maxLevelNoRest() {
        var save = fresh()
        save.level = balance.maxLevel
        save.xp = 999_999
        let result = ProgressionSystem.applyDailyBonus(coins: 1_000_000, xp: 1_000_000, to: &save)
        #expect(result.levelsGained == 0)
        #expect(save.level == balance.maxLevel)
        #expect(save.xp == 0)
        #expect(balance.xpForLevel(balance.maxLevel) == 0)
    }

    @Test("Zeitstempel: kaputter oder fehlender Wert faellt auf die uebergebene Uhr")
    func timestampFallback() {
        let now = ProgressionFixture.nowDate
        #expect(ProgressionSystem.normalizedTimestamp(nil, now: now) == "2026-12-09T10:11:12.345Z")
        #expect(ProgressionSystem.normalizedTimestamp("kaputt", now: now) == "2026-12-09T10:11:12.345Z")
        #expect(ProgressionSystem.normalizedTimestamp("", now: now) == "2026-12-09T10:11:12.345Z")
        #expect(ProgressionSystem.normalizedTimestamp("2026-08-19T12:34:56+02:00", now: now) == "2026-08-19T10:34:56.000Z")
    }
}

// MARK: - Goldene Szenarien gegen TypeScript

@Suite("ProgressionSystem gegen TypeScript")
struct ProgressionGoldenTests {
    @Test("Szenarien Schritt fuer Schritt: Ergebnis und kompletter Spielstand")
    func scenarios() throws {
        let fixture = ProgressionFixture.shared
        let now = ProgressionFixture.nowDate
        var stepCount = 0
        for scenario in fixture.scenarios {
            var save = scenario.initial
            for (index, step) in scenario.steps.enumerated() {
                let label = "\(scenario.name) #\(index) \(step.op)"
                switch step.op {
                case "run":
                    let run = try #require(step.run)
                    #expect(ProgressionSystem.previewAchievementIds(save, run) == step.preview, "\(label) preview")
                    #expect(ProgressionSystem.coinsForRun(run) == step.coinsForRun, "\(label) coinsForRun")
                    let result = ProgressionSystem.applyRun(run, to: &save, now: now)
                    #expect(result == step.runResult, "\(label) result")
                case "daily":
                    let result = ProgressionSystem.applyDailyBonus(
                        coins: try #require(step.coins), xp: try #require(step.xp), to: &save)
                    #expect(result == step.bonusResult, "\(label) result")
                case "bot":
                    let result = ProgressionSystem.applyBotVictoryBonus(
                        coins: try #require(step.coins), xp: try #require(step.xp), to: &save)
                    #expect(result == step.bonusResult, "\(label) result")
                case "grantLevels":
                    ProgressionSystem.grantLevels(Int(try #require(step.count)), to: &save)
                case "purchaseTalent":
                    // Eine unbekannte ID gibt es in Swift gar nicht (`TalentId` ist ein
                    // Enum); TS lehnt sie mit `null` ab.
                    let ok = TalentId(rawValue: step.id ?? "").map { ProgressionSystem.purchaseTalent($0, in: &save) } ?? false
                    #expect(ok == step.ok, "\(label) ok")
                case "resetTalents":
                    #expect(ProgressionSystem.resetTalents(in: &save) == step.ok, "\(label) ok")
                default:
                    Issue.record("unbekannte Operation \(step.op)")
                }
                #expect(save == step.save, "\(label) save")
                #expect(ProgressionSystem.getLevelProgress(save) == step.progress, "\(label) progress")
                stepCount += 1
            }
        }
        #expect(stepCount > 300)
    }

    @Test("coinsForRun ueber 170+ Runs inklusive kaputter und Endlos-Runs")
    func coinCases() {
        let cases = ProgressionFixture.shared.coinCases
        #expect(cases.count > 170)
        for (index, entry) in cases.enumerated() {
            #expect(ProgressionSystem.coinsForRun(entry.run) == entry.coins, "Fall \(index)")
        }
    }
}
