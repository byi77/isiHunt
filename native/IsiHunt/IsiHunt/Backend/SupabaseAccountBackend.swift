import Auth
import Foundation
import Functions
import IsiHuntCore
import PostgREST

/// Der echte Server: supabase-swift (Produkte `Auth`, `PostgREST` und seit
/// Phase 4c `Functions` fuer die Belohnungscodes) hinter dem Protokoll
/// `AccountBackend` aus dem Core.
///
/// Warum nicht das Sammelprodukt `Supabase`: Es zieht Realtime und Storage
/// mit, die die App nicht braucht. Die Verdrahtung, die
/// `SupabaseClient` sonst uebernimmt, steht deshalb hier - und zwar so wie
/// dort (supabase-swift 2.55.8, `SupabaseClient.init`):
///
/// - Auth unter `<url>/auth/v1`, REST unter `<url>/rest/v1`, Edge-Funktionen
///   unter `<url>/functions/v1`;
/// - Kopfzeilen `apikey` und `Authorization: Bearer <Schluessel>`;
/// - Speicherschluessel `sb-<Projekt>-auth-token`;
/// - jeder REST-Aufruf traegt das Zugangstoken der Sitzung, notfalls frisch
///   erneuert.
///
/// Die Sitzung liegt im Schluesselbund (`KeychainLocalStorage`), nicht in den
/// UserDefaults: Ein Erneuerungstoken ist ein Zugang zum Konto.
final class SupabaseAccountBackend: AccountBackend, LeaderboardBackend {
    private let auth: AuthClient
    private let rest: PostgrestClient
    /// Nur fuer lesende, `anon` freigegebene Funktionen (Bestenlisten).
    private let publicRest: PostgrestClient
    /// Edge-Funktionen (`redeem-reward-code`).
    private let functions: FunctionsClient
    /// Fuer das Online-Duell (`SupabaseDuelBackend`), das dieselbe Sitzung
    /// braucht, aber Fehlercodes und Realtime selbst behandelt.
    private let baseURL: URL
    private let headers: [String: String]

    /// `nil`, wenn der Build keine Zugangsdaten hat - dann gibt es wie im Web
    /// (`isBackendConfigured`) keinen Online-Dienst.
    init?(url: String, publishableKey: String) {
        guard !publishableKey.isEmpty, let base = URL(string: url),
            let host = base.host(percentEncoded: false), !host.isEmpty
        else { return nil }
        let headers = ["apikey": publishableKey, "Authorization": "Bearer \(publishableKey)"]
        let projectRef = host.split(separator: ".").first.map(String.init) ?? host
        let auth = AuthClient(configuration: .init(
            url: base.appendingPathComponent("auth/v1"),
            headers: headers,
            storageKey: "sb-\(projectRef)-auth-token",
            localStorage: KeychainLocalStorage(),
            autoRefreshToken: true
        ))
        self.auth = auth
        baseURL = base
        self.headers = headers
        rest = PostgrestClient(configuration: .init(
            url: base.appendingPathComponent("rest/v1"),
            headers: headers,
            fetch: { request in
                var request = request
                // Ohne gueltige Sitzung kein Aufruf: Alle Profil-Funktionen
                // verlangen `auth.uid()`, ein Aufruf mit dem Projektschluessel
                // waere nur ein Umweg zu "Anmeldung erforderlich".
                let token = try await Self.mapped { try await auth.session.accessToken }
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                return try await URLSession.shared.data(for: request)
            },
            // Wiederholt wuerden nur GET/HEAD - RPCs laufen als POST. Die
            // Frist setzt ohnehin `AccountFlow` (`BACKEND_TIMEOUT_MS`).
            retryEnabled: false
        ))
        publicRest = PostgrestClient(configuration: .init(
            url: base.appendingPathComponent("rest/v1"),
            headers: headers,
            fetch: { request in
                var request = request
                // Mit Sitzung, damit `is_own` ueber `auth.uid()` greift. Ohne
                // Sitzung bleibt der Projektschluessel stehen - genau das tut
                // supabase-js im Web, und der Server gibt die Listen `anon` frei.
                do {
                    let token = try await auth.session.accessToken
                    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                } catch AuthError.sessionMissing {
                } catch {
                    throw SupabaseAccountBackend.failure(for: error)
                }
                return try await URLSession.shared.data(for: request)
            },
            retryEnabled: false
        ))
        // Warum das SDK und kein eigener URLSession-Aufruf: Es baut die
        // Anfrage wie supabase-js im Web (Pfad, `apikey`, `x-client-info`,
        // JSON-Inhalt) und meldet Relay-Fehler des Gateways gesondert. Die
        // Sitzung haengt derselbe `fetch` an wie bei REST, damit ein
        // abgelaufenes Token vorher erneuert wird.
        functions = FunctionsClient(
            url: base.appendingPathComponent("functions/v1"),
            headers: headers,
            fetch: { request in
                var request = request
                let token = try await Self.mapped { try await auth.session.accessToken }
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                return try await URLSession.shared.data(for: request)
            }
        )
    }

    // MARK: Fehler

    /// Ein Funkloch darf nie als "abgelehnt" ankommen (CLAUDE.md
    /// "Wiederkehrende Fallen") - sonst zaehlt es als Fehlversuch.
    static func failure(for error: Error) -> BackendFailure {
        if let failure = error as? BackendFailure { return failure }
        if let urlError = error as? URLError {
            return urlError.code == .timedOut ? .timeout : .unreachable
        }
        if error is CancellationError { return .timeout }
        if let authError = error as? AuthError {
            if case .sessionMissing = authError { return .missingSession }
            return .rejected(authError.message)
        }
        if let postgrest = error as? PostgrestError { return .rejected(postgrest.message) }
        if let http = error as? HTTPError {
            let body = String(decoding: http.data, as: UTF8.self)
            return body.isEmpty ? .invalidResponse : .rejected(body)
        }
        return .invalidResponse
    }

    private static func mapped<T>(_ operation: () async throws -> T) async throws -> T {
        do {
            return try await operation()
        } catch {
            throw failure(for: error)
        }
    }

    private static func accountSession(_ session: Session) -> AccountSession {
        let user = session.user
        // `app_metadata.providers` fuehrt GoTrue selbst; die Identitaeten
        // stehen nicht in jeder Antwort (etwa nach einer Erneuerung).
        let listed = user.appMetadata["providers"]?.arrayValue?.compactMap(\.stringValue) ?? []
        let providers = listed.isEmpty ? (user.identities ?? []).map(\.provider) : listed
        return AccountSession(
            userId: user.id.uuidString.lowercased(),
            metadataAlias: user.userMetadata["alias"]?.stringValue,
            email: user.email,
            expiresAt: session.expiresAt,
            providers: providers,
            // `id` einer Identitaet ist die Kennung beim Anbieter - bei Apple
            // der `sub`, den `getCredentialState` erwartet.
            appleUserId: user.identities?.first { $0.provider == SocialProvider.apple.supabaseName }?.id
        )
    }

    private static func openIDCredentials(_ credential: SocialCredential) -> OpenIDConnectCredentials {
        OpenIDConnectCredentials(
            provider: credential.provider == .apple ? .apple : .google,
            idToken: credential.idToken,
            accessToken: credential.accessToken,
            // Der Rohwert: GoTrue hasht ihn und vergleicht mit dem Claim.
            nonce: credential.rawNonce
        )
    }

    // MARK: AccountBackend

    func storedSession() async -> AccountSession? {
        auth.currentSession.map(Self.accountSession)
    }

    func validSession() async throws -> AccountSession {
        try await Self.mapped { Self.accountSession(try await auth.session) }
    }

    func signIn(email: String, password: String) async throws -> AccountSession {
        try await Self.mapped { Self.accountSession(try await auth.signIn(email: email, password: password)) }
    }

    func signUp(email: String, password: String, metadataAlias: String) async throws -> AccountSession? {
        try await Self.mapped {
            let response = try await auth.signUp(email: email, password: password,
                                                 data: ["alias": .string(metadataAlias)])
            return response.session.map(Self.accountSession)
        }
    }

    func signInWithIdToken(_ credential: SocialCredential) async throws -> AccountSession {
        try await Self.mapped {
            Self.accountSession(try await auth.signInWithIdToken(credentials: Self.openIDCredentials(credential)))
        }
    }

    func linkIdentity(_ credential: SocialCredential) async throws -> AccountSession {
        try await Self.mapped {
            Self.accountSession(try await auth.linkIdentityWithIdToken(credentials: Self.openIDCredentials(credential)))
        }
    }

    func refreshSession() async throws -> AccountSession {
        // Nach `update_profile_identity`: Die gespeicherte Sitzung traegt noch
        // Adresse und Alias von vorher. Die Erneuerung liest den Nutzer frisch
        // vom Server und legt ihn in den Schluesselbund.
        try await Self.mapped { Self.accountSession(try await auth.refreshSession()) }
    }

    func signOut() async throws {
        // Wie supabase-js: `global` beendet die Sitzung auf allen Geraeten.
        try await Self.mapped { try await auth.signOut(scope: .global) }
    }

    func rpc(_ function: String, params: [String: RawJSON]) async throws -> RawJSON {
        try await Self.mapped {
            let response = try await rest.rpc(function, params: params).execute()
            if response.data.isEmpty { return .null }
            return try JSONDecoder().decode(RawJSON.self, from: response.data)
        }
    }

    func invokeFunction(_ name: String, body: [String: RawJSON]) async throws -> FunctionResponse {
        do {
            // Ein Woerterbuch geht als JSON mit passendem Content-Type raus -
            // wie `functions.invoke(name, { body })` in supabase-js.
            return try await functions.invoke(name, options: FunctionInvokeOptions(method: .post, body: body)) { data, response in
                FunctionResponse(status: response.statusCode, body: try? JSONDecoder().decode(RawJSON.self, from: data))
            }
        } catch FunctionsError.httpError(let code, let data) {
            // Eine Absage ist eine Antwort: Status und Inhalt gehen an den
            // Core, der nach der Allowlist entscheidet.
            return FunctionResponse(status: code, body: try? JSONDecoder().decode(RawJSON.self, from: data))
        } catch FunctionsError.relayError {
            // Das Gateway hat die Funktion nicht erreicht - wiederholbar.
            throw BackendFailure.unreachable
        } catch {
            throw Self.failure(for: error)
        }
    }

    /// Wie `from(table).select(...).eq(...).gt(...).order(...)` in supabase-js.
    /// Die Zugriffsregel des Servers liefert nur die eigenen Zeilen.
    func select(_ query: RowQuery) async throws -> RawJSON {
        try await Self.mapped {
            var builder = rest.from(query.table).select(query.columns)
            for column in query.equals.keys.sorted() { builder = builder.eq(column, value: query.equals[column]!) }
            for column in query.greaterThan.keys.sorted() {
                builder = builder.gt(column, value: query.greaterThan[column]!)
            }
            let response = try await (query.orderAscending.map { builder.order($0, ascending: true) } ?? builder)
                .execute()
            if response.data.isEmpty { return .array([]) }
            return try JSONDecoder().decode(RawJSON.self, from: response.data)
        }
    }

    // MARK: Online-Duell

    /// Der Duell-Zugang teilt die Sitzung dieses Kontos.
    func makeDuelBackend() -> SupabaseDuelBackend {
        SupabaseDuelBackend(baseURL: baseURL, headers: headers, auth: auth)
    }

    // MARK: LeaderboardBackend

    func readRPC(_ function: String, params: [String: RawJSON]) async throws -> RawJSON {
        try await Self.mapped {
            let response = try await publicRest.rpc(function, params: params).execute()
            if response.data.isEmpty { return .null }
            return try JSONDecoder().decode(RawJSON.self, from: response.data)
        }
    }
}
