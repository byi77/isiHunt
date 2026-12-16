import Foundation
import Testing
@testable import IsiHuntCore

/// Teile der Fixture, die direkt in die portierten Codable-Typen dekodiert
/// werden - das prueft zugleich, dass TS-Objekte in Swift lesbar sind.
private struct ConfigTypedFixture: Decodable {
    struct WorldStarRun: Decodable {
        let run: RunStats
        let goalValues: [String: Double]
        let earned: [String]
    }

    struct WorldStarsPart: Decodable {
        let runs: [WorldStarRun]
    }

    struct Check: Decodable {
        let save: SaveData
        let run: RunStats
        let unlocked: [String]
    }

    struct AchievementsPart: Decodable {
        let checks: [Check]
    }

    let worldStars: WorldStarsPart
    let achievements: AchievementsPart

    static let shared: ConfigTypedFixture = {
        do {
            return try JSONDecoder().decode(ConfigTypedFixture.self, from: Fixtures.data("config"))
        } catch {
            fatalError("config.json nicht in Swift-Typen lesbar: \(error)")
        }
    }()
}

@Suite("Erfolge gegen TypeScript")
struct ProgressConfigTests {
    static let config = Fixtures.config

    /// Die Sterne entfielen mit Schritt 3 des Arena-Umbaus. Ihre Metriken
    /// leben in den Tagesauftraegen weiter; die eingefrorenen Runs pruefen
    /// deren Rechnung (`goalValues`), die Sternvergabe (`earned`) entfaellt.
    @Test("Auftragsmetriken je Run (frueher Weltauftrag)")
    func missionMetricRuns() {
        for entry in ConfigTypedFixture.shared.worldStars.runs {
            for (metric, value) in entry.goalValues {
                #expect(DailyMissionSystem.goalValue(DailyMissionMetric(rawValue: metric)!, entry.run) == value, "\(metric)")
            }
        }
    }

    @Test("Erfolgsliste: IDs, Texte, Raenge, Praemien")
    func achievementDefs() {
        let expected = Self.config["achievements"]["all"].array.filter { !ArenaRename.isRetiredStar($0["id"].string) }
        #expect(expected.count == Achievements.all.count)
        for (a, e) in zip(Achievements.all, expected) {
            #expect(a.id == e["id"].string)
            #expect(a.name == ArenaRename.achievementText(id: a.id, e["name"].string), "\(a.id)")
            let description = ArenaRename.travellerDescriptions[a.id]
                ?? ArenaRename.achievementText(id: a.id, e["description"].string)
            #expect(a.description == description, "\(a.id)")
            #expect(Double(a.rank) == e["rank"].double, "\(a.id)")
            #expect(Double(a.coinReward) == e["coinReward"].double, "\(a.id)")
        }
    }

    @Test("Erfolgspruefung fuer echte TS-Spielstaende")
    func achievementChecks() {
        for entry in ConfigTypedFixture.shared.achievements.checks {
            let unlocked = Achievements.all.filter { $0.check(entry.save, entry.run) }.map(\.id)
            #expect(unlocked == ArenaRename.withoutStars(entry.unlocked), "Level \(entry.save.level), Run \(entry.run.worldId)")
        }
    }

    @Test("SaveData-Rundreise behaelt jeden Wert")
    func saveRoundTrip() throws {
        for entry in ConfigTypedFixture.shared.achievements.checks {
            let data = try JSONEncoder().encode(entry.save)
            #expect(try JSONDecoder().decode(SaveData.self, from: data) == entry.save)
        }
    }
}
