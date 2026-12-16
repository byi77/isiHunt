import Foundation
import Testing
@testable import IsiHuntCore

private func achievement(_ id: String) -> AchievementDef { Achievements.byId[id]! }

@Suite("AchievementProgressSystem")
struct AchievementProgressSystemTests {
    @Test("ordnet historische Tageslauf-IDs korrekt ein und berechnet ihr Ziel")
    func dailyIds() {
        var save = ProgressionFixture.freshSave
        save.totalDailyRuns = 5

        let progress = AchievementProgressSystem.getAchievementProgress(achievement("combo_125"), save)

        #expect(AchievementProgressSystem.achievementCategory(achievement("combo_125")) == .daily)
        #expect(progress.label == "5 / 7 Tagesl\u{E4}ufe")
    }

    @Test("verwendet die fachlichen Score-Ziele statt der alten ID-Zahl")
    func scoreTargets() {
        var save = ProgressionFixture.freshSave
        save.bestScore = 2_750

        let progress = AchievementProgressSystem.getAchievementProgress(achievement("score_5000"), save)

        #expect(progress.target == 3_000)
        #expect(progress.label == "2.750 / 3.000 Punkte")
    }

    @Test("zeigt Run-only-Ziele ehrlich ohne erfundenen Gesamtfortschritt")
    func runOnly() {
        var save = ProgressionFixture.freshSave
        save.collected.legendary = 12

        let progress = AchievementProgressSystem.getAchievementProgress(achievement("legendary_3_run"), save)

        #expect(!progress.trackable)
        #expect(progress.label == "Ziel: 3 legend\u{E4}re in einem Run")
    }

    @Test("markiert das prozentual naechste gesperrte Ziel zentral")
    func nextAchievement() {
        var save = ProgressionFixture.freshSave
        save.bestCombo = 9
        save.unlockedAchievements = ["first_hunt"]

        #expect(AchievementProgressSystem.getNextAchievement(Achievements.all, save)?.id == "combo_10")
    }

    @Test("filtert fast erreichte Ziele ohne freigeschaltete Erfolge einzumischen")
    func nearFilter() {
        var save = ProgressionFixture.freshSave
        save.bestCombo = 9
        save.unlockedAchievements = ["first_hunt"]

        let ids = AchievementProgressSystem.filterAchievements(Achievements.all, save, .near).map(\.id)
        #expect(ids.contains("combo_10"))
        #expect(!ids.contains("first_hunt"))
    }
}

@Suite("AchievementProgressSystem gegen TypeScript")
struct AchievementProgressGoldenTests {
    private static let part = ProgressionFixture.shared.achievementProgress

    // Die Fixtures fuehren noch die 30 Sterne (entfallen mit Schritt 3 des
    // Arena-Umbaus); die Vergleiche lassen sie aus (`ArenaRename.isRetiredStar`).

    @Test("Kategorie jeder Erfolgs-ID")
    func categories() {
        let expected = Self.part.categories.filter { !ArenaRename.isRetiredStar($0.id) }
        #expect(expected.count == Achievements.all.count)
        for entry in expected {
            #expect(AchievementProgressSystem.achievementCategory(achievement(entry.id)) == entry.category, "\(entry.id)")
        }
    }

    @Test("Kategorie-Beschriftung und Symbol")
    func labelsAndIcons() {
        #expect(Self.part.categoryLabels.count == AchievementCategory.allCases.count)
        for category in AchievementCategory.allCases {
            let expected = Self.part.categoryLabels[category.rawValue]
            #expect(AchievementProgressSystem.achievementCategoryLabel(category)
                == expected.map { ArenaRename.categoryLabel($0.label) })
            #expect(AchievementProgressSystem.achievementCategoryIcon(category) == expected?.icon)
        }
    }

    @Test("Fortschritt, Filter und naechstes Ziel ueber viele Staende")
    func progressFiltersNext() throws {
        #expect(Self.part.cases.count >= 25)
        for (index, entry) in Self.part.cases.enumerated() {
            let progress = entry.progress.filter { !ArenaRename.isRetiredStar($0.id) }
            #expect(progress.count == Achievements.all.count)
            for expected in progress {
                let actual = AchievementProgressSystem.getAchievementProgress(achievement(expected.id), entry.save)
                #expect(actual.category == expected.category, "Stand \(index) \(expected.id) category")
                #expect(actual.current == expected.current, "Stand \(index) \(expected.id) current")
                #expect(actual.target == expected.target, "Stand \(index) \(expected.id) target")
                #expect(actual.unit == ArenaRename.unit(expected.unit), "Stand \(index) \(expected.id) unit")
                #expect(actual.trackable == expected.trackable, "Stand \(index) \(expected.id) trackable")
                #expect(actual.label == ArenaRename.unit(expected.label), "Stand \(index) \(expected.id) label")
            }
            for (name, ids) in entry.filters {
                let filter = try #require(AchievementFilter(rawValue: name))
                let actual = AchievementProgressSystem.filterAchievements(Achievements.all, entry.save, filter).map(\.id)
                #expect(actual == ArenaRename.withoutStars(ids), "Stand \(index) Filter \(name)")
            }
            #expect(AchievementProgressSystem.getNextAchievement(Achievements.all, entry.save)?.id == entry.next, "Stand \(index) next")
        }
    }
}
