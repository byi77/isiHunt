import Foundation

/// Besitz, Kategorien und Shop-Hinweise fuer alle Kosmetiktypen - Port von
/// `CosmeticCollectionSystem.ts`.

public struct CosmeticCatalogEntry: Sendable, Equatable {
    public let id: String
    public let name: String
}

public struct CosmeticCollectionSummary: Sendable, Equatable {
    public let category: CosmeticCategory
    public let label: String
    public let owned: Int
    public let total: Int
    public let ownedIds: [String]
    public let newIds: [String]
    public let lastPurchasedId: String?
}

public struct ShopCollectionSummaryText: Sendable, Equatable {
    public let counts: String
    public let activity: String
}

public enum CosmeticCollectionSystem {
    /// Zwei Leerzeichen, Mittelpunkt, zwei Leerzeichen - wie im TS-Text.
    private static let separator = "  \u{00B7}  "
    private static let emptyName = "\u{2014}"

    public static func categoryLabel(_ category: CosmeticCategory) -> String {
        switch category {
        case .shapes: "FORMEN"
        case .colors: "FARBEN"
        case .auras: "AUREN"
        }
    }

    public static func key(_ category: CosmeticCategory, _ id: String) -> String {
        "\(category.rawValue):\(id)"
    }

    public static func catalog(_ category: CosmeticCategory) -> [CosmeticCatalogEntry] {
        switch category {
        case .shapes: Shop.shapes.map { CosmeticCatalogEntry(id: $0.id, name: $0.name) }
        case .colors: Shop.colors.map { CosmeticCatalogEntry(id: $0.id, name: $0.name) }
        case .auras: Shop.auras.map { CosmeticCatalogEntry(id: $0.id, name: $0.name) }
        }
    }

    private static func ownedIds(_ save: SaveData, _ category: CosmeticCategory) -> [String] {
        switch category {
        case .shapes: save.ownedShipShapes
        case .colors: save.ownedShipColors
        case .auras: save.ownedShipAuras
        }
    }

    public static func summary(_ save: SaveData, _ category: CosmeticCategory) -> CosmeticCollectionSummary {
        let entries = catalog(category)
        let owned = Set(ownedIds(save, category))
        let prefix = "\(category.rawValue):"
        let newIds = (save.newCosmeticIds ?? [])
            .filter { $0.hasPrefix(prefix) }
            .map { String($0.dropFirst(prefix.count)) }
            .filter { id in entries.contains { $0.id == id } }
        let lastPurchasedId = save.lastPurchasedCosmetic?.category == category
            ? save.lastPurchasedCosmetic?.id : nil
        let ownedEntries = entries.filter { owned.contains($0.id) }

        return CosmeticCollectionSummary(
            category: category,
            label: categoryLabel(category),
            owned: ownedEntries.count,
            total: entries.count,
            ownedIds: ownedEntries.map(\.id),
            newIds: newIds,
            lastPurchasedId: lastPurchasedId)
    }

    public static func allSummaries(_ save: SaveData) -> [CosmeticCollectionSummary] {
        [CosmeticCategory.shapes, .colors, .auras].map { summary(save, $0) }
    }

    public static func statusText(
        _ save: SaveData, category: CosmeticCategory, id: String, equipped: Bool
    ) -> String {
        if equipped { return "GETRAGEN" }
        if let last = save.lastPurchasedCosmetic, last.category == category, last.id == id {
            return "ZULETZT GEKAUFT"
        }
        if (save.newCosmeticIds ?? []).contains(key(category, id)) { return "NEU" }
        if ownedIds(save, category).contains(id) { return "IM BESITZ" }
        return "NICHT IM BESITZ"
    }

    public static func shopSummaryText(_ save: SaveData) -> ShopCollectionSummaryText {
        let summaries = allSummaries(save)
        let counts = summaries
            .map { "\($0.label) \($0.owned)/\($0.total)" }
            .joined(separator: separator)
        let newCount = summaries.reduce(0) { $0 + $1.newIds.count }
        let lastName = save.lastPurchasedCosmetic.flatMap { last in
            catalog(last.category).first { $0.id == last.id }?.name
        }
        let activity = "NEU SEIT BESUCH: \(newCount)\(separator)ZULETZT GEKAUFT: \(lastName ?? emptyName)"
        return ShopCollectionSummaryText(counts: counts, activity: activity)
    }
}
