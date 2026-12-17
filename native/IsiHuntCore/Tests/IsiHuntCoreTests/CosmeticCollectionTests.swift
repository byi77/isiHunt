import Foundation
import Testing
@testable import IsiHuntCore

@Suite("CosmeticCollectionSystem")
struct CosmeticCollectionTests {
    @Test("liefert getrennte Besitzzaehler fuer Formen, Farben und Auren")
    func separateCounts() {
        let save = SaveData.makeDefault()

        let shapes = CosmeticCollectionSystem.summary(save, .shapes)
        let colors = CosmeticCollectionSystem.summary(save, .colors)
        let auras = CosmeticCollectionSystem.summary(save, .auras)

        #expect(shapes.owned == 1)
        #expect(colors.owned == 1)
        #expect(auras.owned == 1)
        #expect(shapes.total > 1)
        #expect(colors.total > 1)
        #expect(auras.total > 1)
    }

    @Test("merkt einen Kauf als neu und zuletzt gekauft, bis der Reiter besucht wurde")
    func purchaseIsNewUntilSeen() {
        let (system, _) = makeTestSaveSystem()
        system.reset()
        system.recordCosmeticPurchase(.auras, id: "prismasurge")
        var save = system.load()

        #expect(save.newCosmeticIds?.contains("auras:prismasurge") == true)
        #expect(CosmeticCollectionSystem.statusText(save, category: .auras, id: "prismasurge", equipped: false) == "ZULETZT GEKAUFT")
        #expect(CosmeticCollectionSystem.shopSummaryText(save).activity.contains("ZULETZT GEKAUFT"))

        save = system.markCosmeticsSeen(.auras)
        #expect(save.newCosmeticIds?.contains("auras:prismasurge") != true)
        #expect(save.lastPurchasedCosmetic == LastPurchasedCosmetic(category: .auras, id: "prismasurge"))
    }

    @Test("ein zweiter Kauf derselben Sache doppelt den Hinweis nicht")
    func noDuplicateHints() {
        let (system, _) = makeTestSaveSystem()
        system.recordCosmeticPurchase(.shapes, id: "eagle")
        system.recordCosmeticPurchase(.shapes, id: "eagle")

        #expect(system.load().newCosmeticIds == ["shapes:eagle"])
    }

    @Test("der Reiterbesuch entfernt nur die Hinweise der eigenen Kategorie")
    func seenIsPerCategory() {
        let (system, _) = makeTestSaveSystem()
        system.recordCosmeticPurchase(.shapes, id: "eagle")
        system.recordCosmeticPurchase(.colors, id: "gold")

        #expect(system.markCosmeticsSeen(.shapes).newCosmeticIds == ["colors:gold"])
    }
}

@Suite("Kosmetik und Laden gegen TypeScript")
struct CosmeticFixtureTests {
    private let fixture = SaveFixtures.all

    private func save(from entry: JSONValue) -> SaveData {
        let data = try! JSONEncoder().encode(entry["save"].revivedRaw)
        return try! JSONDecoder().decode(SaveData.self, from: data)
    }

    @Test("Sammlungszusammenfassungen, Statustexte und Ladentexte")
    func collections() {
        let cases = fixture["cosmetics"].array
        #expect(cases.count == 6)
        for entry in cases {
            let label = entry["label"].string
            let save = save(from: entry)

            let summaries = CosmeticCollectionSystem.allSummaries(save)
            for (summary, want) in zip(summaries, entry["summaries"].array) {
                #expect(summary.category.rawValue == want["category"].string, "\(label)")
                #expect(summary.label == want["label"].string, "\(label)")
                #expect(summary.owned == want["owned"].int, "\(label) \(summary.label) owned")
                #expect(summary.total == want["total"].int, "\(label) \(summary.label) total")
                #expect(summary.ownedIds == want["ownedIds"].strings, "\(label) \(summary.label) ids")
                #expect(summary.newIds == want["newIds"].strings, "\(label) \(summary.label) new")
                #expect(summary.lastPurchasedId == want["lastPurchasedId"].optionalString, "\(label) \(summary.label) last")
            }

            let text = CosmeticCollectionSystem.shopSummaryText(save)
            #expect(text.counts == entry["text"]["counts"].string, "\(label)")
            #expect(text.activity == entry["text"]["activity"].string, "\(label)")

            for status in entry["statuses"].array {
                let category = CosmeticCategory(rawValue: status["category"].string)!
                let have = CosmeticCollectionSystem.statusText(
                    save, category: category, id: status["id"].string, equipped: status["equipped"].bool)
                #expect(have == status["text"].string, "\(label) \(category) \(status["id"].string)")
            }
        }
    }

    @Test("Katalog: Ids, Preise, Reihenfolge und Freischaltung")
    func shop() {
        let want = fixture["shop"]

        let shapes = want["shapes"].array
        #expect(Shop.shapes.count == shapes.count)
        for (shape, entry) in zip(Shop.shapes, shapes) {
            #expect(shape.id == entry["id"].string)
            #expect(shape.name == entry["name"].string, "\(shape.id)")
            #expect(shape.cost == entry["cost"].int, "\(shape.id) Preis")
            #expect(shape.skinIndex == entry["skinIndex"].int, "\(shape.id)")
            #expect(shape.assetId == entry["assetId"].optionalString, "\(shape.id)")
            #expect(shape.threeDAssetId == entry["threeDAssetId"].optionalString, "\(shape.id)")
        }

        let colors = want["colors"].array
        #expect(Shop.colors.count == colors.count)
        for (color, entry) in zip(Shop.colors, colors) {
            #expect(color.id == entry["id"].string)
            #expect(color.name == ArenaRename.shopColorName(id: color.id, entry["name"].string), "\(color.id)")
            #expect(color.cost == entry["cost"].int, "\(color.id) Preis")
            #expect(color.color.map(Double.init) == entry["color"].saveOptionalDouble, "\(color.id)")
        }

        let auras = want["auras"].array
        #expect(Shop.auras.count == auras.count)
        for (aura, entry) in zip(Shop.auras, auras) {
            #expect(aura.id == entry["id"].string)
            #expect(aura.cost == entry["cost"].int, "\(aura.id) Preis")
            #expect(aura.animIndex.map(Double.init) == entry["animIndex"].saveOptionalDouble, "\(aura.id)")
            #expect(aura.minLevel == entry["minLevel"].int, "\(aura.id)")
            #expect(aura.assetId == entry["assetId"].optionalString, "\(aura.id)")
        }

        #expect(Shop.shape("gibt-es-nicht").id == want["fallbacks"]["shape"].string)
        #expect(Shop.color("gibt-es-nicht").id == want["fallbacks"]["color"].string)
        #expect(Shop.aura("gibt-es-nicht").id == want["fallbacks"]["aura"].string)

        for entry in want["legacyShapes"].array {
            #expect(Shop.shapesEarnedByLegacyLevel(entry["level"].int) == entry["ids"].strings)
        }
        for entry in want["auraLevels"].array {
            let aura = Shop.aura(entry["id"].string)
            #expect(Shop.auraLevelReached(aura, level: entry["level"].int) == entry["reached"].bool)
        }
        let owned = ["none", "wingbeat", "prismasurge", "spin"]
        for entry in want["wear"].array {
            let aura = entry["shipAura"].string
            #expect(Shop.shipAuraIndex(shipAura: aura, ownedShipAuras: owned).map(Double.init) == entry["index"].saveOptionalDouble)
            #expect(Shop.shipAuraAssetId(shipAura: aura, ownedShipAuras: owned) == entry["assetId"].optionalString)
        }
        for entry in want["tints"].array {
            let color = entry["shipColor"].string
            let ownedColors = entry["ownedShipColors"].strings
            #expect(Shop.shipTint(shipColor: color, ownedShipColors: ownedColors, worldAccent: 0x123456) == UInt32(entry["tint"].int))
            #expect(Shop.shipHullTint(shipColor: color, ownedShipColors: ownedColors)
                    == ArenaRename.hullTint(color: color, ownedShipColors: ownedColors, UInt32(entry["hull"].int)))
        }
    }

    @Test("Standard hat einen eigenen Rumpfton, verschieden von Schnee")
    func defaultHullDiffersFromSnow() {
        let standard = Shop.shipHullTint(shipColor: Shop.defaultShipColor, ownedShipColors: [Shop.defaultShipColor])
        let snow = Shop.shipHullTint(shipColor: "snow", ownedShipColors: ["snow"])
        #expect(standard != snow)
        // Nicht gekaufte Farbe faellt auf denselben Ton zurueck wie Standard.
        #expect(Shop.shipHullTint(shipColor: "ruby", ownedShipColors: []) == standard)
    }

    @Test("zwei Auren-Namen stehen in TypeScript als Mojibake, hier korrekt")
    func mojibakeAuras() {
        #expect(Shop.aura("wingbeat").name == "Fl\u{FC}gelschlag")
        #expect(Shop.aura("singularity").name == "Singularit\u{E4}t")
    }
}
