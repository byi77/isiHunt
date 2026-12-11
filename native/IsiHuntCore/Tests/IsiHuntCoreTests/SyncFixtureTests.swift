import Foundation
import Testing
@testable import IsiHuntCore

/// Ein Server nach Drehbuch: zeichnet jeden Aufruf auf und antwortet der Reihe
/// nach. Ist das Drehbuch leer, gilt das Netz als weg - wie der Fake im
/// TypeScript-Generator.
actor ScriptedBackend: AccountBackend {
    enum Answer: Sendable {
        case ok(RawJSON)
        case reject(String)
        case network
    }

    private(set) var calls: [(function: String, params: [String: RawJSON])] = []
    private var answers: [Answer]

    init(_ answers: [Answer] = []) { self.answers = answers }

    func push(_ answer: Answer) { answers.append(answer) }

    var functions: [String] { calls.map(\.function) }

    func rpc(_ function: String, params: [String: RawJSON]) async throws -> RawJSON {
        calls.append((function, params))
        let answer = answers.isEmpty ? .network : answers.removeFirst()
        switch answer {
        case .ok(let data): return data
        case .reject(let message): throw BackendFailure.rejected(message)
        case .network: throw BackendFailure.unreachable
        }
    }

    func storedSession() async -> AccountSession? { nil }
    func validSession() async throws -> AccountSession { throw BackendFailure.missingSession }
    func signIn(email: String, password: String) async throws -> AccountSession { throw BackendFailure.unreachable }
    func signUp(email: String, password: String, metadataAlias: String) async throws -> AccountSession? { nil }
    func signOut() async throws {}
}

/// Gemeinsame Bausteine fuer Outbox- und Fixture-Tests.
enum SyncTestKit {
    static let account = "account-1"

    /// Dieselbe Folge wie der `createUuid`-Ersatz im Generator.
    final class UuidSequence: @unchecked Sendable {
        private let lock = NSLock()
        private var counter = 0
        func next() -> String {
            lock.withLock {
                counter += 1
                return "00000000-0000-4000-8000-" + String(repeating: "0", count: 12 - String(counter).count)
                    + String(counter)
            }
        }
    }

    struct Rig {
        let storage: InMemorySaveStorage
        let save: SaveSystem
        let outbox: ProgressOutbox
        let backend: ScriptedBackend
        let sync: ProgressSync
    }

    static func rig(_ answers: [ScriptedBackend.Answer] = [], nowMs: Double, account: String? = account) -> Rig {
        let storage = InMemorySaveStorage()
        let save = SaveSystem(storage: storage)
        let outbox = ProgressOutbox(storage: storage, saveSystem: save)
        let uuids = UuidSequence()
        outbox.makeUuid = { uuids.next() }
        outbox.nowMs = { nowMs }
        outbox.activeAccountId = account
        let backend = ScriptedBackend(answers)
        let now = Date(timeIntervalSince1970: nowMs / 1_000)
        let sync = ProgressSync(
            backend: backend, outbox: outbox, saveSystem: save, nowMs: { nowMs },
            dailyKeyWithinWindow: { ChallengeSystem.isDailyKeyWithinClientWindow($0, now: now) },
            pause: { _ in })
        return Rig(storage: storage, save: save, outbox: outbox, backend: backend, sync: sync)
    }

    static func decode<T: Decodable>(_ type: T.Type, _ value: RawJSON) -> T {
        let data = try! JSONEncoder().encode(value)
        return try! JSONDecoder().decode(T.self, from: data)
    }
}

/// Der Upload gegen das Verhalten des echten Web-Codes (`sync.json`): gleiche
/// Aufrufe mit gleichen Parametern in gleicher Reihenfolge, gleicher Endstand
/// der Warteschlangen.
@Suite("Fortschritts-Upload gegen TypeScript-Referenz")
struct SyncFixtureTests {
    private static let fixture: RawJSON = try! JSONDecoder().decode(RawJSON.self, from: Fixtures.data("sync"))

    private static func field(_ value: RawJSON, _ key: String) -> RawJSON {
        guard case .object(let object) = value, let field = object[key] else {
            fatalError("Fixture-Schluessel fehlt: \(key)")
        }
        return field
    }

    private static func list(_ value: RawJSON) -> [RawJSON] {
        guard case .array(let items) = value else { fatalError("keine Liste: \(value)") }
        return items
    }

    private static func text(_ value: RawJSON) -> String? {
        if case .string(let text) = value { return text }
        return nil
    }

    private static func number(_ value: RawJSON) -> Double {
        if case .number(let number) = value { return number }
        fatalError("keine Zahl: \(value)")
    }

    private static func answers(_ value: RawJSON) -> [ScriptedBackend.Answer] {
        list(value).map { answer in
            switch text(field(answer, "kind")) {
            case "ok": return .ok(field(answer, "data"))
            case "reject": return .reject(text(field(answer, "message"))!)
            default: return .network
            }
        }
    }

    private static var nowMs: Double { JSDate.parse(text(field(fixture, "now"))!)! }

    private static var scenarios: [RawJSON] { list(field(fixture, "flush")) }

    private static func scenario(_ name: String) -> RawJSON {
        scenarios.first { text(field($0, "name")) == name }!
    }

    private static let scenarioNames: [String] = scenarios.map { text(field($0, "name"))! }

    @Test("Durchgang wie im Web", arguments: scenarioNames)
    func flushMatchesWeb(_ name: String) async {
        let scenario = Self.scenario(name)
        let rig = SyncTestKit.rig(Self.answers(Self.field(scenario, "answers")), nowMs: Self.nowMs)
        let account = SyncTestKit.account

        var eventIds: [String] = []
        for run in Self.list(Self.field(scenario, "runs")) {
            let stats = SyncTestKit.decode(RunStats.self, Self.field(run, "stats"))
            let progression = SyncTestKit.decode(ProgressionResult.self, Self.field(run, "progression"))
            eventIds.append(rig.outbox.enqueueRun(
                stats: stats, progression: progression, dailyKey: Self.text(Self.field(run, "dailyKey")))!)
        }
        #expect(eventIds == Self.list(Self.field(scenario, "eventIds")).map { Self.text($0)! })

        rig.outbox.setBotVictories(account: account, Self.list(Self.field(scenario, "botVictories")).map { Self.text($0)! })
        rig.outbox.setBotVictoryAttempts(account: account, Int(Self.number(Self.field(scenario, "botVictoryAttempts"))))
        if case .object = Self.field(scenario, "pendingDaily") {
            let daily = Self.field(scenario, "pendingDaily")
            rig.save.update { data in
                data.pendingDailyKey = Self.text(Self.field(daily, "key"))
                data.pendingDailyEventId = Self.text(Self.field(daily, "eventId"))
                data.pendingDailyCoins = Int(Self.number(Self.field(daily, "coins")))
                data.pendingDailyScore = Int(Self.number(Self.field(daily, "score")))
            }
        }

        if Self.field(scenario, "concurrent") == .bool(true) {
            async let first = rig.sync.flush()
            async let second = rig.sync.flush()
            _ = await (first, second)
        } else {
            await rig.sync.flush()
            if Self.field(scenario, "flushTwice") == .bool(true) { await rig.sync.flush() }
        }

        let expectedCalls = Self.list(Self.field(scenario, "calls"))
        let calls = await rig.backend.calls
        #expect(calls.map(\.function) == expectedCalls.map { Self.text(Self.field($0, "fn"))! })
        for (call, expected) in zip(calls, expectedCalls) {
            #expect(RawJSON.object(call.params) == Self.field(expected, "params"), "\(call.function)")
        }

        let after = Self.field(scenario, "after")
        let save = rig.save.load()
        let remaining = Set(rig.outbox.pendingEvents(account: account).map(\.eventId))
        #expect(eventIds.filter(remaining.contains) == Self.list(Self.field(after, "remainingEventIds")).map { Self.text($0)! })
        #expect(rig.outbox.rejectedEvents(account: account).map(\.eventId)
            == Self.list(Self.field(after, "rejectedEventIds")).map { Self.text($0)! })
        #expect(rig.outbox.botVictories(account: account) == Self.list(Self.field(after, "botVictories")).map { Self.text($0)! })
        #expect(rig.outbox.rejectedBotVictories(account: account)
            == Self.list(Self.field(after, "rejectedBotVictories")).map { Self.text($0)! })
        #expect(rig.outbox.botVictoryAttempts(account: account) == Int(Self.number(Self.field(after, "botVictoryAttempts"))))
        #expect(save.pendingDailyKey == Self.text(Self.field(after, "pendingDailyKey")))
        #expect(save.pendingDailyCoins == Int(Self.number(Self.field(after, "pendingDailyCoins"))))
        #expect(save.level == Int(Self.number(Self.field(after, "level"))))
        #expect(save.coins == Int(Self.number(Self.field(after, "coins"))))
        #expect(rig.outbox.hasPendingData(account: account) == (Self.field(after, "hasPendingData") == .bool(true)))
    }

    @Test("Bot-Siege: hoechstens 16 vorgemerkt, Duplikat gilt als vorgemerkt")
    func botVictoryCap() {
        let cap = Self.field(Self.fixture, "botVictoryCap")
        let rig = SyncTestKit.rig(nowMs: Self.nowMs)
        var results: [Bool] = []
        for index in 0..<18 {
            let suffix = String(index)
            results.append(rig.outbox.enqueueBotVictory(
                matchId: "cccccccc-0000-4000-8000-" + String(repeating: "0", count: 12 - suffix.count) + suffix))
        }
        results.append(rig.outbox.enqueueBotVictory(matchId: "cccccccc-0000-4000-8000-000000000000"))
        #expect(results == Self.list(Self.field(cap, "results")).map { $0 == .bool(true) })
        #expect(rig.outbox.botVictories(account: SyncTestKit.account)
            == Self.list(Self.field(cap, "stored")).map { Self.text($0)! })
    }

    @Test("Laufereignis: Zahlen gerundet wie Math.round")
    func roundedEvent() {
        let expected = Self.field(Self.field(Self.fixture, "payloads"), "roundedEvent")
        let event = ProgressEvent(
            eventId: "00000000-0000-4000-8000-0000000000aa", worldId: "nebelwald", endlessRound: nil,
            endlessSessionId: nil, endlessTalents: nil, score: 100, bestCombo: 3, xpGained: 11,
            durationMs: 90_016.5, coinsGained: 3, talentPointsGained: 0,
            collected: RarityCounts(poor: 1), unlockedAchievementIds: [], dailyKey: nil, createdAt: "")
        let call = SyncPayloads.submit(event)
        #expect(call.function == Self.text(Self.field(expected, "fn")))
        #expect(RawJSON.object(call.params) == Self.field(expected, "params"))
    }

    @Test("Kosmetik, Talente, Login-Bonus und Bot-Match: dieselben Parameter")
    func otherPayloads() {
        let payloads = Self.field(Self.fixture, "payloads")
        var save = SaveData()
        save.ownedShipShapes = ["dart", "orb"]
        save.ownedShipColors = ["white", "ember"]
        save.ownedShipAuras = ["none"]
        save.shipShape = "orb"
        save.shipColor = "ember"
        save.shipAura = "none"
        save.coinsSpent = 340
        let cosmetics = SyncPayloads.cosmetics(CosmeticSnapshot(identity: SyncTestKit.account, save: save))
        let expectedCosmetics = Self.field(Self.field(payloads, "cosmetics"), "call")
        #expect(cosmetics.function == Self.text(Self.field(expectedCosmetics, "fn")))
        #expect(RawJSON.object(cosmetics.params) == Self.field(expectedCosmetics, "params"))

        let talents = Self.list(Self.field(payloads, "talents"))
        let purchase = SyncPayloads.purchaseTalent(.magnetism)
        let reset = SyncPayloads.resetTalents()
        #expect([purchase.function, reset.function] == talents.map { Self.text(Self.field($0, "fn"))! })
        #expect(RawJSON.object(purchase.params) == Self.field(talents[0], "params"))
        #expect(RawJSON.object(reset.params) == Self.field(talents[1], "params"))

        let login = Self.field(Self.field(payloads, "loginBonus"), "call")
        #expect(SyncPayloads.claimDailyLoginBonus().function == Self.text(Self.field(login, "fn")))
        let bot = Self.list(Self.field(Self.field(payloads, "startBotMatch"), "calls"))
        #expect(SyncPayloads.startBotMatch().function == Self.text(Self.field(bot[0], "fn")))
    }

    @Test("Bot-Match: ein Fehlversuch wird wiederholt, die ID kommt an")
    func startBotMatchRetries() async {
        let expected = Self.field(Self.field(Self.fixture, "payloads"), "startBotMatch")
        let rig = SyncTestKit.rig([.reject("Serverfehler"), .ok("aaaaaaaa-0000-4000-8000-000000000001")], nowMs: Self.nowMs)
        let id = await rig.sync.startBotMatch()
        #expect(id == Self.text(Self.field(expected, "value")))
        #expect(await rig.backend.calls.count == Self.list(Self.field(expected, "calls")).count)
    }

    @Test("Login-Bonus: Profil uebernommen, Bonus gemeldet")
    func loginBonus() async {
        let expected = Self.field(Self.field(Self.fixture, "payloads"), "loginBonus")
        let profile = Self.list(Self.field(Self.scenarios[0], "answers"))[0]
        let rig = SyncTestKit.rig(
            [.ok(["claimed": true, "profile": Self.field(profile, "data")])], nowMs: Self.nowMs)
        let claimed = await rig.sync.claimDailyLoginBonus()
        #expect(claimed == (Self.field(expected, "claimed") == .bool(true)))
        #expect(rig.save.load().coins == 75)
    }

    private static var bestScoreCases: [String] {
        list(field(field(fixture, "bestScore"), "cases")).map { text(field($0, "name"))! }
    }

    @Test("Bestwert: Nutzlast und Umgang mit Ablehnungen wie im Web", arguments: bestScoreCases)
    func bestScore(_ name: String) async {
        let root = Self.field(Self.fixture, "bestScore")
        let input = Self.field(root, "input")
        let entry = Self.list(Self.field(root, "cases")).first { Self.text(Self.field($0, "name")) == name }!
        // Die Kennung ist hier zugleich das Konto - die Ablage liegt wie im
        // Web unter der Spieler-ID.
        let playerId = Self.text(Self.field(input, "playerId"))!
        let rig = SyncTestKit.rig(Self.answers(Self.field(entry, "answers")), nowMs: Self.nowMs, account: playerId)
        let pending = PendingBestScore(
            playerId: playerId, playerName: Self.text(Self.field(input, "playerName"))!,
            worldId: Self.text(Self.field(input, "worldId"))!, level: 4,
            score: Int(Self.number(Self.field(input, "score")).rounded()),
            bestCombo: Int(Self.number(Self.field(input, "bestCombo"))),
            durationMs: Self.number(Self.field(input, "durationMs")),
            collected: SyncTestKit.decode(RarityCounts.self, Self.field(input, "collected")),
            recordedAt: Self.text(Self.field(input, "recordedAt"))!)
        if case .number(let attempts) = Self.field(entry, "previousAttempts") {
            var previous = pending
            previous.belegVersuche = Int(attempts)
            rig.outbox.savePendingBestScore(account: playerId, previous)
        }

        let ok = await rig.sync.submitBestScore(pending)
        #expect(ok == (Self.field(entry, "ok") == .bool(true)))
        let calls = await rig.backend.calls
        let expectedCalls = Self.list(Self.field(entry, "calls"))
        #expect(calls.count == expectedCalls.count)
        for (call, expected) in zip(calls, expectedCalls) {
            var params = call.params
            var expectedParams = Self.field(expected, "params")
            // Ohne lokale Cloud-ID liefert das Web `null`, die App ebenfalls.
            #expect(params["p_access_token"] == .null)
            params["p_access_token"] = nil
            if case .object(var object) = expectedParams {
                object["p_access_token"] = nil
                expectedParams = .object(object)
            }
            #expect(RawJSON.object(params) == expectedParams)
        }
        let stored = rig.outbox.pendingBestScore(account: playerId)
        #expect((stored != nil) == (Self.field(entry, "pendingAfter") == .bool(true)))
        if case .number(let attempts) = Self.field(entry, "belegVersuche") {
            #expect(stored?.belegVersuche == Int(attempts))
        } else {
            #expect(stored?.belegVersuche == nil)
        }
    }
}
