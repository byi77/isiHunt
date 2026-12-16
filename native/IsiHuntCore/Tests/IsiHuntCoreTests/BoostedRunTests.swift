import Foundation
import Testing
@testable import IsiHuntCore

/// Antworten der Edge-Funktion `boosted-run` lesen. Der Kern wie bei den
/// Belohnungscodes: Nur ein bekannter Code mit `retryable: false` ist
/// endgueltig - ein Funkloch, ein 503 oder eine unbekannte Antwort nie.
@Suite("Bonusrunden: Antworten lesen")
struct BoostedRunRulesTests {
    private static func answer(_ status: Int, _ body: RawJSON) -> FunctionResponse {
        FunctionResponse(status: status, body: body)
    }

    private static let started: RawJSON = [
        "ok": true, "runId": "aaaaaaaa-0000-4000-8000-000000000001", "status": "active",
        "startedAt": "2026-12-16T10:00:00+00:00", "expiresAt": "2026-12-16T10:04:00+00:00",
        "factor": 1.5, "remainingApplications": 2,
    ]

    @Test("Start: aktive Runde, beendete Runde, endgueltige und wiederholbare Absage")
    func classifyStart() {
        guard case .started(let run) = BoostedRunRules.classifyStart(Self.answer(200, Self.started)) else {
            Issue.record("Start nicht erkannt"); return
        }
        #expect(run.factor == 1.5)
        #expect(run.remainingApplications == 2)

        var ended = Self.started.fields
        ended["status"] = "settled"
        #expect(BoostedRunRules.classifyStart(Self.answer(200, .object(ended))) == .ended(status: "settled"))
        #expect(BoostedRunRules.classifyStart(Self.answer(400, ["ok": false, "code": "conflict", "retryable": false]))
            == .finalRejection(code: "conflict"))
        // Die Edge-Funktion meldet einen RPC-Fehler als `unavailable` mit
        // `retryable: true` (503) - das ist kein fehlendes Recht.
        #expect(BoostedRunRules.classifyStart(Self.answer(503, ["ok": false, "code": "unavailable", "retryable": true]))
            == .retryable(code: "unavailable"))
        #expect(BoostedRunRules.classifyStart(Self.answer(401, ["ok": false, "code": "unauthorized", "retryable": false]))
            == .unauthorized)
        #expect(BoostedRunRules.classifyStart(Self.answer(400, ["ok": false, "code": "neu", "retryable": false]))
            == .retryable(code: "neu"))
    }

    @Test("Abschluss: gebucht, abgelaufen, wiederholbar")
    func classifyFinish() {
        let settled: RawJSON = ["ok": true, "runId": "aaaaaaaa-0000-4000-8000-000000000001", "status": "settled",
                                "baseXp": 300, "bonusXp": 150]
        #expect(BoostedRunRules.classifyFinish(Self.answer(200, settled)) == .settled(
            BoostedRunSettlement(runId: "aaaaaaaa-0000-4000-8000-000000000001", baseXp: 300, bonusXp: 150)))
        #expect(BoostedRunRules.classifyFinish(Self.answer(400, ["ok": false, "code": "unavailable", "retryable": false]))
            == .finalRejection(code: "unavailable"))
        #expect(BoostedRunRules.classifyFinish(Self.answer(503, ["ok": false, "code": "unavailable", "retryable": true]))
            == .retryable(code: "unavailable"))
        #expect(BoostedRunRules.classifyFinish(FunctionResponse(status: 502, body: nil)) == .retryable(code: nil))
    }

    @Test("Laufeffekte: 4xx-unavailable heisst keine Effekte, fremde Faktoren sind ein Fehler")
    func classifyEffects() {
        #expect(BoostedRunRules.classifyEffects(Self.answer(400, ["ok": false, "code": "unavailable", "retryable": false]))
            == .effects(nil))
        #expect(BoostedRunRules.classifyEffects(Self.answer(200, ["ok": true, "effects": ["speed": 1.3, "combo_grace": 1.3]]))
            == .effects(RunEffects(speed: 1.3, comboGrace: 1.3)))
        #expect(BoostedRunRules.classifyEffects(Self.answer(200, ["ok": true, "effects": ["speed": 2]]))
            == .failure(BoostedRunText.effectUnknown))
        #expect(BoostedRunRules.classifyEffects(Self.answer(503, ["ok": false, "code": "unavailable", "retryable": true]))
            == .failure(BoostedRunText.effectNotConfirmed))
    }

    @Test("Bestand: Summe aktiver Rechte, Faktor des aeltesten mit Bestand")
    func balance() {
        let rows: RawJSON = [
            ["factor": 2, "remaining_applications": 0, "created_at": "2026-12-01T00:00:00+00:00"],
            ["factor": "1.50", "remaining_applications": 2, "created_at": "2026-12-02T00:00:00+00:00"],
            ["factor": 1.25, "remaining_applications": 3, "created_at": "2026-12-03T00:00:00+00:00"],
        ]
        #expect(BoostedRunRules.balance(rows: rows) == BoostBalance(remaining: 5, nextFactor: 1.5))
        #expect(BoostedRunRules.balance(rows: .array([])) == .none)
    }

    @Test("Effekte wirken wie applyRewardEffects auf Tempo, Magnet und Serienfenster")
    func applyEffects() {
        let base = Talents.resolveStats([.magnetism: 1])
        let boosted = base.applying(RunEffects(speed: 1.3, magnetism: 1.3, comboGrace: 1.3))
        #expect(boosted.moveSpeed == base.moveSpeed * 1.3)
        #expect(boosted.magnetRadius == base.magnetRadius * 1.3)
        #expect(boosted.magnetPullSpeed == base.magnetPullSpeed * 1.3)
        #expect(boosted.comboGraceMs == JS.round(base.comboGraceMs * 1.3))
        #expect(boosted.collectRadius == base.collectRadius)
        #expect(boosted.runDurationMs == base.runDurationMs)
        #expect(base.applying(nil) == base)
        #expect(base.applying(RunEffects(speed: 1.3)).magnetRadius == base.magnetRadius)
    }

    @Test("Faktor wie formatFactor")
    func formatFactor() {
        #expect(BoostedRunText.formatFactor(2) == "2")
        #expect(BoostedRunText.formatFactor(1.5) == "1,5")
        #expect(BoostedRunText.formatFactor(1.25) == "1,25")
        #expect(BoostedRunText.offerLabel(factor: 1.5, remaining: 2) == "BONUS-XP-RUN \u{00B7} XP \u{00D7}1,5 \u{00B7} NOCH 2")
    }
}

/// Start, Effekte und Abschluss gegen den nachgebauten Server.
@Suite("Bonusrunden mit nachgebautem Server")
struct BoostedRunServiceTests {
    private static let account = "00000000-0000-4000-8000-0000000000aa"
    private static let session = AccountSession(
        userId: account, metadataAlias: "nina", email: nil, expiresAt: .greatestFiniteMagnitude)
    private static let world = Worlds.defaultWorldId
    private static let firstId = "11111111-1111-4111-8111-111111111111"
    private static let secondId = "22222222-2222-4222-9222-222222222222"
    private static let runId = "aaaaaaaa-0000-4000-8000-000000000001"

    private static let started = FunctionResponse(status: 200, body: [
        "ok": true, "runId": .string(runId), "status": "active",
        "startedAt": "2026-12-16T10:00:00+00:00", "expiresAt": "2026-12-16T10:04:00+00:00",
        "factor": 1.5, "remainingApplications": 1,
    ])
    private static let noEffects = FunctionResponse(
        status: 400, body: ["ok": false, "code": "unavailable", "retryable": false])

    private static func service(_ device: RewardDevice, _ server: FakeServer, uuids: [String] = [firstId, secondId])
        -> BoostedRunService
    {
        let sequence = UUIDSequence(uuids)
        return BoostedRunService(flow: device.flow(server), storage: device.storage, makeUuid: { sequence.next() })
    }

    private static func requestIds(_ log: [String]) -> [String] {
        log.compactMap { line in
            line.range(of: "\"requestId\":\"").map { String(line[$0.upperBound...].prefix(36)) }
        }
    }

    private static func profile(level: Int, coins: Int) -> RawJSON {
        var data = SaveData()
        data.playerName = "Nina"
        data.level = level
        data.coins = coins
        return .array([["data": saveRawForTest(data), "total_xp": 0, "updated_at": "2026-12-16T10:05:00.000Z"]])
    }

    private static let input = BoostedRunFinishInput(
        runId: runId, score: 1_200, bestCombo: 7, durationMs: 90_000,
        collected: RarityCounts(common: 9, rare: 1), achievementIds: ["first_run"])

    private static func pending() -> PendingBoostedFinish {
        guard case .started(let run) = BoostedRunRules.classifyStart(started) else { fatalError() }
        return PendingBoostedFinish(run: run, input: input, worldId: world)
    }

    @Test("Verlorene Startantwort: der zweite Versuch traegt dieselbe Request-ID")
    func startRetriesSameRequestId() async throws {
        let server = FakeServer()
        await server.queueFunction(.failure(.timeout))
        let device = RewardDevice()
        let service = Self.service(device, server)

        let first = await service.start(session: Self.session, worldId: Self.world, online: true)
        #expect(throws: AccountFailure.self) { try first.get() }
        #expect(service.pendingStart(account: Self.account, worldId: Self.world)?.requestId == Self.firstId)

        await server.queueFunction(.success(Self.started))
        await server.queueFunction(.success(Self.noEffects))
        let launch = try await service.start(session: Self.session, worldId: Self.world, online: true).get()
        #expect(launch.run.runId == Self.runId)
        #expect(launch.effects == nil)

        let starts = await server.log.filter { $0.contains("\"action\":\"start\"") }
        #expect(Self.requestIds(starts) == [Self.firstId, Self.firstId])
        #expect(starts.allSatisfy { $0.contains("\"mode\":\"solo\"") })
        // Erst der gelungene Start raeumt die Ablage.
        #expect(service.pendingStart(account: Self.account, worldId: Self.world) == nil)
    }

    @Test("Endgueltige Absage raeumt den Start, ein 503 laesst ihn liegen")
    func finalRejectionClearsStart() async {
        let server = FakeServer()
        await server.queueFunction(.success(FunctionResponse(
            status: 503, body: ["ok": false, "code": "unavailable", "retryable": true])))
        let device = RewardDevice()
        let service = Self.service(device, server)

        _ = await service.start(session: Self.session, worldId: Self.world, online: true)
        #expect(service.pendingStart(account: Self.account, worldId: Self.world) != nil)

        await server.queueFunction(.success(FunctionResponse(
            status: 400, body: ["ok": false, "code": "unavailable", "retryable": false])))
        let result = await service.start(session: Self.session, worldId: Self.world, online: true)
        #expect(result == .failure(AccountFailure(.rejected, BoostedRunText.rejection(code: "unavailable"))))
        #expect(service.pendingStart(account: Self.account, worldId: Self.world) == nil)
    }

    @Test("Wartende Laeufe blockieren den Start, ohne zu senden")
    func pendingUploadBlocks() async {
        let server = FakeServer()
        await server.failRpc(with: .unreachable)
        let device = RewardDevice()
        let stats = RunStats(worldId: Self.world, score: 10, bestCombo: 1, bestMultiplier: 1,
                             collected: RarityCounts(common: 1), totalCollected: 1, missed: 0, xpGained: 5,
                             durationMs: 90_000, completedAt: "2026-12-16T10:00:00.000Z")
        var save = device.save.load()
        let progression = ProgressionSystem.applyRun(stats, to: &save)
        _ = device.outbox.enqueueRun(stats: stats, progression: progression)
        let service = Self.service(device, server)

        let result = await service.start(session: Self.session, worldId: Self.world, online: true)
        #expect(result == .failure(AccountFailure(.pendingUpload, BoostedRunText.pendingUpload)))
        #expect(await server.log.allSatisfy { !$0.hasPrefix("fn ") })
    }

    @Test("Laufeffekte ohne Netz: Start ohne Effekte, die Request-ID bleibt fuer spaeter")
    func effectsOfflineKeepRequest() async throws {
        let server = FakeServer()
        let device = RewardDevice()
        let service = Self.service(device, server)

        // Funkloch beim Senden (leere Antwortliste im FakeServer).
        let offline = try await service.startEffects(session: Self.session, worldId: Self.world, online: true).get()
        #expect(offline == nil)

        await server.queueFunction(.success(FunctionResponse(status: 200, body: ["ok": true, "effects": ["speed": 1.3]])))
        let effects = try await service.startEffects(session: Self.session, worldId: Self.world, online: true).get()
        #expect(effects == RunEffects(speed: 1.3))
        #expect(Self.requestIds(await server.log) == [Self.firstId, Self.firstId])
        #expect(service.consumeEffects(account: Self.account, worldId: Self.world, effects: effects))
        #expect(!service.consumeEffects(account: Self.account, worldId: Self.world, effects: effects))
    }

    @Test("Laufeffekte: eine echte Absage blockiert den Start")
    func effectsFailureBlocks() async {
        let server = FakeServer()
        await server.queueFunction(.success(FunctionResponse(
            status: 503, body: ["ok": false, "code": "unavailable", "retryable": true])))
        let service = Self.service(RewardDevice(), server)
        let result = await service.startEffects(session: Self.session, worldId: Self.world, online: true)
        #expect(result == .failure(AccountFailure(.server, BoostedRunText.effectNotConfirmed)))
    }

    @Test("Abschluss: verlorene Antwort laesst den Auftrag liegen, der zweite sendet denselben Inhalt")
    func finishResendsSameInput() async throws {
        let server = FakeServer()
        await server.setProfile(Self.profile(level: 14, coins: 900))
        await server.queueFunction(.failure(.timeout))
        let device = RewardDevice()
        let service = Self.service(device, server)
        #expect(service.savePendingFinish(account: Self.account, Self.pending()))

        let first = await service.finish(session: Self.session, online: true)
        #expect(first == .pending(BoostedRunText.timeout))
        #expect(service.pendingFinish(account: Self.account) == Self.pending())

        await server.queueFunction(.success(FunctionResponse(status: 200, body: [
            "ok": true, "runId": .string(Self.runId), "status": "settled", "baseXp": 300, "bonusXp": 150,
        ])))
        guard case .settled(let report) = await service.finish(session: Self.session, online: true) else {
            Issue.record("nicht gebucht"); return
        }
        #expect(report.settlement.bonusXp == 150)
        #expect(report.after.level == 14)
        #expect(device.save.load().coins == 900)
        #expect(service.pendingFinish(account: Self.account) == nil)

        let finishes = await server.log.filter { $0.contains("\"action\":\"finish\"") }
        #expect(finishes.count == 2)
        #expect(finishes[0] == finishes[1])
        #expect(finishes[0].contains("\"durationMs\":90000"))
    }

    @Test("Abschluss: Profil nicht ladbar - Auftrag bleibt fuer die gefahrlose Wiederholung")
    func finishKeepsPendingWithoutProfile() async {
        let server = FakeServer()
        await server.failRpc(with: .unreachable)
        await server.queueFunction(.success(FunctionResponse(status: 200, body: [
            "ok": true, "runId": .string(Self.runId), "status": "settled", "baseXp": 300, "bonusXp": 150,
        ])))
        let device = RewardDevice()
        let service = Self.service(device, server)
        _ = service.savePendingFinish(account: Self.account, Self.pending())

        #expect(await service.finish(session: Self.session, online: true) == .pending(BoostedRunText.profileReloadFailed))
        #expect(service.pendingFinish(account: Self.account) != nil)
    }

    @Test("Abschluss: endgueltige Absage raeumt, ein 503 nicht")
    func finishFinalRejectionClears() async {
        let server = FakeServer()
        await server.queueFunction(.success(FunctionResponse(
            status: 503, body: ["ok": false, "code": "unavailable", "retryable": true])))
        await server.queueFunction(.success(FunctionResponse(
            status: 400, body: ["ok": false, "code": "unavailable", "retryable": false])))
        let device = RewardDevice()
        let service = Self.service(device, server)
        _ = service.savePendingFinish(account: Self.account, Self.pending())

        _ = await service.finish(session: Self.session, online: true)
        #expect(service.pendingFinish(account: Self.account) != nil)
        let lost = await service.finish(session: Self.session, online: true)
        #expect(lost == .lost(BoostedRunText.bookingLost(BoostedRunText.finishRejection(code: "unavailable"))))
        #expect(service.pendingFinish(account: Self.account) == nil)
        #expect(await service.finish(session: Self.session, online: true) == .nothingPending)
    }

    @Test("Bestand: Abfrage wie fetchBoostBalance, Funkloch heisst unbekannt")
    func fetchBalance() async {
        let server = FakeServer()
        let service = Self.service(RewardDevice(), server)
        #expect(await service.fetchBalance() == nil)
        await server.setSelectResult([["factor": 1.5, "remaining_applications": 2, "created_at": "x"]])
        #expect(await service.fetchBalance() == BoostBalance(remaining: 2, nextFactor: 1.5))
        #expect(await server.log.last
            == "select profile_boosts factor, remaining_applications, created_at status=eq.active remaining_applications=gt.0 order=created_at")
    }

    @Test("Abschlussauftrag nimmt die Erfolge nach Anwendung des Laufs")
    func finishInputAchievements() {
        var save = SaveData()
        save.totalRuns = 0
        let stats = RunStats(worldId: Self.world, score: 500, bestCombo: 3, bestMultiplier: 1,
                             collected: RarityCounts(common: 5), totalCollected: 5, missed: 0, xpGained: 40,
                             durationMs: 90_000.4)
        let input = BoostedRunRules.finishInput(runId: Self.runId, stats: stats, save: save)
        var expected = save
        #expect(input.achievementIds == ProgressionSystem.applyRun(stats, to: &expected).unlockedAchievementIds)
        #expect(input.durationMs == 90_000)
        #expect(save.totalRuns == 0)
    }
}
