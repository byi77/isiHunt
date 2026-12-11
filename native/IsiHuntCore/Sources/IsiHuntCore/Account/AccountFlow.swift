import Foundation

/// Warum eine Kontohandlung nicht durchging - mit dem Satz fuer den Nutzer.
public struct AccountFailure: Error, Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        /// Eingabe passt nicht zu den Regeln; es wurde nichts gesendet.
        case validation
        /// Fehlversuchsbremse; es wurde nichts gesendet.
        case throttled
        /// Kein Netz - vor oder waehrend des Aufrufs.
        case offline
        /// Server erreicht, Anmeldung abgelehnt.
        case rejected
        /// Server zu langsam oder Antwort unbrauchbar.
        case server
        /// Sitzung fehlt oder ist abgelaufen.
        case session
    }

    public let kind: Kind
    public let message: String

    public init(_ kind: Kind, _ message: String) {
        self.kind = kind
        self.message = message
    }
}

/// Ergebnis einer erfolgreichen Anmeldung oder Registrierung.
public struct SignedIn: Sendable, Equatable {
    public let session: AccountSession
    /// Der Spielstand nach der Uebernahme vom Server.
    public let save: SaveData
}

/// Ergebnis des Profilabgleichs beim Start.
public enum ProfilePull: Sendable, Equatable {
    /// Das Konto hat (noch) keinen Profilstand - im Web passiert dann nichts.
    case noProfile
    /// Der lokale Stand bleibt; der Server ist nicht weiter.
    case keptLocal
    /// Uebernommen. `visibleChange` sagt, ob die Anzeige sich aendert.
    case adopted(save: SaveData, resetDetected: Bool, visibleChange: Bool)
}

/// Der Kontoablauf der App - Port von `AuthSystem.ts` plus den Kontoschritten
/// aus `AccountScene.ts` (`signIn`, `signUp`, `syncProfile`),
/// `BootScene.ts` (Start-Gate), `MenuScene.ts` (`checkCloudSave`) und
/// `ProfileScene.ts` (`signOutAccount`).
///
/// ## Was Phase 4a bewusst NICHT tut
///
/// Das Web schreibt waehrend dieser Schritte zusaetzlich zum Server:
/// `update_profile_identity` nach jeder Anmeldung, `claim_cloud_profile` fuer
/// alte anonyme Staende, `ProgressSyncSystem.flush()` (Outbox), die
/// Kosmetik-Outbox und `claim_daily_login_bonus`. Phase 4a liest nur und
/// schreibt allein, was die Registrierung braucht
/// (`initialize_profile_progress`). Die Stellen fuer Phase 4b sind unten mit
/// "PHASE 4b" markiert.
public final class AccountFlow: @unchecked Sendable {
    private let backend: AccountBackend
    private let saveSystem: SaveSystem
    private let backendURL: String
    private let timeoutMs: Double
    private let nowMs: @Sendable () -> Double
    private let lock = NSLock()
    private var throttle = AuthThrottle()

    public init(
        backend: AccountBackend, saveSystem: SaveSystem, backendURL: String,
        timeoutMs: Double = AccountConfig.backendTimeoutMs,
        nowMs: @escaping @Sendable () -> Double = { Date().timeIntervalSince1970 * 1_000 }
    ) {
        self.backend = backend
        self.saveSystem = saveSystem
        self.backendURL = backendURL
        self.timeoutMs = timeoutMs
        self.nowMs = nowMs
    }

    // MARK: Fehler uebersetzen

    /// Ein Funkloch ist kein "abgelehnt" (CLAUDE.md "Wiederkehrende Fallen").
    public static func failure(for error: Error) -> AccountFailure {
        switch error as? BackendFailure {
        case .unreachable?: AccountFailure(.offline, AccountText.unreachable)
        case .timeout?: AccountFailure(.server, AccountText.serverTimeout)
        case .rejected(let message)?: AccountFailure(.rejected, AccountText.friendly(message))
        case .missingSession?: AccountFailure(.session, AccountText.sessionLost)
        case .notConfigured?: AccountFailure(.server, AccountText.notConfigured)
        case .invalidResponse?, nil: AccountFailure(.server, AccountText.invalidResponse)
        }
    }

    private func call<T: Sendable>(_ operation: @escaping @Sendable () async throws -> T) async throws -> T {
        try await withDeadline(ms: timeoutMs, operation)
    }

    private func throttleMessage(_ alias: String) -> String? {
        lock.withLock { throttle.message(alias: alias, nowMs: nowMs()) }
    }

    private func recordFailure(_ alias: String) {
        lock.withLock { throttle.recordFailure(alias: alias, nowMs: nowMs()) }
    }

    private func clearFailures(_ alias: String) {
        lock.withLock { throttle.clear(alias: alias) }
    }

    // MARK: Start-Gate (BootScene.ts)

    /// Die Sitzung, mit der gespielt werden darf - oder `nil` fuer die Anmeldung.
    ///
    /// Eine noch gueltige Sitzung aus dem Schluesselbund reicht, auch offline:
    /// Wer angemeldet war, spielt im Funkloch weiter. Eine abgelaufene muss
    /// erst erneuert werden, und das braucht Netz. Klappt es nicht innerhalb
    /// der Startfrist, geht es zur Anmeldung - die Produktentscheidung vom
    /// 2026-09-19 (ADR-0026): kein Offline-Kulanzpfad an der Sperre vorbei.
    public func startupSession(online: Bool) async -> AccountSession? {
        guard let stored = await backend.storedSession() else { return nil }
        if stored.expiresAt * 1_000 > nowMs() { return stored }
        let waitMs = online ? AccountConfig.startupSessionTimeoutOnlineMs : AccountConfig.startupSessionTimeoutOfflineMs
        let backend = self.backend
        return try? await withDeadline(ms: waitMs) { try await backend.validSession() }
    }

    // MARK: Anmelden (AccountScene.signIn + AuthSystem.signIn)

    public func signIn(alias rawAlias: String, pin: String, online: Bool) async -> Result<SignedIn, AccountFailure> {
        // Wie `ensureAccountOnline`: ohne Netz gar nicht erst versuchen.
        guard online else { return .failure(AccountFailure(.offline, AccountText.firstProfileOffline)) }
        let alias = AccountRules.normalizeAlias(rawAlias)
        guard AccountRules.isValidAlias(alias), !pin.isEmpty else {
            return .failure(AccountFailure(.validation, AccountText.signInMissing))
        }
        if let message = throttleMessage(alias) { return .failure(AccountFailure(.throttled, message)) }

        let email = AccountRules.authEmail(alias: alias, backendURL: backendURL)
        let backend = self.backend
        let session: AccountSession
        do {
            // Bestehende Profile duerfen ihr altes Passwort weiter verwenden;
            // deshalb wird die PIN hier nicht auf sechs Ziffern geprueft.
            session = try await call { try await backend.signIn(email: email, password: pin) }
        } catch let error as BackendFailure {
            switch error {
            case .rejected, .missingSession:
                recordFailure(alias)
                // Das Web zeigt hier bewusst keinen Servertext: "Name falsch"
                // und "PIN falsch" sollen nicht unterscheidbar sein.
                return .failure(AccountFailure(.rejected, AccountText.signInFailed))
            case .unreachable:
                return .failure(AccountFailure(.offline, AccountText.signInOffline))
            default:
                return .failure(Self.failure(for: error))
            }
        } catch {
            return .failure(Self.failure(for: error))
        }
        clearFailures(alias)
        return await loadProfileAfterLogin(session: session, alias: alias)
    }

    // MARK: Registrieren (AccountScene.signUp + AuthSystem.signUp)

    public func signUp(alias rawAlias: String, pin: String, confirmation: String,
                       online: Bool) async -> Result<SignedIn, AccountFailure>
    {
        guard online else { return .failure(AccountFailure(.offline, AccountText.firstProfileOffline)) }
        let alias = AccountRules.normalizeAlias(rawAlias)
        guard AccountRules.isValidNewAlias(alias), AccountRules.isValidPin(pin), pin == confirmation else {
            return .failure(AccountFailure(.validation, AccountText.signUpInvalid))
        }
        if let message = throttleMessage(alias) { return .failure(AccountFailure(.throttled, message)) }

        let email = AccountRules.authEmail(alias: alias, backendURL: backendURL)
        let backend = self.backend
        let created: AccountSession?
        do {
            created = try await call {
                try await backend.signUp(email: email, password: pin, metadataAlias: alias)
            }
        } catch BackendFailure.rejected(let message) {
            recordFailure(alias)
            let readable = AccountText.readableAuthError(message, fallback: AccountText.signUpFallback)
            return .failure(AccountFailure(.rejected, AccountText.friendly(readable)))
        } catch {
            return .failure(Self.failure(for: error))
        }
        clearFailures(alias)
        guard let created else {
            return .failure(AccountFailure(.rejected, AccountText.signUpWithoutSession))
        }
        return await loadProfileAfterLogin(session: created, alias: alias)
    }

    // MARK: Profil nach der Anmeldung (AccountScene.syncProfile)

    private func fetchProfile() async throws -> RemoteProfileProgress? {
        let backend = self.backend
        let raw = try await call { try await backend.rpc("get_profile_progress", params: [:]) }
        return ProfileSync.normalize(raw)
    }

    /// Profil lesen, bei Bedarf anlegen, lokal uebernehmen.
    ///
    /// Uebernommen wird immer - wie im Web beim Erststart. Vorher wird der
    /// lokale Profilstand geleert: Seit ADR-0026 gibt es keinen Fortschritt
    /// ohne Konto, im Web ist der lokale Stand vor einer Anmeldung deshalb
    /// immer leer (frisch installiert oder beim Abmelden geleert). Die App
    /// hatte bis Phase 3 aber lokale Spielstaende ohne Konto; ohne das Leeren
    /// wuerde `adoptRemote` deren Ladenkaeufe in das Konto mischen
    /// (`mergeShopOwnership` vereinigt Besitz) und Phase 4b laedt sie hoch.
    /// Ton, Haptik und Effektstufe bleiben (`clearLocalProfile`).
    private func loadProfileAfterLogin(session: AccountSession, alias: String) async -> Result<SignedIn, AccountFailure> {
        var remote: RemoteProfileProgress?
        do {
            remote = try await fetchProfile()
            // PHASE 4b: Das Web fuehrt hier alte anonyme Ranglisteneintraege
            // zusammen (`claim_cloud_profile`, nur mit lokaler `cloudId`).
            if remote == nil {
                // Neues Konto: Der Server legt den Stand an und nimmt aus
                // `p_data` allein den Namen - Fortschritt aus dem Geraet ist
                // keine vertrauenswuerdige Quelle (CloudSystem.ts).
                let backend = self.backend
                let raw = try await call {
                    try await backend.rpc("initialize_profile_progress", params: [
                        "p_data": .object(["playerName": .string(alias)]),
                        "p_total_xp": .number(0),
                    ])
                }
                remote = ProfileSync.normalize(raw)
            }
            // PHASE 4b: Das Web schreibt hier `update_profile_identity(alias)`.
            // Fuer ein neues Konto setzt `initialize_profile_progress` Name und
            // Alias bereits; fuer ein bestehendes waere es ein Schreibzugriff,
            // den 4a nicht macht.
        } catch {
            return .failure(Self.failure(for: error))
        }

        var adopted = saveSystem.load()
        if let remote {
            saveSystem.clearLocalProfile()
            adopted = saveSystem.adoptRemote(
                remote.data, cloudId: session.userId, resetDetected: false, cloudUpdatedAt: remote.updatedAt)
        }
        // PHASE 4b: `ProgressSyncSystem.flush()` - offene Laeufe hochladen.
        return .success(SignedIn(session: session, save: adopted))
    }

    // MARK: Abgleich beim Start (MenuScene.checkCloudSave)

    /// Der Server fuehrt: Ist er weiter oder zurueckgesetzt, wird uebernommen.
    /// Ein lokal weiterer Stand bleibt stehen - bis Phase 4b laedt ihn nichts
    /// hoch.
    public func pullProfile(session: AccountSession) async -> Result<ProfilePull, AccountFailure> {
        // PHASE 4b: Vorher `ProgressSyncSystem.flush()` und
        // `NetworkDuelSystem.flushPendingRoundResults()`, damit Offline-Laeufe
        // nicht von einem aelteren Server-Stand ueberdeckt werden.
        let remote: RemoteProfileProgress?
        do {
            remote = try await fetchProfile()
        } catch {
            return .failure(Self.failure(for: error))
        }
        guard let remote else { return .success(.noProfile) }

        let local = saveSystem.load()
        switch ProfileSync.startDecision(local: local, remote: remote.data) {
        case .keepLocal:
            return .success(.keptLocal)
        case .adopt(let resetDetected):
            // PHASE 4b: Bei einem Reset auch Outbox und Kosmetik-Outbox leeren.
            let cloudId = local.cloudId.flatMap { $0.isEmpty ? nil : $0 } ?? session.userId
            let adopted = saveSystem.adoptRemote(
                remote.data, cloudId: cloudId, resetDetected: resetDetected, cloudUpdatedAt: remote.updatedAt)
            let changed = ProfileSync.hasVisibleChange(
                before: .init(local), after: .init(adopted), resetDetected: resetDetected)
            return .success(.adopted(save: adopted, resetDetected: resetDetected, visibleChange: changed))
        }
        // PHASE 4b: danach Kosmetik-Outbox, Bestenliste und
        // `claim_daily_login_bonus` (schreibt Muenzen).
    }

    // MARK: Abmelden (ProfileScene.signOutAccount)

    /// Abmelden braucht Netz: Die Sitzung soll auch serverseitig enden.
    /// Danach wird der lokale Profilstand geleert - der naechste Login laedt
    /// ihn vom Server.
    public func signOut(online: Bool) async -> Result<Void, AccountFailure> {
        guard online else { return .failure(AccountFailure(.offline, AccountText.signOutOffline)) }
        // PHASE 4b: Vorher Outbox hochladen und bei offenen Daten ablehnen
        // ("Abmelden erst moeglich, wenn der Profilstand abgeglichen wurde.").
        let backend = self.backend
        var failure: AccountFailure?
        do {
            try await call { try await backend.signOut() }
        } catch {
            failure = Self.failure(for: error)
        }
        // supabase-swift entfernt die Sitzung lokal schon vor dem Netzaufruf.
        // Ist sie weg, ist das Geraet abgemeldet - dann muss der lokale Stand
        // folgen, auch wenn der Server nicht antwortete. Sonst wirkte das
        // Profil weiter wie angemeldet.
        if await backend.storedSession() == nil {
            saveSystem.clearLocalProfile()
            return .success(())
        }
        return .failure(failure ?? AccountFailure(.server, AccountText.invalidResponse))
    }
}
