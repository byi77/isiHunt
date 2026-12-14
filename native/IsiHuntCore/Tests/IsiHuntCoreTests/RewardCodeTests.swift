import Foundation
import Testing
@testable import IsiHuntCore

/// Belohnungscodes gegen Referenzdaten aus dem echten TS-Code
/// (`fixtures/reward.fixtures.ts`).
@Suite("Belohnungscodes gegen TypeScript-Referenz")
struct RewardCodeFixtureTests {
    private static let fixture: RawJSON = try! JSONDecoder().decode(RawJSON.self, from: Fixtures.data("reward"))

    private static func text(_ value: RawJSON?) -> String? {
        if case .string(let text)? = value { return text }
        return nil
    }

    private static func list(_ value: RawJSON?) -> [RawJSON] {
        if case .array(let items)? = value { return items }
        return []
    }

    private static func encoded(_ grants: [RewardGrant]) throws -> RawJSON {
        try JSONDecoder().decode(RawJSON.self, from: JSONEncoder().encode(grants))
    }

    @Test("Normalisieren, Formatieren und Schwaerzen wie RewardCodeSystem.ts")
    func codes() {
        let cases = Self.list(Self.fixture["codes"])
        #expect(cases.count > 10)
        for entry in cases {
            let input = Self.text(entry["input"]) ?? ""
            #expect(RewardCodeRules.normalize(input) == Self.text(entry["normalized"]), "\(input)")
            #expect(RewardCodeRules.format(input) == Self.text(entry["formatted"]), "\(input)")
            #expect(RewardCodeRules.redact(input) == Self.text(entry["redacted"]), "\(input)")
        }
    }

    @Test("Eingabefeld wie der input-Handler in RewardCodeScene.ts")
    func display() {
        for entry in Self.list(Self.fixture["display"]) {
            let input = Self.text(entry["input"]) ?? ""
            #expect(RewardCodeRules.displayInput(input) == Self.text(entry["display"]), "\(input)")
            #expect(RewardCodeRules.displayInput(input).count <= RewardCodeConfig.displayLength)
        }
    }

    @Test("Request-ID wie isRewardRequestId")
    func requestIds() {
        for entry in Self.list(Self.fixture["requestIds"]) {
            let value = Self.text(entry["value"]) ?? ""
            #expect(RewardCodeRules.isRequestId(value) == (entry["valid"] == .bool(true)), "\(value)")
        }
    }

    @Test("Beleg lesen wie normalizeRewardRedemption")
    func receipts() throws {
        for entry in Self.list(Self.fixture["receipts"]) {
            let name = Self.text(entry["name"]) ?? ""
            let receipt = RewardCodeRules.receipt(entry["raw"])
            guard case .object(let expected)? = entry["receipt"] else {
                #expect(receipt == nil, "\(name)")
                continue
            }
            let parsed = try #require(receipt, "\(name)")
            #expect(parsed.redemptionId == Self.text(expected["redemptionId"]))
            #expect(parsed.requestId == Self.text(expected["requestId"]))
            #expect(.number(Double(parsed.packageVersion)) == expected["packageVersion"])
            #expect(parsed.profileRevision == Self.text(expected["profileRevision"]))
            #expect(try Self.encoded(parsed.grants) == expected["grants"], "\(name)")
        }
    }

    private static let session = AccountSession(
        userId: "00000000-0000-4000-8000-0000000000aa", metadataAlias: "nina", email: nil,
        expiresAt: .greatestFiniteMagnitude)

    /// Die Antwort aus dem Drehbuch so, wie die App sie vom Transport bekommt.
    private static func answer(_ raw: RawJSON?) -> Result<FunctionResponse, BackendFailure> {
        switch text(raw?["kind"]) {
        case "ok": .success(FunctionResponse(status: 200, body: raw?["data"]))
        case "http":
            if case .number(let status)? = raw?["status"] {
                .success(FunctionResponse(status: Int(status), body: raw?["body"]))
            } else {
                .failure(.invalidResponse)
            }
        default: .failure(.unreachable)
        }
    }

    @Test("Aufruf: dieselbe Edge-Funktion mit demselben Inhalt wie CloudSystem.redeemRewardCode")
    func redeemCall() async throws {
        let redeem = Self.list(Self.fixture["redeem"]?["cases"])
        let first = try #require(redeem.first)
        let call = try #require(Self.list(first["calls"]).first)
        let expected = "fn \(Self.text(call["name"]) ?? "") \(try call["body"]!.stringified())"

        let server = FakeServer()
        await server.queueFunction(Self.answer(first["answer"]))
        let requestId = try #require(Self.text(call["body"]?["requestId"]))
        let device = RewardDevice(uuid: requestId)
        _ = await device.redeemer(server).redeem(session: Self.session, code: "1234-5678-9012", online: true)
        #expect(await server.log.first { $0.hasPrefix("fn ") } == expected)

        // Ein ungueltiger Code verlaesst wie im Web das Geraet nicht.
        let webInvalidCalls = Self.list(Self.fixture["redeem"]?["invalid"]?["calls"])
        #expect(webInvalidCalls.isEmpty)
        let quiet = FakeServer()
        _ = await device.redeemer(quiet).redeem(session: Self.session, code: "1234", online: true)
        #expect(await quiet.log.isEmpty)
    }

    /// Wie die App jede Antwort einordnet. Das Web zeigt bei jeder Absage
    /// denselben Satz (supabase-js liefert `data: null`); die Fixture belegt
    /// das. Die App liest den Inhalt und trennt endgueltig von wiederholbar.
    private static let expectedKinds: [String: AccountFailure.Kind?] = [
        "ok": nil,
        "okBroken": .server,
        "rateLimited": .throttled,
        "alreadyRedeemed": .rejected,
        "unavailable": .rejected,
        "unavailableRetry": .server,
        "invalidRequest": .rejected,
        "unauthorized": .session,
        "gateway": .server,
        "network": .offline,
    ]

    @Test("Antworten: Erfolg wie im Web, Absagen nach Allowlist - Vormerk bleibt ausser bei endgueltiger Absage")
    func answers() async throws {
        let cases = Self.list(Self.fixture["redeem"]?["cases"])
        #expect(cases.count == Self.expectedKinds.count)
        for entry in cases {
            let name = try #require(Self.text(entry["name"]))
            let webOk = entry["result"]?["ok"] == .bool(true)
            let server = FakeServer()
            await server.queueFunction(Self.answer(entry["answer"]))
            let device = RewardDevice()
            let redeemer = device.redeemer(server)
            let result = await redeemer.redeem(session: Self.session, code: "123456789012", online: true)
            let expectedKind = try #require(Self.expectedKinds[name], "\(name) fehlt")
            switch result {
            case .success(let success):
                #expect(webOk, "\(name)")
                #expect(expectedKind == nil)
                #expect(try Self.encoded(success.receipt.grants) == entry["result"]?["value"]?["grants"])
                #expect(redeemer.pending(account: Self.session.userId) == nil, "\(name)")
            case .failure(let failure):
                #expect(!webOk, "\(name)")
                #expect(failure.kind == expectedKind, "\(name): \(failure)")
                let kept = redeemer.pending(account: Self.session.userId) != nil
                #expect(kept == (failure.kind != .rejected), "\(name): Vormerk")
            }
        }
    }

    @Test("Ablage: Schluessel, Inhalt und Request-ID wie prepareRewardRedemption")
    func pendingStore() throws {
        let pending = try #require(Self.fixture["pending"])
        let account = try #require(Self.text(Self.fixture["account"]))
        #expect(RewardCodeRedemption.pendingKey(account: account) == Self.text(pending["key"]))

        let firstId = try #require(Self.text(pending["first"]?["requestId"]))
        let otherId = try #require(Self.text(pending["other"]?["requestId"]))
        let device = RewardDevice(uuids: [firstId, otherId])
        let redeemer = device.redeemer(FakeServer())

        let first = redeemer.prepare(account: account, code: "0000-0000-0012")
        #expect(first?.code == Self.text(pending["first"]?["code"]))
        #expect(first?.requestId == firstId)
        let stored = try #require(try device.storage.read(RewardCodeRedemption.pendingKey(account: account)))
        #expect(try RawJSON.parse(stored) == RawJSON.parse(try #require(Self.text(pending["stored"]))))

        #expect(redeemer.prepare(account: account, code: "000000000012")?.requestId
            == Self.text(pending["retry"]?["requestId"]))
        let other = redeemer.prepare(account: account, code: "9999-9999-9999")
        #expect(other?.requestId == otherId)

        redeemer.clear(account: account, requestId: firstId)
        #expect(redeemer.pending(account: account)?.requestId == otherId)
        #expect(pending["afterWrongClear"] != .null)
        redeemer.clear(account: account, requestId: otherId)
        #expect(redeemer.pending(account: account) == nil)
        #expect(pending["afterClear"] == .null)

        #expect(redeemer.prepare(account: account, code: "1234") == nil)
        #expect(pending["invalid"] == .null)
        #expect(redeemer.prepare(account: "", code: "123456789012") == nil)
        #expect(pending["noAccount"] == .null)
    }
}

/// Ein Geraet mit Spielstand, Outbox und fester UUID-Folge.
struct RewardDevice {
    let storage = InMemorySaveStorage()
    let save: SaveSystem
    let outbox: ProgressOutbox
    private let uuids: UUIDSequence

    init(uuid: String = "11111111-1111-4111-8111-111111111111") {
        self.init(uuids: [uuid])
    }

    init(uuids: [String]) {
        save = SaveSystem(storage: storage)
        outbox = ProgressOutbox(storage: storage, saveSystem: save)
        self.uuids = UUIDSequence(uuids)
        save.update { $0.cloudId = "00000000-0000-4000-8000-0000000000aa" }
        outbox.activeAccountId = "00000000-0000-4000-8000-0000000000aa"
    }

    func flow(_ server: FakeServer) -> AccountFlow {
        AccountFlow(backend: server, saveSystem: save, backendURL: "https://x.supabase.co", outbox: outbox,
                    timeoutMs: 1_000, nowMs: { 1_800_000_000_000 })
    }

    func redeemer(_ server: FakeServer) -> RewardCodeRedemption {
        let uuids = self.uuids
        return RewardCodeRedemption(flow: flow(server), storage: storage, makeUuid: { uuids.next() })
    }
}

final class UUIDSequence: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String]
    private var index = 0

    init(_ values: [String]) { self.values = values }

    func next() -> String {
        lock.withLock {
            defer { index += 1 }
            return values[index % values.count]
        }
    }
}

/// Einloesen gegen den nachgebauten Server. Der Kern: Ein eingegebener Code
/// geht nur bei einer bekannten, endgueltigen Absage verloren - nie bei einem
/// Funkloch, einer Zeitueberschreitung oder einer unbekannten Antwort. Und
/// ein Wiederholversuch traegt dieselbe Request-ID, damit der Server eine
/// verlorene Antwort als dieselbe Einloesung erkennt.
@Suite("Belohnungscode einloesen mit nachgebautem Server")
struct RewardCodeRedemptionTests {
    private static let account = "00000000-0000-4000-8000-0000000000aa"
    private static let session = AccountSession(
        userId: account, metadataAlias: "nina", email: nil, expiresAt: .greatestFiniteMagnitude)
    private static let firstId = "11111111-1111-4111-8111-111111111111"
    private static let secondId = "22222222-2222-4222-9222-222222222222"

    private static func receipt(requestId: String = firstId) -> RawJSON {
        [
            "ok": true, "redemptionId": "aaaaaaaa-0000-4000-8000-000000000001", "requestId": .string(requestId),
            "packageVersion": 1, "profileRevision": "2026-12-14T10:00:00+00:00",
            "grants": [["type": "coins", "amount": 500], ["type": "xp_run_boost", "factor": 1.5, "applications": 3]],
        ]
    }

    private static func profile(coins: Int) -> RawJSON {
        var data = SaveData()
        data.playerName = "Nina"
        data.coins = coins
        return .array([["data": saveRawForTest(data), "total_xp": 0, "updated_at": "2026-12-14T10:00:00.000Z"]])
    }

    private static func rejection(_ code: String, retryable: Bool, status: Int = 400) -> FunctionResponse {
        FunctionResponse(status: status, body: ["ok": false, "code": .string(code), "retryable": .bool(retryable)])
    }

    private static func sentIds(_ log: [String]) -> [String] {
        log.filter { $0.hasPrefix("fn ") }.compactMap { line in
            line.range(of: "\"requestId\":\"").map { String(line[$0.upperBound...].prefix(36)) }
        }
    }

    @Test("Erfolg: einloesen, Ablage raeumen, Profil neu laden und uebernehmen")
    func redeemSucceeds() async throws {
        let server = FakeServer()
        await server.setProfile(Self.profile(coins: 1_140))
        await server.queueFunction(.success(FunctionResponse(status: 200, body: Self.receipt())))
        let device = RewardDevice()
        let redeemer = device.redeemer(server)

        let success = try await redeemer.redeem(session: Self.session, code: "1234 5678 9012", online: true).get()

        #expect(await server.log == [
            "fn redeem-reward-code {\"code\":\"123456789012\",\"requestId\":\"\(Self.firstId)\"}",
            "rpc get_profile_progress",
        ])
        #expect(success.receipt.grants == [.coins(amount: 500), .xpRunBoost(factor: 1.5, applications: 3)])
        #expect(success.receipt.containsRunBoosts)
        #expect(success.save?.coins == 1_140)
        #expect(device.save.load().coins == 1_140)
        #expect(device.save.load().cloudId == Self.account)
        #expect(redeemer.pending(account: Self.account) == nil)
    }

    @Test("Verlorene Antwort: Code bleibt, der zweite Versuch traegt dieselbe Request-ID")
    func lostAnswerKeepsRequestId() async throws {
        let server = FakeServer()
        await server.queueFunction(.failure(.unreachable))
        await server.queueFunction(.failure(.timeout))
        await server.queueFunction(.success(FunctionResponse(status: 200, body: Self.receipt())))
        let device = RewardDevice(uuids: [Self.firstId, Self.secondId])
        let redeemer = device.redeemer(server)

        let offline = await redeemer.redeem(session: Self.session, code: "123456789012", online: true)
        #expect(offline.failureKind == .offline)
        #expect(redeemer.pending(account: Self.account)?.code == "123456789012")
        let slow = await redeemer.redeem(session: Self.session, code: "1234-5678-9012", online: true)
        #expect(slow.failureKind == .server)
        #expect(redeemer.pending(account: Self.account)?.requestId == Self.firstId)
        let done = await redeemer.redeem(session: Self.session, code: "123456789012", online: true)
        #expect(done.failureKind == nil)

        #expect(Self.sentIds(await server.log) == [Self.firstId, Self.firstId, Self.firstId])
        #expect(redeemer.pending(account: Self.account) == nil)
    }

    @Test("Nur bekannte endgueltige Absagen raeumen den Code - alles andere bleibt vorgemerkt",
          arguments: [
              ("already_redeemed", false, 400, true),
              ("unavailable", false, 400, true),
              ("invalid_request", false, 400, true),
              ("unavailable", true, 503, false),
              ("already_redeemed", true, 400, false),
              ("rate_limited", true, 400, false),
              ("unauthorized", false, 401, false),
              ("something_new", false, 400, false),
          ])
    func rejectionAllowlist(code: String, retryable: Bool, status: Int, dropsCode: Bool) async {
        let server = FakeServer()
        await server.queueFunction(.success(Self.rejection(code, retryable: retryable, status: status)))
        let device = RewardDevice()
        let redeemer = device.redeemer(server)

        let result = await redeemer.redeem(session: Self.session, code: "123456789012", online: true)

        #expect(result.failureKind != nil)
        #expect((result.failureKind == .rejected) == dropsCode, "\(code)")
        #expect((redeemer.pending(account: Self.account) == nil) == dropsCode, "\(code)")
        #expect(await !server.log.contains("rpc get_profile_progress"))
    }

    @Test("Antwort 2xx ohne gueltigen Beleg ist kein Erfolg und kein Verlust")
    func brokenSuccessKeepsCode() async {
        for body: RawJSON? in [nil, ["ok": true], ["ok": true, "grants": [["type": "save_patch"]]]] {
            let server = FakeServer()
            await server.queueFunction(.success(FunctionResponse(status: 200, body: body)))
            let device = RewardDevice()
            let redeemer = device.redeemer(server)
            let result = await redeemer.redeem(session: Self.session, code: "123456789012", online: true)
            #expect(result.failureKind == .server)
            #expect(redeemer.pending(account: Self.account) != nil)
        }
    }

    @Test("Ohne Netz: nichts senden, Code ablegen; der spaetere Versuch nutzt dieselbe ID")
    func offlineStoresCode() async throws {
        let server = FakeServer()
        await server.queueFunction(.success(FunctionResponse(status: 200, body: Self.receipt())))
        let device = RewardDevice(uuids: [Self.firstId, Self.secondId])
        let redeemer = device.redeemer(server)

        let offline = await redeemer.redeem(session: Self.session, code: "123456789012", online: false)
        #expect(offline.failureKind == .offline)
        #expect(await server.log.isEmpty)
        #expect(redeemer.pending(account: Self.account)?.requestId == Self.firstId)

        _ = try await redeemer.redeem(session: Self.session, code: "123456789012", online: true).get()
        #expect(Self.sentIds(await server.log) == [Self.firstId])
    }

    @Test("Wartende Laeufe: erst hochladen; bleibt etwas haengen, wird nicht eingeloest")
    func pendingUploadBlocks() async {
        let server = FakeServer()
        await server.failRpc(with: .unreachable)
        await server.queueFunction(.success(FunctionResponse(status: 200, body: Self.receipt())))
        let device = RewardDevice()
        #expect(device.outbox.enqueueBotVictory(matchId: "bbbbbbbb-0000-4000-8000-000000000001"))
        let redeemer = device.redeemer(server)

        let result = await redeemer.redeem(session: Self.session, code: "123456789012", online: true)

        #expect(result.failureKind == .pendingUpload)
        #expect(await !server.log.contains { $0.hasPrefix("fn ") })
        #expect(await server.log.contains { $0.hasPrefix("rpc claim_bot_victory_bonus") })
        #expect(redeemer.pending(account: Self.account) != nil)
    }

    @Test("Ablage nicht schreibbar: nichts senden - ohne gesicherte ID waere ein Wiederholen unsicher")
    func storageFailureSendsNothing() async {
        let server = FakeServer()
        let device = RewardDevice()
        device.storage.failsWrites = { $0.hasPrefix(RewardCodeConfig.pendingKeyPrefix) }
        let result = await device.redeemer(server).redeem(session: Self.session, code: "123456789012", online: true)
        #expect(result.failureKind == .server)
        #expect(await server.log.isEmpty)
    }

    @Test("Profil nach dem Einloesen nicht lesbar: trotzdem gutgeschrieben, Code geraeumt")
    func reloadFailureStillRedeemed() async throws {
        let server = FakeServer()
        await server.queueFunction(.success(FunctionResponse(status: 200, body: Self.receipt())))
        await server.failRpc(with: .unreachable)
        let device = RewardDevice()
        let redeemer = device.redeemer(server)
        let success = try await redeemer.redeem(session: Self.session, code: "123456789012", online: true).get()
        #expect(success.save == nil)
        #expect(redeemer.pending(account: Self.account) == nil)
    }

    @Test("Ablage je Konto: ein anderes Konto sieht den Code nicht")
    func pendingPerAccount() {
        let device = RewardDevice(uuids: [Self.firstId, Self.secondId])
        let redeemer = device.redeemer(FakeServer())
        _ = redeemer.prepare(account: Self.account, code: "123456789012")
        #expect(redeemer.pending(account: "someone-else") == nil)
        #expect(redeemer.prepare(account: "someone-else", code: "123456789012")?.requestId == Self.secondId)
        redeemer.clearAll(account: Self.account)
        #expect(redeemer.pending(account: Self.account) == nil)
        #expect(redeemer.pending(account: "someone-else") != nil)
    }

    @Test("Gutschriften lesbar statt Typnamen")
    func grantText() {
        #expect(RewardCodeText.received([
            .coins(amount: 20_000), .minimumLevel(level: 50), .xpRunBoost(factor: 1.25, applications: 3),
            .runEffectBoost(effect: .comboGrace, factor: 1.3, applications: 5),
            .cosmeticGrant(cosmeticType: .shipColor, cosmeticId: "gold"), .shopGodMode,
        ]) == "Erhalten: 20.000 Coins, mindestens Level 50, 3 \u{00D7} XP-Bonusrunde (\u{00D7}1,25), 5 \u{00D7} +30 % Serienzeit, Farbe \u{201E}Gold\u{201C}, alle Schiffsteile.")
    }
}

extension Result where Failure == AccountFailure {
    var failureKind: AccountFailure.Kind? {
        if case .failure(let failure) = self { return failure.kind }
        return nil
    }
}
