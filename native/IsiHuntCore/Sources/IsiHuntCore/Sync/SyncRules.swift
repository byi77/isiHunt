import Foundation

/// Welche Serverantworten einen Outbox-Eintrag austragen duerfen - Port der
/// Allowlisten aus `ProgressSyncSystem.ts` und `CloudSystem.ts`.
///
/// Die Klassifikation ist eine Allowlist, keine Heuristik
/// (ARCHITECTURE.md 8.3): Nur woertlich bekannte fachliche Ablehnungen sind
/// dauerhaft. Alles andere - Funkloch, Zeitueberschreitung, abgelaufene
/// Sitzung, unbekannte Meldung - wird wiederholt. Ein faelschlich behaltener
/// Eintrag kostet einen Retry, ein faelschlich verworfener den Fortschritt.
public enum SyncRejections {
    /// `PERMANENT_REJECTIONS` (`submit_progress_event`, `claim_daily_bonus`).
    /// Nicht hier: 'Fortschrittslauf zu schnell eingereicht' (Cooldown) und
    /// 'Profilstand noch nicht angelegt' (entsteht beim naechsten Abgleich).
    public static let progressEvent = [
        "Ungueltiger Tageslauf",
        "Ereignis-ID bereits mit anderem Lauf-Typ verwendet",
    ]

    /// `PERMANENT_BOT_VICTORY_REJECTIONS`. Nicht hier: 'Bot-Duell noch nicht
    /// beendet' und 'Bot-Duell zu schnell eingereicht' - beides Cooldowns.
    public static let botVictory = [
        "Bot-Duell nicht gestartet",
        "Ungueltiges Bot-Duell",
    ]

    /// `PERMANENTE_BESTWERT_ABLEHNUNGEN`. Nicht hier: Sitzungsfehler (ein neuer
    /// Login behebt sie) und 'Spielername bereits vergeben' (eine
    /// Namensaenderung behebt ihn).
    public static let bestScore = [
        "Punktestand nicht plausibel",
        "Ungueltiges Spielerprofil",
    ]

    /// `BELEG_FEHLT`: erledigt sich, sobald das Laufereignis angekommen ist -
    /// wird deshalb gezaehlt wiederholt, nicht verworfen.
    public static let bestScoreMissingEvidence = "Bestwert braucht ein bestaetigtes Laufereignis"

    /// `Anmeldung erforderlich`: die einzige fachliche Ablehnung von
    /// `start_bot_match` - ein Wiederholen aendert daran nichts.
    public static let signInRequired = "Anmeldung erforderlich"

    /// Die Meldung des Servers - nur, wenn er wirklich geantwortet hat.
    ///
    /// Das ist die Stelle, an der die App strenger sein kann als das Web: Dort
    /// meldet das SDK ein Funkloch als Antwort mit gesetztem `error`
    /// (CLAUDE.md "Wiederkehrende Fallen"); hier ist es ein eigener Fall
    /// (`BackendFailure.unreachable`) und traegt gar keine Meldung.
    public static func serverMessage(_ error: Error) -> String? {
        if case .rejected(let message)? = error as? BackendFailure { return message }
        return nil
    }

    /// TS `reasons.some((reason) => error.includes(reason))`.
    public static func matches(_ error: Error, _ allowlist: [String]) -> Bool {
        guard let message = serverMessage(error) else { return false }
        return allowlist.contains { message.contains($0) }
    }
}

/// Ein Lauf in der Outbox mit seinem Einreihungszeitpunkt - TS
/// `StoredProgressEvent`.
public struct StoredProgressEvent: Codable, Sendable, Equatable {
    public var event: ProgressEvent
    public var queuedAt: Double

    public init(event: ProgressEvent, queuedAt: Double) {
        self.event = event
        self.queuedAt = queuedAt
    }
}

/// Stand der Kosmetik fuer `sync_profile_cosmetics` - TS `PendingCosmeticSync`.
public struct CosmeticSnapshot: Codable, Sendable, Equatable {
    public var identity: String
    public var ownedShipShapes: [String]
    public var ownedShipColors: [String]
    public var ownedShipAuras: [String]
    public var shipShape: String
    public var shipColor: String
    public var shipAura: String
    /// Monotoner Marker; der Server bucht ihn nicht mehr als Kaufbeleg, das
    /// Web sendet ihn aber weiter mit.
    public var coinsSpent: Int

    public init(identity: String, save: SaveData) {
        self.identity = identity
        ownedShipShapes = save.ownedShipShapes
        ownedShipColors = save.ownedShipColors
        ownedShipAuras = save.ownedShipAuras
        shipShape = save.shipShape
        shipColor = save.shipColor
        shipAura = save.shipAura
        coinsSpent = save.coinsSpent
    }
}

/// Ein noch nicht zugestellter Bestwert - TS `PendingLeaderboardScore`.
public struct PendingBestScore: Codable, Sendable, Equatable {
    public var playerId: String
    public var playerName: String
    public var worldId: String
    public var level: Int
    public var score: Int
    public var bestCombo: Int
    public var durationMs: Double
    public var collected: RarityCounts
    public var recordedAt: String
    /// TS `belegVersuche`: wie oft dieser Wert am fehlenden Laufbeleg scheiterte.
    public var belegVersuche: Int?

    public init(playerId: String, playerName: String, worldId: String, level: Int, score: Int, bestCombo: Int,
                durationMs: Double, collected: RarityCounts, recordedAt: String, belegVersuche: Int? = nil)
    {
        self.playerId = playerId
        self.playerName = playerName
        self.worldId = worldId
        self.level = level
        self.score = score
        self.bestCombo = bestCombo
        self.durationMs = durationMs
        self.collected = collected
        self.recordedAt = recordedAt
        self.belegVersuche = belegVersuche
    }
}

/// Nutzlasten der Serverfunktionen - Feld fuer Feld wie `CloudSystem.ts`.
///
/// Der Server prueft die Plausibilitaet (Laufdauer, Reliktmenge, Punkte,
/// Endlos-Welt). Jede Abweichung hier waere eine Ablehnung, die das Web nicht
/// kennt; `SyncFixtureTests` vergleicht deshalb jeden Aufruf mit dem, was der
/// TypeScript-Code fuer dieselbe Eingabe sendet.
public enum SyncPayloads {
    public typealias Call = (function: String, params: [String: RawJSON])

    private static func int(_ value: Int) -> RawJSON { .number(Double(value)) }

    /// `Math.max(0, Math.round(value))`.
    private static func nonNegative(_ value: Double) -> RawJSON {
        .number(Double(Swift.max(0, JS.roundToInt(value))))
    }

    static func collected(_ counts: RarityCounts) -> RawJSON {
        var fields: [String: RawJSON] = [:]
        for rarity in RarityId.allCases { fields[rarity.rawValue] = int(counts[rarity]) }
        return .object(fields)
    }

    static func talents(_ ranks: TalentRanks) -> RawJSON {
        .object(ranks.raw.mapValues { RawJSON.number($0) })
    }

    // MARK: Laufereignis (`ProgressSyncSystem.enqueueRun`)

    /// Baut das Ereignis wie `enqueueRun`. Die Dauer wird hier schon gerundet:
    /// TS speichert sie ganzzahlig (`isProgressEvent` verlangt das), und der
    /// Server nimmt ohnehin `Math.round`.
    public static func event(
        stats: RunStats, progression: ProgressionResult, dailyKey: String?, eventId: String, createdAt: String
    ) -> ProgressEvent {
        ProgressEvent(
            eventId: eventId, worldId: stats.worldId, endlessRound: stats.endlessRound,
            endlessSessionId: stats.endlessSessionId, endlessTalents: stats.endlessTalents,
            score: stats.score, bestCombo: stats.bestCombo, xpGained: stats.xpGained,
            durationMs: Double(JS.roundToInt(stats.durationMs ?? 0)),
            coinsGained: progression.coinsGained, talentPointsGained: progression.talentPointsGained,
            collected: stats.collected, unlockedAchievementIds: progression.unlockedAchievementIds,
            dailyKey: dailyKey, createdAt: createdAt)
    }

    /// `CloudSystem.submitProgressEvent`: Endlos-Runden gehen an
    /// `submit_endless_round`, alles andere an `submit_progress_event`.
    public static func submit(_ event: ProgressEvent) -> Call {
        var params: [String: RawJSON] = [
            "p_event_id": .string(event.eventId),
            "p_world_id": .string(event.worldId),
            "p_score": nonNegative(Double(event.score)),
            "p_best_combo": nonNegative(Double(event.bestCombo)),
            "p_xp_gained": nonNegative(Double(event.xpGained)),
            "p_duration_ms": nonNegative(event.durationMs),
            "p_coins_gained": nonNegative(Double(event.coinsGained)),
            "p_talent_points_gained": nonNegative(Double(event.talentPointsGained)),
            "p_collected": collected(event.collected),
            "p_achievement_ids": .array(event.unlockedAchievementIds.map(RawJSON.string)),
        ]
        // TS prueft `event.endlessRound` auf Wahrheit - Runde 0 gilt als keine.
        if let round = event.endlessRound, round != 0 {
            params["p_round"] = int(round)
            // `undefined` faellt in JSON weg; der Schluessel fehlt dann ganz.
            if let session = event.endlessSessionId { params["p_session_id"] = .string(session) }
            params["p_talents"] = talents(event.endlessTalents ?? TalentRanks())
            return ("submit_endless_round", params)
        }
        params["p_daily_key"] = event.dailyKey.map(RawJSON.string) ?? .null
        return ("submit_progress_event", params)
    }

    // MARK: Boni

    /// Der Score wird bewusst nie mehr gesendet (TS `claimDailyBonus`).
    public static func claimDailyBonus(dailyKey: String, eventId: String) -> Call {
        ("claim_daily_bonus", ["p_daily_key": .string(dailyKey), "p_event_id": .string(eventId)])
    }

    public static func claimBotVictory(matchId: String) -> Call {
        ("claim_bot_victory_bonus", ["p_match_id": .string(matchId)])
    }

    public static func startBotMatch() -> Call { ("start_bot_match", [:]) }

    public static func claimDailyLoginBonus() -> Call { ("claim_daily_login_bonus", [:]) }

    // MARK: Talente

    public static func purchaseTalent(_ id: TalentId) -> Call {
        ("purchase_talent", ["p_talent_id": .string(id.rawValue)])
    }

    public static func resetTalents() -> Call { ("reset_talents", [:]) }

    public static func fetchProfile() -> Call { ("get_profile_progress", [:]) }

    // MARK: Kosmetik

    public static func cosmetics(_ snapshot: CosmeticSnapshot) -> Call {
        ("sync_profile_cosmetics", [
            "p_owned_ship_shapes": .array(snapshot.ownedShipShapes.map(RawJSON.string)),
            "p_owned_ship_colors": .array(snapshot.ownedShipColors.map(RawJSON.string)),
            "p_owned_ship_auras": .array(snapshot.ownedShipAuras.map(RawJSON.string)),
            "p_ship_shape": .string(snapshot.shipShape),
            "p_ship_color": .string(snapshot.shipColor),
            "p_ship_aura": .string(snapshot.shipAura),
            "p_coins_spent": int(JS.roundToInt(Double(snapshot.coinsSpent))),
        ])
    }

    // MARK: Bestwert (`CloudSystem.submitScore`)

    /// TS `normalizedRecordTimestamp`: der Zeitpunkt des Laufs, nicht des
    /// Uploads - ein Offline-Bestwert soll mit seinem echten Datum erscheinen.
    public static func recordTimestamp(_ value: String, nowMs: Double) -> String {
        if let ms = JSDate.parse(value), let iso = JSDate.isoString(ms: ms) { return iso }
        return JSDate.isoString(ms: nowMs) ?? value
    }

    /// `nil`, wenn das Web gar nicht erst sendet (kein Name, keine Kennung).
    ///
    /// `accessToken` haengt im Web an der alten anonymen Bestenliste. Fuer
    /// angemeldete Spieler wertet der Server ihn nicht aus (phase_2_34:
    /// geprueft wird nur ohne `auth.uid()`); er geht trotzdem mit, damit die
    /// Nutzlast der des Webs gleicht.
    public static func bestScore(_ pending: PendingBestScore, accessToken: String?, nowMs: Double) -> Call? {
        let name = PlayerName.sanitize(pending.playerName)
        guard !name.isEmpty, !pending.playerId.isEmpty else { return nil }
        return ("submit_best_score", [
            "p_player_id": .string(pending.playerId),
            "p_player_name": .string(name),
            "p_world_id": .string(pending.worldId),
            "p_player_level": .number(Double(Swift.max(1, JS.roundToInt(Double(pending.level))))),
            "p_score": nonNegative(Double(pending.score)),
            "p_best_combo": nonNegative(Double(pending.bestCombo)),
            "p_duration_ms": nonNegative(pending.durationMs),
            "p_collected": collected(pending.collected),
            "p_access_token": accessToken.map(RawJSON.string) ?? .null,
            "p_recorded_at": .string(recordTimestamp(pending.recordedAt, nowMs: nowMs)),
        ])
    }
}

/// TS `isProgressEvent`: Ein gespeichertes Ereignis, das diese Pruefung nicht
/// besteht, ist beschaedigt und wandert in die Quarantaene, statt die Outbox
/// zu blockieren.
public enum ProgressEventCheck {
    private typealias Limits = SyncConfig.EventLimits

    private static func isHexId(_ value: String, minLength: Int, maxLength: Int) -> Bool {
        let scalars = value.unicodeScalars
        return scalars.count >= minLength && scalars.count <= maxLength
            && scalars.allSatisfy { $0 == "-" || $0.properties.isASCIIHexDigit }
    }

    private static func isDailyKey(_ value: String) -> Bool {
        let scalars = Array(value.unicodeScalars)
        let dashes: Set<Int> = [4, 7]
        return scalars.count == 10 && scalars.enumerated().allSatisfy { index, scalar in
            dashes.contains(index) ? scalar == "-" : (scalar.value >= 48 && scalar.value <= 57)
        }
    }

    private static func isWholeNumber(_ value: Double, max: Double) -> Bool {
        value.isFinite && value.rounded(.towardZero) == value && value >= 0 && value <= max
    }

    public static func isValid(_ event: ProgressEvent) -> Bool {
        let collectedOk = RarityId.allCases.allSatisfy { (0...Limits.maxPerRarity).contains(event.collected[$0]) }
        let talentsOk = event.endlessTalents?.raw.values.allSatisfy {
            isWholeNumber($0, max: Limits.maxEndlessTalentRank)
        } ?? true
        return isHexId(event.eventId, minLength: Limits.idMinLength, maxLength: Limits.idMaxLength)
            && !event.worldId.isEmpty && event.worldId.utf16.count <= Limits.worldIdMaxLength
            && (0...Limits.maxScore).contains(event.score)
            && (0...Limits.maxCombo).contains(event.bestCombo)
            && (0...Limits.maxXp).contains(event.xpGained)
            && isWholeNumber(event.durationMs, max: Limits.maxDurationMs)
            && (event.endlessRound.map { (1...Limits.maxEndlessRound).contains($0) } ?? true)
            && (event.endlessSessionId.map {
                $0.unicodeScalars.count == Limits.sessionIdLength
                    && isHexId($0, minLength: Limits.sessionIdLength, maxLength: Limits.sessionIdLength)
            } ?? true)
            && talentsOk
            && (0...Limits.maxCoins).contains(event.coinsGained)
            && (0...Limits.maxTalentPoints).contains(event.talentPointsGained)
            && collectedOk
            && event.unlockedAchievementIds.count <= Limits.maxAchievements
            && event.unlockedAchievementIds.allSatisfy { !$0.isEmpty && $0.utf16.count <= Limits.maxAchievementIdLength }
            && (event.dailyKey.map(isDailyKey) ?? true)
            && JSDate.parse(event.createdAt) != nil
    }
}
