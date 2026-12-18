import Foundation
import Testing
@testable import IsiHuntCore

/// Anmeldung mit Apple und Google gegen den nachgebauten Server
/// (SOCIAL_LOGIN_PLAN.md Schritt 2, 5, 6 und 8).
@Suite("Apple und Google mit nachgebautem Server")
struct SocialLoginTests {
    private static let url = "https://abcdefghijklmnop.supabase.co"
    private static let now: Double = 1_800_000_000_000
    private static let appleAccount = "user-apple-1"
    /// Wie ein Apple-Konto mit Weiterleitungsadresse: kein Alias, keine PIN.
    private static let appleSession = AccountSession(
        userId: appleAccount, metadataAlias: nil, email: "x7k2p9q4@privaterelay.appleid.com",
        expiresAt: now / 1_000 + 3_600, providers: ["apple"], appleUserId: "001234.abcd.0001")
    private static let pinSession = AccountSession(
        userId: "user-yavuz", metadataAlias: "yavuz", email: "yavuz@abcdefghijklmnop.supabase.co",
        expiresAt: now / 1_000 + 3_600, providers: ["email"])
    private static let credential = SocialCredential(provider: .apple, idToken: "apple-token", rawNonce: "roh")

    private func makeFlow(_ server: FakeServer, save: SaveSystem = SaveSystem(storage: InMemorySaveStorage()),
                          outbox: ProgressOutbox? = nil) -> AccountFlow
    {
        AccountFlow(backend: server, saveSystem: save, backendURL: Self.url, outbox: outbox, nowMs: { Self.now })
    }

    private static func profile(_ fields: [String: RawJSON]) -> RawJSON {
        var data = saveRawForTest(SaveData())
        if case .object(var object) = data {
            for (key, value) in fields { object[key] = value }
            data = .object(object)
        }
        return .array([["data": data, "total_xp": 0, "updated_at": "2026-12-17T10:00:00.000Z"]])
    }

    // MARK: Nonce

    @Test("Nonce: SHA-256 als kleines Hex wie GoTrue, Rohwert zufaellig und lang genug")
    func nonce() {
        // Bekannter Testvektor (FIPS 180-2, "abc").
        #expect(SocialNonce.sha256Hex("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        let first = SocialNonce.random()
        let second = SocialNonce.random()
        #expect(first.count == SocialLoginConfig.nonceLength)
        #expect(first != second)
    }

    // MARK: Anmelden

    @Test("Bestehendes Profil: Token an Supabase, Profil lesen, uebernehmen - nichts anlegen")
    func signInExistingProfile() async throws {
        let server = FakeServer()
        await server.setSocialSession(.success(Self.appleSession))
        await server.setProfile(Self.profile(["level": 6, "playerName": "Nina"]))
        let save = SaveSystem(storage: InMemorySaveStorage())
        let result = try await makeFlow(server, save: save).signIn(with: Self.credential, online: true).get()

        guard case .signedIn(let signedIn) = result else {
            Issue.record("kein Profil uebernommen: \(result)")
            return
        }
        #expect(signedIn.save.level == 6)
        #expect(save.load().cloudId == Self.appleAccount)
        #expect(await server.log == ["idToken apple apple-token nonce=roh", "rpc get_profile_progress"])
    }

    @Test("Regression: Erste Anmeldung legt kein Profil mit fremdem Namen an, sondern fragt nach dem Namen")
    func signInNewAccountAsksForName() async throws {
        let server = FakeServer()
        await server.setSocialSession(.success(Self.appleSession))
        await server.setProfile(.array([]))
        let outbox = ProgressOutbox(storage: InMemorySaveStorage(), saveSystem: SaveSystem(storage: InMemorySaveStorage()))
        outbox.activeAccountId = "user-vorher"
        let result = try await makeFlow(server, outbox: outbox).signIn(with: Self.credential, online: true).get()

        #expect(result == .needsPlayerName(Self.appleSession))
        #expect(!(await server.log.contains { $0.contains("initialize_profile_progress") }))
        // Die Outbox des vorigen Kontos gehoert nicht diesem.
        #expect(outbox.activeAccountId == nil)
    }

    @Test("Ohne Netz: nichts gesendet; Funkloch und Absage bekommen eigene Saetze")
    func signInFailures() async {
        let server = FakeServer()
        #expect(await makeFlow(server).signIn(with: Self.credential, online: false)
            == .failure(AccountFailure(.offline, SocialLoginText.offline)))
        #expect(await server.log.isEmpty)

        await server.setSocialSession(.failure(.unreachable))
        #expect(await makeFlow(server).signIn(with: Self.credential, online: true)
            == .failure(AccountFailure(.offline, SocialLoginText.offline)))

        await server.setSocialSession(.failure(.rejected("Nonces mismatch")))
        #expect(await makeFlow(server).signIn(with: Self.credential, online: true)
            == .failure(AccountFailure(.rejected, SocialLoginText.failed(.apple, detail: "Nonces mismatch"))))
    }

    @Test("Blatt geschlossen ist kein Fehler; fehlende Einrichtung und andere Gruende schon")
    func sheetFailures() {
        #expect(AccountFlow.failure(for: .canceled, provider: .google) == nil)
        #expect(AccountFlow.failure(for: .notConfigured, provider: .google)
            == AccountFailure(.server, SocialLoginText.notConfigured(.google)))
        #expect(AccountFlow.failure(for: .failed("x"), provider: .apple)
            == AccountFailure(.rejected, SocialLoginText.failed(.apple, detail: "x")))
    }

    // MARK: Namensschritt

    @Test("Namensschritt: frei pruefen, dann mit dem Namen anlegen - Grossschreibung bleibt")
    func choosePlayerName() async throws {
        let server = FakeServer()
        await server.setRpcResult("is_player_name_available", .bool(true))
        await server.setProfile(.array([]))
        await server.setInitializedProfile(Self.profile(["playerName": "Nina"]))
        let save = SaveSystem(storage: InMemorySaveStorage())
        let signedIn = try await makeFlow(server, save: save)
            .choosePlayerName(session: Self.appleSession, name: " Nina ", online: true).get()

        #expect(signedIn.save.playerName == "Nina")
        #expect(save.load().cloudId == Self.appleAccount)
        #expect(await server.log == [
            "rpc is_player_name_available p_player_id=\"user-apple-1\" p_player_name=\"Nina\"",
            "rpc get_profile_progress",
            "rpc initialize_profile_progress p_data={\"playerName\":\"Nina\"} p_total_xp=0",
        ])
    }

    @Test("Namensschritt: ungueltig oder offline wird nicht gesendet, vergeben bekommt den eigenen Satz")
    func choosePlayerNameFailures() async {
        let server = FakeServer()
        let flow = makeFlow(server)
        #expect(await flow.choosePlayerName(session: Self.appleSession, name: "ab", online: true)
            == .failure(AccountFailure(.validation, AccountText.renameInvalid)))
        #expect(await flow.choosePlayerName(session: Self.appleSession, name: "", online: true)
            == .failure(AccountFailure(.validation, AccountText.nameMissing)))
        #expect(await flow.choosePlayerName(session: Self.appleSession, name: "Nina", online: false)
            == .failure(AccountFailure(.offline, SocialLoginText.nameOffline)))
        #expect(await server.log.isEmpty)

        await server.setRpcResult("is_player_name_available", .bool(false))
        #expect(await flow.choosePlayerName(session: Self.appleSession, name: "Nina", online: true)
            == .failure(AccountFailure(.rejected, AccountText.renameTaken)))
        #expect(!(await server.log.contains { $0.contains("initialize_profile_progress") }))
    }

    @Test("Namensschritt: Absagen des Servers nach Allowlist, Unbekanntes und Funkloch bleiben")
    func nameStepAllowlist() {
        #expect(AccountFlow.nameStepFailure(AccountFailure(.rejected, AccountText.nameTaken))
            == AccountFailure(.rejected, AccountText.renameTaken))
        #expect(AccountFlow.nameStepFailure(AccountFailure(
            .rejected, "duplicate key value violates unique constraint \"profiles_alias_normalized_key\""))
            == AccountFailure(.rejected, AccountText.renameTaken))
        #expect(AccountFlow.nameStepFailure(AccountFailure(.rejected, "Ungueltiger Spielername"))
            == AccountFailure(.rejected, AccountText.renameInvalid))
        let unknown = AccountFailure(.rejected, "permission denied")
        #expect(AccountFlow.nameStepFailure(unknown) == unknown)
        let offline = AccountFailure(.offline, AccountText.unreachable)
        #expect(AccountFlow.nameStepFailure(offline) == offline)
    }

    @Test("Namensschritt abbrechen: Server loescht den Nutzer ohne Profil, dann endet die Sitzung")
    func abandonPlayerName() async {
        let server = FakeServer()
        await server.setStored(Self.appleSession)
        await server.setRpcResult(SocialLoginConfig.abandonFunction, .bool(true))
        await makeFlow(server).abandonPlayerName()
        #expect(await server.log == ["rpc abandon_social_signup", "signOut"])
        #expect(await server.storedSession() == nil)
    }

    @Test("Namensschritt abbrechen: Sitzung endet, auch wenn der Server nicht antwortet")
    func abandonPlayerNameOffline() async {
        let server = FakeServer()
        await server.setStored(Self.appleSession)
        await server.failRpc(with: .unreachable)
        await server.failSignOut(with: .unreachable, keepsSession: false)
        await makeFlow(server).abandonPlayerName()
        #expect(await server.log == ["rpc abandon_social_signup", "signOut"])
        #expect(await server.storedSession() == nil)
    }

    // MARK: Start

    @Test("Start: Name+PIN und schon geladene Profile gehen ohne Netzaufruf durch, auch offline")
    func startupWithoutCheck() async {
        let server = FakeServer()
        await server.setStored(Self.pinSession)
        #expect(await makeFlow(server).resolveStartup(online: false) == .signedIn(Self.pinSession))

        await server.setStored(Self.appleSession)
        let save = SaveSystem(storage: InMemorySaveStorage())
        save.update { $0.cloudId = Self.appleAccount }
        #expect(await makeFlow(server, save: save).resolveStartup(online: false) == .signedIn(Self.appleSession))
        #expect(await server.log.isEmpty)
    }

    @Test("Regression: Apple-Sitzung ohne Profil fuehrt beim Start in den Namensschritt, nicht ins Menue")
    func startupNeedsName() async {
        let server = FakeServer()
        await server.setStored(Self.appleSession)
        await server.setProfile(.array([]))
        #expect(await makeFlow(server).resolveStartup(online: true) == .needsPlayerName(Self.appleSession))

        #expect(await makeFlow(server).resolveStartup(online: false)
            == .signedOut(AccountFailure(.offline, SocialLoginText.offline)))

        await server.setProfile(Self.profile(["playerName": "Nina"]))
        #expect(await makeFlow(server).resolveStartup(online: true) == .signedIn(Self.appleSession))
    }

    // MARK: Verbinden

    @Test("Verbinden: dieselbe Kennung, Anbieter aus der erneuerten Sitzung")
    func linkSuccess() async throws {
        let server = FakeServer()
        let linked = AccountSession(userId: "user-yavuz", metadataAlias: "yavuz", email: Self.pinSession.email,
                                    expiresAt: 0, providers: ["email"])
        let refreshed = AccountSession(userId: "user-yavuz", metadataAlias: "yavuz", email: Self.pinSession.email,
                                       expiresAt: 0, providers: ["email", "apple"], appleUserId: "001")
        await server.setLinkResult(.success(linked))
        await server.setRefreshed(refreshed)
        let result = try await makeFlow(server).link(Self.credential, session: Self.pinSession, online: true).get()
        #expect(result == refreshed)
        #expect(result.isPinAccount && result.isLinked(to: .apple))
        #expect(await server.log == ["link apple apple-token", "refreshSession"])
    }

    @Test("Verbinden ohne Erneuerung: Name+PIN bleibt erhalten, auch wenn die Antwort keine Anbieter nennt")
    func linkKeepsPin() async throws {
        let server = FakeServer()
        let linked = AccountSession(userId: "user-yavuz", metadataAlias: "yavuz", email: nil, expiresAt: 0)
        await server.setLinkResult(.success(linked))
        let result = try await makeFlow(server).link(Self.credential, session: Self.pinSession, online: true).get()
        #expect(result.isPinAccount)
        #expect(result.isLinked(to: .apple))
    }

    @Test("Verbinden: vergeben, abgeschaltet, fremde Kennung, offline")
    func linkFailures() async {
        let server = FakeServer()
        let flow = makeFlow(server)
        #expect(await flow.link(Self.credential, session: Self.pinSession, online: false)
            == .failure(AccountFailure(.offline, SocialLoginText.linkOffline)))
        await server.setLinkResult(.failure(.rejected("Identity is already linked to another user")))
        #expect(await flow.link(Self.credential, session: Self.pinSession, online: true)
            == .failure(AccountFailure(.rejected, SocialLoginText.linkTaken(.apple))))
        await server.setLinkResult(.failure(.rejected("Manual linking is disabled")))
        #expect(await flow.link(Self.credential, session: Self.pinSession, online: true)
            == .failure(AccountFailure(.rejected, SocialLoginText.linkDisabled)))
        await server.setLinkResult(.failure(.unreachable))
        #expect(await flow.link(Self.credential, session: Self.pinSession, online: true)
            == .failure(AccountFailure(.offline, SocialLoginText.offline)))
        await server.setLinkResult(.success(Self.appleSession))
        #expect(await flow.link(Self.credential, session: Self.pinSession, online: true)
            == .failure(AccountFailure(.server, AccountText.invalidResponse)))
    }

    // MARK: Namen und Adressen

    @Test("Regression: Umbenennen fasst die Apple-Adresse nicht an, die Name+PIN-Adresse schon")
    func renamedSessionKeepsProviderEmail() {
        #expect(ProfileRules.renamedSession(Self.appleSession, name: "Mira") == Self.appleSession)
        let pin = ProfileRules.renamedSession(Self.pinSession, name: "Mira")
        #expect(pin.email == "mira@abcdefghijklmnop.supabase.co")
        #expect(pin.alias == "mira")
        #expect(pin.providers == ["email"])
    }

    @Test("Anzeigename: Profilname zuerst, Alias nur fuer Name+PIN")
    func displayName() {
        #expect(AccountRules.displayName(profileName: "Nina", session: Self.appleSession) == "Nina")
        #expect(AccountRules.displayName(profileName: "", session: Self.appleSession) == nil)
        #expect(AccountRules.displayName(profileName: "", session: Self.pinSession) == "yavuz")
        // Ohne Anbieterliste bleibt das alte Verhalten (Name+PIN).
        let legacy = AccountSession(userId: "u", metadataAlias: "nina", email: nil, expiresAt: 0)
        #expect(legacy.isPinAccount)
    }

    // MARK: Loeschen

    private struct Device {
        let save = SaveSystem(storage: InMemorySaveStorage())
        let outbox: ProgressOutbox

        init() {
            outbox = ProgressOutbox(storage: InMemorySaveStorage(), saveSystem: save)
            save.update {
                $0.playerName = "Nina"
                $0.level = 9
                $0.cloudId = SocialLoginTests.appleAccount
            }
            outbox.activeAccountId = SocialLoginTests.appleAccount
        }

        var intact: Bool { save.load().level == 9 }
    }

    private func deleteFlow(_ server: FakeServer, _ device: Device) -> AccountFlow {
        AccountFlow(backend: server, saveSystem: device.save, backendURL: Self.url, outbox: device.outbox,
                    deleteTimeoutMs: 1_000, nowMs: { Self.now })
    }

    @Test("Regression: Loeschbestaetigung verlangt bei Apple den Spielernamen, nicht die Weiterleitungsadresse")
    func deletionConfirmsProfileName() async {
        let device = Device()
        let server = FakeServer()
        await server.setStored(Self.appleSession)
        await server.setRpcResult("delete_own_account", .bool(true))
        let flow = deleteFlow(server, device)
        #expect(flow.confirmationName(session: Self.appleSession) == "Nina")
        let wrong = await flow.deleteAccount(session: Self.appleSession, confirmation: "x7k2p9q4", online: true)
        #expect(outcome(wrong) == AccountFailure(.validation, AccountText.deleteNameMismatch))
        #expect(device.intact)
        let right = await flow.deleteAccount(session: Self.appleSession, confirmation: "nina", online: true)
        #expect(outcome(right) == nil)
        #expect(!device.intact)
    }

    @Test("Loeschen mit Apple-Code: ueber delete-account, Widerruf gemeldet, danach Geraet leer")
    func deletionWithRevoke() async throws {
        let device = Device()
        let server = FakeServer()
        await server.setStored(Self.appleSession)
        await server.queueFunction(.success(FunctionResponse(status: 200, body: ["ok": true, "revoked": true])))
        let result = try await deleteFlow(server, device).deleteAccount(
            session: Self.appleSession, confirmation: "Nina", online: true, appleAuthorizationCode: "c0de").get()
        #expect(result == AccountDeletion(appleRevoked: true))
        #expect(await server.log == ["fn delete-account {\"appleAuthorizationCode\":\"c0de\"}", "signOut"])
        #expect(!device.intact)
        #expect(device.outbox.activeAccountId == nil)
    }

    @Test("Loeschen: Widerruf gescheitert ist trotzdem geloescht - mit Hinweis")
    func deletionRevokeFailed() async throws {
        let device = Device()
        let server = FakeServer()
        await server.queueFunction(.success(FunctionResponse(status: 200, body: ["ok": true, "revoked": false])))
        let result = try await deleteFlow(server, device).deleteAccount(
            session: Self.appleSession, confirmation: "Nina", online: true, appleAuthorizationCode: "c0de").get()
        #expect(result == AccountDeletion(appleRevoked: false))
        #expect(!device.intact)
    }

    @Test("Loeschen ueber delete-account: Admin, Sitzung, unbekannte Absage und Funkloch lassen alles stehen")
    func deletionFunctionFailures() async {
        let cases: [(Result<FunctionResponse, BackendFailure>, AccountFailure)] = [
            (.success(FunctionResponse(status: 400, body: ["ok": false, "code": "admin_blocked"])),
             AccountFailure(.rejected, AccountText.deleteAdminBlocked)),
            (.success(FunctionResponse(status: 401, body: ["ok": false, "code": "unauthorized"])),
             AccountFailure(.session, AccountText.sessionLost)),
            (.success(FunctionResponse(status: 503, body: ["ok": false, "code": "unavailable"])),
             AccountFailure(.server, AccountText.deleteTimeout)),
            // `ok` fehlt trotz 200: nicht als geloescht werten.
            (.success(FunctionResponse(status: 200, body: nil)), AccountFailure(.server, AccountText.deleteTimeout)),
            (.failure(.unreachable), AccountFailure(.offline, AccountText.deleteUnreachable)),
        ]
        for (answer, expected) in cases {
            let device = Device()
            let server = FakeServer()
            await server.setStored(Self.appleSession)
            await server.queueFunction(answer)
            let result = await deleteFlow(server, device).deleteAccount(
                session: Self.appleSession, confirmation: "Nina", online: true, appleAuthorizationCode: "c0de")
            #expect(result == .failure(expected))
            #expect(device.intact)
            #expect(await server.storedSession() == Self.appleSession)
        }
    }
}
