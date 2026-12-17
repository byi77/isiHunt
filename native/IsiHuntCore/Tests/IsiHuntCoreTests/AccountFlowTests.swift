import Foundation
import Testing
@testable import IsiHuntCore

/// Der Kontoablauf gegen einen nachgebauten Server: welche Aufrufe in welcher
/// Reihenfolge rausgehen, was lokal uebernommen wird und wie Fehler beim
/// Nutzer ankommen. Kein Test spricht ein echtes Netz an.
@Suite("Kontoablauf mit nachgebautem Server")
struct AccountFlowTests {
    private static let url = "https://abcdefghijklmnop.supabase.co"
    private static let now: Double = 1_800_000_000_000

    private func makeFlow(_ server: FakeServer, save: SaveSystem = SaveSystem(storage: InMemorySaveStorage()),
                          timeoutMs: Double = AccountConfig.backendTimeoutMs) -> AccountFlow
    {
        AccountFlow(backend: server, saveSystem: save, backendURL: Self.url, timeoutMs: timeoutMs,
                    nowMs: { Self.now })
    }

    private static func profile(_ fields: [String: RawJSON]) -> RawJSON {
        var data = saveRawForTest(SaveData())
        if case .object(var object) = data {
            for (key, value) in fields { object[key] = value }
            data = .object(object)
        }
        return .array([["data": data, "total_xp": 0, "updated_at": "2026-12-11T10:00:00.000Z"]])
    }

    // MARK: Anmelden

    @Test("Anmelden: Adresse aus Name, PIN als Passwort, dann Profil lesen und uebernehmen")
    func signInAdoptsServerProfile() async throws {
        let server = FakeServer()
        await server.setProfile(Self.profile(["level": 7, "coins": 120, "playerName": "Nina"]))
        let save = SaveSystem(storage: InMemorySaveStorage())
        let result = await makeFlow(server, save: save).signIn(alias: "  Nina ", pin: "123456", online: true)

        let signedIn = try result.get()
        #expect(signedIn.save.level == 7)
        #expect(signedIn.save.coins == 120)
        #expect(signedIn.save.cloudId == "user-nina")
        #expect(save.load().level == 7)
        #expect(await server.log == [
            "signIn nina@abcdefghijklmnop.supabase.co 123456",
            "rpc get_profile_progress",
        ])
    }

    @Test("Regression: Anmeldung verwirft lokale Phase-3-Kaeufe statt sie ins Konto zu mischen")
    func signInDropsLocalGuestPurchases() async throws {
        let save = SaveSystem(storage: InMemorySaveStorage())
        // Phase-3-Stand ohne Konto: Farbe gekauft.
        save.update {
            $0.coins = 0
            $0.coinsSpent = 300
            $0.ownedShipColors = ["world", "ember"]
            $0.shipColor = "ember"
        }
        let server = FakeServer()
        await server.setProfile(Self.profile(["level": 3, "coins": 40, "totalRuns": 5]))
        let signedIn = try await makeFlow(server, save: save).signIn(alias: "nina", pin: "123456", online: true).get()

        #expect(signedIn.save.ownedShipColors == ["world"])
        #expect(signedIn.save.shipColor == "world")
        #expect(signedIn.save.coins == 40)
        #expect(signedIn.save.coinsSpent == 0)
    }

    @Test("Anmelden ohne Netz: nichts wird gesendet")
    func signInOffline() async {
        let server = FakeServer()
        let result = await makeFlow(server).signIn(alias: "nina", pin: "123456", online: false)
        #expect(result == .failure(AccountFailure(.offline, AccountText.firstProfileOffline)))
        #expect(await server.log.isEmpty)
    }

    @Test("Anmelden mit altem Alias (Unterstrich) ist erlaubt, leeres Feld nicht")
    func signInValidation() async {
        let server = FakeServer()
        let flow = makeFlow(server)
        let empty = await flow.signIn(alias: "nina", pin: "", online: true)
        #expect(empty == .failure(AccountFailure(.validation, AccountText.signInMissing)))
        let invalid = await flow.signIn(alias: "a b", pin: "123456", online: true)
        #expect(invalid == .failure(AccountFailure(.validation, AccountText.signInMissing)))
        #expect(await server.log.isEmpty)
        _ = await flow.signIn(alias: "max_2000", pin: "altes-passwort", online: true)
        #expect(await server.log.first == "signIn max_2000@abcdefghijklmnop.supabase.co altes-passwort")
    }

    @Test("Falsche PIN: allgemeiner Text, nach fuenf Fehlern sperrt die Bremse ohne Aufruf")
    func signInRejectedAndThrottled() async {
        let server = FakeServer()
        await server.failSignIn(with: .rejected("Invalid login credentials"))
        let flow = makeFlow(server)
        for _ in 0..<AccountConfig.authMaxAttempts {
            let result = await flow.signIn(alias: "nina", pin: "000000", online: true)
            #expect(result == .failure(AccountFailure(.rejected, AccountText.signInFailed)))
        }
        let locked = await flow.signIn(alias: "Nina", pin: "000000", online: true)
        #expect(locked == .failure(AccountFailure(.throttled, AccountText.throttled(seconds: 300))))
        #expect(await server.log.count == AccountConfig.authMaxAttempts)
    }

    @Test("Funkloch beim Anmelden zaehlt nicht als Fehlversuch")
    func signInUnreachableIsNotAFailure() async {
        let server = FakeServer()
        await server.failSignIn(with: .unreachable)
        let flow = makeFlow(server)
        for _ in 0..<(AccountConfig.authMaxAttempts + 1) {
            let result = await flow.signIn(alias: "nina", pin: "123456", online: true)
            #expect(result == .failure(AccountFailure(.offline, AccountText.signInOffline)))
        }
        #expect(await server.log.count == AccountConfig.authMaxAttempts + 1)
    }

    @Test("Zeitueberschreitung beim Server ergibt einen verstaendlichen Text")
    func signInTimeout() async {
        let server = FakeServer()
        await server.setSignInDelay(milliseconds: 500)
        let result = await makeFlow(server, timeoutMs: 20).signIn(alias: "nina", pin: "123456", online: true)
        #expect(result == .failure(AccountFailure(.server, AccountText.serverTimeout)))
    }

    @Test("Profil nicht lesbar: Fehler sichtbar, lokaler Stand unberuehrt")
    func signInProfileFailureKeepsLocal() async {
        let save = SaveSystem(storage: InMemorySaveStorage())
        save.update { $0.coins = 77 }
        let server = FakeServer()
        await server.failRpc(with: .rejected("permission denied for function get_profile_progress"))
        let result = await makeFlow(server, save: save).signIn(alias: "nina", pin: "123456", online: true)
        #expect(result == .failure(AccountFailure(.rejected, "permission denied for function get_profile_progress")))
        #expect(save.load().coins == 77)
    }

    // MARK: Registrieren

    @Test("Registrieren: Metadaten-Alias, dann Profil anlegen mit dem Namen")
    func signUpInitializesProfile() async throws {
        let server = FakeServer()
        await server.setProfile(.array([]))
        await server.setInitializedProfile(Self.profile(["playerName": "Zoe7"]))
        let result = await makeFlow(server).signUp(alias: "Zoe7", pin: "135790", confirmation: "135790", online: true)

        let signedIn = try result.get()
        #expect(signedIn.save.playerName == "Zoe7")
        #expect(await server.log == [
            "signUp zoe7@abcdefghijklmnop.supabase.co 135790 alias=zoe7",
            "rpc get_profile_progress",
            "rpc initialize_profile_progress p_data={\"playerName\":\"zoe7\"} p_total_xp=0",
        ])
    }

    @Test("Registrieren: Namensregel, PIN-Regel und Wiederholung pruefen vor dem Senden")
    func signUpValidation() async {
        let server = FakeServer()
        let flow = makeFlow(server)
        let invalid = AccountFailure(.validation, AccountText.signUpInvalid)
        #expect(await flow.signUp(alias: "max_1", pin: "123456", confirmation: "123456", online: true) == .failure(invalid))
        #expect(await flow.signUp(alias: "max12345", pin: "123456", confirmation: "123456", online: true) == .failure(invalid))
        #expect(await flow.signUp(alias: "nina", pin: "12345", confirmation: "12345", online: true) == .failure(invalid))
        #expect(await flow.signUp(alias: "nina", pin: "123456", confirmation: "123457", online: true) == .failure(invalid))
        #expect(await server.log.isEmpty)
    }

    @Test("Registrieren: vergebener Name wird verstaendlich gemeldet")
    func signUpNameTaken() async {
        let server = FakeServer()
        await server.failSignUp(with: .rejected("User already registered"))
        let result = await makeFlow(server).signUp(alias: "nina", pin: "123456", confirmation: "123456", online: true)
        #expect(result == .failure(AccountFailure(.rejected, AccountText.nameTaken)))
    }

    @Test("Registrieren: Server gibt keine Sitzung aus")
    func signUpWithoutSession() async {
        let server = FakeServer()
        await server.setSignUpWithoutSession()
        let result = await makeFlow(server).signUp(alias: "nina", pin: "123456", confirmation: "123456", online: true)
        #expect(result == .failure(AccountFailure(.rejected, AccountText.signUpWithoutSession)))
        #expect(await server.log == ["signUp nina@abcdefghijklmnop.supabase.co 123456 alias=nina"])
    }

    // MARK: Start-Gate

    @Test("Start: gueltige Sitzung aus dem Schluesselbund reicht, auch offline")
    func startupWithValidSession() async {
        let server = FakeServer()
        let stored = AccountSession(userId: "u", metadataAlias: "nina", email: nil, expiresAt: Self.now / 1_000 + 60)
        await server.setStored(stored)
        let session = await makeFlow(server).startupSession(online: false)
        #expect(session == stored)
        #expect(await server.log.isEmpty)
    }

    @Test("Start: abgelaufene Sitzung ohne Erneuerung fuehrt zur Anmeldung")
    func startupWithExpiredSession() async {
        let server = FakeServer()
        await server.setStored(AccountSession(userId: "u", metadataAlias: nil, email: "nina@x", expiresAt: Self.now / 1_000 - 1))
        #expect(await makeFlow(server).startupSession(online: true) == nil)
        #expect(await server.log == ["validSession"])

        let refreshed = AccountSession(userId: "u", metadataAlias: nil, email: "nina@x", expiresAt: Self.now / 1_000 + 3_600)
        await server.setRefreshed(refreshed)
        #expect(await makeFlow(server).startupSession(online: true) == refreshed)
    }

    @Test("Start: keine Sitzung, kein Netzaufruf")
    func startupWithoutSession() async {
        let server = FakeServer()
        #expect(await makeFlow(server).startupSession(online: true) == nil)
        #expect(await server.log.isEmpty)
    }

    // MARK: Abgleich beim Start

    private static let session = AccountSession(userId: "user-nina", metadataAlias: "nina", email: nil, expiresAt: 0)

    @Test("Start-Abgleich: Server weiter -> uebernehmen, mit sichtbarer Aenderung")
    func pullAdoptsWhenRemoteAhead() async throws {
        let save = SaveSystem(storage: InMemorySaveStorage())
        save.update { $0.level = 2 }
        let server = FakeServer()
        await server.setProfile(Self.profile(["level": 5]))
        let pull = try await makeFlow(server, save: save).pullProfile(session: Self.session).get()
        guard case .adopted(let adopted, let reset, let changed) = pull else {
            Issue.record("nicht uebernommen: \(pull)")
            return
        }
        #expect(adopted.level == 5 && !reset && changed)
        #expect(adopted.cloudId == "user-nina")
    }

    @Test("Start-Abgleich: lokal weiter -> lokal bleibt (hochgeladen wird erst in 4b)")
    func pullKeepsLocalWhenAhead() async throws {
        let save = SaveSystem(storage: InMemorySaveStorage())
        save.update {
            $0.level = 9
            $0.totalRuns = 10
        }
        let server = FakeServer()
        await server.setProfile(Self.profile(["level": 4, "totalRuns": 3]))
        #expect(try await makeFlow(server, save: save).pullProfile(session: Self.session).get() == .keptLocal)
        #expect(save.load().level == 9)
    }

    @Test("Start-Abgleich: Reset auf dem Server wird uebernommen und leert den Laden")
    func pullAdoptsReset() async throws {
        let save = SaveSystem(storage: InMemorySaveStorage())
        save.update {
            $0.level = 12
            $0.totalRuns = 30
            $0.ownedShipShapes = ["arrow", "dart"]
            $0.shipShape = "dart"
        }
        let server = FakeServer()
        await server.setProfile(Self.profile([:]))
        let pull = try await makeFlow(server, save: save).pullProfile(session: Self.session).get()
        guard case .adopted(let adopted, let reset, _) = pull else {
            Issue.record("nicht uebernommen: \(pull)")
            return
        }
        #expect(reset)
        #expect(adopted.level == 1 && adopted.ownedShipShapes == ["arrow"] && adopted.shipShape == "arrow")
    }

    @Test("Start-Abgleich: kein Profil -> nichts passiert; Fehler -> Fehler")
    func pullNoProfileAndFailure() async {
        let server = FakeServer()
        await server.setProfile(.array([]))
        #expect(await makeFlow(server).pullProfile(session: Self.session) == .success(.noProfile))
        await server.failRpc(with: .timeout)
        #expect(await makeFlow(server).pullProfile(session: Self.session)
            == .failure(AccountFailure(.server, AccountText.serverTimeout)))
    }

    @Test("Abgleich und Anmeldung rufen keine schreibende Funktion ausser initialize_profile_progress")
    func onlyReadingCalls() async {
        let server = FakeServer()
        await server.setProfile(Self.profile(["level": 2]))
        let flow = makeFlow(server)
        _ = await flow.signIn(alias: "nina", pin: "123456", online: true)
        _ = await flow.pullProfile(session: Self.session)
        let functions = await server.log.filter { $0.hasPrefix("rpc ") }
        #expect(functions == ["rpc get_profile_progress", "rpc get_profile_progress"])
    }

    // MARK: Abmelden

    @Test("Abmelden: offline abgelehnt, online leert den lokalen Profilstand")
    func signOut() async {
        let save = SaveSystem(storage: InMemorySaveStorage())
        save.update {
            $0.level = 8
            $0.hapticsEnabled = false
        }
        let server = FakeServer()
        await server.setStored(Self.session)
        let flow = makeFlow(server, save: save)
        #expect(outcome(await flow.signOut(online: false)) == AccountFailure(.offline, AccountText.signOutOffline))
        #expect(save.load().level == 8)
        #expect(outcome(await flow.signOut(online: true)) == nil)
        #expect(save.load().level == 1)
        #expect(save.load().hapticsEnabled == false)
    }

    @Test("Abmelden: Server nicht erreichbar, Sitzung aber lokal weg -> trotzdem abgemeldet")
    func signOutUnreachableButLocallyGone() async {
        let save = SaveSystem(storage: InMemorySaveStorage())
        save.update { $0.level = 8 }
        let server = FakeServer()
        await server.setStored(Self.session)
        await server.failSignOut(with: .unreachable, keepsSession: false)
        #expect(outcome(await makeFlow(server, save: save).signOut(online: true)) == nil)
        #expect(save.load().level == 1)

        await server.setStored(Self.session)
        save.update { $0.level = 8 }
        await server.failSignOut(with: .unreachable, keepsSession: true)
        #expect(outcome(await makeFlow(server, save: save).signOut(online: true))
            == AccountFailure(.offline, AccountText.unreachable))
        #expect(save.load().level == 8)
    }

    // MARK: Hilfen

    @Test("Sichtbarer Name: Metadaten vor Adresse")
    func displayAlias() {
        #expect(AccountSession(userId: "u", metadataAlias: "nina", email: "x@y", expiresAt: 0).alias == "nina")
        #expect(AccountSession(userId: "u", metadataAlias: "", email: "max_2000@host", expiresAt: 0).alias == "max_2000")
        #expect(AccountSession(userId: "u", metadataAlias: nil, email: nil, expiresAt: 0).alias == nil)
    }

    @Test("withDeadline reicht Fehler durch und bricht nach der Frist ab")
    func deadline() async throws {
        await #expect(throws: BackendFailure.rejected("x")) {
            try await withDeadline(ms: 1_000) { () async throws -> Int in throw BackendFailure.rejected("x") }
        }
        await #expect(throws: BackendFailure.timeout) {
            try await withDeadline(ms: 10) { () async throws -> Int in
                try await Task.sleep(nanoseconds: 2_000_000_000)
                return 1
            }
        }
        #expect(try await withDeadline(ms: 1_000) { 42 } == 42)
    }
}

/// `Result<Void, _>` ist nicht vergleichbar; `nil` heisst Erfolg.
func outcome(_ result: Result<Void, AccountFailure>) -> AccountFailure? {
    if case .failure(let failure) = result { return failure }
    return nil
}

func saveRawForTest(_ save: SaveData) -> RawJSON {
    try! JSONDecoder().decode(RawJSON.self, from: JSONEncoder().encode(save))
}

/// Nachgebauter Supabase-Server mit Protokoll aller Aufrufe.
actor FakeServer: AccountBackend {
    private(set) var log: [String] = []
    private var stored: AccountSession?
    private var refreshed: AccountSession?
    private var profile: RawJSON = .array([])
    private var initialized: RawJSON = .array([])
    private var signInError: BackendFailure?
    private var signUpError: BackendFailure?
    private var signUpWithoutSession = false
    private var rpcError: BackendFailure?
    private var onceErrors: [String: BackendFailure] = [:]
    private var signOutError: BackendFailure?
    private var signOutKeepsSession = false
    private var signInDelayMs: UInt64 = 0
    private var rpcResults: [String: RawJSON] = [:]
    private var rpcDelayMs: UInt64 = 0
    /// Antworten der Edge-Funktionen der Reihe nach; leer heisst Funkloch.
    private var functionAnswers: [Result<FunctionResponse, BackendFailure>] = []

    func setStored(_ session: AccountSession?) { stored = session }
    func setRefreshed(_ session: AccountSession) { refreshed = session }
    func setProfile(_ raw: RawJSON) { profile = raw }
    func setInitializedProfile(_ raw: RawJSON) { initialized = raw }
    func failSignIn(with error: BackendFailure) { signInError = error }
    func failSignUp(with error: BackendFailure) { signUpError = error }
    func setSignUpWithoutSession() { signUpWithoutSession = true }
    func failRpc(with error: BackendFailure) { rpcError = error }
    func failRpcOnce(function: String, with error: BackendFailure) { onceErrors[function] = error }
    func failSignOut(with error: BackendFailure, keepsSession: Bool) {
        signOutError = error
        signOutKeepsSession = keepsSession
    }
    func setSignInDelay(milliseconds: UInt64) { signInDelayMs = milliseconds }
    func setRpcResult(_ function: String, _ raw: RawJSON) { rpcResults[function] = raw }
    func setRpcDelay(milliseconds: UInt64) { rpcDelayMs = milliseconds }
    func queueFunction(_ answer: Result<FunctionResponse, BackendFailure>) { functionAnswers.append(answer) }
    /// Antwort auf Tabellenabfragen; `nil` heisst Funkloch.
    private var selectResult: RawJSON?
    func setSelectResult(_ raw: RawJSON?) { selectResult = raw }
    /// Antwort auf `signInWithIdToken`/`linkIdentity`; Fehler statt Sitzung.
    private var socialSession: Result<AccountSession, BackendFailure> = .failure(.unreachable)
    private var linkResult: Result<AccountSession, BackendFailure> = .failure(.unreachable)
    func setSocialSession(_ result: Result<AccountSession, BackendFailure>) { socialSession = result }
    func setLinkResult(_ result: Result<AccountSession, BackendFailure>) { linkResult = result }

    func signInWithIdToken(_ credential: SocialCredential) async throws -> AccountSession {
        log.append("idToken \(credential.provider.rawValue) \(credential.idToken) nonce=\(credential.rawNonce ?? "-")")
        let session = try socialSession.get()
        stored = session
        return session
    }

    func linkIdentity(_ credential: SocialCredential) async throws -> AccountSession {
        log.append("link \(credential.provider.rawValue) \(credential.idToken)")
        let session = try linkResult.get()
        stored = session
        return session
    }

    private func session(for email: String) -> AccountSession {
        let name = String(email.split(separator: "@").first ?? "")
        return AccountSession(userId: "user-\(name)", metadataAlias: name, email: email, expiresAt: .greatestFiniteMagnitude)
    }

    func storedSession() async -> AccountSession? { stored }

    func validSession() async throws -> AccountSession {
        log.append("validSession")
        guard let refreshed else { throw BackendFailure.unreachable }
        return refreshed
    }

    /// Erzwungene Erneuerung (Umbenennen): liefert `refreshed`, sonst Funkloch.
    func refreshSession() async throws -> AccountSession {
        log.append("refreshSession")
        guard let refreshed else { throw BackendFailure.unreachable }
        return refreshed
    }

    func signIn(email: String, password: String) async throws -> AccountSession {
        log.append("signIn \(email) \(password)")
        if signInDelayMs > 0 { try await Task.sleep(nanoseconds: signInDelayMs * 1_000_000) }
        if let signInError { throw signInError }
        stored = session(for: email)
        return stored!
    }

    func signUp(email: String, password: String, metadataAlias: String) async throws -> AccountSession? {
        log.append("signUp \(email) \(password) alias=\(metadataAlias)")
        if let signUpError { throw signUpError }
        if signUpWithoutSession { return nil }
        stored = session(for: email)
        return stored
    }

    func signOut() async throws {
        log.append("signOut")
        if !signOutKeepsSession { stored = nil }
        if let signOutError { throw signOutError }
    }

    func rpc(_ function: String, params: [String: RawJSON]) async throws -> RawJSON {
        let rendered = params.keys.sorted().map { "\($0)=\((try? params[$0]!.stringified()) ?? "?")" }
        log.append((["rpc", function] + rendered).joined(separator: " "))
        if let rpcError { throw rpcError }
        if let once = onceErrors.removeValue(forKey: function) { throw once }
        if rpcDelayMs > 0 { try await Task.sleep(nanoseconds: rpcDelayMs * 1_000_000) }
        if let result = rpcResults[function] { return result }
        return function == "initialize_profile_progress" ? initialized : profile
    }

    func invokeFunction(_ name: String, body: [String: RawJSON]) async throws -> FunctionResponse {
        log.append("fn \(name) " + ((try? RawJSON.object(body).stringified()) ?? "?"))
        guard !functionAnswers.isEmpty else { throw BackendFailure.unreachable }
        return try functionAnswers.removeFirst().get()
    }

    func select(_ query: RowQuery) async throws -> RawJSON {
        let filters = query.equals.keys.sorted().map { "\($0)=eq.\(query.equals[$0]!)" }
            + query.greaterThan.keys.sorted().map { "\($0)=gt.\(query.greaterThan[$0]!)" }
        log.append((["select", query.table, query.columns] + filters + ["order=\(query.orderAscending ?? "-")"])
            .joined(separator: " "))
        guard let selectResult else { throw BackendFailure.unreachable }
        return selectResult
    }
}
