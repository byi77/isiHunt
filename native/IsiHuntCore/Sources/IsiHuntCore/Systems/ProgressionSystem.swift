import Foundation

/// XP-Fortschritt innerhalb des aktuellen Levels - fuer die HUD-Leiste.
public struct LevelProgress: Codable, Sendable, Equatable {
    public let level: Int
    public let xpInLevel: Int
    public let xpNeeded: Int
    /// 0 bis 1.
    public let ratio: Double
}

/// Ergebnis eines Bonuspfads (Tageslauf, Bot-Sieg) - ohne Run-Statistik.
public struct BonusGrantResult: Codable, Sendable, Equatable {
    public let coinsGained: Int
    public let xpGained: Int
    public let levelsGained: Int
    public let talentPointsGained: Int
}

/// Charakterlevel, XP, Coins, Weltenfreischaltung und Achievements - Port von
/// `src/systems/ProgressionSystem.ts`.
///
/// Anders als TS liest und schreibt der Port keinen globalen Spielstand:
/// Jede Funktion bekommt den `SaveData` als `inout`. Das ist dieselbe Rechnung
/// (`SaveSystem.update` klont, mutiert und speichert nur), laesst sich aber
/// ohne Speicher testen, und das SaveSystem entscheidet selbst, wann es
/// schreibt (CLAUDE.md: einmal pro Run, nicht pro Fang).
///
/// Die Kaeufe im Laden (`purchaseShipShape` & Co.) buchen auch die
/// Neu-Markierung fuer die Shop-Uebersicht. Nicht portiert ist nur
/// `CloudSystem.queueCosmeticSync` am Ende jedes TS-Kaufs: Das ist ein
/// Schreibzugriff auf die Cloud-Warteschlange, kein Spielstand - die Huelle,
/// die den Kauf aufruft, reiht den Abgleich selbst ein.
public enum ProgressionSystem {
    // MARK: - Hilfsrechnungen

    /// Ganzzahliger, nie negativer Zaehler. TS faengt damit NaN, Infinity und
    /// negative Werte aus einem beschaedigten Run ab.
    private static func safeCount(_ value: Int) -> Int {
        Swift.max(0, value)
    }

    private static func safeCount(_ value: Double?) -> Double {
        guard let value, value.isFinite else { return 0 }
        return Swift.max(0, value.rounded(.down))
    }

    /// Coins bleiben wertvoll: Fangmenge und hochwertige Beute helfen, nicht Masse allein.
    public static func coinsForRun(_ run: RunStats) -> Int {
        let balance = Balance.shared
        let totalCollected = Double(safeCount(run.totalCollected))
        let rare = Double(safeCount(run.collected.rare))
        let epic = Double(safeCount(run.collected.epic))
        let legendary = Double(safeCount(run.collected.legendary))
        let collectionBonus = Swift.min(
            Double(balance.maxCollectionBonusCoins),
            (totalCollected / balance.collectionStepSize).rounded(.down) * Double(balance.coinsPerCollectionStep)
        )
        let rarityBonus =
            (rare / balance.rareCatchesPerBonusCoin).rounded(.down)
            + (epic / balance.epicCatchesPerBonusStep).rounded(.down) * Double(balance.epicBonusCoinsPerStep)
            + legendary * Double(balance.legendaryBonusCoins)
        let base: Double
        if let round = run.endlessRound, round != 0 {
            // Eine Endlos-Runde ist kuerzer als ein Run; die Basispraemie
            // skaliert deshalb mit der gespielten Zeit.
            base = JS.round(Double(balance.coinsPerRun) * (run.durationMs ?? 0) / GameConfig.runDurationMs)
                + Endless.rewards(round).bonusCoins
        } else {
            base = Double(balance.coinsPerRun)
        }
        return Int(Swift.max(0, base + collectionBonus + rarityBonus))
    }

    private static func grantLevelReward(_ data: inout SaveData) -> Int {
        let balance = Balance.shared
        data.coins += balance.coinsPerLevel
        let previousLevel = Swift.max(1, data.level - 1)
        let pointsBefore = balance.talentPointsEarnedByLevel(previousLevel)
        let pointsAfter = balance.talentPointsEarnedByLevel(data.level)
        data.talentPoints += Swift.max(0, pointsAfter - pointsBefore)
        return balance.coinsPerLevel
    }

    /// Rechnet vorhandene XP in Levelaufstiege um und gibt dabei Coins sowie
    /// kostenlose Talentpunkte. Mehrere Aufstiege auf einmal sind moeglich.
    ///
    /// Der `guard` begrenzt die Schleife auf `maxLevel` Durchlaeufe: Ein
    /// beschaedigter Stand mit unsinnig hoher XP soll das Spiel nicht einfrieren.
    private static func applyLevelUps(_ data: inout SaveData) -> Int {
        let balance = Balance.shared
        let maxLevel = balance.maxLevel
        var coinsGained = 0
        var guardCount = 0
        while data.level < maxLevel, data.xp >= balance.xpForLevel(data.level), guardCount < maxLevel {
            data.xp -= balance.xpForLevel(data.level)
            data.level += 1
            coinsGained += grantLevelReward(&data)
            guardCount += 1
        }

        // Auf Maximalstufe gibt es keinen unsichtbar anwachsenden XP-Vorrat.
        if data.level >= maxLevel {
            data.level = maxLevel
            data.xp = 0
        }
        return coinsGained
    }

    public static func getLevelProgress(_ save: SaveData) -> LevelProgress {
        let balance = Balance.shared
        if save.level >= balance.maxLevel {
            return LevelProgress(level: balance.maxLevel, xpInLevel: 0, xpNeeded: 0, ratio: 1)
        }
        let xpNeeded = balance.xpForLevel(save.level)
        return LevelProgress(
            level: save.level,
            xpInLevel: save.xp,
            xpNeeded: xpNeeded,
            ratio: xpNeeded > 0 ? Swift.min(Double(save.xp) / Double(xpNeeded), 1) : 0
        )
    }

    // MARK: - Run verrechnen

    /// Verrechnet einen abgeschlossenen Run mit dem Spielstand.
    ///
    /// - Parameters:
    ///   - now: Ersatz-Zeitstempel, wenn `run.completedAt` fehlt oder kaputt
    ///     ist. Als Parameter, damit Tests nicht an der Uhr haengen.
    ///   - missionDay: Tagesschluessel vom Start der Runde, wenn sie
    ///     Tagesauftraege erfuellen kann (Jagd, Bonusrunde, Tageslauf).
    ///     `nil` fuer alles andere - der Modus entscheidet, nicht der Run.
    public static func applyRun(
        _ run: RunStats, to save: inout SaveData, now: Date = Date(), missionDay: String? = nil
    ) -> ProgressionResult {
        let before = save
        let levelBefore = before.level

        let safeScore = safeCount(run.score)
        let safeBestCombo = safeCount(run.bestCombo)
        let safeXpGained = safeCount(run.xpGained)
        var safeCollected = RarityCounts.empty
        for id in RarityId.allCases { safeCollected[id] = safeCount(run.collected[id]) }
        var safeRun = run
        safeRun.score = safeScore
        safeRun.bestCombo = safeBestCombo
        safeRun.xpGained = safeXpGained
        safeRun.collected = safeCollected
        safeRun.totalCollected = safeCount(run.totalCollected)
        safeRun.missed = safeCount(run.missed)
        safeRun.durationMs = safeCount(run.durationMs)

        let isNewBestScore = safeScore > before.bestScore
        let recordTimestamp = normalizedTimestamp(run.completedAt, now: now)
        var coinsGained = 0
        let runCoins = coinsForRun(safeRun)
        coinsGained += runCoins

        save.totalRuns += 1
        save.totalScore += safeScore
        save.totalPlayTimeMs += safeCount(run.durationMs)
        save.bestScore = Swift.max(save.bestScore, safeScore)
        if isNewBestScore { save.bestScoreRecordedAt = recordTimestamp }
        save.bestCombo = Swift.max(save.bestCombo, safeBestCombo)
        save.lastWorldId = run.worldId
        save.coins += runCoins

        for id in RarityId.allCases { save.collected[id] += safeCollected[id] }

        // XP verrechnen; mehrere Levelaufstiege in einem Run sind moeglich.
        save.xp += safeXpGained
        coinsGained += applyLevelUps(&save)

        let levelsGained = save.level - levelBefore
        let talentPointsGained = Swift.max(0, save.talentPoints - before.talentPoints)

        let unlockedWorldIds = Worlds.all
            .filter { $0.unlockLevel > levelBefore && $0.unlockLevel <= save.level }
            .map(\.id)

        // Achievements erst NACH der XP-Verrechnung pruefen: manche haengen am Level.
        var unlockedAchievementIds = previewAchievementIds(save, safeRun)
        save.unlockedAchievements.append(contentsOf: unlockedAchievementIds)
        var achievementCoins = unlockedAchievementIds.reduce(0) { sum, id in
            sum + (Achievements.byId[id]?.coinReward ?? 0)
        }
        // Tagesauftraege reisen als Erfolge mit (gleiche Outbox, gleiche
        // Serverpruefung), zahlen aber nach eigener Rechnung statt nach Rang.
        if let missionDay {
            let missions = DailyMissionSystem.newlyEarned(
                dayKey: missionDay, run: safeRun, unlocked: save.unlockedAchievements)
            save.unlockedAchievements.append(contentsOf: missions.ids)
            unlockedAchievementIds.append(contentsOf: missions.ids)
            achievementCoins += missions.coins
        }
        if achievementCoins > 0 {
            save.coins += achievementCoins
            coinsGained += achievementCoins
        }

        save.totalCoinsEarned += coinsGained

        return ProgressionResult(
            levelsGained: levelsGained,
            newLevel: save.level,
            talentPointsGained: talentPointsGained,
            coinsGained: coinsGained,
            unlockedWorldIds: unlockedWorldIds,
            unlockedAchievementIds: unlockedAchievementIds,
            isNewBestScore: isNewBestScore
        )
    }

    /// Gewaehrt den einmaligen Tageslauf-Bonus lokal. Der gleiche Schritt wird
    /// beim naechsten Sync serverseitig wiederholt; die Merker im Save machen
    /// ihn geraeteuebergreifend idempotent.
    ///
    /// `coins` und `xp` sind `Double`, weil der Server Zahlen liefert und TS
    /// sie mit `Math.round` ganzzahlig macht. Nicht endliche Werte zaehlen 0
    /// (TS wuerde NaN weiterreichen und den Stand vergiften).
    public static func applyDailyBonus(coins: Double, xp: Double, to save: inout SaveData) -> BonusGrantResult {
        let before = save
        let safeCoins = roundedNonNegative(coins)
        let safeXp = roundedNonNegative(xp)
        var totalCoinGain = safeCoins

        save.coins += safeCoins
        save.xp += safeXp
        totalCoinGain += applyLevelUps(&save)
        save.totalCoinsEarned += totalCoinGain

        return BonusGrantResult(
            coinsGained: totalCoinGain,
            xpGained: safeXp,
            levelsGained: save.level - before.level,
            talentPointsGained: Swift.max(0, save.talentPoints - before.talentPoints)
        )
    }

    /// Gewaehrt den einmaligen Siegbonus eines Bot-Duells.
    ///
    /// Bot-Duelle sind kein normaler Run und schreiben deshalb weder Runs,
    /// Bestwerte noch Reliktzaehler. XP, Levelaufstiege und Coins laufen aber
    /// ueber denselben sicheren Bonuspfad wie der Tagesbonus.
    public static func applyBotVictoryBonus(coins: Double, xp: Double, to save: inout SaveData) -> BonusGrantResult {
        applyDailyBonus(coins: coins, xp: xp, to: &save)
    }

    private static func roundedNonNegative(_ value: Double) -> Int {
        guard value.isFinite else { return 0 }
        // Erst begrenzen, dann wandeln: `Int(1e300)` wuerde abstuerzen.
        return Int(Swift.min(Swift.max(0, JS.round(value)), Double(Int32.max)))
    }

    /// Bewahrt einen vom Run stammenden Zeitstempel, ohne kaputte Altwerte zu speichern.
    ///
    /// Anders als JavaScripts `Date.parse` versteht der Port nur ISO 8601 mit
    /// Zeitzone oder als reines Datum (UTC) - das ist, was `toISOString()`
    /// schreibt; andere Formate fallen auf `now`.
    static func normalizedTimestamp(_ value: String?, now: Date) -> String {
        let accepted: [ISO8601DateFormatter.Options] = [
            [.withInternetDateTime, .withFractionalSeconds], [.withInternetDateTime], [.withFullDate],
        ]
        if let value, !value.isEmpty {
            let parser = ISO8601DateFormatter()
            for options in accepted {
                parser.formatOptions = options
                if let date = parser.date(from: value) { return isoString(date) }
            }
        }
        return isoString(now)
    }

    /// Wie `Date.toISOString()`: UTC, immer drei Nachkommastellen. Die
    /// Millisekunden werden ganzzahlig gerechnet - der Formatter rundet die
    /// Bruchteile einer Sekunde sonst um eine Millisekunde falsch.
    private static func isoString(_ date: Date) -> String {
        let totalMs = (date.timeIntervalSince1970 * 1000).rounded()
        let seconds = (totalMs / 1000).rounded(.down)
        let ms = Int(totalMs - seconds * 1000)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        let base = formatter.string(from: Date(timeIntervalSince1970: seconds))
        return String(base.dropLast()) + "." + String(format: "%03d", ms) + "Z"
    }

    // MARK: - Talente

    /// Kauft genau einen Rang lokal mit einem kostenlosen Talentpunkt.
    /// `false`, wenn kein Punkt frei ist oder der Maximalrang erreicht ist.
    @discardableResult
    public static func purchaseTalent(_ talentId: TalentId, in save: inout SaveData) -> Bool {
        guard let talent = Talents.def(talentId) else { return false }
        let currentRank = save.talents[talentId] ?? 0
        if save.talentPoints < 1 || currentRank >= talent.maxRank { return false }
        save.talentPoints -= 1
        save.talents[talentId] = currentRank + 1
        return true
    }

    /// Setzt alle Talentraenge kostenlos zurueck und erstattet die investierten Punkte.
    ///
    /// Der Rueckgabewert sagt, ob etwas zurueckgesetzt wurde - ohne ihn
    /// meldete ein uebersprungener Guard einen Erfolg (Audit 2026-08-23).
    @discardableResult
    public static func resetTalents(in save: inout SaveData) -> Bool {
        let investedRanks = Talents.all.reduce(0) { $0 + (save.talents[$1.id] ?? 0) }
        if investedRanks <= 0 { return false }
        save.talentPoints += investedRanks
        save.talents = TalentRanks()
        return true
    }

    // MARK: - Laden

    /// Gemeinsamer Kauf von Form, Farbe und Aura. Die Reihenfolge der
    /// Pruefungen ist die der TS-Funktionen; `unlocked` ist die zusaetzliche
    /// Huerde der Aura (Mindestlevel) und steht hier und nicht nur in der
    /// Ladenanzeige, damit ein manipulierter Aufruf sie nicht umgehen kann.
    private static func purchaseCosmetic(
        category: CosmeticCategory, id: String, cost: Int, unlocked: Bool, in save: inout SaveData,
        owned: WritableKeyPath<SaveData, [String]>, equipped: WritableKeyPath<SaveData, String>
    ) -> Bool {
        if save[keyPath: owned].contains(id) { return false }
        if !unlocked { return false }
        if save.coins < cost { return false }
        save.coins -= cost
        save.coinsSpent += cost
        save[keyPath: owned] += [id]
        // Frisch Gekauftes gleich anziehen - wer kauft, will es sehen.
        save[keyPath: equipped] = id
        save.newCosmeticIds = Reconcile.unique((save.newCosmeticIds ?? []) + ["\(category.rawValue):\(id)"])
        save.lastPurchasedCosmetic = LastPurchasedCosmetic(category: category, id: id)
        return true
    }

    /// Kauft eine Schiffsform. `false`, wenn die ID unbekannt ist, das Guthaben
    /// nicht reicht oder die Form schon gehoert; der Spielstand bleibt dann unberuehrt.
    @discardableResult
    public static func purchaseShipShape(_ shapeId: String, in save: inout SaveData) -> Bool {
        guard let shape = Shop.shapes.first(where: { $0.id == shapeId }) else { return false }
        return purchaseCosmetic(
            category: .shapes, id: shape.id, cost: shape.cost, unlocked: true, in: &save,
            owned: \.ownedShipShapes, equipped: \.shipShape)
    }

    /// Kauft eine Farbe. Gleiche Regeln wie bei den Formen.
    @discardableResult
    public static func purchaseShipColor(_ colorId: String, in save: inout SaveData) -> Bool {
        guard let color = Shop.colors.first(where: { $0.id == colorId }) else { return false }
        return purchaseCosmetic(
            category: .colors, id: color.id, cost: color.cost, unlocked: true, in: &save,
            owned: \.ownedShipColors, equipped: \.shipColor)
    }

    /// Kauft eine Aura - mit Mindestlevel, falls die Aura eines verlangt.
    @discardableResult
    public static func purchaseShipAura(_ auraId: String, in save: inout SaveData) -> Bool {
        guard let aura = Shop.auras.first(where: { $0.id == auraId }) else { return false }
        return purchaseCosmetic(
            category: .auras, id: aura.id, cost: aura.cost,
            unlocked: Shop.auraLevelReached(aura, level: save.level), in: &save,
            owned: \.ownedShipAuras, equipped: \.shipAura)
    }

    /// Zieht eine bereits gekaufte Form, Farbe oder Aura an. Was nicht im
    /// Besitz ist, wird still abgelehnt - ein manipulierter Spielstand soll
    /// keine ungekaufte Form tragen koennen. `true`, wenn sich etwas geaendert hat.
    @discardableResult
    public static func equipShip(shape: String? = nil, color: String? = nil, aura: String? = nil,
                                 in save: inout SaveData) -> Bool {
        var changed = false
        // TS prueft `if (id && ...)`: ein leerer Text zaehlt wie "nicht angegeben".
        if let shape, !shape.isEmpty, save.ownedShipShapes.contains(shape), save.shipShape != shape {
            save.shipShape = shape
            changed = true
        }
        if let color, !color.isEmpty, save.ownedShipColors.contains(color), save.shipColor != color {
            save.shipColor = color
            changed = true
        }
        if let aura, !aura.isEmpty, save.ownedShipAuras.contains(aura), save.shipAura != aura {
            save.shipAura = aura
            changed = true
        }
        return changed
    }

    // MARK: - Achievements

    /// Prueft alle noch nicht freigeschalteten Achievements ohne Seiteneffekt.
    public static func previewAchievementIds(_ save: SaveData, _ run: RunStats) -> [String] {
        Achievements.all
            .filter { !save.unlockedAchievements.contains($0.id) && $0.check(save, run) }
            .map(\.id)
    }

    // MARK: - Debug

    /// Debug-Hilfe: gewaehrt Level, ohne einen Run spielen zu muessen.
    public static func grantLevels(_ count: Int, to save: inout SaveData) {
        let maxLevel = Balance.shared.maxLevel
        let currentLevel = Swift.min(maxLevel, Swift.max(1, save.level))
        // `count` vorab auf `maxLevel` begrenzt: dasselbe Ergebnis wie in TS,
        // aber ohne Ueberlauf bei `currentLevel + Int.max`.
        let gained = Swift.min(maxLevel, currentLevel + Swift.min(maxLevel, Swift.max(0, count))) - currentLevel
        for index in 0..<gained {
            save.level = currentLevel + index + 1
            _ = grantLevelReward(&save)
        }
        save.xp = 0
    }
}
