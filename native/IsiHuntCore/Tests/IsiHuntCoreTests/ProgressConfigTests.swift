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

@Suite("Weltsterne und Erfolge gegen TypeScript")
struct ProgressConfigTests {
    static let config = Fixtures.config

    @Test("Sterndefinitionen in derselben Reihenfolge")
    func worldStarDefs() {
        let f = Self.config["worldStars"]
        let expected = f["all"].array
        #expect(expected.count == WorldStars.all.count)
        for (d, e) in zip(WorldStars.all, expected) {
            #expect(d.worldId == e["worldId"].string)
            #expect(d.slug == e["slug"].string)
            #expect([d.scores.0, d.scores.1] == e["scores"].doubles)
            #expect(d.goalMetric.rawValue == e["goal"]["metric"].string)
            #expect(d.goalTarget == e["goal"]["target"].double)
            #expect(Double(d.rankOffset) == e["rankOffset"].double)
        }
        let ids = WorldStars.all.flatMap { d in (1...3).map { WorldStars.achievementId(d, star: $0) } }
        #expect(ids == f["achievementIds"].strings)
        for e in f["parse"].array {
            let parsed = WorldStars.parseAchievementId(e["id"].string)
            #expect(parsed?.def.worldId == e["worldId"].optionalString, "\(e["id"].string)")
            #expect(parsed.map { Double($0.star) } == (e["star"] == .null ? nil : e["star"].double))
        }
        for e in f["labels"].array {
            #expect(WorldStars.label(e["count"].int) == e["label"].string)
        }
        for e in f["counts"].array {
            #expect(Double(WorldStars.count(unlockedAchievements: e["unlocked"].strings, worldId: e["worldId"].string))
                == e["count"].double)
        }
    }

    @Test("Weltauftrag und Sternvergabe je Run")
    func worldStarRuns() {
        for entry in ConfigTypedFixture.shared.worldStars.runs {
            for (metric, value) in entry.goalValues {
                #expect(WorldStars.goalValue(WorldGoalMetric(rawValue: metric)!, entry.run) == value, "\(metric)")
            }
            let earned = WorldStars.all.flatMap { d in
                (1...3).filter { WorldStars.earns(d, star: $0, entry.run) }.map { WorldStars.achievementId(d, star: $0) }
            }
            #expect(earned == entry.earned, "\(entry.run.worldId) \(entry.run.score)")
        }
    }

    @Test("Erfolgsliste: IDs, Texte, Raenge, Praemien")
    func achievementDefs() {
        let expected = Self.config["achievements"]["all"].array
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
            #expect(unlocked == entry.unlocked, "Level \(entry.save.level), Run \(entry.run.worldId)")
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
