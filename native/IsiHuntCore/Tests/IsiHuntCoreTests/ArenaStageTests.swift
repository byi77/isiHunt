import Foundation
import Testing
@testable import IsiHuntCore

@Suite("ArenaStage")
struct ArenaStageTests {
    /// Ausgeschrieben statt aus `Worlds.all` abgeleitet: Der Test soll auch
    /// eine verschobene Reihenfolge dort bemerken, denn die Server-Pruefungen
    /// haengen an den IDs, die Spieler aber an der Stufennummer.
    static let expectedIds = [
        "silberhain", "frostzinne", "glutmark", Worlds.leerenbluteId, "sonnenhort",
        "mondschmiede", "kristallbruch", "sturmgrenze", "lichtkern", "horizonttor",
    ]
    static let unlockLevels = [1, 3, 6, 10, 15, 22, 30, 40, 55, 75]

    @Test("ordnet alle zehn Stufen ihrer Welt zu und zurueck")
    func mapping() {
        #expect(ArenaStage.count == 10)
        #expect(Array(ArenaStage.all) == Array(1...10))
        for (index, id) in Self.expectedIds.enumerated() {
            let stage = index + 1
            #expect(ArenaStage.worldId(stage) == id, "Stufe \(stage)")
            #expect(ArenaStage.stage(of: id) == stage, "\(id)")
            #expect(ArenaStage.unlockLevel(stage) == Self.unlockLevels[index], "Stufe \(stage)")
        }
    }

    @Test("unbekannte Welt-ID zaehlt als Stufe 1 wie Worlds.get")
    func unknownId() {
        #expect(ArenaStage.stage(of: "gibt-es-nicht") == 1)
        #expect(ArenaStage.stage(of: "") == 1)
        #expect(ArenaStage.worldId(ArenaStage.stage(of: "gibt-es-nicht")) == Worlds.get("gibt-es-nicht").id)
        #expect(ArenaStage.name(worldId: "gibt-es-nicht") == "Stufe 1")
    }

    @Test("Stufen ausserhalb des Bereichs werden auf den Rand gezogen")
    func clamping() {
        #expect(ArenaStage.worldId(0) == "silberhain")
        #expect(ArenaStage.worldId(-3) == "silberhain")
        #expect(ArenaStage.worldId(11) == "horizonttor")
        #expect(ArenaStage.isUnlocked(0, level: 99) == false)
        #expect(ArenaStage.isUnlocked(11, level: 99) == false)
    }

    @Test("schaltet je Stufe genau an ihrer Levelgrenze frei")
    func unlockBoundaries() {
        for (index, level) in Self.unlockLevels.enumerated() {
            let stage = index + 1
            #expect(ArenaStage.isUnlocked(stage, level: level), "Stufe \(stage) ab Level \(level)")
            #expect(ArenaStage.highestUnlocked(level: level) == stage, "Level \(level)")
            if level > 1 {
                #expect(!ArenaStage.isUnlocked(stage, level: level - 1), "Stufe \(stage) vor Level \(level)")
                #expect(ArenaStage.highestUnlocked(level: level - 1) == stage - 1, "Level \(level - 1)")
                #expect(ArenaStage.nextLocked(level: level - 1) == stage, "Level \(level - 1)")
            }
        }
        #expect(ArenaStage.nextLocked(level: 75) == nil)
        #expect(ArenaStage.highestUnlocked(level: 100) == 10)
    }

    @Test("Startstufe ist auch fuer Level 0 waehlbar")
    func levelZero() {
        #expect(ArenaStage.highestUnlocked(level: 0) == 1)
    }

    @Test("Anzeigenamen")
    func names() {
        #expect(ArenaStage.name(3) == "Stufe 3")
        #expect(ArenaStage.label(3) == "STUFE 3")
        #expect(ArenaStage.label(worldId: "horizonttor") == "STUFE 10")
        #expect(ArenaStage.shortName(7) == "S7")
    }
}

/// Die eingefrorenen Fixtures (ADR-0050) stammen aus der Zeit der Welten und
/// nennen Weltnamen, wo die App seit dem Arena-Umbau (N-16, Schritt 1) Stufen
/// nennt. Die Fixtures bleiben unangetastet; die Vergleiche uebersetzen den
/// erwarteten Text vorher genau so, wie es die Umbenennung vorsieht. Alles
/// andere am Fixture (Art, Fortschritt, Raenge, IDs) wird unveraendert verglichen.
enum ArenaRename {
    /// "Noch 2 Level bis Eisring" -> "Noch 2 Level bis Stufe 2".
    static func nextGoal(_ goal: NextGoal) -> NextGoal {
        guard goal.kind == .world else { return goal }
        var title = goal.title
        for (index, world) in Worlds.all.enumerated() where title.hasSuffix(" bis \(world.name)") {
            title = String(title.dropLast(world.name.count)) + ArenaStage.name(index + 1)
        }
        let detail = goal.detail.replacingOccurrences(of: "die Welt zu oeffnen", with: "die Stufe zu oeffnen")
        return NextGoal(kind: goal.kind, title: title, detail: detail, current: goal.current, target: goal.target)
    }

    /// Erfolgstexte: Weltnamen der Sterne werden zur Stufe, die vier
    /// Weltenwanderer-Beschreibungen nennen die Stufe direkt.
    static let travellerDescriptions = [
        "world_traveller": "Schalte Stufe 3 frei.",
        "world_traveller_5": "Schalte Stufe 5 frei.",
        "world_traveller_8": "Schalte Stufe 8 frei.",
        "world_traveller_10": "Schalte Stufe 10 frei.",
    ]

    /// Kategorie "WELTEN" heisst jetzt "STUFEN".
    static func categoryLabel(_ label: String) -> String {
        label == "WELTEN" ? "STUFEN" : label
    }

    /// Fortschritt der Weltenwanderer: "1 / 3 Welten" -> "1 / 3 Stufen".
    static func unit(_ text: String) -> String {
        text.hasSuffix("Welten") ? String(text.dropLast("Welten".count)) + "Stufen" : text
    }

    static func achievementText(id: String, _ text: String) -> String {
        if let parsed = WorldStars.parseAchievementId(id) {
            let world = Worlds.get(parsed.def.worldId)
            return text.replacingOccurrences(of: world.name, with: ArenaStage.name(worldId: world.id))
        }
        return text
    }
}
