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
    /// Die vier Stufenwanderer-Beschreibungen nennen die Stufe direkt.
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

    /// Fortschritt der Stufenwanderer: "1 / 3 Welten" -> "1 / 3 Stufen".
    static func unit(_ text: String) -> String {
        text.hasSuffix("Welten") ? String(text.dropLast("Welten".count)) + "Stufen" : text
    }

    /// Erfolgsnamen, die noch von Welten sprachen (Schritt 5). Die IDs
    /// bleiben, nur der Anzeigename folgt der Arena.
    static let achievementNames = [
        "level_20": ("Weltenkenner", "Arenakenner"),
        "world_traveller": ("Weltenwanderer", "Stufenwanderer"),
    ]

    static func achievementText(id: String, _ text: String) -> String {
        guard let (old, new) = achievementNames[id], text == old else { return text }
        return new
    }

    /// Die Shop-Farbe `world` heisst seit Schritt 5 "Standard" statt "Weltfarbe".
    static func shopColorName(id: String, _ name: String) -> String {
        id == "world" && name == "Weltfarbe" ? "Standard" : name
    }

    /// Die Referenz kennt fuer Standard und nicht gekaufte Farben den weissen
    /// Rumpf; seit dem Arena-Aufraeumen traegt Standard einen eigenen Ton.
    /// Nur dieser Rueckfall wird uebersetzt - eine gekaufte weisse Farbe
    /// (Schnee) bleibt weiss.
    static func hullTint(color: String, ownedShipColors: [String], _ reference: UInt32) -> UInt32 {
        let fallsBack = !ownedShipColors.contains(color) || Shop.color(color).color == nil
        return fallsBack ? Shop.defaultHullTint : reference
    }

    /// Die Sterne je Welt entfielen mit Schritt 3 (Tagesauftraege). Die
    /// Fixtures nennen sie noch als Erfolge `star_<slug>_<1..3>`; die
    /// Vergleiche lassen genau diese IDs aus.
    static func isRetiredStar(_ id: String) -> Bool {
        id.hasPrefix("star_")
    }

    static func withoutStars(_ ids: [String]) -> [String] {
        ids.filter { !isRetiredStar($0) }
    }

    /// Coin-Praemie je Stern laut eingefrorener Erfolgsliste.
    static let retiredStarCoins: [String: Int] = Dictionary(uniqueKeysWithValues:
        Fixtures.config["achievements"]["all"].array
            .filter { isRetiredStar($0["id"].string) }
            .map { ($0["id"].string, Int($0["coinReward"].double)) })

    private static func starCoins(_ ids: [String]) -> Int {
        ids.filter(isRetiredStar).reduce(0) { $0 + (retiredStarCoins[$1] ?? 0) }
    }

    /// Erwartetes Laufergebnis ohne die Sterne, die TS darin vergab.
    static func withoutStars(_ result: ProgressionResult) -> ProgressionResult {
        var copy = result
        copy.coinsGained -= starCoins(result.unlockedAchievementIds)
        copy.unlockedAchievementIds = withoutStars(result.unlockedAchievementIds)
        return copy
    }

    /// Traegt die Sterne samt Coins nach, die TS in diesem Lauf vergab - wie
    /// ein alter Spielstand, der sie schon enthaelt. Danach laeuft der
    /// Vergleich des ganzen Spielstands unveraendert weiter, und die
    /// folgenden Schritte pruefen nebenbei, dass liegengebliebene Stern-IDs
    /// nichts stoeren. Angehaengt wird hinten, wie TS sie als letzte Erfolge
    /// vergab.
    static func grantRetiredStars(of result: ProgressionResult, to save: inout SaveData) {
        let stars = result.unlockedAchievementIds.filter(isRetiredStar)
        let coins = starCoins(stars)
        save.unlockedAchievements.append(contentsOf: stars)
        save.coins += coins
        save.totalCoinsEarned += coins
    }
}
