#if DEBUG
import Foundation
import IsiHuntCore

/// Nachgebaute Bestenlisten fuer den Simulator - nur im Debug-Build.
///
/// Warum es den braucht: Der Server ist Produktion. Liste, Leerzustand und
/// Fehlerkarten sollen sich vorfuehren lassen, ohne ihn zu fragen.
///
/// Eingeschaltet per Startargument, z. B.
/// `xcrun simctl launch <Geraet> io.github.byi77.isihunt.native -IsiHuntAccountDemo signedIn -IsiHuntLeaderboardDemo empty`.
/// Laeuft eine Konto-Vorfuehrung ohne dieses Argument, gilt `filled` - sonst
/// fragte ein Demo-Konto den echten Server.
enum LeaderboardDemo: String, CaseIterable {
    /// Volle Listen in allen Wertungen, "Nina" ist hervorgehoben (unter
    /// "Heute" erst nach einem gebuchten Lauf).
    case filled
    /// Alle Listen leer.
    case empty
    /// Wie `filled`, aber jede Antwort braucht drei Sekunden - Ladezustand.
    case slow
    /// Kein Netz. Auch in den anderen Faellen ist der Server "weg", solange
    /// `DebugAccountBackend.offlineFlag` im tmp-Ordner der App liegt - so
    /// laesst sich "Wiederholen" vorfuehren.
    case offline
    /// Unbekannte Servermeldung: voruebergehend, mit "Wiederholen".
    case serverError
    /// Funktion fehlt auf dem Server: dauerhaft, ohne "Wiederholen".
    case outdated

    static let argument = "-IsiHuntLeaderboardDemo"

    static var current: LeaderboardDemo? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: argument), arguments.indices.contains(index + 1) else { return nil }
        return LeaderboardDemo(rawValue: arguments[index + 1])
    }
}

actor DebugLeaderboardBackend: LeaderboardBackend {
    private let demo: LeaderboardDemo
    /// Der Demo-Server des Kontos, falls einer laeuft: Unter "Heute" steht
    /// der eigene Eintrag nur, wenn dort heute ein Lauf gebucht wurde - so
    /// prueft der UI-Test den Weg vom Lauf bis in die Liste.
    private let account: DebugAccountBackend?

    init(demo: LeaderboardDemo, account: DebugAccountBackend? = nil) {
        self.demo = demo
        self.account = account
    }

    private static var isOffline: Bool {
        let tmp = URL(fileURLWithPath: NSTemporaryDirectory())
        return FileManager.default.fileExists(atPath: tmp.appendingPathComponent(DebugAccountBackend.offlineFlag).path)
    }

    func readRPC(_ function: String, params: [String: RawJSON]) async throws -> RawJSON {
        print("[DemoLeaderboard] \(function) \(params.keys.sorted().joined(separator: ","))")
        // Kurz warten, damit der Ladezustand ueberhaupt zu sehen ist.
        try? await Task.sleep(nanoseconds: demo == .slow ? 3_000_000_000 : 500_000_000)
        if demo == .offline || Self.isOffline { throw BackendFailure.unreachable }
        switch demo {
        case .serverError: throw BackendFailure.rejected("canceling statement due to statement timeout")
        case .outdated:
            throw BackendFailure.rejected("Could not find the function public.\(function) in the schema cache")
        case .empty: return []
        case .filled, .slow, .offline: break
        }
        switch function {
        case "get_public_leaderboard":
            let world = params["p_world_id"]?.stringValue
            let rows = Self.hunt.filter { world == nil || $0.world == world }
            return .array(rows.map { row in
                ["player_name": .string(row.name), "player_level": .number(Double(row.level)),
                 "score": .number(Double(row.score)), "best_combo": .number(Double(row.combo)),
                 "created_at": .string(row.date), "world_id": .string(row.world),
                 "is_own": .bool(row.name == Self.ownName)]
            })
        case "get_daily_leaderboard":
            return await dailyRows(day: params["p_day"]?.stringValue ?? DailyLeaderboardDay.key(at: Date()))
        case "get_endless_leaderboard":
            return .array(Self.endless.enumerated().map { index, row in
                ["rank": .number(Double(index + 1)), "player_name": .string(row.name),
                 "score": .number(Double(row.score)), "rounds": .number(Double(row.rounds)),
                 "total_score": .number(Double(row.score * 2)), "created_at": .string(row.date),
                 "is_own": .bool(row.name == Self.ownName)]
            })
        case "get_duel_leaderboard":
            return .array(Self.duel.enumerated().map { index, row in
                ["rank": .number(Double(index + 1)), "player_name": .string(row.name),
                 "rating": .number(Double(row.rating)), "matches": .number(Double(row.wins + row.losses + row.draws)),
                 "wins": .number(Double(row.wins)), "losses": .number(Double(row.losses)),
                 "draws": .number(Double(row.draws)), "is_own": .bool(row.name == Self.ownName)]
            })
        default:
            throw BackendFailure.rejected("Demo kennt \(function) nicht")
        }
    }

    /// Fremde Eintraege von heute plus der eigene beste Lauf, sortiert und
    /// nummeriert wie `get_daily_leaderboard`.
    private func dailyRows(day: String) async -> RawJSON {
        let nowMs = Date().timeIntervalSince1970 * 1_000
        var rows: [[String: RawJSON]] = Self.today.map { row in
            ["player_name": .string(row.name), "player_level": .number(Double(row.level)),
             "world_id": .string(row.world), "score": .number(Double(row.score)),
             "best_combo": .number(Double(row.combo)),
             "created_at": .string(JSDate.isoString(ms: nowMs - Double(row.minutesAgo) * 60_000) ?? ""),
             "is_own": false]
        }
        if let own = await account?.dailyBoardRow(day: day) { rows.append(own) }
        rows.sort { RawJSON.toNumber($0["score"]) > RawJSON.toNumber($1["score"]) }
        return .array(rows.prefix(LeaderboardConfig.limit).enumerated().map { index, row in
            var ranked = row
            ranked["rank"] = .number(Double(index + 1))
            return .object(ranked)
        })
    }

    // MARK: Beispieldaten

    /// Heutige Laeufe der anderen; Nina fehlt bewusst, ihr Eintrag kommt
    /// nur aus einem gebuchten Lauf.
    private static let today: [(name: String, level: Int, score: Int, combo: Int, world: String, minutesAgo: Int)] = [
        ("Mira", 27, 9_840, 28, "frostzinne", 12),
        ("Ole", 31, 7_420, 24, "glutmark", 95),
        ("Pia", 11, 3_310, 12, "silberhain", 40),
    ]

    /// Wie das Demo-Konto in `DebugAccountBackend`.
    private static let ownName = "Nina"

    private static let hunt: [(name: String, level: Int, score: Int, combo: Int, date: String, world: String)] = [
        ("Ole", 31, 48_250, 64, "2026-12-12T19:04:00Z", "glutmark"),
        ("Mira", 27, 41_900, 52, "2026-12-10T08:30:00Z", "frostzinne"),
        ("Kaspar", 24, 37_480, 47, "2026-12-13T21:15:00Z", "silberhain"),
        ("Lio", 19, 29_960, 38, "2026-12-08T17:45:00Z", "frostzinne"),
        ("Nina", 12, 18_400, 31, "2026-12-11T12:00:00Z", "silberhain"),
        ("Jules", 15, 17_120, 29, "2026-12-01T09:12:00Z", "glutmark"),
        ("Pia", 11, 14_050, 22, "2026-11-28T16:40:00Z", "silberhain"),
        ("Theo", 9, 11_870, 19, "2026-11-30T10:05:00Z", "frostzinne"),
        ("Emil", 7, 8_420, 14, "2026-12-05T18:22:00Z", "silberhain"),
        ("Romy", 4, 5_310, 9, "2026-12-14T07:58:00Z", "silberhain"),
    ]

    private static let endless: [(name: String, score: Int, rounds: Int, date: String)] = [
        ("Mira", 96_400, 14, "2026-12-12T20:10:00Z"),
        ("Nina", 71_250, 11, "2026-12-13T18:02:00Z"),
        ("Ole", 64_800, 10, "2026-12-09T22:41:00Z"),
        ("Kaspar", 40_120, 7, "2026-12-06T15:30:00Z"),
        ("Pia", 22_600, 4, "2026-12-02T11:11:00Z"),
        ("Romy", 9_870, 2, "2026-12-14T08:20:00Z"),
    ]

    private static let duel: [(name: String, rating: Int, wins: Int, losses: Int, draws: Int)] = [
        ("Ole", 1_312, 21, 6, 2),
        ("Kaspar", 1_188, 14, 8, 1),
        ("Mira", 1_104, 9, 7, 0),
        ("Nina", 1_046, 6, 5, 1),
        ("Lio", 978, 3, 6, 0),
        ("Theo", 902, 1, 5, 1),
    ]
}
#endif
