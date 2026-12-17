import Foundation

/// Effektstufe (ADR-0035). Spielrelevante Anzeigen haengen an keiner Stufe.
public enum EffectsQuality: String, Codable, Sendable {
    case full, medium, reduced
}

public enum CosmeticCategory: String, Codable, Sendable {
    case shapes, colors, auras
}

public struct LastPurchasedCosmetic: Codable, Sendable, Equatable {
    public var category: CosmeticCategory
    public var id: String

    public init(category: CosmeticCategory, id: String) {
        self.category = category
        self.id = id
    }
}

/// Persistenter Spielstand - Port von `SaveData` aus `src/types/index.ts`.
///
/// Gleiche JSON-Schluessel wie die Web-Fassung, damit ein Web-Stand
/// importiert werden kann. Versioniert: Jede Bedeutungsaenderung erhoeht
/// `GameConfig.saveVersion` und braucht eine Migration.
///
/// **Dekodieren ist `reconcile()`, nicht `migrate()`.** Wie in TS fuellt der
/// Decoder fehlende oder unbrauchbare Felder mit dem Standard auf und setzt
/// `version` auf die aktuelle Fassung - er wirft nie. Die Umrechnung alter
/// Staende (XP-Kurve, Wirtschaft) macht erst `SaveSystem.migrate`; wer einen
/// fremden Stand einliest, geht ueber `SaveSystem` und nicht ueber den
/// Decoder, sonst gilt ein v1-Stand ungeprueft als aktuell.
///
/// **Kodieren schreibt `null` ausdruecklich.** `createDefaultSave()` und
/// `reconcile()` setzen jedes optionale Feld, also traegt das TS-JSON immer
/// `"cloudId": null` und nie einen fehlenden Schluessel. Swifts
/// synthetisierter Encoder liesse `nil` weg; der Server-Abgleich und der
/// Vergleich "gespeichert == neu serialisiert" brauchen dieselbe Form.
public struct SaveData: Codable, Sendable, Equatable {
    public var version: Int
    public var level: Int
    /// XP innerhalb des aktuellen Levels, nicht kumulativ.
    public var xp: Int
    /// Nicht ausgegebene, durch Levelaufstiege verdiente Talentpunkte.
    public var talentPoints: Int
    /// Waehrung fuer Run-Belohnungen und den kosmetischen Shop.
    public var coins: Int
    public var talents: TalentRanks
    public var bestScore: Int
    /// Zeitpunkt, zu dem der aktuelle Bestwert erspielt wurde.
    public var bestScoreRecordedAt: String?
    public var bestCombo: Int
    public var totalScore: Int
    public var totalRuns: Int
    /// Gesamte abgeschlossene Solo-Spielzeit. Double, weil TS Frame-Deltas aufsummiert.
    public var totalPlayTimeMs: Double
    /// Alle gutgeschriebenen Coins, inklusive Boni.
    public var totalCoinsEarned: Int
    /// Historische Buchhaltung frueherer Talent- und Resetkosten.
    public var coinsSpent: Int
    /// Serverbestaetigter Kalendertag des zuletzt abgeholten Login-Bonus.
    public var lastLoginBonusKey: String?
    /// Lokaler Schluessel des zuletzt abgeschlossenen Tageslaufs.
    public var lastDailyKey: String?
    public var dailyBestScore: Int
    public var totalDailyRuns: Int
    /// Cloud-Nachholung, falls der Tagesbonus offline verdient wurde.
    public var pendingDailyKey: String?
    /// Das zugehoerige Laufereignis muss vor dem Tagesbonus synchronisiert sein.
    public var pendingDailyEventId: String?
    public var pendingDailyCoins: Int
    public var pendingDailyScore: Int
    /// Ueber alle Runs eingesammelte Relikte je Seltenheit.
    public var collected: RarityCounts
    public var unlockedAchievements: [String]
    public var lastWorldId: String

    /// Gekaufte Schiffsformen. Der Pfeil ist immer dabei.
    public var ownedShipShapes: [String]
    /// Gekaufte Farben. "Standard" (`world`) ist immer dabei.
    public var ownedShipColors: [String]
    /// Gekaufte Auren. "Keine" ist immer dabei.
    public var ownedShipAuras: [String]
    public var shipShape: String
    public var shipColor: String
    public var shipAura: String
    /// Kosmetik, die seit dem letzten Besuch im Shop-Reiter neu ist.
    public var newCosmeticIds: [String]?
    /// Letzter Kauf fuer die sichtbare Rueckmeldung im Laden.
    public var lastPurchasedCosmetic: LastPurchasedCosmetic?
    public var soundEnabled: Bool
    /// Haptik ist getrennt vom Ton schaltbar.
    public var hapticsEnabled: Bool
    /// Bildrate im Run einblenden - die einzige Messung vom echten Geraet.
    public var showFrameRate: Bool
    public var effectsQuality: EffectsQuality
    /// Ob das Spiel die Stufe selbst gesenkt hat, weil das Geraet nicht mitkam.
    public var effectsQualityAutoLowered: Bool
    /// Welche Effekt-Voreinstellung dieser Stand schon gesehen hat (ADR-0041).
    public var effectsDefaultRevision: Int
    /// Lokale Tageslauf-Erinnerung (`DailyReminderPlanner`). Standardmaessig
    /// aus: Mitteilungen nur nach ausdruecklicher Zustimmung. Eine
    /// Geraeteeinstellung wie der Ton - sie haengt an der Mitteilungs-Erlaubnis
    /// dieses Geraets und reist deshalb nicht mit dem Cloud-Stand.
    public var dailyReminderEnabled: Bool

    /// Anzeigename im Profil und in der Bestenliste. Leer beim ersten Start.
    public var playerName: String
    /// Offline geaenderter Name, der noch serverseitig geprueft werden muss.
    public var pendingPlayerName: String?
    /// Kennung im Online-Speicher; entsteht erst beim ersten Abgleich.
    public var cloudId: String?
    /// Revision des zuletzt gelesenen/geschriebenen Cloud-Saves fuer CAS.
    public var cloudUpdatedAt: String?

    /// Standardstand - Port von `createDefaultSave()`.
    public init() {
        version = GameConfig.saveVersion
        level = 1
        xp = 0
        talentPoints = 0
        coins = 0
        talents = TalentRanks()
        bestScore = 0
        bestScoreRecordedAt = nil
        bestCombo = 0
        totalScore = 0
        totalRuns = 0
        totalPlayTimeMs = 0
        totalCoinsEarned = 0
        coinsSpent = 0
        lastLoginBonusKey = nil
        lastDailyKey = nil
        dailyBestScore = 0
        totalDailyRuns = 0
        pendingDailyKey = nil
        pendingDailyEventId = nil
        pendingDailyCoins = 0
        pendingDailyScore = 0
        collected = RarityCounts.empty
        unlockedAchievements = []
        lastWorldId = Worlds.defaultWorldId
        ownedShipShapes = [Shop.defaultShipShape]
        ownedShipColors = [Shop.defaultShipColor]
        ownedShipAuras = [Shop.defaultShipAura]
        shipShape = Shop.defaultShipShape
        shipColor = Shop.defaultShipColor
        shipAura = Shop.defaultShipAura
        newCosmeticIds = []
        lastPurchasedCosmetic = nil
        soundEnabled = true
        hapticsEnabled = true
        showFrameRate = false
        effectsQuality = .medium
        effectsQualityAutoLowered = false
        effectsDefaultRevision = SaveConfig.effectsDefaultRevision
        dailyReminderEnabled = false
        playerName = ""
        pendingPlayerName = nil
        cloudId = nil
        cloudUpdatedAt = nil
    }

    public static func makeDefault() -> SaveData { SaveData() }

    // MARK: Codable

    enum CodingKeys: String, CodingKey {
        case version, level, xp, talentPoints, coins, talents, bestScore, bestScoreRecordedAt
        case bestCombo, totalScore, totalRuns, totalPlayTimeMs, totalCoinsEarned, coinsSpent
        case lastLoginBonusKey, lastDailyKey, dailyBestScore, totalDailyRuns
        case pendingDailyKey, pendingDailyEventId, pendingDailyCoins, pendingDailyScore
        case collected, unlockedAchievements, lastWorldId
        case ownedShipShapes, ownedShipColors, ownedShipAuras, shipShape, shipColor, shipAura
        case newCosmeticIds, lastPurchasedCosmetic
        case soundEnabled, hapticsEnabled, showFrameRate
        case effectsQuality, effectsQualityAutoLowered, effectsDefaultRevision, dailyReminderEnabled
        case playerName, pendingPlayerName, cloudId, cloudUpdatedAt
    }

    /// Tolerant wie `reconcile()`: wirft nie, fehlende Felder bekommen den Standard.
    public init(from decoder: Decoder) throws {
        self = SaveData.reconcile(try RawJSON(from: decoder))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(version, forKey: .version)
        try c.encode(level, forKey: .level)
        try c.encode(xp, forKey: .xp)
        try c.encode(talentPoints, forKey: .talentPoints)
        try c.encode(coins, forKey: .coins)
        try c.encode(talents, forKey: .talents)
        try c.encode(bestScore, forKey: .bestScore)
        try c.encode(bestScoreRecordedAt, forKey: .bestScoreRecordedAt)
        try c.encode(bestCombo, forKey: .bestCombo)
        try c.encode(totalScore, forKey: .totalScore)
        try c.encode(totalRuns, forKey: .totalRuns)
        try c.encode(totalPlayTimeMs, forKey: .totalPlayTimeMs)
        try c.encode(totalCoinsEarned, forKey: .totalCoinsEarned)
        try c.encode(coinsSpent, forKey: .coinsSpent)
        try c.encode(lastLoginBonusKey, forKey: .lastLoginBonusKey)
        try c.encode(lastDailyKey, forKey: .lastDailyKey)
        try c.encode(dailyBestScore, forKey: .dailyBestScore)
        try c.encode(totalDailyRuns, forKey: .totalDailyRuns)
        try c.encode(pendingDailyKey, forKey: .pendingDailyKey)
        try c.encode(pendingDailyEventId, forKey: .pendingDailyEventId)
        try c.encode(pendingDailyCoins, forKey: .pendingDailyCoins)
        try c.encode(pendingDailyScore, forKey: .pendingDailyScore)
        try c.encode(collected, forKey: .collected)
        try c.encode(unlockedAchievements, forKey: .unlockedAchievements)
        try c.encode(lastWorldId, forKey: .lastWorldId)
        try c.encode(ownedShipShapes, forKey: .ownedShipShapes)
        try c.encode(ownedShipColors, forKey: .ownedShipColors)
        try c.encode(ownedShipAuras, forKey: .ownedShipAuras)
        try c.encode(shipShape, forKey: .shipShape)
        try c.encode(shipColor, forKey: .shipColor)
        try c.encode(shipAura, forKey: .shipAura)
        try c.encode(newCosmeticIds ?? [], forKey: .newCosmeticIds)
        try c.encode(lastPurchasedCosmetic, forKey: .lastPurchasedCosmetic)
        try c.encode(soundEnabled, forKey: .soundEnabled)
        try c.encode(hapticsEnabled, forKey: .hapticsEnabled)
        try c.encode(showFrameRate, forKey: .showFrameRate)
        try c.encode(effectsQuality, forKey: .effectsQuality)
        try c.encode(effectsQualityAutoLowered, forKey: .effectsQualityAutoLowered)
        try c.encode(effectsDefaultRevision, forKey: .effectsDefaultRevision)
        try c.encode(dailyReminderEnabled, forKey: .dailyReminderEnabled)
        try c.encode(playerName, forKey: .playerName)
        try c.encode(pendingPlayerName, forKey: .pendingPlayerName)
        try c.encode(cloudId, forKey: .cloudId)
        try c.encode(cloudUpdatedAt, forKey: .cloudUpdatedAt)
    }

    // MARK: reconcile

    /// Port von `reconcile()` in `SaveSystem.ts`: fuellt fehlende Felder aus
    /// dem Standard auf und raeumt unbrauchbare Werte ab, ohne zu migrieren.
    /// `nil` steht fuer `undefined`/nicht vorhanden.
    public static func reconcile(_ raw: RawJSON?) -> SaveData {
        let base = SaveData()
        let source = raw?.fields
        func field(_ key: String) -> RawJSON? { source?[key] }

        let rawRuns = Reconcile.nonNegativeInteger(field("totalRuns"), base.totalRuns)
        let ownedShipShapes = Reconcile.unique(
            [Shop.defaultShipShape] + Reconcile.stringArray(field("ownedShipShapes"), base.ownedShipShapes))
        let ownedShipColors = Reconcile.unique(
            [Shop.defaultShipColor] + Reconcile.stringArray(field("ownedShipColors"), base.ownedShipColors))
        let ownedShipAuras = Reconcile.unique(
            [Shop.defaultShipAura] + Reconcile.stringArray(field("ownedShipAuras"), base.ownedShipAuras))

        var collected = RarityCounts.empty
        let rawCollected = field("collected")?.fields ?? [:]
        for rarityId in RarityId.allCases {
            collected[rarityId] = Reconcile.nonNegativeInteger(rawCollected[rarityId.rawValue], 0)
        }

        var talents = base.talents
        let rawTalents = field("talents")?.fields ?? [:]
        for talent in Talents.all {
            // `typeof rank === 'number'`: Texte und Wahrheitswerte zaehlen nicht.
            if let rank = rawTalents[talent.id.rawValue]?.numberValue, rank.isFinite {
                talents.raw[talent.id.rawValue] = Swift.min(Double(talent.maxRank), Swift.max(0, rank.rounded(.down)))
            }
        }

        let selectedShape = Reconcile.string(field("shipShape"), base.shipShape)
        let selectedColor = Reconcile.string(field("shipColor"), base.shipColor)
        let selectedAura = Reconcile.string(field("shipAura"), base.shipAura)
        let pendingNameRaw = Reconcile.nullableString(field("pendingPlayerName"), base.pendingPlayerName)

        var result = base
        result.version = GameConfig.saveVersion
        result.level = Swift.max(1, Swift.min(Balance.shared.maxLevel,
            Reconcile.nonNegativeInteger(field("level"), base.level)))
        result.xp = Reconcile.nonNegativeInteger(field("xp"), base.xp)
        result.talentPoints = Reconcile.nonNegativeInteger(field("talentPoints"), base.talentPoints)
        result.coins = Reconcile.nonNegativeInteger(field("coins"), base.coins)
        result.talents = talents
        result.bestScore = Reconcile.nonNegativeInteger(field("bestScore"), base.bestScore)
        result.bestCombo = Reconcile.nonNegativeInteger(field("bestCombo"), base.bestCombo)
        result.totalScore = Reconcile.nonNegativeInteger(field("totalScore"), base.totalScore)
        result.totalRuns = rawRuns
        // Fehlt die Spielzeit (alte Staende), gilt jeder Run als voll gespielt.
        result.totalPlayTimeMs = Reconcile.nonNegativeNumber(
            field("totalPlayTimeMs"), Double(rawRuns) * GameConfig.runDurationMs)
        result.totalCoinsEarned = Reconcile.nonNegativeInteger(field("totalCoinsEarned"), base.totalCoinsEarned)
        result.coinsSpent = Reconcile.nonNegativeInteger(field("coinsSpent"), base.coinsSpent)
        result.lastLoginBonusKey = Reconcile.nullableString(field("lastLoginBonusKey"), base.lastLoginBonusKey)
        result.lastDailyKey = Reconcile.nullableString(field("lastDailyKey"), base.lastDailyKey)
        result.dailyBestScore = Reconcile.nonNegativeInteger(field("dailyBestScore"), base.dailyBestScore)
        result.totalDailyRuns = Reconcile.nonNegativeInteger(field("totalDailyRuns"), base.totalDailyRuns)
        result.pendingDailyKey = Reconcile.nullableString(field("pendingDailyKey"), base.pendingDailyKey)
        result.pendingDailyEventId = Reconcile.nullableString(field("pendingDailyEventId"), base.pendingDailyEventId)
        result.pendingDailyCoins = Reconcile.nonNegativeInteger(field("pendingDailyCoins"), base.pendingDailyCoins)
        result.pendingDailyScore = Reconcile.nonNegativeInteger(field("pendingDailyScore"), base.pendingDailyScore)
        result.bestScoreRecordedAt = Reconcile.isoTimestamp(field("bestScoreRecordedAt")) ?? base.bestScoreRecordedAt
        result.collected = collected
        result.unlockedAchievements = Reconcile.stringArray(field("unlockedAchievements"), base.unlockedAchievements)
        result.lastWorldId = Reconcile.string(field("lastWorldId"), base.lastWorldId)
        // Der Pfeil und die Standardfarbe gehoeren immer dazu - sonst stuende ein
        // Spieler ohne Schiff da, wenn eine Liste beschaedigt ankommt.
        result.ownedShipShapes = ownedShipShapes
        result.ownedShipColors = ownedShipColors
        result.ownedShipAuras = ownedShipAuras
        result.shipShape = ownedShipShapes.contains(selectedShape) ? selectedShape : Shop.defaultShipShape
        result.shipColor = ownedShipColors.contains(selectedColor) ? selectedColor : Shop.defaultShipColor
        result.shipAura = ownedShipAuras.contains(selectedAura) ? selectedAura : Shop.defaultShipAura
        result.newCosmeticIds = Reconcile.stringArray(field("newCosmeticIds"), base.newCosmeticIds ?? [])
        result.lastPurchasedCosmetic = Reconcile.cosmeticPurchase(field("lastPurchasedCosmetic"), base.lastPurchasedCosmetic)
        result.soundEnabled = Reconcile.bool(field("soundEnabled"), base.soundEnabled)
        result.hapticsEnabled = Reconcile.bool(field("hapticsEnabled"), base.hapticsEnabled)
        result.showFrameRate = Reconcile.bool(field("showFrameRate"), base.showFrameRate)
        Reconcile.effects(into: &result, source: source ?? [:], base: base)
        // Neu nach dem Web-Stand: Alte Staende kennen das Feld nicht und
        // bekommen hier "aus" - ohne Migration und ohne saveVersion-Sprung.
        result.dailyReminderEnabled = Reconcile.bool(field("dailyReminderEnabled"), base.dailyReminderEnabled)
        result.playerName = PlayerName.sanitize(Reconcile.string(field("playerName"), base.playerName))
        result.pendingPlayerName = pendingNameRaw.map(PlayerName.sanitize)
        result.cloudId = Reconcile.nullableString(field("cloudId"), base.cloudId)
        if let stamp = field("cloudUpdatedAt")?.stringValue, JSDate.parse(stamp) != nil {
            result.cloudUpdatedAt = stamp
        } else {
            result.cloudUpdatedAt = base.cloudUpdatedAt
        }
        return result
    }
}

/// Die kleinen Umwandler aus `SaveSystem.ts` (`nonNegativeNumber` & Co.).
enum Reconcile {
    /// `Math.max(0, Number(value))`, bei NaN/Infinity der Rueckfall.
    static func nonNegativeNumber(_ value: RawJSON?, _ fallback: Double) -> Double {
        let number = RawJSON.toNumber(value)
        let safeFallback = fallback.isFinite ? Swift.max(0, fallback) : 0
        let result = number.isFinite ? Swift.max(0, number) : safeFallback
        // `Math.max(0, -0)` ist +0, `Swift.max` lieferte -0.
        return result == 0 ? 0 : result
    }

    static func nonNegativeInteger(_ value: RawJSON?, _ fallback: Int) -> Int {
        saturatingInt(nonNegativeNumber(value, Double(fallback)).rounded(.down))
    }

    /// Double nach Int, ohne bei grossen Werten abzustuerzen. JS rechnet
    /// oberhalb von 2^63 weiter, `Int` kann das nicht - dort gilt `Int.max`.
    static func saturatingInt(_ value: Double) -> Int {
        guard value.isFinite else { return 0 }
        if value >= Double(Int.max) { return Int.max }
        if value <= Double(Int.min) { return Int.min }
        return Int(value)
    }

    static func string(_ value: RawJSON?, _ fallback: String) -> String {
        value?.stringValue ?? fallback
    }

    static func nullableString(_ value: RawJSON?, _ fallback: String?) -> String? {
        switch value {
        case .string(let text): text
        case .null: nil
        default: fallback
        }
    }

    static func bool(_ value: RawJSON?, _ fallback: Bool) -> Bool {
        if case .bool(let flag) = value { return flag }
        return fallback
    }

    /// `[...new Set(strings)]`: erstes Vorkommen gewinnt, Reihenfolge bleibt.
    static func unique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { seen.insert($0).inserted }
    }

    static func stringArray(_ value: RawJSON?, _ fallback: [String]) -> [String] {
        guard case .array(let items) = value else { return fallback }
        return unique(items.compactMap(\.stringValue))
    }

    static func cosmeticPurchase(_ value: RawJSON?, _ fallback: LastPurchasedCosmetic?) -> LastPurchasedCosmetic? {
        let entry = value?.fields ?? [:]
        if let name = entry["category"]?.stringValue, let category = CosmeticCategory(rawValue: name),
            let id = entry["id"]?.stringValue
        {
            return LastPurchasedCosmetic(category: category, id: id)
        }
        return fallback
    }

    /// Gueltiger Zeitstempel, auf die ISO-Form normalisiert.
    static func isoTimestamp(_ value: RawJSON?) -> String? {
        guard let text = value?.stringValue, let ms = JSDate.parse(text) else { return nil }
        return JSDate.isoString(ms: ms)
    }

    /// Effektstufe: "Voll" aus der Zeit vor der aktuellen Voreinstellung wird
    /// einmalig zu "Mittel" - alte Staende hatten es nur als damaligen
    /// Standard, nicht als Wahl (ADR-0041). "Sparsam" bleibt: Das war immer
    /// eine bewusste Wahl oder eine Absenkung durch den Frame-Waechter.
    static func effects(into result: inout SaveData, source: [String: RawJSON], base: SaveData) {
        let quality = source["effectsQuality"]?.stringValue.flatMap(EffectsQuality.init(rawValue:))
            ?? base.effectsQuality
        let autoLowered = bool(source["effectsQualityAutoLowered"], base.effectsQualityAutoLowered)
        let revision = nonNegativeInteger(source["effectsDefaultRevision"], 0)
        if revision < SaveConfig.effectsDefaultRevision && quality == .full {
            result.effectsQuality = base.effectsQuality
            result.effectsQualityAutoLowered = false
            result.effectsDefaultRevision = SaveConfig.effectsDefaultRevision
        } else {
            result.effectsQuality = quality
            result.effectsQualityAutoLowered = autoLowered
            result.effectsDefaultRevision = Swift.max(revision, SaveConfig.effectsDefaultRevision)
        }
    }
}
