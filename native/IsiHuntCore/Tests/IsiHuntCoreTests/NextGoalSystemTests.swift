import Foundation
import Testing
@testable import IsiHuntCore

private let shapes = ProgressionFixture.shared.nextGoal.shapes

@Suite("NextGoalSystem")
struct NextGoalSystemTests {
    private func save(_ change: (inout SaveData) -> Void = { _ in }) -> SaveData {
        var save = ProgressionFixture.freshSave
        change(&save)
        return save
    }

    @Test("priorisiert ein sofort kaufbares Talent")
    func buyableTalent() {
        let goal = NextGoalSystem.getNextGoal(save { $0.talentPoints = 1 }, shapes: shapes)
        #expect(goal.kind == .talent)
        #expect(goal.title.contains("Reichweite"))
        #expect(goal.detail.contains("Rang 1"))
    }

    @Test("zeigt das erste Talentziel vor einem nahen Gebiet")
    func firstTalentBeforeWorld() {
        let goal = NextGoalSystem.getNextGoal(save { $0.level = 1; $0.coins = 0 }, shapes: shapes)
        #expect(goal.kind == .talent)
        #expect(goal.title.contains("Reichweite"))
    }

    @Test("zeigt den fehlenden Talentpunkt fuer den naechsten Talent-Rang")
    func missingTalentPoint() {
        let goal = NextGoalSystem.getNextGoal(save { $0.level = 7; $0.coins = 100 }, shapes: shapes)
        #expect(goal.kind == .talent)
        #expect(goal.title.contains("1 Talentpunkt"))
    }

    @Test("faellt nach vollstaendigem Talent- und Formen-Ausbau auf den Tageslauf zurueck")
    func dailyFallback() {
        let all = save {
            $0.level = 100
            $0.talents = [
                .reach: 5, .swiftness: 5, .magnetism: 4, .endurance: 4, .focus: 4, .prospector: 3,
                .insight: 5, .fortune: 5, .resonance: 3, .shield: 3, .luck: 5,
            ]
            $0.ownedShipShapes = shapes.map(\.id)
        }
        #expect(NextGoalSystem.getNextGoal(all, shapes: shapes).kind == .daily)
    }
}

@Suite("NextGoalSystem gegen TypeScript")
struct NextGoalGoldenTests {
    @Test("Ziel ueber viele Staende: Art, Texte und Fortschritt")
    func cases() {
        let part = ProgressionFixture.shared.nextGoal
        #expect(part.cases.count > 200)
        var kinds = Set<NextGoalKind>()
        for (index, entry) in part.cases.enumerated() {
            let goal = NextGoalSystem.getNextGoal(entry.save, shapes: part.shapes)
            #expect(goal == ArenaRename.nextGoal(entry.goal), "Fall \(index) Level \(entry.save.level)")
            kinds.insert(goal.kind)
        }
        #expect(kinds.count == 5)
    }
}
