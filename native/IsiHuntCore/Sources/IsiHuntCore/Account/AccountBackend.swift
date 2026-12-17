import Foundation

/// Eine Anmeldung, wie die App sie braucht - ohne Supabase-Typen, damit der
/// Core und seine Tests das SDK nicht kennen muessen.
public struct AccountSession: Sendable, Equatable {
    public let userId: String
    /// `user_metadata.alias` - beim Registrieren gesetzt.
    public let metadataAlias: String?
    /// Interne, nicht zustellbare Adresse (`name@host`).
    public let email: String?
    /// Ablauf des Zugangstokens in Sekunden seit 1970.
    public let expiresAt: Double
    /// Anmeldewege des Kontos (`app_metadata.providers`): `email` fuer Name
    /// und PIN, dazu `apple`/`google`. Leer, wenn die Sitzung es nicht
    /// verraet - dann gilt das Konto wie bisher als Name+PIN-Konto.
    public let providers: [String]
    /// Kennung bei Apple (`sub`) - fuer `getCredentialState` beim Start.
    public let appleUserId: String?

    public init(userId: String, metadataAlias: String?, email: String?, expiresAt: Double,
                providers: [String] = [], appleUserId: String? = nil)
    {
        self.userId = userId
        self.metadataAlias = metadataAlias
        self.email = email
        self.expiresAt = expiresAt
        self.providers = providers
        self.appleUserId = appleUserId
    }

    /// Sichtbarer Name des Kontos (TS `currentAlias`). Nur fuer Name+PIN
    /// aussagekraeftig: Bei Apple waere es der Teil einer Weiterleitungsadresse.
    /// Angezeigt wird deshalb der Profilname (`AccountRules.displayName`).
    public var alias: String? {
        AccountRules.displayAlias(metadataAlias: metadataAlias, email: email)
    }

    /// Meldet sich mit Name und PIN an - nur dann ist die Adresse der Login.
    public var isPinAccount: Bool {
        providers.isEmpty || providers.contains(SocialLoginConfig.pinProviderName)
    }

    public func isLinked(to provider: SocialProvider) -> Bool {
        providers.contains(provider.supabaseName)
    }
}

/// Warum ein Aufruf beim Server nicht ankam oder abgelehnt wurde.
///
/// Die Unterscheidung ist keine Formsache (CLAUDE.md "Wiederkehrende
/// Fallen"): Ein Funkloch ist kein "fachlich abgelehnt". Nur `rejected` traegt
/// eine Antwort des Servers.
public enum BackendFailure: Error, Sendable, Equatable {
    /// Keine Verbindung (Funkloch, Flugmodus, DNS).
    case unreachable
    /// Keine Antwort innerhalb von `AccountConfig.backendTimeoutMs`.
    case timeout
    /// Der Server hat geantwortet und abgelehnt - mit seiner Meldung.
    case rejected(String)
    /// Es gibt keine (gueltige) Sitzung mehr.
    case missingSession
    /// Die Antwort liess sich nicht lesen.
    case invalidResponse
    /// Keine Zugangsdaten in der App (Build ohne `.env.production`).
    case notConfigured
}

/// Die Naht zwischen Kontoablauf und Netz.
///
/// Die App setzt hier supabase-swift ein (`SupabaseAccountBackend`), die Tests
/// einen nachgebauten Server. Alles, was Regeln hat - welcher Name, welche
/// Adresse, wann uebernommen wird -, liegt in `AccountFlow` und ist damit ohne
/// Netz pruefbar.
public protocol AccountBackend: Sendable {
    /// Die im Schluesselbund gespeicherte Sitzung, ohne Netz und ohne
    /// Erneuerung. Kann abgelaufen sein.
    func storedSession() async -> AccountSession?
    /// Eine gueltige Sitzung, notfalls erneuert (braucht dann Netz).
    func validSession() async throws -> AccountSession
    func signIn(email: String, password: String) async throws -> AccountSession
    /// `nil`, wenn der Server das Konto anlegt, aber (noch) keine Sitzung
    /// ausgibt - etwa bei eingeschalteter E-Mail-Bestaetigung.
    func signUp(email: String, password: String, metadataAlias: String) async throws -> AccountSession?
    func signOut() async throws
    /// Anmeldung mit dem Identitaetstoken von Apple oder Google
    /// (`signInWithIdToken`). Legt das Supabase-Konto bei Bedarf an.
    func signInWithIdToken(_ credential: SocialCredential) async throws -> AccountSession
    /// Verbindet die Identitaet mit dem angemeldeten Konto
    /// (`linkIdentityWithIdToken`) - die `auth.users.id` bleibt.
    func linkIdentity(_ credential: SocialCredential) async throws -> AccountSession
    /// Aufruf einer Postgres-Funktion mit der Sitzung des Nutzers.
    func rpc(_ function: String, params: [String: RawJSON]) async throws -> RawJSON
    /// Erneuert die Sitzung jetzt, auch wenn sie noch gilt - damit Name und
    /// Adresse im Schluesselbund den Stand des Servers tragen (Umbenennen).
    func refreshSession() async throws -> AccountSession
    /// Aufruf einer Edge-Funktion mit der Sitzung des Nutzers (POST, JSON).
    ///
    /// Anders als `rpc` wirft das nur, wenn keine Antwort kam: Auch eine
    /// Absage (4xx/5xx) kommt mit Status und Inhalt zurueck. Die
    /// Edge-Funktionen melden ihre Gruende im Inhalt (`code`, `retryable`),
    /// und erst der Core entscheidet nach der Allowlist, was endgueltig ist.
    func invokeFunction(_ name: String, body: [String: RawJSON]) async throws -> FunctionResponse
    /// Liest Zeilen einer Tabelle mit der Sitzung des Nutzers - die
    /// Zugriffsregeln des Servers beschraenken sie auf die eigenen. Liefert
    /// die JSON-Liste, wie PostgREST sie schickt.
    func select(_ query: RowQuery) async throws -> RawJSON
}

/// Eine Tabellenabfrage ohne SDK-Typen: Spalten, Gleichheits- und
/// Groesser-Filter, Sortierung. Mehr braucht die App nicht (Bonusrechte).
public struct RowQuery: Sendable, Equatable {
    public let table: String
    public let columns: String
    public let equals: [String: String]
    public let greaterThan: [String: Int]
    public let orderAscending: String?

    public init(table: String, columns: String, equals: [String: String] = [:],
                greaterThan: [String: Int] = [:], orderAscending: String? = nil)
    {
        self.table = table
        self.columns = columns
        self.equals = equals
        self.greaterThan = greaterThan
        self.orderAscending = orderAscending
    }
}

/// Antwort einer Edge-Funktion: HTTP-Status und der gelesene JSON-Inhalt
/// (`nil`, wenn er leer oder kein JSON war).
public struct FunctionResponse: Sendable, Equatable {
    public let status: Int
    public let body: RawJSON?

    public init(status: Int, body: RawJSON?) {
        self.status = status
        self.body = body
    }

    /// Wie `response.ok` im Browser.
    public var isSuccess: Bool { (200..<300).contains(status) }
}

extension AccountBackend {
    /// Nachgebaute Server ohne eigene Erneuerung liefern die gueltige Sitzung.
    public func refreshSession() async throws -> AccountSession {
        try await validSession()
    }

    /// Nachgebaute Server ohne Edge-Funktionen (aeltere Testfakes): Der
    /// Aufruf kommt nie an - das ist wiederholbar, nie "abgelehnt".
    public func invokeFunction(_ name: String, body: [String: RawJSON]) async throws -> FunctionResponse {
        throw BackendFailure.notConfigured
    }

    /// Nachgebaute Server ohne Apple/Google: Die Anmeldung kommt nie an.
    public func signInWithIdToken(_ credential: SocialCredential) async throws -> AccountSession {
        throw BackendFailure.notConfigured
    }

    public func linkIdentity(_ credential: SocialCredential) async throws -> AccountSession {
        throw BackendFailure.notConfigured
    }

    /// Wie oben: Ohne Tabellenzugang kommt die Abfrage nie an.
    public func select(_ query: RowQuery) async throws -> RawJSON {
        throw BackendFailure.notConfigured
    }
}

/// Wartet hoechstens `ms` auf `operation` - TS `withTimeout`.
///
/// Ohne Grenze haengt die Oberflaeche bei schlechtem Empfang beliebig lange.
/// Ein Fehler der Operation selbst wird unveraendert weitergereicht.
public func withDeadline<T: Sendable>(
    ms: Double, _ operation: @escaping @Sendable () async throws -> T
) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask { try await operation() }
        group.addTask {
            try await Task.sleep(nanoseconds: UInt64(Swift.max(0, ms) * 1_000_000))
            throw BackendFailure.timeout
        }
        defer { group.cancelAll() }
        guard let first = try await group.next() else { throw BackendFailure.timeout }
        return first
    }
}
