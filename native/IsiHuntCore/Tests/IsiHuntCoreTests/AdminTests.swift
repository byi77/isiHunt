import Foundation
import Testing
@testable import IsiHuntCore

/// Wartungsbereich: Antwort lesen wie `normalizeAdminDashboard`, Aufrufe wie
/// `CloudSystem.ts` und die Einordnung der Absagen.
///
/// Referenz ist der Web-Code aus Git (`src/systems/CloudSystem.ts`,
/// `RewardCampaignPresets.ts`) und die SQL-Fassung von `get_admin_dashboard`
/// (`phase_2_6_auth.sql`); eine TS-Fixture gibt es dafuer nicht.
@Suite("Wartungsbereich")
struct AdminTests {
    // MARK: Statistik lesen

    @Test("Dashboard wie normalizeAdminDashboard: kaputte Zeilen fallen weg, Zahlen werden gesaeubert")
    func normalize() throws {
        let raw: RawJSON = [[
            "profileCount": 12,
            "playedProfileCount": "7",
            "totalRuns": -3,
            "totalPlayTimeMs": 90_000,
            "totalCoinsEarned": .null,
            "totalCoinsHeld": "abc",
            "totalDailyRuns": .bool(true),
            "totalXp": 1_234_567,
            "totalAchievements": 9,
            "highestScore": 18_400.9,
            "users": [
                [
                    "playerName": "Nina", "level": 12, "totalRuns": 48, "totalPlayTimeMs": 3_600_000,
                    "totalCoinsEarned": 900, "currentCoins": 640, "totalDailyRuns": 3, "totalXp": 5_000,
                    "bestScore": 18_400, "bestCombo": 22, "achievementCount": 4,
                    "updatedAt": "2026-12-01T10:00:00.000Z",
                ],
                "kaputt",
                ["level": 0, "playerName": 5],
            ],
        ]]
        let dashboard = try #require(AdminRules.normalizeDashboard(raw))
        #expect(dashboard.profileCount == 12)
        #expect(dashboard.playedProfileCount == 7)
        #expect(dashboard.totalRuns == 0)
        #expect(dashboard.totalPlayTimeMs == 90_000)
        #expect(dashboard.totalCoinsEarned == 0)
        #expect(dashboard.totalCoinsHeld == 0)
        #expect(dashboard.totalDailyRuns == 1)
        #expect(dashboard.totalXp == 1_234_567)
        #expect(dashboard.highestScore == 18_400)
        #expect(dashboard.users.count == 2)
        let nina = dashboard.users[0]
        #expect(nina.playerName == "Nina")
        #expect(nina.level == 12)
        #expect(nina.currentCoins == 640)
        #expect(nina.achievementCount == 4)
        #expect(nina.updatedAt == "2026-12-01T10:00:00.000Z")
        // Leere Zeile: Name "Ohne Namen", Level mindestens 1, Rest 0.
        let empty = dashboard.users[1]
        #expect(empty.playerName == AdminText.unnamed)
        #expect(empty.level == 1)
        #expect(empty.totalRuns == 0)
        #expect(empty.updatedAt == "")
    }

    @Test("Keine Objektantwort ergibt nil, fehlende Nutzerliste eine leere")
    func normalizeBroken() throws {
        #expect(AdminRules.normalizeDashboard(.null) == nil)
        #expect(AdminRules.normalizeDashboard(.array([])) == nil)
        #expect(AdminRules.normalizeDashboard("x") == nil)
        let bare = try #require(AdminRules.normalizeDashboard(["users": "nein"]))
        #expect(bare.users.isEmpty)
        #expect(bare.profileCount == 0)
    }

    @Test("Riesige Zahlen stuerzen nicht ab")
    func hugeNumbers() throws {
        let dashboard = try #require(AdminRules.normalizeDashboard(["totalXp": 1e300]))
        #expect(dashboard.totalXp == Int.max)
    }

    // MARK: Eingaben

    @Test("Alias wie trim().toLowerCase()")
    func alias() {
        #expect(AdminRules.normalizeAlias("  Alex ") == "alex")
        #expect(AdminRules.normalizeAlias("   ") == nil)
        #expect(AdminRules.normalizeAlias("") == nil)
    }

    @Test("Anzahl der Codes: 1 bis 1000, nur Ziffern")
    func codeCount() {
        #expect(AdminRules.codeCount("1") == 1)
        #expect(AdminRules.codeCount(" 1000 ") == 1_000)
        #expect(AdminRules.codeCount("0") == nil)
        #expect(AdminRules.codeCount("1001") == nil)
        #expect(AdminRules.codeCount("") == nil)
        #expect(AdminRules.codeCount("5.0") == nil)
        #expect(AdminRules.codeCount("\u{0665}") == nil)
        #expect(AdminRules.displayCount("12a34567") == "1234")
    }

    // MARK: Fehler

    @Test("Absagen nach Allowlist, Funkloch nie als Absage")
    func failures() {
        #expect(AdminRules.failure(for: BackendFailure.rejected("Wartungsrechte erforderlich")).kind == .notAdmin)
        #expect(AdminRules.failure(for: BackendFailure.rejected("Profil nicht gefunden"))
            == AdminFailure(.rejected, AdminText.profileMissing))
        #expect(AdminRules.failure(for: BackendFailure.rejected("Profilstand noch nicht angelegt"))
            == AdminFailure(.rejected, AdminText.progressMissing))
        // Unbekannt: Text des Servers wie im Web, aber kein "kein Admin".
        #expect(AdminRules.failure(for: BackendFailure.rejected("boom")) == AdminFailure(.server, "boom"))
        #expect(AdminRules.failure(for: BackendFailure.unreachable).kind == .offline)
        #expect(AdminRules.failure(for: BackendFailure.timeout).kind == .server)
        #expect(AdminRules.failure(for: BackendFailure.missingSession).kind == .session)
    }

    // MARK: Aufrufe

    @Test("Statistik: get_admin_dashboard mit p_limit 200")
    func dashboardCall() async throws {
        let server = FakeServer()
        await server.setRpcResult("get_admin_dashboard", ["profileCount": 3, "users": []])
        let result = await AdminService(backend: server).dashboard()
        let dashboard = try #require(try result.get())
        #expect(dashboard.profileCount == 3)
        #expect(await server.log == ["rpc get_admin_dashboard p_limit=200"])
    }

    @Test("Statistik ohne Rechte: notAdmin")
    func dashboardNotAdmin() async {
        let server = FakeServer()
        await server.failRpc(with: .rejected("Wartungsrechte erforderlich"))
        let result = await AdminService(backend: server).dashboard()
        #expect(result == .failure(AdminFailure(.notAdmin, AdminText.notAdmin)))
    }

    @Test("Boost und Reset: Parameter wie adminBoostUser/adminResetUser")
    func profileCalls() async {
        let server = FakeServer()
        await server.setRpcResult("admin_boost_user", .bool(true))
        await server.setRpcResult("admin_reset_user", .bool(true))
        let service = AdminService(backend: server)
        #expect(await service.boost(alias: " Alex ") == .success("alex"))
        #expect(await service.reset(alias: "ALEX") == .success("alex"))
        #expect(await server.log == [
            "rpc admin_boost_user p_alias=\"alex\" p_coins=50000 p_level=50",
            "rpc admin_reset_user p_alias=\"alex\"",
        ])
    }

    @Test("Leerer Alias verlaesst das Geraet nicht")
    func emptyAlias() async {
        let server = FakeServer()
        let service = AdminService(backend: server)
        #expect(await service.boost(alias: "  ") == .failure(AdminFailure(.validation, AdminText.aliasMissing)))
        #expect(await service.reset(alias: "") == .failure(AdminFailure(.validation, AdminText.aliasMissing)))
        #expect(await server.log.isEmpty)
    }

    private static let campaignId = "11111111-2222-4333-8444-555555555555"
    /// 2026-12-16T00:00:00.000Z
    private static let nowMs: Double = 1_797_379_200_000

    private static func ok(_ body: RawJSON) -> Result<FunctionResponse, BackendFailure> {
        .success(FunctionResponse(status: 200, body: body))
    }

    @Test("Codes: anlegen, aktivieren, erzeugen - Inhalt wie createAdminRewardCodes")
    func createCodes() async throws {
        let server = FakeServer()
        await server.queueFunction(Self.ok(["campaignId": .string(Self.campaignId)]))
        await server.queueFunction(Self.ok(["ok": true]))
        await server.queueFunction(Self.ok(["codes": ["123456789012", "000000000001"]]))
        let preset = try #require(AdminConfig.presets.first { $0.id == "level_50_coins_20000" })
        let service = AdminService(backend: server, nowMs: { Self.nowMs })
        let result = await service.createRewardCodes(preset: preset, count: 2)
        #expect(result == .success(["123456789012", "000000000001"]))
        let log = await server.log
        #expect(log.count == 3)
        let package = #"{"grants":[{"level":50,"type":"minimum_level"},{"amount":20000,"type":"coins"}],"version":1}"#
        #expect(log[0] == "fn admin-reward-campaign "
            + #"{"accountLimit":1,"action":"createCampaign","description":"Hebt mindestens auf Level 50 und schreibt 20.000 Coins gut.","#
            + #""endsAt":"2027-12-16T00:00:00.000Z","globalLimit":2,"name":"LEVEL 50 + 20.000 C","package":"# + package
            + #","startsAt":"2026-12-16T00:00:00.000Z"}"#)
        #expect(log[1] == "fn admin-reward-campaign "
            + #"{"action":"setStatus","campaignId":"\#(Self.campaignId)","status":"active"}"#)
        #expect(log[2] == "fn admin-reward-campaign "
            + #"{"action":"generateCodes","campaignId":"\#(Self.campaignId)","count":2}"#)
    }

    @Test("Codes: jeder Abbruch nennt den erreichten Stand")
    func createCodesFailures() async throws {
        let preset = try #require(AdminConfig.presets.first)

        let rejected = FakeServer()
        await rejected.queueFunction(.success(FunctionResponse(status: 400, body: ["error": "invalid_campaign"])))
        #expect(await AdminService(backend: rejected).createRewardCodes(preset: preset, count: 1)
            == .failure(AdminFailure(.rejected, AdminText.campaignFailed)))

        let noSession = FakeServer()
        await noSession.queueFunction(.success(FunctionResponse(status: 401, body: ["error": "unauthorized"])))
        #expect(await AdminService(backend: noSession).createRewardCodes(preset: preset, count: 1)
            == .failure(AdminFailure(.session, AccountText.sessionLost)))

        let offline = FakeServer()
        #expect(await AdminService(backend: offline).createRewardCodes(preset: preset, count: 1)
            == .failure(AdminFailure(.offline, AdminText.offline)))

        let notActivated = FakeServer()
        await notActivated.queueFunction(Self.ok(["campaignId": .string(Self.campaignId)]))
        await notActivated.queueFunction(.success(FunctionResponse(status: 400, body: ["error": "invalid_campaign"])))
        #expect(await AdminService(backend: notActivated).createRewardCodes(preset: preset, count: 1)
            == .failure(AdminFailure(.server, AdminText.activationFailed)))

        // Funkloch nach dem Anlegen: nicht "kein Internet", sondern wie weit es kam.
        let lostAfterCreate = FakeServer()
        await lostAfterCreate.queueFunction(Self.ok(["campaignId": .string(Self.campaignId)]))
        #expect(await AdminService(backend: lostAfterCreate).createRewardCodes(preset: preset, count: 1)
            == .failure(AdminFailure(.server, AdminText.activationFailed)))

        let notGenerated = FakeServer()
        await notGenerated.queueFunction(Self.ok(["campaignId": .string(Self.campaignId)]))
        await notGenerated.queueFunction(Self.ok(["ok": true]))
        await notGenerated.queueFunction(.success(FunctionResponse(status: 400, body: ["error": "invalid_codes"])))
        #expect(await AdminService(backend: notGenerated).createRewardCodes(preset: preset, count: 1)
            == .failure(AdminFailure(.server, AdminText.generationFailed)))

        let brokenCodes = FakeServer()
        await brokenCodes.queueFunction(Self.ok(["campaignId": .string(Self.campaignId)]))
        await brokenCodes.queueFunction(Self.ok(["ok": true]))
        await brokenCodes.queueFunction(Self.ok(["codes": ["123456789012", 5]]))
        #expect(await AdminService(backend: brokenCodes).createRewardCodes(preset: preset, count: 1)
            == .failure(AdminFailure(.server, AdminText.invalidCodes)))
    }

    @Test("Codes: ungueltige Anzahl verlaesst das Geraet nicht")
    func invalidCount() async throws {
        let server = FakeServer()
        let preset = try #require(AdminConfig.presets.first)
        let service = AdminService(backend: server)
        #expect(await service.createRewardCodes(preset: preset, count: 0)
            == .failure(AdminFailure(.validation, AdminText.invalidPreset)))
        #expect(await service.createRewardCodes(preset: preset, count: AdminConfig.maxCodeCount + 1)
            == .failure(AdminFailure(.validation, AdminText.invalidPreset)))
        #expect(await server.log.isEmpty)
    }

    // MARK: Vorlagen

    @Test("Jede Vorlage besteht die Paket-Whitelist, Kennungen sind eindeutig")
    func presets() {
        // Acht im Web, davon eine doppelt (siehe `AdminConfig.presets`).
        #expect(AdminConfig.presets.count == 7)
        #expect(Set(AdminConfig.presets.map(\.id)).count == AdminConfig.presets.count)
        for preset in AdminConfig.presets {
            #expect(AdminRules.packageJSON(preset.package) != nil, "\(preset.id)")
        }
    }
}
