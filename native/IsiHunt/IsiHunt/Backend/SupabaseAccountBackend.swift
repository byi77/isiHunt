import Auth
import Foundation
import IsiHuntCore
import PostgREST

/// Der echte Server: supabase-swift (Produkte `Auth` und `PostgREST`) hinter
/// dem Protokoll `AccountBackend` aus dem Core.
///
/// Warum nicht das Sammelprodukt `Supabase`: Es zieht Realtime, Storage und
/// Functions mit, die Phase 4a nicht braucht. Die Verdrahtung, die
/// `SupabaseClient` sonst uebernimmt, steht deshalb hier - und zwar so wie
/// dort (supabase-swift 2.55.8, `SupabaseClient.init`):
///
/// - Auth unter `<url>/auth/v1`, REST unter `<url>/rest/v1`;
/// - Kopfzeilen `apikey` und `Authorization: Bearer <Schluessel>`;
/// - Speicherschluessel `sb-<Projekt>-auth-token`;
/// - jeder REST-Aufruf traegt das Zugangstoken der Sitzung, notfalls frisch
///   erneuert.
///
/// Die Sitzung liegt im Schluesselbund (`KeychainLocalStorage`), nicht in den
/// UserDefaults: Ein Erneuerungstoken ist ein Zugang zum Konto.
final class SupabaseAccountBackend: AccountBackend {
    private let auth: AuthClient
    private let rest: PostgrestClient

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
        AccountSession(
            userId: session.user.id.uuidString.lowercased(),
            metadataAlias: session.user.userMetadata["alias"]?.stringValue,
            email: session.user.email,
            expiresAt: session.expiresAt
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
}
