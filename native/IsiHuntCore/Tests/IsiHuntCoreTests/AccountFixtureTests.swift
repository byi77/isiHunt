import Foundation
import Testing
@testable import IsiHuntCore

/// Prueft Konto und Profilabgleich gegen den echten TypeScript-Code
/// (`fixtures/account.fixtures.ts`, ADR-0043).
///
/// Der wichtigste Teil ist `mapping`: Dort steht, welche Adresse, welches
/// Passwort und welche Metadaten das Web an Supabase-Auth schickt. Weicht die
/// App davon ab, kommen bestehende Web-Konten nativ nicht hinein.
@Suite("Konto gegen TypeScript")
struct AccountFixtureTests {
    private static let fixture = Fixtures.load("account")
    private var fixture: JSONValue { Self.fixture }

    @Test("Konstanten stimmen mit AuthSystem.ts und backend.ts ueberein")
    func constants() {
        let c = fixture["rules"]["constants"]
        #expect(c["aliasMinLength"].int == AccountConfig.aliasMinLength)
        #expect(c["aliasMaxLength"].int == AccountConfig.aliasMaxLength)
        #expect(c["pinLength"].int == AccountConfig.pinLength)
        #expect(c["maxAttempts"].int == AccountConfig.authMaxAttempts)
        #expect(c["failureWindowMs"].double == AccountConfig.authFailureWindowMs)
        #expect(c["lockoutMs"].double == AccountConfig.authLockoutMs)
        #expect(c["backendTimeoutMs"].double == AccountConfig.backendTimeoutMs)
        #expect(c["syncMinIntervalMs"].double == AccountConfig.syncMinIntervalMs)
        #expect(c["syncRetryDelaysMs"].doubles == AccountConfig.syncRetryDelaysMs)
    }

    @Test("Namen: normalisieren, alte und neue Regel")
    func names() {
        for entry in fixture["rules"]["names"].array {
            let input = entry["input"].string
            let normalized = AccountRules.normalizeAlias(input)
            #expect(normalized == entry["normalized"].string, "\(input.debugDescription)")
            #expect(AccountRules.isValidAlias(normalized) == entry["validAlias"].bool, "\(input.debugDescription)")
            #expect(AccountRules.isValidNewAlias(normalized) == entry["validNewAlias"].bool, "\(input.debugDescription)")
        }
    }

    @Test("PIN: genau sechs ASCII-Ziffern")
    func pins() {
        for entry in fixture["rules"]["pins"].array {
            #expect(AccountRules.isValidPin(entry["input"].string) == entry["valid"].bool, "\(entry["input"].string)")
        }
    }

    @Test("Name+PIN -> Supabase-Auth: Adresse, Passwort, Metadaten wie im Web")
    func authMapping() async {
        let cases = fixture["mapping"].array
        #expect(cases.count == 24)
        for entry in cases {
            let url = entry["backendUrl"].string
            let alias = entry["alias"].string
            let backend = RecordingBackend()
            let flow = AccountFlow(backend: backend, saveSystem: SaveSystem(storage: InMemorySaveStorage()),
                                   backendURL: url)
            _ = await flow.signIn(alias: alias, pin: "123456", online: true)
            _ = await flow.signUp(alias: alias, pin: "654321", confirmation: "654321", online: true)
            let expected = entry["calls"].array.map { call -> RecordingBackend.Call in
                let data: String? = {
                    guard case .object(let fields)? = call.object["data"] else { return nil }
                    return fields["alias"]?.string
                }()
                return RecordingBackend.Call(kind: call["kind"].string, email: call["email"].string,
                                             password: call["password"].string, metadataAlias: data)
            }
            #expect(await backend.calls == expected, "\(url) / \(alias)")
        }
    }

    @Test("Servermeldungen werden wie readableAuthError uebersetzt")
    func readableErrors() {
        for entry in fixture["errors"]["cases"].array {
            let message = entry["message"].string
            #expect(AccountText.readableAuthError(message, fallback: AccountText.signInFallback)
                == entry["signIn"].string, "\(message)")
            #expect(AccountText.readableAuthError(message, fallback: AccountText.signUpFallback)
                == entry["signUp"].string, "\(message)")
        }
        #expect(fixture["errors"]["invalidSignIn"]["error"].string == AccountText.invalidSignInAlias)
        #expect(fixture["errors"]["invalidSignUp"]["error"].string == AccountText.invalidSignUp)
        #expect(fixture["errors"]["invalidSignUpPin"]["error"].string == AccountText.invalidSignUp)
    }

    @Test("Fehlversuchsbremse: Zaehler, Sperre, Fenster und Text wie im Web")
    func throttle() {
        var throttle = AuthThrottle()
        for step in fixture["throttle"].array {
            let alias = AccountRules.normalizeAlias(step["alias"].string)
            let now = step["atMs"].double
            let message = throttle.message(alias: alias, nowMs: now)
            #expect((message == nil) == step["sent"].bool, "\(alias) @ \(now)")
            if let message {
                #expect(message == step["error"].string)
                continue
            }
            if step["succeeds"].bool {
                throttle.clear(alias: alias)
            } else {
                throttle.recordFailure(alias: alias, nowMs: now)
            }
        }
    }

    @Test("Profilantwort wird wie normalizeProfileProgress gelesen")
    func normalizeProfile() {
        for entry in fixture["profile"]["normalize"].array {
            let raw = entry["raw"].revivedRaw
            let result = ProfileSync.normalize(raw)
            if case .null = entry["result"] {
                #expect(result == nil, "\(entry["raw"])")
                continue
            }
            #expect(result?.data == entry["result"]["data"].revivedRaw)
            #expect(result?.totalXp == entry["result"]["totalXp"].double)
            #expect(result?.updatedAt == entry["result"]["updatedAt"].string)
        }
    }

    @Test("Server weiter / zurueckgesetzt / lokal weiter wie CloudSystem.ts")
    func comparisons() throws {
        let pairs = fixture["profile"]["pairs"].array
        #expect(pairs.count >= 10)
        for entry in pairs {
            let label = entry["label"].string
            let local = try JSONDecoder().decode(SaveData.self, from: JSONEncoder().encode(entry["local"].revivedRaw))
            let remote = try #require(entry["remote"].revivedRaw)
            #expect(ProfileSync.isRemoteAhead(local: local, remote: remote) == entry["remoteAhead"].bool, "\(label)")
            #expect(ProfileSync.isRemoteReset(local: local, remote: remote) == entry["remoteReset"].bool, "\(label)")
            #expect(ProfileSync.isLocalAhead(local: local, remote: remote) == entry["localAhead"].bool, "\(label)")
        }
    }

    @Test("Drossel und sichtbare Aenderung wie SyncGateSystem.ts")
    func syncGate() {
        for entry in fixture["syncGate"]["gate"].array {
            let i = entry["input"]
            let decision = SyncGate.decide(.init(
                busy: i["busy"].bool, cloudAvailable: i["cloudAvailable"].bool, testProfile: i["testProfile"].bool,
                online: i["online"].bool, force: i["force"].bool,
                lastStartedAt: i["lastStartedAt"].double, now: i["now"].double))
            let expected: SyncGate.Decision = entry["decision"]["run"].bool
                ? .run
                : .skip(SyncGate.Reason(rawValue: entry["decision"]["reason"].string)!)
            #expect(decision == expected, "\(i)")
        }
        for entry in fixture["syncGate"]["visibleChange"].array {
            func progress(_ value: JSONValue) -> ProfileSync.VisibleProgress {
                .init(level: value["level"].int, coins: value["coins"].int,
                      bestScore: value["bestScore"].int, totalRuns: value["totalRuns"].int)
            }
            #expect(ProfileSync.hasVisibleChange(before: progress(entry["before"]), after: progress(entry["after"]),
                                                 resetDetected: entry["reset"].bool) == entry["changed"].bool)
        }
    }
}

/// Nachgebauter Server, der nur aufzeichnet und immer zusagt.
actor RecordingBackend: AccountBackend {
    struct Call: Equatable, Sendable {
        let kind: String
        let email: String
        let password: String
        let metadataAlias: String?
    }

    private(set) var calls: [Call] = []

    private func session(_ email: String) -> AccountSession {
        AccountSession(userId: "u-1", metadataAlias: nil, email: email, expiresAt: .greatestFiniteMagnitude)
    }

    func storedSession() async -> AccountSession? { nil }
    func validSession() async throws -> AccountSession { throw BackendFailure.missingSession }

    func signIn(email: String, password: String) async throws -> AccountSession {
        calls.append(Call(kind: "signIn", email: email, password: password, metadataAlias: nil))
        return session(email)
    }

    func signUp(email: String, password: String, metadataAlias: String) async throws -> AccountSession? {
        calls.append(Call(kind: "signUp", email: email, password: password, metadataAlias: metadataAlias))
        return session(email)
    }

    func signOut() async throws {}

    func rpc(_ function: String, params: [String: RawJSON]) async throws -> RawJSON {
        ["data": ["level": 1], "total_xp": 0, "updated_at": "2026-12-11T10:00:00.000Z"]
    }
}
