import Foundation

/// Bonusrechte, aus denen `start_boosted_run_internal` beim Start abbucht -
/// TS `BoostBalance`.
public struct BoostBalance: Sendable, Equatable {
    /// Noch nicht verbrauchte Bonusrunden ueber alle aktiven Rechte.
    public let remaining: Int
    /// Faktor des Rechts, das der Server als naechstes verbraucht (aeltestes zuerst).
    public let nextFactor: Double

    public init(remaining: Int, nextFactor: Double) {
        self.remaining = remaining
        self.nextFactor = nextFactor
    }

    public static let none = BoostBalance(remaining: 0, nextFactor: BoostedRunConfig.minimumFactor)
}

/// Bestaetigter Start einer XP-Bonusrunde - TS `BoostedRunStart`.
public struct BoostedRunStart: Codable, Sendable, Equatable {
    public let runId: String
    public let status: String
    public let startedAt: String
    public let expiresAt: String
    public let factor: Double
    public let remainingApplications: Int

    public init(runId: String, status: String, startedAt: String, expiresAt: String, factor: Double,
                remainingApplications: Int)
    {
        self.runId = runId
        self.status = status
        self.startedAt = startedAt
        self.expiresAt = expiresAt
        self.factor = factor
        self.remainingApplications = remainingApplications
    }
}

/// Was der Server zum Buchen braucht - TS `BoostedRunFinishInput`. Ganze
/// Zahlen, weil die Edge-Funktion `Number.isInteger` prueft.
public struct BoostedRunFinishInput: Codable, Sendable, Equatable {
    public let runId: String
    public let score: Int
    public let bestCombo: Int
    public let durationMs: Int
    public let collected: RarityCounts
    public let achievementIds: [String]

    public init(runId: String, score: Int, bestCombo: Int, durationMs: Int, collected: RarityCounts,
                achievementIds: [String])
    {
        self.runId = runId
        self.score = score
        self.bestCombo = bestCombo
        self.durationMs = durationMs
        self.collected = collected
        self.achievementIds = achievementIds
    }
}

/// Ein Start, dessen Antwort noch aussteht - TS `PendingBoostedStart`.
public struct PendingBoostedStart: Codable, Sendable, Equatable {
    public let worldId: String
    public let requestId: String
}

/// Ein gespielter, noch nicht gebuchter Abschluss - TS `PendingBoostedFinish`.
public struct PendingBoostedFinish: Codable, Sendable, Equatable {
    public let run: BoostedRunStart
    public let input: BoostedRunFinishInput
    /// Nur in der App: Welt der Runde, fuer die Ergebnisseite nach einem
    /// Neustart. Der Server kennt sie aus dem Start.
    public let worldId: String?

    public init(run: BoostedRunStart, input: BoostedRunFinishInput, worldId: String? = nil) {
        self.run = run
        self.input = input
        self.worldId = worldId
    }
}

/// Bestaetigte Buchung - TS `BoostedRunFinish` ohne das rohe Profil.
public struct BoostedRunSettlement: Sendable, Equatable {
    public let runId: String
    public let baseXp: Int
    public let bonusXp: Int
}

public enum BoostedStartAnswer: Sendable, Equatable {
    case started(BoostedRunStart)
    /// Dieselbe Request-ID gehoert zu einer Runde, die schon abgerechnet,
    /// abgebrochen oder abgelaufen ist.
    case ended(status: String)
    /// Bekannte Absage mit `retryable: false`. Abgebucht wurde fuer diese
    /// Request-ID nichts.
    case finalRejection(code: String)
    case unauthorized
    /// Alles andere - der Auftrag bleibt liegen.
    case retryable(code: String?)
}

public enum BoostedFinishAnswer: Sendable, Equatable {
    case settled(BoostedRunSettlement)
    case finalRejection(code: String)
    case unauthorized
    case retryable(code: String?)
}

public enum RunEffectsAnswer: Sendable, Equatable {
    /// `nil`: keine Effekte (`unavailable`, endgueltig) - kein Fehler.
    case effects(RunEffects?)
    case failure(String)
}

/// Regeln der Bonusrunden - Port der Antwortpruefung aus `CloudSystem.ts`
/// (`fetchBoostBalance`, `startBoostedRun`, `finishBoostedRun`,
/// `startRewardEffectRun`) und `ResultScene.createBoostedResult`.
public enum BoostedRunRules {
    /// Endgueltig nur, wenn der Server selbst `retryable: false` meldet. Die
    /// Edge-Funktion schickt `unavailable` auch mit `true` (RPC-Fehler, 503) -
    /// das ist ein Serverproblem, keine verbrauchte Runde (ADR-0047).
    public static let finalRejectionCodes: Set<String> = ["unavailable", "conflict", "invalid_request"]

    static let effectKeys: Set<String> = ["speed", "magnetism", "combo_grace"]

    /// TS `finiteNonNegative`.
    static func finiteNonNegative(_ value: RawJSON?, fallback: Double = 0) -> Double {
        let number = RawJSON.toNumber(value)
        return number.isFinite ? Swift.max(0, number) : fallback
    }

    static func code(_ body: RawJSON?) -> String? {
        if case .string(let text)? = body?["code"] { return text }
        return nil
    }

    static func isFinal(_ body: RawJSON?) -> String? {
        guard let code = code(body), finalRejectionCodes.contains(code), body?["retryable"] == .bool(false)
        else { return nil }
        return code
    }

    // MARK: Bestand

    /// `fetchBoostBalance`: Zeilen der Reihe nach (der Server sortiert nach
    /// `created_at`); der Faktor kommt vom ersten Recht mit Bestand.
    public static func balance(rows: RawJSON) -> BoostBalance {
        guard case .array(let items) = rows else { return .none }
        var remaining = 0
        var nextFactor = BoostedRunConfig.minimumFactor
        for row in items {
            let count = Int(finiteNonNegative(row["remaining_applications"]).rounded(.towardZero))
            if count <= 0 { continue }
            if remaining == 0 {
                nextFactor = Swift.max(BoostedRunConfig.minimumFactor,
                                       finiteNonNegative(row["factor"], fallback: BoostedRunConfig.minimumFactor))
            }
            remaining += count
        }
        return BoostBalance(remaining: remaining, nextFactor: nextFactor)
    }

    public static var balanceQuery: RowQuery {
        RowQuery(table: BoostedRunConfig.boostsTable, columns: BoostedRunConfig.boostsColumns,
                 equals: ["status": BoostedRunConfig.activeStatus],
                 greaterThan: ["remaining_applications": 0], orderAscending: "created_at")
    }

    // MARK: Start

    public static func startBody(worldId: String, requestId: String) -> [String: RawJSON] {
        ["action": "start", "requestId": .string(requestId), "worldId": .string(worldId),
         "mode": .string(BoostedRunConfig.mode)]
    }

    public static func classifyStart(_ response: FunctionResponse) -> BoostedStartAnswer {
        let body = response.body
        if code(body) == "unauthorized" { return .unauthorized }
        if let final = isFinal(body) { return .finalRejection(code: final) }
        guard response.isSuccess, body?["ok"] == .bool(true),
            case .string(let runId)? = body?["runId"], case .string(let status)? = body?["status"]
        else { return .retryable(code: code(body)) }
        guard status == BoostedRunConfig.activeStatus else { return .ended(status: status) }
        guard case .string(let startedAt)? = body?["startedAt"], case .string(let expiresAt)? = body?["expiresAt"]
        else { return .retryable(code: nil) }
        return .started(BoostedRunStart(
            runId: runId, status: status, startedAt: startedAt, expiresAt: expiresAt,
            factor: Swift.max(BoostedRunConfig.minimumFactor,
                              finiteNonNegative(body?["factor"], fallback: BoostedRunConfig.minimumFactor)),
            remainingApplications: Int(finiteNonNegative(body?["remainingApplications"]))))
    }

    // MARK: Abschluss

    /// `endRun` im Web: Punkte samt Abschlusspraemie, Dauer der Runde.
    /// Die Erfolge werden an einer Kopie des Spielstands ermittelt, auf die
    /// der Lauf schon angewendet ist - so wie `applyRun` sie bei einem
    /// normalen Lauf meldet. Das Web pruefte gegen den Stand vor dem Lauf und
    /// uebersah damit Erfolge, die an Summen oder am Level haengen.
    ///
    /// `missionDay`: Tagesschluessel vom Start - eine Bonusrunde ist eine Jagd
    /// und erfuellt Tagesauftraege wie sie.
    public static func finishInput(
        runId: String, stats: RunStats, save: SaveData, missionDay: String? = nil
    ) -> BoostedRunFinishInput {
        var preview = save
        let achievements = ProgressionSystem.applyRun(stats, to: &preview, missionDay: missionDay)
            .unlockedAchievementIds
        return BoostedRunFinishInput(
            runId: runId, score: stats.score, bestCombo: stats.bestCombo,
            durationMs: JS.roundToInt(stats.durationMs ?? 0), collected: stats.collected,
            achievementIds: achievements)
    }

    public static func finishBody(_ input: BoostedRunFinishInput) -> [String: RawJSON] {
        var collected: [String: RawJSON] = [:]
        for rarity in RarityId.allCases { collected[rarity.rawValue] = .number(Double(input.collected[rarity])) }
        return [
            "action": "finish", "runId": .string(input.runId), "score": .number(Double(input.score)),
            "bestCombo": .number(Double(input.bestCombo)), "durationMs": .number(Double(input.durationMs)),
            "collected": .object(collected), "achievementIds": .array(input.achievementIds.map(RawJSON.string)),
        ]
    }

    public static func classifyFinish(_ response: FunctionResponse) -> BoostedFinishAnswer {
        let body = response.body
        if code(body) == "unauthorized" { return .unauthorized }
        if let final = isFinal(body) { return .finalRejection(code: final) }
        guard response.isSuccess, body?["ok"] == .bool(true), body?["status"] == .string("settled"),
            case .string(let runId)? = body?["runId"]
        else { return .retryable(code: code(body)) }
        return .settled(BoostedRunSettlement(
            runId: runId, baseXp: Int(finiteNonNegative(body?["baseXp"])),
            bonusXp: Int(finiteNonNegative(body?["bonusXp"]))))
    }

    public static func abandonBody(runId: String) -> [String: RawJSON] {
        ["action": "abandon", "runId": .string(runId)]
    }

    /// ResultScene.ts: was die Buchung am Spielstand veraendert hat.
    public static func progression(before: SaveData, after: SaveData, score: Int) -> ProgressionResult {
        ProgressionResult(
            levelsGained: Swift.max(0, after.level - before.level),
            newLevel: after.level,
            talentPointsGained: Swift.max(0, after.talentPoints - before.talentPoints),
            coinsGained: Swift.max(0, after.coins - before.coins),
            unlockedWorldIds: Worlds.all
                .filter { $0.unlockLevel > before.level && $0.unlockLevel <= after.level }.map(\.id),
            unlockedAchievementIds: after.unlockedAchievements.filter { !before.unlockedAchievements.contains($0) },
            isNewBestScore: score > before.bestScore)
    }

    // MARK: Laufeffekte

    public static func effectsBody(worldId: String, requestId: String) -> [String: RawJSON] {
        ["action": "startEffects", "requestId": .string(requestId), "worldId": .string(worldId)]
    }

    /// `startRewardEffectRun`: `unavailable` mit `retryable: false` heisst
    /// "keine Effekte" - auch im Inhalt einer 4xx-Absage.
    public static func classifyEffects(_ response: FunctionResponse) -> RunEffectsAnswer {
        let body = response.body
        if code(body) == "unavailable", body?["retryable"] == .bool(false) { return .effects(nil) }
        guard response.isSuccess, body?["ok"] == .bool(true), case .object(let raw)? = body?["effects"] else {
            return .failure(BoostedRunText.effectNotConfirmed)
        }
        var effects = RunEffects()
        for (key, value) in raw {
            guard effectKeys.contains(key), value == .number(RewardCodes.runEffectFactor) else {
                return .failure(BoostedRunText.effectUnknown)
            }
            switch key {
            case "speed": effects.speed = RewardCodes.runEffectFactor
            case "magnetism": effects.magnetism = RewardCodes.runEffectFactor
            default: effects.comboGrace = RewardCodes.runEffectFactor
            }
        }
        return .effects(raw.isEmpty ? nil : effects)
    }
}

extension PlayerStats {
    /// GameScene.ts `applyRewardEffects`: Tempo, Magnet (Radius und Zug) und
    /// Serienfenster, das Fenster wie dort gerundet.
    public func applying(_ effects: RunEffects?) -> PlayerStats {
        guard let effects else { return self }
        let magnetism = effects.magnetism ?? 1
        return PlayerStats(
            talentRanks: talentRanks,
            moveSpeed: moveSpeed * (effects.speed ?? 1),
            collectRadius: collectRadius,
            magnetRadius: magnetRadius * magnetism,
            magnetPullSpeed: magnetPullSpeed * magnetism,
            runDurationMs: runDurationMs,
            comboGraceMs: JS.round(comboGraceMs * (effects.comboGrace ?? 1)),
            rarityPromotionChance: rarityPromotionChance,
            xpMultiplier: xpMultiplier,
            scoreMultiplier: scoreMultiplier,
            seriesMultiplierBonus: seriesMultiplierBonus,
            obstacleResistance: obstacleResistance,
            critChance: critChance)
    }
}
