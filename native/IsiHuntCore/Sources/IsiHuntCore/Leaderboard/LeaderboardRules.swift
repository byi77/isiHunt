import Foundation

// MARK: - Eintraege (TS `LeaderboardEntry`, `EndlessLeaderboardEntry`, `DuelLeaderboardEntry`)

/// Die getrennten Wertungen der Ranglisten-Seite (`LeaderboardScene.ts`),
/// dazu seit Arena-Umbau Schritt 4 die Tagesbestenliste `today`. Die
/// Reihenfolge ist die der Reiter: Heute zuerst, dann die Allzeitliste
/// (`hunt`, Rohwert bleibt fuer die eingefrorenen Fixtures).
public enum LeaderboardMode: String, Sendable, CaseIterable, Hashable {
    case today, hunt, endless, duel
}

/// Was geladen werden soll.
///
/// `worldId` bleibt nur, weil `get_public_leaderboard` den Parameter hat und
/// die eingefrorenen Fixtures ihn pruefen. Die App setzt ihn nie: `scores`
/// haelt je Spieler nur den Allzeit-Bestwert, ein Stufenfilter zeigte also
/// nur, wessen Bestwert zufaellig auf dieser Stufe lag (Filter abgeschafft,
/// Arena-Umbau Schritt 4).
public struct LeaderboardQuery: Sendable, Equatable, Hashable {
    public let mode: LeaderboardMode
    /// `nil` heisst: alle Welten zusammen - der Normalfall im Web.
    public let worldId: String?
    /// Nur Tagesbestenliste: Berlin-Tag "JJJJ-MM-TT"
    /// (`DailyLeaderboardDay.key`). `nil` laesst den Server "heute" waehlen.
    public let day: String?

    public init(mode: LeaderboardMode, worldId: String? = nil, day: String? = nil) {
        self.mode = mode
        self.worldId = mode == .hunt ? worldId : nil
        self.day = mode == .today ? day : nil
    }
}

/// Zahlen bleiben `Double` wie in TypeScript: Der Server liefert Ganzzahlen,
/// aber wer hier rundet, zeigte bei einer schiefen Antwort etwas anderes als
/// das Web.
public struct HuntLeaderboardEntry: Sendable, Equatable {
    public let playerName: String
    public let level: Double
    public let score: Double
    public let bestCombo: Double
    public let createdAt: String
    public let worldId: String
    public let isOwn: Bool
}

/// Eine Zeile aus `get_daily_leaderboard` (Phase 2.76): der beste Lauf
/// eines Spielers an diesem Tag.
public struct DailyLeaderboardEntry: Sendable, Equatable {
    public let rank: Double
    public let playerName: String
    public let level: Double
    /// Stufe des besten Laufs, als Welt-ID wie ueberall auf dem Server.
    public let worldId: String
    public let score: Double
    public let bestCombo: Double
    public let createdAt: String
    public let isOwn: Bool
}

public struct EndlessLeaderboardEntry: Sendable, Equatable {
    public let rank: Double
    public let playerName: String
    public let score: Double
    public let rounds: Double
    public let createdAt: String
    public let isOwn: Bool
}

public struct DuelLeaderboardEntry: Sendable, Equatable {
    public let rank: Double
    public let playerName: String
    public let rating: Double
    public let matches: Double
    public let wins: Double
    public let losses: Double
    public let draws: Double
    public let isOwn: Bool
}

public enum LeaderboardList: Sendable, Equatable {
    case hunt([HuntLeaderboardEntry])
    case today([DailyLeaderboardEntry])
    case endless([EndlessLeaderboardEntry])
    case duel([DuelLeaderboardEntry])

    public var isEmpty: Bool {
        switch self {
        case .hunt(let entries): entries.isEmpty
        case .today(let entries): entries.isEmpty
        case .endless(let entries): entries.isEmpty
        case .duel(let entries): entries.isEmpty
        }
    }
}

// MARK: - Fehler

/// Warum eine Liste nicht kam.
///
/// Die Einteilung folgt der Regel aus CLAUDE.md ("Ein error ... heisst nicht
/// fachlich abgelehnt"): Nur Meldungen aus `LeaderboardConfig.permanentRejections`
/// gelten als dauerhaft. Ein Funkloch, eine Zeitueberschreitung und jede
/// unbekannte Servermeldung sind voruebergehend - dort hilft "Wiederholen".
public struct LeaderboardFailure: Error, Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        case offline
        case timeout
        /// Server hat geantwortet, die Meldung steht nicht auf der Allowlist.
        case transient
        /// Server hat geantwortet, die Meldung steht auf der Allowlist.
        case permanent
        case invalidResponse
        case session
        case notConfigured
    }

    public let kind: Kind
    /// Die Servermeldung - leer, wenn keine Antwort kam.
    public let message: String

    public init(_ kind: Kind, _ message: String = "") {
        self.kind = kind
        self.message = message
    }

    /// Lohnt ein neuer Versuch? Ohne Zugangsdaten im Build und bei einer
    /// fehlenden oder gesperrten Serverfunktion aendert er nichts.
    public var isRetryable: Bool {
        switch kind {
        case .offline, .timeout, .transient, .invalidResponse, .session: true
        case .permanent, .notConfigured: false
        }
    }

    /// Text fuer die Fehlerkarte. Im Web: "Bestenliste nicht erreichbar." und
    /// darunter die Meldung (`LeaderboardScene.loadList`).
    public var text: String {
        switch kind {
        case .notConfigured: return AccountText.notConfigured
        case .offline: return LeaderboardText.unreachableTitle + "\n" + AccountText.unreachable
        case .timeout: return LeaderboardText.unreachableTitle + "\n" + AccountText.serverTimeout
        case .invalidResponse: return LeaderboardText.unreachableTitle + "\n" + AccountText.invalidResponse
        case .session: return LeaderboardText.unreachableTitle + "\n" + AccountText.sessionLost
        case .transient, .permanent:
            return message.isEmpty ? LeaderboardText.unreachableTitle : LeaderboardText.unreachableTitle + "\n" + message
        }
    }
}

// MARK: - Aufruf und Auswertung

/// Reine Regeln der Bestenlisten - Port der Lese-Teile aus `CloudSystem.ts`
/// und der Anzeige-Entscheidungen aus `LeaderboardScene.ts`.
public enum LeaderboardRules {
    public struct Call: Sendable, Equatable {
        public let function: String
        public let params: [String: RawJSON]
    }

    /// Dieselben Funktionen und Parameter wie das Web. Nur die Jagd-Liste
    /// kennt Welt und Zugangstoken: `is_own` erkennt dort auch alte anonyme
    /// Eintraege ueber das Token, die beiden anderen Listen nur ueber
    /// `auth.uid()`.
    public static func call(_ query: LeaderboardQuery, accessToken: String?) -> Call {
        let limit = RawJSON.number(Double(LeaderboardConfig.limit))
        switch query.mode {
        case .hunt:
            return Call(function: "get_public_leaderboard", params: [
                "p_world_id": query.worldId.map(RawJSON.string) ?? .null,
                "p_access_token": accessToken.map(RawJSON.string) ?? .null,
                "p_limit": limit,
            ])
        case .today:
            return Call(function: "get_daily_leaderboard", params: [
                "p_day": query.day.map(RawJSON.string) ?? .null,
                "p_limit": limit,
            ])
        case .endless:
            return Call(function: "get_endless_leaderboard", params: ["p_limit": limit])
        case .duel:
            return Call(function: "get_duel_leaderboard", params: ["p_limit": limit])
        }
    }

    /// TS `finiteNonNegative`: `Number()` statt Typpruefung. `null` wird
    /// dabei zu 0 (nicht zum Ersatzwert) - so rechnet das Web, also hier auch.
    static func finiteNonNegative(_ value: RawJSON?, fallback: Double = 0) -> Double {
        let number = RawJSON.toNumber(value)
        return number.isFinite ? Swift.max(0, number) : fallback
    }

    /// TS `String(row.x)`: Ein fehlendes Feld heisst dort "undefined".
    static func jsString(_ value: RawJSON?) -> String {
        value?.jsString ?? "undefined"
    }

    /// Kein Array (Objekt, Text, `null`) heisst im Web: leere Liste.
    private static func rows(_ raw: RawJSON) -> [[String: RawJSON]] {
        guard case .array(let items) = raw else { return [] }
        // Ein Text- oder Zahl-Element liest das Web wie ein Objekt ohne
        // Felder - lauter Ersatzwerte. Bei `null` braeche das Web mit einem
        // TypeError ab; hier gilt dafuer dasselbe wie fuer Text.
        return items.map(\.fields)
    }

    public static func parse(_ raw: RawJSON, mode: LeaderboardMode) -> LeaderboardList {
        let rows = rows(raw)
        switch mode {
        case .hunt:
            return .hunt(rows.map { row in
                HuntLeaderboardEntry(
                    playerName: jsString(row["player_name"]),
                    level: Swift.max(LeaderboardConfig.minLevel,
                                     finiteNonNegative(row["player_level"], fallback: LeaderboardConfig.minLevel)),
                    score: finiteNonNegative(row["score"]),
                    bestCombo: finiteNonNegative(row["best_combo"]),
                    createdAt: jsString(row["created_at"]),
                    worldId: jsString(row["world_id"]),
                    isOwn: row["is_own"] == .bool(true))
            })
        case .today:
            return .today(rows.map { row in
                DailyLeaderboardEntry(
                    rank: Swift.max(LeaderboardConfig.minRank,
                                    finiteNonNegative(row["rank"], fallback: LeaderboardConfig.minRank)),
                    playerName: jsString(row["player_name"]),
                    level: Swift.max(LeaderboardConfig.minLevel,
                                     finiteNonNegative(row["player_level"], fallback: LeaderboardConfig.minLevel)),
                    worldId: jsString(row["world_id"]),
                    score: finiteNonNegative(row["score"]),
                    bestCombo: finiteNonNegative(row["best_combo"]),
                    createdAt: jsString(row["created_at"]),
                    isOwn: row["is_own"] == .bool(true))
            })
        case .endless:
            return .endless(rows.map { row in
                EndlessLeaderboardEntry(
                    rank: Swift.max(LeaderboardConfig.minRank,
                                    finiteNonNegative(row["rank"], fallback: LeaderboardConfig.minRank)),
                    playerName: jsString(row["player_name"]),
                    score: finiteNonNegative(row["score"]),
                    rounds: Swift.max(LeaderboardConfig.minRounds,
                                      finiteNonNegative(row["rounds"], fallback: LeaderboardConfig.minRounds)),
                    createdAt: jsString(row["created_at"]),
                    isOwn: row["is_own"] == .bool(true))
            })
        case .duel:
            return .duel(rows.map { row in
                DuelLeaderboardEntry(
                    rank: Swift.max(LeaderboardConfig.minRank,
                                    finiteNonNegative(row["rank"], fallback: LeaderboardConfig.minRank)),
                    playerName: jsString(row["player_name"]),
                    rating: Swift.max(LeaderboardConfig.minDuelRating,
                                      finiteNonNegative(row["rating"], fallback: LeaderboardConfig.fallbackDuelRating)),
                    matches: finiteNonNegative(row["matches"]),
                    wins: finiteNonNegative(row["wins"]),
                    losses: finiteNonNegative(row["losses"]),
                    draws: finiteNonNegative(row["draws"]),
                    isOwn: row["is_own"] == .bool(true))
            })
        }
    }

    /// Ordnet einen Fehler des Transports ein - Allowlist statt Heuristik.
    public static func classify(_ error: Error) -> LeaderboardFailure {
        switch error as? BackendFailure {
        case .unreachable?: return LeaderboardFailure(.offline)
        case .timeout?: return LeaderboardFailure(.timeout)
        case .missingSession?: return LeaderboardFailure(.session)
        case .invalidResponse?: return LeaderboardFailure(.invalidResponse)
        case .notConfigured?: return LeaderboardFailure(.notConfigured)
        case .rejected(let message)?:
            let permanent = LeaderboardConfig.permanentRejections.contains { message.contains($0) }
            return LeaderboardFailure(permanent ? .permanent : .transient, message)
        case nil:
            // Unbekannte Fehlerart: nicht als endgueltig verbuchen.
            return LeaderboardFailure(.transient, String(describing: error))
        }
    }

    /// TS `ProgressSyncSystem.pendingLeaderboardCount`: Laeufe, die noch auf
    /// den Upload warten und deshalb in der Liste fehlen. Tageslaeufe zaehlen
    /// nicht zur Jagd-Wertung; ein leerer `dailyKey` gilt wie im Web
    /// (`!event.dailyKey`) als keiner. Duelle laufen nicht ueber die Outbox.
    /// Die Tagesbestenliste zaehlt dieselben Laeufe wie die Jagd; Bonusrunden
    /// gehen nicht ueber die Outbox und fehlen hier wie dort.
    public static func pendingCount(_ events: [ProgressEvent], mode: LeaderboardMode) -> Int {
        switch mode {
        case .duel: return 0
        case .endless: return events.filter { $0.endlessRound != nil }.count
        case .hunt, .today: return events.filter { $0.endlessRound == nil && ($0.dailyKey ?? "").isEmpty }.count
        }
    }
}

// MARK: - Anzeige

/// Eine Zeile, wie `LeaderboardScene.renderList` & Co. sie zeichnen.
public struct LeaderboardRow: Sendable, Equatable, Identifiable {
    /// Position in der Serverantwort - stabil, auch wenn Raenge doppelt sind.
    public let id: Int
    public let rank: String
    public let name: String
    public let detail: String
    /// Rechts stehender Wert; Duelle zeigen keinen (das Rating steht im Detail).
    public let value: String?
    /// Jagd und Tagesbestenliste: Welt des Laufs, fuer die Stufenmarke.
    public let worldId: String?
    public let isOwn: Bool
    public let isPodium: Bool
}

/// Was die Seite unter Reitern und Filter zeigt.
public enum LeaderboardContent: Sendable, Equatable {
    /// `status` ist der rote Hinweis auf offene Laufbelege - oder `nil`.
    case rows([LeaderboardRow], status: String?)
    case empty(String)
    case failed(LeaderboardFailure)
}

public enum LeaderboardFormat {
    /// `toLocaleString('de-DE')`: Tausenderpunkt, bis zu drei Nachkommastellen.
    public static func number(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 3
        return formatter.string(from: NSNumber(value: value)) ?? JS.numberToString(value)
    }

    /// TS `formatRecordDate`: `TT.MM.JJJJ` in Ortszeit, sonst "DATUM UNBEKANNT".
    public static func recordDate(_ value: String, timeZone: TimeZone = .current) -> String {
        guard let ms = JSDate.parse(value) else { return LeaderboardText.unknownDate }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.day, .month, .year], from: Date(timeIntervalSince1970: ms / 1_000))
        guard let day = parts.day, let month = parts.month, let year = parts.year else {
            return LeaderboardText.unknownDate
        }
        return String(format: "%02d.%02d.%04d", day, month, year)
    }

    /// Zahlen in Textvorlagen (`${entry.rank}`) - JavaScript-Schreibweise.
    static func plain(_ value: Double) -> String { JS.numberToString(value) }
}

extension LeaderboardRules {
    public static func rows(_ list: LeaderboardList, timeZone: TimeZone = .current) -> [LeaderboardRow] {
        switch list {
        case .hunt(let entries):
            // Die Jagd-Liste nummeriert nach Position, nicht nach einem Feld:
            // `get_public_leaderboard` liefert keinen Rang.
            return entries.enumerated().map { index, entry in
                LeaderboardRow(
                    id: index, rank: String(index + 1), name: entry.playerName,
                    detail: LeaderboardText.huntDetail(
                        level: LeaderboardFormat.plain(entry.level),
                        date: LeaderboardFormat.recordDate(entry.createdAt, timeZone: timeZone)),
                    value: LeaderboardFormat.number(entry.score), worldId: entry.worldId,
                    isOwn: entry.isOwn, isPodium: index < LeaderboardConfig.podiumSize)
            }
        case .today(let entries):
            return entries.enumerated().map { index, entry in
                LeaderboardRow(
                    id: index, rank: LeaderboardFormat.plain(entry.rank), name: entry.playerName,
                    detail: LeaderboardText.todayDetail(
                        level: LeaderboardFormat.plain(entry.level),
                        time: DailyLeaderboardDay.time(entry.createdAt)),
                    value: LeaderboardFormat.number(entry.score), worldId: entry.worldId,
                    isOwn: entry.isOwn, isPodium: entry.rank <= Double(LeaderboardConfig.podiumSize))
            }
        case .endless(let entries):
            return entries.enumerated().map { index, entry in
                LeaderboardRow(
                    id: index, rank: LeaderboardFormat.plain(entry.rank), name: entry.playerName,
                    detail: LeaderboardText.endlessDetail(
                        rounds: LeaderboardFormat.plain(entry.rounds),
                        date: LeaderboardFormat.recordDate(entry.createdAt, timeZone: timeZone)),
                    value: LeaderboardFormat.number(entry.score), worldId: nil,
                    isOwn: entry.isOwn, isPodium: entry.rank <= Double(LeaderboardConfig.podiumSize))
            }
        case .duel(let entries):
            return entries.enumerated().map { index, entry in
                LeaderboardRow(
                    id: index, rank: LeaderboardFormat.plain(entry.rank), name: entry.playerName,
                    detail: LeaderboardText.duelDetail(entry), value: nil, worldId: nil,
                    isOwn: entry.isOwn, isPodium: entry.rank <= Double(LeaderboardConfig.podiumSize))
            }
        }
    }

    /// `LeaderboardScene.loadList` nach der Antwort: Fehler, Leerzustand
    /// (mit Hinweis auf wartende Laeufe) oder Liste samt rotem Hinweis.
    ///
    public static func content(
        _ result: Result<LeaderboardList, LeaderboardFailure>, pending: Int,
        timeZone: TimeZone = .current
    ) -> LeaderboardContent {
        let list: LeaderboardList
        switch result {
        case .failure(let failure): return .failed(failure)
        case .success(let value): list = value
        }
        if list.isEmpty {
            switch list {
            case .duel: return .empty(LeaderboardText.emptyDuel)
            case .today: return .empty(pending > 0 ? LeaderboardText.pendingHunt(pending) : LeaderboardText.emptyToday)
            case .endless: return .empty(pending > 0 ? LeaderboardText.pendingEndless(pending) : LeaderboardText.emptyEndless)
            case .hunt:
                return .empty(pending > 0 ? LeaderboardText.pendingHunt(pending) : LeaderboardText.emptyHunt)
            }
        }
        let status: String?
        if case .duel = list { status = nil } else { status = pending > 0 ? LeaderboardText.pendingStatus(pending) : nil }
        return .rows(rows(list, timeZone: timeZone), status: status)
    }
}

// MARK: - Backend

/// Lesender Zugang zu den Ranglisten.
///
/// Getrennt von `AccountBackend.rpc`, weil der Server diese Funktionen
/// auch `anon` freigibt und supabase-js im Web ohne Sitzung schlicht den
/// Projektschluessel schickt. Eine abgelaufene Sitzung soll die Liste deshalb
/// nicht leeren, sondern nur die eigene Hervorhebung kosten.
public protocol LeaderboardBackend: Sendable {
    func readRPC(_ function: String, params: [String: RawJSON]) async throws -> RawJSON
}

/// Laedt eine Liste mit Frist - TS `fetchLeaderboard` & Co.
public struct LeaderboardService: Sendable {
    private let backend: LeaderboardBackend
    private let timeoutMs: Double

    public init(backend: LeaderboardBackend, timeoutMs: Double = AccountConfig.backendTimeoutMs) {
        self.backend = backend
        self.timeoutMs = timeoutMs
    }

    public func load(_ query: LeaderboardQuery, accessToken: String?) async -> Result<LeaderboardList, LeaderboardFailure> {
        let call = LeaderboardRules.call(query, accessToken: accessToken)
        let backend = self.backend
        do {
            let raw = try await withDeadline(ms: timeoutMs) {
                try await backend.readRPC(call.function, params: call.params)
            }
            return .success(LeaderboardRules.parse(raw, mode: query.mode))
        } catch {
            return .failure(LeaderboardRules.classify(error))
        }
    }
}
