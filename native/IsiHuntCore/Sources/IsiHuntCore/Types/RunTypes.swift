import Foundation

/// Ein benannter Posten der Abschlussrechnung, wie ihn das Ergebnis zeigt.
public struct RunBonusEntrySummary: Codable, Sendable, Equatable {
    public let id: String
    public let label: String
    public let detail: String
    public let score: Int
    public let xp: Int

    public init(id: String, label: String, detail: String, score: Int, xp: Int) {
        self.id = id
        self.label = label
        self.detail = detail
        self.score = score
        self.xp = xp
    }
}

public struct RunBonusSummary: Codable, Sendable, Equatable {
    public let entries: [RunBonusEntrySummary]
    public let score: Int
    public let xp: Int
    /// Ob der Deckel die Summe unter die Einzelposten gekuerzt hat.
    public let capped: Bool

    public init(entries: [RunBonusEntrySummary], score: Int, xp: Int, capped: Bool) {
        self.entries = entries
        self.score = score
        self.xp = xp
        self.capped = capped
    }
}

/// Ergebnis eines einzelnen Runs - Eingabe fuer Progression und Erfolge.
public struct RunStats: Codable, Sendable, Equatable {
    public var worldId: String
    /// Eigenstaendige 30-Sekunden-Runde im Endlosmodus.
    public var endlessRound: Int?
    public var endlessSessionId: String?
    public var endlessTalents: TalentRanks?
    public var score: Int
    public var bestCombo: Int
    public var bestMultiplier: Double
    public var collected: RarityCounts
    public var totalCollected: Int
    /// Relikte, die verblasst sind, bevor sie eingesammelt wurden.
    public var missed: Int
    public var xpGained: Int
    /// Abschlusspraemien, bereits in `score` und `xpGained` enthalten - die
    /// Summen sind verrechnet, damit jeder Pfad dieselbe Zahl sieht.
    public var bonus: RunBonusSummary?
    /// Dauer des Runs; temporaere Duell-Talente koennen sie verlaengern.
    public var durationMs: Double?
    /// Lokaler Zeitpunkt des Run-Endes, auch fuer einen spaeteren Offline-Upload.
    public var completedAt: String?

    public init(
        worldId: String, endlessRound: Int? = nil, endlessSessionId: String? = nil,
        endlessTalents: TalentRanks? = nil, score: Int, bestCombo: Int, bestMultiplier: Double,
        collected: RarityCounts, totalCollected: Int, missed: Int, xpGained: Int,
        bonus: RunBonusSummary? = nil, durationMs: Double? = nil, completedAt: String? = nil
    ) {
        self.worldId = worldId
        self.endlessRound = endlessRound
        self.endlessSessionId = endlessSessionId
        self.endlessTalents = endlessTalents
        self.score = score
        self.bestCombo = bestCombo
        self.bestMultiplier = bestMultiplier
        self.collected = collected
        self.totalCollected = totalCollected
        self.missed = missed
        self.xpGained = xpGained
        self.bonus = bonus
        self.durationMs = durationMs
        self.completedAt = completedAt
    }
}

/// In welchem Modus ein Run laeuft. `challenge` schreibt keine Progression.
public enum RunMode: String, Codable, Sendable {
    case solo, endless, challenge, daily, bot
}

/// Eine aktive Talentverstaerkung, getrennt in Name und Wirkung - die
/// Pausenliste setzt beides in zwei Spalten.
public struct ActiveTalentLine: Codable, Sendable, Equatable {
    /// Talentname, bereits in Grossbuchstaben.
    public let name: String
    public let rank: Int
    /// Die Wirkung, fertig formatiert - etwa "+12" oder "-25%".
    public let effect: String

    public init(name: String, rank: Int, effect: String) {
        self.name = name
        self.rank = rank
        self.effect = effect
    }
}

/// Was ein Run an Progression ausgeloest hat - fuer den Ergebnisbildschirm.
public struct ProgressionResult: Codable, Sendable, Equatable {
    public var levelsGained: Int
    public var newLevel: Int
    public var talentPointsGained: Int
    public var coinsGained: Int
    public var unlockedWorldIds: [String]
    public var unlockedAchievementIds: [String]
    public var isNewBestScore: Bool

    public init(
        levelsGained: Int, newLevel: Int, talentPointsGained: Int, coinsGained: Int,
        unlockedWorldIds: [String], unlockedAchievementIds: [String], isNewBestScore: Bool
    ) {
        self.levelsGained = levelsGained
        self.newLevel = newLevel
        self.talentPointsGained = talentPointsGained
        self.coinsGained = coinsGained
        self.unlockedWorldIds = unlockedWorldIds
        self.unlockedAchievementIds = unlockedAchievementIds
        self.isNewBestScore = isNewBestScore
    }
}

/// Ein abgeschlossener Solo-Run fuer den geraeteuebergreifenden Abgleich.
public struct ProgressEvent: Codable, Sendable, Equatable {
    public var eventId: String
    public var worldId: String
    public var endlessRound: Int?
    public var endlessSessionId: String?
    public var endlessTalents: TalentRanks?
    public var score: Int
    public var bestCombo: Int
    public var xpGained: Int
    public var durationMs: Double
    public var coinsGained: Int
    public var talentPointsGained: Int
    public var collected: RarityCounts
    public var unlockedAchievementIds: [String]
    /// Nur fuer Tageslaeufe; der Server bindet den Bonus an dieses Event.
    public var dailyKey: String?
    public var createdAt: String
}
