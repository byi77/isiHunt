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
        /// Es warten noch Laeufe oder Boni auf den Upload (Abmelden).
        case pendingUpload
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

/// Ergebnis eines vollen Abgleichs (`MenuScene.synchronizeData`).
public struct SyncReport: Sendable, Equatable {
    public let pull: ProfilePull
    /// Der Login-Bonus wurde gerade zum ersten Mal heute gebucht.
    public let loginBonusClaimed: Bool
    /// Es wartet noch etwas - ein spaeterer Versuch lohnt sich.
    public let needsRetry: Bool
    /// Was aus einem offline gewaehlten Namen wurde.
    public let pendingName: PendingNameOutcome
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
/// ## Fortschritt hochladen (Phase 4b)
///
/// Anmelden, Abgleich und Abmelden laden zuerst die Outbox hoch
/// (`ProgressSync`) und gleichen erst dann ab - wie das Web. Bewusst nicht
/// uebernommen: `claim_cloud_profile` (fuehrt anonyme Web-Staende aus der
/// Gastzeit zusammen; die App hatte nie welche, ADR-0026) und
/// `update_profile_identity` nach jeder Anmeldung: Das Web ruft es dort mit
/// dem eingetippten Alias, der beim Anmelden ohnehin der Kontoname ist. Die
/// Namensaenderung selbst (Phase 4c) steht in `AccountRename.swift`.
public final class AccountFlow: @unchecked Sendable {
    // Ohne `private`: Die Namensaenderung (`AccountRename.swift`) ist eine
    // Erweiterung in eigener Datei und braucht dieselben Teile.
    let backend: AccountBackend
    let saveSystem: SaveSystem
    /// Die Warteschlangen dieses Geraets, je Konto.
    public let outbox: ProgressOutbox
    /// Der Upload der Warteschlangen.
    public let sync: ProgressSync
    private let backendURL: String
    private let timeoutMs: Double
    private let deleteTimeoutMs: Double
    private let nowMs: @Sendable () -> Double
    private let lock = NSLock()
    private var throttle = AuthThrottle()

    /// - Parameters:
    ///   - outbox: ohne Angabe eine fluechtige - fuer Tests, die nur das Konto
    ///     pruefen. Die App reicht `ProgressOutbox.shared` herein.
    ///   - sync: ohne Angabe einer ueber dasselbe Backend und dieselbe Outbox.
    public init(
        backend: AccountBackend, saveSystem: SaveSystem, backendURL: String,
        outbox: ProgressOutbox? = nil, sync: ProgressSync? = nil,
        timeoutMs: Double = AccountConfig.backendTimeoutMs,
        deleteTimeoutMs: Double = AccountConfig.deleteAccountTimeoutMs,
        nowMs: @escaping @Sendable () -> Double = { Date().timeIntervalSince1970 * 1_000 }
    ) {
        self.backend = backend
        self.saveSystem = saveSystem
        self.backendURL = backendURL
        self.timeoutMs = timeoutMs
        self.deleteTimeoutMs = deleteTimeoutMs
        self.nowMs = nowMs
        let outbox = outbox ?? ProgressOutbox(storage: InMemorySaveStorage(), saveSystem: saveSystem)
        self.outbox = outbox
        self.sync = sync ?? ProgressSync(
            backend: backend, outbox: outbox, saveSystem: saveSystem, timeoutMs: timeoutMs, nowMs: nowMs)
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

    func call<T: Sendable>(_ operation: @escaping @Sendable () async throws -> T) async throws -> T {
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
        let session = await resolveStartupSession(online: online)
        // Die Outbox gehoert ab hier diesem Konto - wie `currentUserId()` im Web.
        outbox.activeAccountId = session?.userId
        return session
    }

    private func resolveStartupSession(online: Bool) async -> AccountSession? {
        guard let stored = await backend.storedSession() else { return nil }
        if stored.expiresAt * 1_000 > nowMs() { return stored }
        let waitMs = online ? AccountConfig.startupSessionTimeoutOnlineMs : AccountConfig.startupSessionTimeoutOfflineMs
        let backend = self.backend
        return try? await withDeadline(ms: waitMs) { try await backend.validSession() }
    }

    /// Die Sitzung ist serverseitig weg (Waechter im Menue): nichts mehr
    /// einreihen oder hochladen. Die Outbox selbst bleibt fuer die naechste
    /// Anmeldung desselben Kontos liegen.
    public func sessionLost() {
        outbox.activeAccountId = nil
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

    /// Erst hochladen, dann Profil lesen (bei Bedarf anlegen) und uebernehmen.
    ///
    /// Gehoert der lokale Stand einem anderen Konto oder keinem, wird er
    /// vorher geleert: Seit ADR-0026 gibt es keinen Fortschritt ohne Konto,
    /// und die App hatte bis Phase 3 lokale Staende ohne Konto - deren
    /// Ladenkaeufe wuerde `adoptRemote` sonst ins Konto mischen
    /// (`mergeShopOwnership` vereinigt Besitz). Ton, Haptik und Effektstufe
    /// bleiben (`clearLocalProfile`).
    ///
    /// Gehoert er demselben Konto (Sitzung abgelaufen, neu angemeldet), bleibt
    /// er stehen: Seine offenen Laeufe liegen in der Outbox dieses Kontos und
    /// gehen zuerst hoch. Danach fuehrt der Server - uebernommen wird immer,
    /// wie im Web beim Erststart.
    private func loadProfileAfterLogin(session: AccountSession, alias: String) async -> Result<SignedIn, AccountFailure> {
        switch await loadProfile(session: session, createWithName: alias) {
        case .success(.loaded(let signedIn)): .success(signedIn)
        // Mit Namen legt der Server immer an; ein leeres Ergebnis bleibt wie
        // bisher beim lokalen Stand.
        case .success(.missing): .success(SignedIn(session: session, save: saveSystem.load()))
        case .failure(let failure): .failure(failure)
        }
    }

    /// Ergebnis von `loadProfile`.
    enum ProfileLoad: Sendable, Equatable {
        case loaded(SignedIn)
        /// Kein Profil auf dem Server, und angelegt werden sollte keins.
        case missing
    }

    /// - Parameter name: `nil` legt kein Profil an (Apple/Google vor dem
    ///   Namensschritt) - der Name kommt dann vom Spieler, nicht vom Login.
    func loadProfile(session: AccountSession, createWithName name: String?) async -> Result<ProfileLoad, AccountFailure> {
        let previousAccount = outbox.activeAccountId
        let localBelongsToAccount = saveSystem.load().cloudId == session.userId
        outbox.activeAccountId = session.userId
        // Nur auf dem eigenen Stand: Die Antworten des Uploads werden in den
        // lokalen Spielstand uebernommen, und ein fremder bleibt bei einem
        // Lesefehler unten unangetastet stehen.
        if localBelongsToAccount { await sync.flush() }

        var remote: RemoteProfileProgress?
        do {
            remote = try await fetchProfile()
            if remote == nil, let name {
                // Neues Konto: Der Server legt den Stand an und nimmt aus
                // `p_data` allein den Namen - Fortschritt aus dem Geraet ist
                // keine vertrauenswuerdige Quelle (CloudSystem.ts).
                let backend = self.backend
                let raw = try await call {
                    try await backend.rpc("initialize_profile_progress", params: [
                        "p_data": .object(["playerName": .string(name)]),
                        "p_total_xp": .number(0),
                    ])
                }
                remote = ProfileSync.normalize(raw)
            }
        } catch {
            outbox.activeAccountId = previousAccount
            return .failure(Self.failure(for: error))
        }

        guard let remote else {
            if name == nil {
                // Ohne Profil gibt es nichts hochzuladen - und die Outbox eines
                // vorher angemeldeten Kontos gehoert nicht diesem.
                outbox.activeAccountId = nil
                return .success(.missing)
            }
            return .success(.loaded(SignedIn(session: session, save: saveSystem.load())))
        }
        if !localBelongsToAccount { saveSystem.clearLocalProfile() }
        let adopted = saveSystem.adoptRemote(
            remote.data, cloudId: session.userId, resetDetected: false, cloudUpdatedAt: remote.updatedAt)
        return .success(.loaded(SignedIn(session: session, save: adopted)))
    }

    // MARK: Abgleich beim Start (MenuScene.checkCloudSave)

    /// Erst die Outbox hochladen, dann den Server-Stand lesen. Ist er weiter
    /// oder zurueckgesetzt, wird uebernommen; sonst bleibt der lokale Stand,
    /// und sein Kosmetikstand wird zum Abgleich vorgemerkt (wie im Web).
    public func pullProfile(session: AccountSession) async -> Result<ProfilePull, AccountFailure> {
        await pullProfileReporting(session: session).map(\.pull)
    }

    /// `pullProfile` samt dem Ergebnis fuer einen offline gewaehlten Namen.
    private func pullProfileReporting(
        session: AccountSession
    ) async -> Result<(pull: ProfilePull, pendingName: PendingNameOutcome), AccountFailure> {
        // Wie `checkCloudSave`: der vorgemerkte Name zuerst, dann der Upload.
        let pendingName = await syncPendingName(session: session)
        await sync.flush()
        let remote: RemoteProfileProgress?
        do {
            remote = try await fetchProfile()
        } catch {
            return .failure(Self.failure(for: error))
        }
        if case .rejected = pendingName { dropRejectedPendingName(remote: remote) }
        guard let remote else { return .success((.noProfile, pendingName)) }

        let local = saveSystem.load()
        switch ProfileSync.startDecision(local: local, remote: remote.data) {
        case .keepLocal:
            // Auch alte lokale Kaeufe erreichen so den Server - ohne einen
            // Reset wieder aufzubauen (der laeuft durch den Zweig unten).
            outbox.queueCosmeticSync(local)
            return .success((.keptLocal, pendingName))
        case .adopt(let resetDetected):
            if resetDetected {
                // Die Outbox enthaelt Laeufe, die der Server gerade geloescht
                // hat - hochgeladen, baute sich der Fortschritt sofort wieder auf.
                outbox.clearAfterReset(account: session.userId)
                outbox.clearCosmetics(account: session.userId)
            }
            let cloudId = local.cloudId.flatMap { $0.isEmpty ? nil : $0 } ?? session.userId
            let adopted = saveSystem.adoptRemote(
                remote.data, cloudId: cloudId, resetDetected: resetDetected, cloudUpdatedAt: remote.updatedAt)
            let changed = ProfileSync.hasVisibleChange(
                before: .init(local), after: .init(adopted), resetDetected: resetDetected)
            return .success((.adopted(save: adopted, resetDetected: resetDetected, visibleChange: changed), pendingName))
        }
    }

    /// Der ganze Abgleich des Menues (`MenuScene.synchronizeData`): Outbox,
    /// Profil, dann Kosmetik, offener Bestwert und Login-Bonus.
    public func synchronize(session: AccountSession) async -> Result<SyncReport, AccountFailure> {
        let pull: ProfilePull
        let pendingName: PendingNameOutcome
        switch await pullProfileReporting(session: session) {
        case .failure(let failure): return .failure(failure)
        case .success(let value): (pull, pendingName) = value
        }
        let cosmeticsDone = await sync.flushCosmetics()
        await sync.flushPendingBestScore()
        let claimed = await sync.claimDailyLoginBonus()
        let stillPending = outbox.hasAnythingPending(account: session.userId)
        return .success(SyncReport(pull: pull, loginBonusClaimed: claimed,
                                   needsRetry: stillPending || !cosmeticsDone,
                                   pendingName: pendingName))
    }

    // MARK: Abmelden (ProfileScene.signOutAccount)

    /// Abmelden braucht Netz: Die Sitzung soll auch serverseitig enden.
    /// Danach wird der lokale Profilstand geleert - der naechste Login laedt
    /// ihn vom Server.
    public func signOut(online: Bool) async -> Result<Void, AccountFailure> {
        guard online else { return .failure(AccountFailure(.offline, AccountText.signOutOffline)) }
        // Erst hochladen: Was danach noch wartet, ginge mit dem lokalen Stand
        // verloren. Dann lieber angemeldet bleiben (ProfileScene.ts).
        await sync.flush()
        if let account = outbox.activeAccountId, outbox.hasPendingData(account: account) {
            return .failure(AccountFailure(.pendingUpload, SyncText.signOutPending))
        }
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
            outbox.activeAccountId = nil
            return .success(())
        }
        return .failure(failure ?? AccountFailure(.server, AccountText.invalidResponse))
    }

    // MARK: Konto loeschen (nur nativ, Apple 5.1.1(v), Phase 2.73)

    /// Loescht das Konto auf dem Server und danach alles, was auf diesem
    /// Geraet zu ihm gehoert: Spielstand, Outbox, Sitzung im Schluesselbund.
    ///
    /// Die Reihenfolge ist der Kern: **erst der Server, dann das Geraet.**
    /// Scheitert der Aufruf - Funkloch, Zeitueberschreitung, Ablehnung -,
    /// bleibt lokal alles stehen. Sonst waeren offene Laeufe weg, waehrend das
    /// Konto weiterlebt. Ging nur die Antwort verloren, ist ein zweiter
    /// Versuch gefahrlos: `delete_own_account` ist wiederholbar.
    ///
    /// Bewusst kein Upload vorher (anders als beim Abmelden): Was noch wartet,
    /// wuerde gleich mitgeloescht.
    public func deleteAccount(session: AccountSession, confirmation: String,
                              online: Bool) async -> Result<Void, AccountFailure>
    {
        await deleteAccount(session: session, confirmation: confirmation, online: online,
                            appleAuthorizationCode: nil).map { _ in () }
    }

    /// Der Name, den die Loeschung verlangt - derselbe, den die App zeigt.
    public func confirmationName(session: AccountSession) -> String? {
        AccountRules.displayName(profileName: saveSystem.load().playerName, session: session)
    }

    /// - Parameter appleAuthorizationCode: frisch vom Apple-Blatt geholt, wenn
    ///   das Konto mit Apple verbunden ist. Dann loescht die Edge-Funktion
    ///   `delete-account` und widerruft danach das Apple-Token (TN3194); der
    ///   Schluessel dafuer darf nie in die App. Ohne Code wie bisher direkt
    ///   `delete_own_account`.
    public func deleteAccount(session: AccountSession, confirmation: String, online: Bool,
                              appleAuthorizationCode: String?) async -> Result<AccountDeletion, AccountFailure>
    {
        guard AccountRules.deletionConfirmed(confirmation, alias: confirmationName(session: session)) else {
            return .failure(AccountFailure(.validation, AccountText.deleteNameMismatch))
        }
        guard online else { return .failure(AccountFailure(.offline, AccountText.deleteOffline)) }

        let backend = self.backend
        let deletion: AccountDeletion
        if let code = appleAuthorizationCode {
            let response: FunctionResponse
            do {
                response = try await withDeadline(ms: deleteTimeoutMs) {
                    try await backend.invokeFunction(SocialLoginConfig.deleteFunction,
                                                     body: ["appleAuthorizationCode": .string(code)])
                }
            } catch {
                return .failure(Self.deletionFailure(for: error))
            }
            switch Self.deletionAnswer(response) {
            case .failure(let failure): return .failure(failure)
            case .success(let value): deletion = value
            }
        } else {
            let answer: RawJSON
            do {
                answer = try await withDeadline(ms: deleteTimeoutMs) {
                    try await backend.rpc("delete_own_account", params: [:])
                }
            } catch {
                return .failure(Self.deletionFailure(for: error))
            }
            // Nur ein ausdrueckliches `true` gilt als geloescht - eine leere oder
            // fremde Antwort darf keine lokalen Daten kosten.
            guard answer == .bool(true) else {
                return .failure(AccountFailure(.server, AccountText.invalidResponse))
            }
            deletion = AccountDeletion(appleRevoked: nil)
        }

        outbox.activeAccountId = nil
        outbox.clearAccount(session.userId)
        saveSystem.clearLocalProfile()
        // supabase-swift entfernt die Sitzung lokal vor dem Netzaufruf und
        // uebergeht 401/403/404 - die Antwort fuer ein geloeschtes Konto. Ein
        // Netzfehler hier aendert nichts mehr: Das Konto ist schon weg.
        _ = try? await call { try await backend.signOut() }
        return .success(deletion)
    }

    /// Antwort von `delete-account` nach Allowlist (ADR-0047): Nur ein
    /// ausdrueckliches `ok: true` gilt als geloescht. Unbekanntes laesst lokal
    /// alles stehen - ein zweiter Versuch ist gefahrlos, weil
    /// `delete_own_account` wiederholbar ist.
    static func deletionAnswer(_ response: FunctionResponse) -> Result<AccountDeletion, AccountFailure> {
        let ok = response.body?["ok"]
        if response.isSuccess, ok == .bool(true) {
            return .success(AccountDeletion(appleRevoked: response.body?["revoked"] == .bool(true)))
        }
        switch response.body?["code"]?.stringValue {
        case "admin_blocked": return .failure(AccountFailure(.rejected, AccountText.deleteAdminBlocked))
        case "unauthorized": return .failure(AccountFailure(.session, AccountText.sessionLost))
        default:
            // Auch eine Absage mit unbekanntem Code: Ob die Datenbank schon
            // geloescht hat, sagt sie nicht sicher.
            return .failure(AccountFailure(.server, AccountText.deleteTimeout))
        }
    }

    /// Wie `failure(for:)`, aber mit Saetzen, die sagen, ob geloescht wurde.
    static func deletionFailure(for error: Error) -> AccountFailure {
        switch error as? BackendFailure {
        case .unreachable?: AccountFailure(.offline, AccountText.deleteUnreachable)
        case .timeout?: AccountFailure(.server, AccountText.deleteTimeout)
        case .rejected(let message)? where message.contains("Admin-Konten"):
            AccountFailure(.rejected, AccountText.deleteAdminBlocked)
        default: failure(for: error)
        }
    }
}
