import Foundation
import Testing
@testable import IsiHuntCore

/// Lesender Server nach Drehbuch: eine Antwort, jeder Aufruf wird
/// aufgezeichnet.
actor ScriptedLeaderboardBackend: LeaderboardBackend {
    enum Answer: Sendable {
        case ok(RawJSON)
        case reject(String)
        case network
        case hang
    }

    private(set) var calls: [LeaderboardRules.Call] = []
    private let answer: Answer

    init(_ answer: Answer) { self.answer = answer }

    func readRPC(_ function: String, params: [String: RawJSON]) async throws -> RawJSON {
        calls.append(LeaderboardRules.Call(function: function, params: params))
        switch answer {
        case .ok(let data): return data
        case .reject(let message): throw BackendFailure.rejected(message)
        case .network: throw BackendFailure.unreachable
        case .hang:
            try await Task.sleep(nanoseconds: 5_000_000_000)
            return .null
        }
    }
}

// MARK: - Gegen TypeScript

/// `leaderboard.json` stammt aus dem echten `CloudSystem.ts`: gleiche
/// Aufrufe, gleiche Parameter, gleiche Eintraege aus denselben (absichtlich
/// schiefen) Zeilen.
@Suite("Bestenlisten gegen TypeScript-Referenz")
struct LeaderboardFixtureTests {
    private static let fixture: RawJSON = try! JSONDecoder().decode(RawJSON.self, from: Fixtures.data("leaderboard"))
    private static var scenarios: [RawJSON] {
        guard case .array(let items)? = fixture["scenarios"] else { fatalError("scenarios fehlt") }
        return items
    }

    private static let names: [String] = scenarios.map { $0["name"]!.stringValue! }

    private static func scenario(_ name: String) -> RawJSON {
        scenarios.first { $0["name"]?.stringValue == name }!
    }

    private static func answer(_ raw: RawJSON) -> ScriptedLeaderboardBackend.Answer {
        switch raw["kind"]?.stringValue {
        case "ok": return .ok(raw["data"] ?? .null)
        case "reject": return .reject(raw["message"]!.stringValue!)
        default: return .network
        }
    }

    /// Die Eintraege in der Form, die TS in die Fixture schreibt.
    private static func encoded(_ list: LeaderboardList) -> RawJSON {
        switch list {
        case .hunt(let entries):
            return .array(entries.map {
                ["playerName": .string($0.playerName), "level": .number($0.level), "score": .number($0.score),
                 "bestCombo": .number($0.bestCombo), "createdAt": .string($0.createdAt),
                 "worldId": .string($0.worldId), "isOwn": .bool($0.isOwn)]
            })
        case .endless(let entries):
            return .array(entries.map {
                ["rank": .number($0.rank), "playerName": .string($0.playerName), "score": .number($0.score),
                 "rounds": .number($0.rounds), "createdAt": .string($0.createdAt), "isOwn": .bool($0.isOwn)]
            })
        case .today:
            // Die Fixtures stammen aus dem Web, das keine Tagesliste kannte;
            // `DailyLeaderboardTests` prueft sie direkt in Swift.
            return .null
        case .duel(let entries):
            return .array(entries.map {
                ["rank": .number($0.rank), "playerName": .string($0.playerName), "rating": .number($0.rating),
                 "matches": .number($0.matches), "wins": .number($0.wins), "losses": .number($0.losses),
                 "draws": .number($0.draws), "isOwn": .bool($0.isOwn)]
            })
        }
    }

    @Test("Limit wie LEADERBOARD_LIMIT")
    func limitMatchesWeb() {
        #expect(Self.fixture["limit"] == .number(Double(LeaderboardConfig.limit)))
    }

    @Test("Aufruf und Auswertung wie im Web", arguments: names)
    func matchesWeb(_ name: String) async {
        let scenario = Self.scenario(name)
        let mode = LeaderboardMode(rawValue: scenario["mode"]!.stringValue!)!
        let query = LeaderboardQuery(mode: mode, worldId: scenario["worldId"]?.stringValue)
        let backend = ScriptedLeaderboardBackend(Self.answer(scenario["answer"]!))
        let result = await LeaderboardService(backend: backend).load(query, accessToken: scenario["token"]?.stringValue)

        let calls = await backend.calls
        guard case .array(let expectedCalls)? = scenario["calls"] else { fatalError("calls fehlt") }
        #expect(calls.count == expectedCalls.count)
        for (call, expected) in zip(calls, expectedCalls) {
            #expect(call.function == expected["fn"]?.stringValue)
            #expect(RawJSON.object(call.params) == expected["params"])
        }

        let web = scenario["result"]!
        switch result {
        case .success(let list):
            #expect(web["ok"] == .bool(true))
            #expect(Self.encoded(list) == web["value"])
        case .failure(let failure):
            #expect(web["ok"] == .bool(false))
            // Die Servermeldung kommt unveraendert an; ein Funkloch hat in der
            // App eine eigene Art statt des SDK-Texts "Failed to fetch".
            if case .reject(let message) = Self.answer(scenario["answer"]!) {
                #expect(failure.message == message)
                #expect(web["error"]?.stringValue == message)
            } else {
                #expect(failure.kind == .offline)
            }
        }
    }
}

// MARK: - Regeln

@Suite("Bestenlisten-Regeln")
struct LeaderboardRulesTests {
    private static let utc = TimeZone(identifier: "UTC")!

    private func hunt(_ name: String, score: Double, own: Bool = false, world: String = "silberhain") -> HuntLeaderboardEntry {
        HuntLeaderboardEntry(playerName: name, level: 4, score: score, bestCombo: 2,
                             createdAt: "2026-12-01T10:00:00Z", worldId: world, isOwn: own)
    }

    private func event(endless: Int? = nil, daily: String? = nil) -> ProgressEvent {
        ProgressEvent(
            eventId: UUID().uuidString, worldId: "silberhain", endlessRound: endless, endlessSessionId: nil,
            endlessTalents: nil, score: 1, bestCombo: 1, xpGained: 1, durationMs: 1, coinsGained: 0,
            talentPointsGained: 0, collected: RarityCounts(), unlockedAchievementIds: [], dailyKey: daily,
            createdAt: "2026-12-01T10:00:00.000Z")
    }

    @Test("Jagd nummeriert nach Position, Gold fuer die ersten drei")
    func huntRanksByPosition() {
        let list = LeaderboardList.hunt((0..<5).map { hunt("P\($0)", score: Double(1_000 - $0)) })
        let rows = LeaderboardRules.rows(list, timeZone: Self.utc)
        #expect(rows.map(\.rank) == ["1", "2", "3", "4", "5"])
        #expect(rows.map(\.isPodium) == [true, true, true, false, false])
    }

    @Test("Endlos und Duell zeigen den Rang des Servers")
    func serverRanks() {
        let entries = [
            EndlessLeaderboardEntry(rank: 2, playerName: "A", score: 10, rounds: 3, createdAt: "x", isOwn: false),
            EndlessLeaderboardEntry(rank: 4, playerName: "B", score: 5, rounds: 1, createdAt: "x", isOwn: true),
        ]
        let rows = LeaderboardRules.rows(.endless(entries), timeZone: Self.utc)
        #expect(rows.map(\.rank) == ["2", "4"])
        #expect(rows.map(\.isPodium) == [true, false])
        #expect(rows[1].isOwn)
    }

    @Test("Zeilentexte wie LeaderboardScene.ts")
    func rowTexts() {
        let huntRow = LeaderboardRules.rows(.hunt([hunt("Nina", score: 18_400, own: true)]), timeZone: Self.utc)[0]
        #expect(huntRow.detail == "LEVEL 4 \u{00B7} REKORD 01.12.2026")
        #expect(huntRow.value == "18.400")
        #expect(huntRow.worldId == "silberhain")

        let duel = DuelLeaderboardEntry(rank: 1, playerName: "Ole", rating: 1_240, matches: 18, wins: 12,
                                        losses: 5, draws: 1, isOwn: false)
        let duelRow = LeaderboardRules.rows(.duel([duel]), timeZone: Self.utc)[0]
        #expect(duelRow.detail == "RATING 1240 \u{00B7} 18 MATCHES \u{00B7} S 12 / N 5 / U 1")
        #expect(duelRow.value == nil)

        let endless = EndlessLeaderboardEntry(rank: 1, playerName: "A", score: 52_000, rounds: 9,
                                              createdAt: "kaputt", isOwn: false)
        let endlessRow = LeaderboardRules.rows(.endless([endless]), timeZone: Self.utc)[0]
        #expect(endlessRow.detail == "9 RUNDEN \u{00B7} DATUM UNBEKANNT")
    }

    @Test("Zahlen und Datum wie de-DE im Web")
    func formatting() {
        #expect(LeaderboardFormat.number(1_234_567) == "1.234.567")
        #expect(LeaderboardFormat.number(12.5) == "12,5")
        #expect(LeaderboardFormat.number(0) == "0")
        #expect(LeaderboardFormat.recordDate("2026-12-01T10:20:30.123456+00:00", timeZone: Self.utc) == "01.12.2026")
        // Ortszeit: kurz vor Mitternacht UTC ist in Berlin schon der naechste Tag.
        let berlin = TimeZone(identifier: "Europe/Berlin")!
        #expect(LeaderboardFormat.recordDate("2026-11-30T23:59:59Z", timeZone: berlin) == "01.12.2026")
        #expect(LeaderboardFormat.recordDate("null") == "DATUM UNBEKANNT")
    }

    @Test("Leerzustand je Wertung, mit und ohne wartende Laeufe")
    func emptyStates() {
        #expect(LeaderboardRules.content(.success(.hunt([])), pending: 0)
            == .empty("Noch kein Eintrag.\nSpiel einen Run mit Namen und sei dabei."))
        #expect(LeaderboardRules.content(.success(.hunt([])), pending: 2)
            == .empty(LeaderboardText.pendingHunt(2)))
        #expect(LeaderboardRules.content(.success(.endless([])), pending: 1)
            == .empty("1 Endlos-Runde warten auf den Upload.\nDie Rangliste zeigt nur best\u{00E4}tigte Punkte."))
        #expect(LeaderboardRules.content(.success(.duel([])), pending: 3)
            == .empty(LeaderboardText.emptyDuel))
    }

    @Test("Roter Hinweis nur bei wartenden Laeufen und nie beim Duell")
    func pendingStatus() {
        let list = LeaderboardList.hunt([hunt("A", score: 1)])
        guard case .rows(_, let status) = LeaderboardRules.content(.success(list), pending: 2) else {
            Issue.record("keine Liste"); return
        }
        #expect(status == "2 Laufbelege offen \u{00B7} nur best\u{00E4}tigte Punkte")
        guard case .rows(_, let none) = LeaderboardRules.content(.success(list), pending: 0) else {
            Issue.record("keine Liste"); return
        }
        #expect(none == nil)
        let duel = LeaderboardList.duel([DuelLeaderboardEntry(rank: 1, playerName: "A", rating: 1_000, matches: 1,
                                                              wins: 1, losses: 0, draws: 0, isOwn: false)])
        guard case .rows(_, let duelStatus) = LeaderboardRules.content(.success(duel), pending: 4)
        else { Issue.record("keine Liste"); return }
        #expect(duelStatus == nil)
    }

    @Test("Wartende Laeufe je Wertung wie pendingLeaderboardCount")
    func pendingCount() {
        let events = [event(), event(daily: "2026-12-01"), event(daily: ""), event(endless: 1), event(endless: 2)]
        #expect(LeaderboardRules.pendingCount(events, mode: .hunt) == 2)
        #expect(LeaderboardRules.pendingCount(events, mode: .endless) == 2)
        #expect(LeaderboardRules.pendingCount(events, mode: .duel) == 0)
    }

    @Test("Allowlist: nur bekannte Meldungen sind endgueltig")
    func classification() {
        #expect(LeaderboardRules.classify(BackendFailure.unreachable).kind == .offline)
        #expect(LeaderboardRules.classify(BackendFailure.timeout).kind == .timeout)
        let missing = LeaderboardRules.classify(BackendFailure.rejected(
            "Could not find the function public.get_endless_leaderboard(p_limit) in the schema cache"))
        #expect(missing.kind == .permanent)
        #expect(!missing.isRetryable)
        // Ein Funkloch, das als Servermeldung ankommt, darf nie endgueltig sein.
        let fetch = LeaderboardRules.classify(BackendFailure.rejected("TypeError: Failed to fetch"))
        #expect(fetch.kind == .transient)
        #expect(fetch.isRetryable)
        #expect(fetch.text == "Bestenliste nicht erreichbar.\nTypeError: Failed to fetch")
        #expect(LeaderboardRules.classify(BackendFailure.unreachable).isRetryable)
        #expect(!LeaderboardRules.classify(BackendFailure.notConfigured).isRetryable)
    }

    @Test("Fehler wird zur Fehlerkarte, nicht zum Leerzustand")
    func failureContent() {
        let failure = LeaderboardFailure(.offline)
        #expect(LeaderboardRules.content(.failure(failure), pending: 0) == .failed(failure))
    }

    /// Die App filtert nicht mehr nach Stufe; der Parameter bleibt nur fuer
    /// die Fixtures und geht ohne Welt als `null` an den Server.
    @Test("Allzeitliste ohne Stufenfilter fragt p_world_id null an")
    func allTimeWithoutFilter() {
        let call = LeaderboardRules.call(LeaderboardQuery(mode: .hunt), accessToken: nil)
        #expect(call.function == "get_public_leaderboard")
        #expect(call.params["p_world_id"] == .null)
        #expect(LeaderboardText.tab(.hunt) == "Alle Zeiten")
    }

    @Test("Weltfilter nur fuer die Jagd")
    func worldFilterOnlyForHunt() {
        #expect(LeaderboardQuery(mode: .endless, worldId: "glutmark").worldId == nil)
        let call = LeaderboardRules.call(LeaderboardQuery(mode: .hunt, worldId: "glutmark"), accessToken: nil)
        #expect(call.params["p_world_id"] == .string("glutmark"))
        #expect(call.params["p_access_token"] == .null)
    }

    @Test("Haengender Server endet in der Frist")
    func timeout() async {
        let service = LeaderboardService(backend: ScriptedLeaderboardBackend(.hang), timeoutMs: 20)
        let result = await service.load(LeaderboardQuery(mode: .duel), accessToken: nil)
        #expect(result == .failure(LeaderboardFailure(.timeout)))
    }
}
