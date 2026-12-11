import Foundation
import Testing
@testable import IsiHuntCore

/// Was die Referenzdaten nicht abdecken: Konten getrennt, Speicherfehler,
/// Kontowechsel mitten im Upload, Nachschub waehrend eines Uploads und der
/// Ablauf "erst hochladen, dann abgleichen" bei Anmeldung und Abmeldung.
@Suite("Outbox der App")
struct ProgressOutboxTests {
    private static let now: Double = 1_786_968_000_000 // 2026-08-17T12:00:00Z

    private static func stats(score: Int = 500) -> RunStats {
        RunStats(worldId: "nebelwald", score: score, bestCombo: 4, bestMultiplier: 1,
                 collected: RarityCounts(common: 5), totalCollected: 5, missed: 0, xpGained: 60,
                 durationMs: 90_000)
    }

    private static let progression = ProgressionResult(
        levelsGained: 0, newLevel: 1, talentPointsGained: 0, coinsGained: 10, unlockedWorldIds: [],
        unlockedAchievementIds: [], isNewBestScore: false)

    private static func profile(level: Int, coins: Int) -> RawJSON {
        var data = saveRawForTest(SaveData())
        if case .object(var object) = data {
            object["level"] = .number(Double(level))
            object["coins"] = .number(Double(coins))
            data = .object(object)
        }
        return .array([["data": data, "total_xp": 0, "updated_at": "2026-08-17T12:00:00.000Z"]])
    }

    @Test("Ohne Konto wird nichts eingereiht")
    func noAccountNoEvent() {
        let rig = SyncTestKit.rig(nowMs: Self.now, account: nil)
        #expect(rig.outbox.enqueueRun(stats: Self.stats(), progression: Self.progression) == nil)
        #expect(rig.outbox.enqueueBotVictory(matchId: "aaaaaaaa-0000-4000-8000-000000000001") == false)
    }

    @Test("Laeufe gehoeren dem Konto, unter dem sie entstanden")
    func accountsAreSeparate() async {
        let rig = SyncTestKit.rig([.ok(Self.profile(level: 2, coins: 5))], nowMs: Self.now)
        let id = rig.outbox.enqueueRun(stats: Self.stats(), progression: Self.progression)!
        rig.outbox.activeAccountId = "account-2"
        await rig.sync.flush()
        #expect(await rig.backend.calls.isEmpty)
        #expect(rig.outbox.pendingEvents(account: SyncTestKit.account).map(\.eventId) == [id])
        #expect(rig.outbox.pendingEvents(account: "account-2").isEmpty)
    }

    @Test("Die Outbox ueberlebt einen Neustart")
    func survivesRestart() {
        let rig = SyncTestKit.rig(nowMs: Self.now)
        let first = rig.outbox.enqueueRun(stats: Self.stats(score: 1), progression: Self.progression)!
        let second = rig.outbox.enqueueRun(stats: Self.stats(score: 2), progression: Self.progression)!
        let reborn = ProgressOutbox(storage: rig.storage, saveSystem: rig.save)
        #expect(reborn.pendingEvents(account: SyncTestKit.account).map(\.eventId) == [first, second])
    }

    @Test("Speicher voll: Lauf bleibt im Arbeitsspeicher und geht trotzdem hoch")
    func volatileFallback() async {
        let rig = SyncTestKit.rig([.ok(Self.profile(level: 3, coins: 9))], nowMs: Self.now)
        rig.storage.failsWrites = { $0.hasPrefix("isihunt.progress-events.v2.") }
        let id = rig.outbox.enqueueRun(stats: Self.stats(), progression: Self.progression)
        #expect(id != nil)
        #expect(rig.outbox.hasVolatileData)
        #expect(rig.outbox.hasPendingData(account: SyncTestKit.account))
        await rig.sync.flush()
        #expect(await rig.backend.functions == ["submit_progress_event"])
        #expect(!rig.outbox.hasVolatileData)
        #expect(rig.save.load().level == 3)
    }

    @Test("Beschaedigter Eintrag blockiert nicht, verschwindet aber nicht spurlos")
    func corruptEntryIsSetAside() throws {
        let rig = SyncTestKit.rig(nowMs: Self.now)
        let id = rig.outbox.enqueueRun(stats: Self.stats(), progression: Self.progression)!
        let key = "isihunt.progress-events.v2.\(SyncTestKit.account)"
        let raw = try rig.storage.read(key)!
        guard case .array(var items) = try RawJSON.parse(raw) else { Issue.record("keine Liste"); return }
        items.append(["event": ["eventId": "kaputt"], "queuedAt": 1])
        try rig.storage.write(try RawJSON.array(items).stringified(), for: key)

        #expect(rig.outbox.pendingEvents(account: SyncTestKit.account).map(\.eventId) == [id])
        #expect(rig.outbox.invalidEventCount(account: SyncTestKit.account) == 1)
    }

    @Test("Kontowechsel waehrend des Uploads: nichts uebernehmen, nichts austragen")
    func accountSwitchDuringUpload() async {
        let rig = SyncTestKit.rig(nowMs: Self.now)
        let switching = SwitchingBackend(outbox: rig.outbox, answer: Self.profile(level: 9, coins: 999))
        let sync = ProgressSync(backend: switching, outbox: rig.outbox, saveSystem: rig.save, pause: { _ in })
        let id = rig.outbox.enqueueRun(stats: Self.stats(), progression: Self.progression)!
        await sync.flush()
        #expect(rig.save.load().level == 1)
        #expect(rig.outbox.pendingEvents(account: SyncTestKit.account).map(\.eventId) == [id])
    }

    @Test("Ein waehrend des Uploads beendeter Lauf geht sofort hinterher")
    func runQueuedDuringUploadFollows() async {
        let rig = SyncTestKit.rig(nowMs: Self.now)
        let appending = AppendingBackend(outbox: rig.outbox, answer: Self.profile(level: 2, coins: 1))
        let sync = ProgressSync(backend: appending, outbox: rig.outbox, saveSystem: rig.save, pause: { _ in })
        rig.outbox.enqueueRun(stats: Self.stats(score: 1), progression: Self.progression)
        await sync.flush()
        #expect(await appending.count == 2)
        #expect(rig.outbox.pendingEvents(account: SyncTestKit.account).isEmpty)
    }

    @Test("Kosmetik: ein waehrend des Uploads neuerer Stand bleibt liegen")
    func newerCosmeticsSurvive() async {
        let rig = SyncTestKit.rig([.ok(Self.profile(level: 1, coins: 0))], nowMs: Self.now)
        var save = SaveData()
        save.shipColor = "ember"
        rig.outbox.queueCosmeticSync(save)
        let sent = rig.outbox.pendingCosmetics(account: SyncTestKit.account)!
        save.shipColor = "frost"
        rig.outbox.queueCosmeticSync(save)
        rig.outbox.clearCosmetics(account: SyncTestKit.account, ifUnchanged: sent)
        #expect(rig.outbox.pendingCosmetics(account: SyncTestKit.account)?.shipColor == "frost")
    }

    @Test("Bestwert: ein niedrigerer verdraengt keinen hoeheren")
    func lowerBestScoreDoesNotReplace() {
        let rig = SyncTestKit.rig(nowMs: Self.now)
        func score(_ value: Int) -> PendingBestScore {
            PendingBestScore(playerId: SyncTestKit.account, playerName: "Max", worldId: "nebelwald", level: 2,
                             score: value, bestCombo: 1, durationMs: 90_000, collected: RarityCounts(),
                             recordedAt: "2026-08-17T12:00:00.000Z")
        }
        rig.outbox.savePendingBestScore(account: SyncTestKit.account, score(900))
        rig.outbox.savePendingBestScore(account: SyncTestKit.account, score(400))
        #expect(rig.outbox.pendingBestScore(account: SyncTestKit.account)?.score == 900)
    }

    // MARK: Anmelden und Abmelden

    private static let url = "https://abcdefghijklmnop.supabase.co"

    @Test("Regression 4b: Anmeldung laedt offene Laeufe desselben Kontos erst hoch, dann wird abgeglichen")
    func signInUploadsBeforeAdopting() async throws {
        let storage = InMemorySaveStorage()
        let save = SaveSystem(storage: storage)
        save.update {
            $0.cloudId = "user-nina"
            $0.level = 4
        }
        let outbox = ProgressOutbox(storage: storage, saveSystem: save)
        outbox.activeAccountId = "user-nina"
        let id = outbox.enqueueRun(stats: Self.stats(), progression: Self.progression)!
        outbox.activeAccountId = nil

        let server = FakeServer()
        await server.setProfile(Self.profile(level: 5, coins: 40))
        let flow = AccountFlow(backend: server, saveSystem: save, backendURL: Self.url, outbox: outbox)
        let signedIn = try await flow.signIn(alias: "nina", pin: "123456", online: true).get()

        let log = await server.log
        #expect(log.count == 3)
        #expect(log[1].hasPrefix("rpc submit_progress_event") && log[1].contains("p_event_id=\"\(id)\""))
        #expect(log[2] == "rpc get_profile_progress")
        #expect(outbox.pendingEvents(account: "user-nina").isEmpty)
        #expect(signedIn.save.level == 5)
        #expect(outbox.activeAccountId == "user-nina")
    }

    @Test("Anmeldung mit fremdem lokalem Stand: nichts hochladen, Stand ersetzen")
    func signInForeignLocalNotUploaded() async throws {
        let storage = InMemorySaveStorage()
        let save = SaveSystem(storage: storage)
        save.update {
            $0.cloudId = "user-other"
            $0.coins = 999
        }
        let outbox = ProgressOutbox(storage: storage, saveSystem: save)
        outbox.activeAccountId = "user-other"
        outbox.enqueueRun(stats: Self.stats(), progression: Self.progression)
        outbox.activeAccountId = nil

        let server = FakeServer()
        await server.setProfile(Self.profile(level: 2, coins: 7))
        let flow = AccountFlow(backend: server, saveSystem: save, backendURL: Self.url, outbox: outbox)
        let signedIn = try await flow.signIn(alias: "nina", pin: "123456", online: true).get()
        #expect(await server.log.filter { $0.hasPrefix("rpc") } == ["rpc get_profile_progress"])
        #expect(signedIn.save.coins == 7)
        #expect(outbox.pendingEvents(account: "user-other").count == 1)
    }

    @Test("Abmelden mit unzustellbaren Laeufen wird abgelehnt, der Stand bleibt")
    func signOutRefusedWithPendingData() async {
        let storage = InMemorySaveStorage()
        let save = SaveSystem(storage: storage)
        save.update { $0.level = 6 }
        let outbox = ProgressOutbox(storage: storage, saveSystem: save)
        outbox.activeAccountId = "user-nina"
        outbox.enqueueRun(stats: Self.stats(), progression: Self.progression)

        let server = FakeServer()
        await server.setStored(AccountSession(userId: "user-nina", metadataAlias: "nina", email: nil, expiresAt: 0))
        await server.failRpc(with: .unreachable)
        let flow = AccountFlow(backend: server, saveSystem: save, backendURL: Self.url, outbox: outbox)
        let result = await flow.signOut(online: true)
        #expect(outcome(result) == AccountFailure(.pendingUpload, SyncText.signOutPending))
        #expect(save.load().level == 6)
        #expect(!(await server.log.contains("signOut")))
    }

    @Test("Abmelden nach erfolgreichem Upload geht durch")
    func signOutAfterUpload() async {
        let storage = InMemorySaveStorage()
        let save = SaveSystem(storage: storage)
        let outbox = ProgressOutbox(storage: storage, saveSystem: save)
        outbox.activeAccountId = "user-nina"
        outbox.enqueueRun(stats: Self.stats(), progression: Self.progression)

        let server = FakeServer()
        await server.setStored(AccountSession(userId: "user-nina", metadataAlias: "nina", email: nil, expiresAt: 0))
        await server.setProfile(Self.profile(level: 2, coins: 3))
        let flow = AccountFlow(backend: server, saveSystem: save, backendURL: Self.url, outbox: outbox)
        #expect(outcome(await flow.signOut(online: true)) == nil)
        #expect(outbox.activeAccountId == nil)
        #expect(outbox.pendingEvents(account: "user-nina").isEmpty)
    }

    @Test("Zuruecksetzung durch den Server leert die Outbox, statt sie erneut hochzuladen")
    func resetClearsOutbox() async throws {
        let storage = InMemorySaveStorage()
        let save = SaveSystem(storage: storage)
        save.update {
            $0.cloudId = "user-nina"
            $0.level = 30
            $0.totalRuns = 200
        }
        let outbox = ProgressOutbox(storage: storage, saveSystem: save)
        outbox.activeAccountId = "user-nina"
        let server = FakeServer()
        // Der Upload scheitert (Cooldown) - dann meldet der Server einen
        // frischen Stand: Wartungs-Reset.
        await server.failRpcOnce(function: "submit_progress_event", with: .rejected("zu schnell"))
        await server.setProfile(Self.profile(level: 1, coins: 0))
        outbox.enqueueRun(stats: Self.stats(), progression: Self.progression)
        let flow = AccountFlow(backend: server, saveSystem: save, backendURL: Self.url, outbox: outbox)
        let pull = try await flow.pullProfile(
            session: AccountSession(userId: "user-nina", metadataAlias: "nina", email: nil, expiresAt: 0)).get()
        guard case .adopted(_, let resetDetected, _) = pull else {
            Issue.record("kein Reset erkannt: \(pull)")
            return
        }
        #expect(resetDetected)
        #expect(outbox.pendingEvents(account: "user-nina").isEmpty)
    }
}

/// Meldet waehrend des Aufrufs ein anderes Konto an - wie ein Kontowechsel,
/// waehrend eine Antwort noch unterwegs ist.
actor SwitchingBackend: AccountBackend {
    let outbox: ProgressOutbox
    let answer: RawJSON

    init(outbox: ProgressOutbox, answer: RawJSON) {
        self.outbox = outbox
        self.answer = answer
    }

    func rpc(_ function: String, params: [String: RawJSON]) async throws -> RawJSON {
        outbox.activeAccountId = "account-2"
        return answer
    }

    func storedSession() async -> AccountSession? { nil }
    func validSession() async throws -> AccountSession { throw BackendFailure.missingSession }
    func signIn(email: String, password: String) async throws -> AccountSession { throw BackendFailure.unreachable }
    func signUp(email: String, password: String, metadataAlias: String) async throws -> AccountSession? { nil }
    func signOut() async throws {}
}

/// Reiht beim ersten Aufruf einen weiteren Lauf ein - wie ein Run, der endet,
/// waehrend der vorige noch hochgeladen wird.
actor AppendingBackend: AccountBackend {
    let outbox: ProgressOutbox
    let answer: RawJSON
    private(set) var count = 0

    init(outbox: ProgressOutbox, answer: RawJSON) {
        self.outbox = outbox
        self.answer = answer
    }

    func rpc(_ function: String, params: [String: RawJSON]) async throws -> RawJSON {
        count += 1
        if count == 1 {
            outbox.enqueueRun(
                stats: RunStats(worldId: "nebelwald", score: 2, bestCombo: 1, bestMultiplier: 1,
                                collected: RarityCounts(), totalCollected: 0, missed: 0, xpGained: 1,
                                durationMs: 90_000),
                progression: ProgressionResult(levelsGained: 0, newLevel: 1, talentPointsGained: 0,
                                               coinsGained: 0, unlockedWorldIds: [], unlockedAchievementIds: [],
                                               isNewBestScore: false))
        }
        return answer
    }

    func storedSession() async -> AccountSession? { nil }
    func validSession() async throws -> AccountSession { throw BackendFailure.missingSession }
    func signIn(email: String, password: String) async throws -> AccountSession { throw BackendFailure.unreachable }
    func signUp(email: String, password: String, metadataAlias: String) async throws -> AccountSession? { nil }
    func signOut() async throws {}
}
