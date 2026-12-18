import Foundation

/// Anmelden, Namensschritt und Verbinden mit Apple und Google
/// (SOCIAL_LOGIN_PLAN.md Schritt 2).
///
/// Derselbe Profilpfad wie Name+PIN (`loadProfile`) - mit einem Unterschied:
/// Fehlt das Profil, legt die App es **nicht** selbst an. Der Name kommt vom
/// Spieler (Namensschritt), nicht aus Apple oder Google.
extension AccountFlow {
    // MARK: Fehler

    /// Was der Spieler nach einem Anbieterblatt sieht. `nil` bei Abbruch:
    /// Wer das Blatt schliesst, hat nichts falsch gemacht.
    public static func failure(for failure: SocialAuthFailure, provider: SocialProvider) -> AccountFailure? {
        switch failure {
        case .canceled: nil
        case .notConfigured: AccountFailure(.server, SocialLoginText.notConfigured(provider))
        case .failed(let detail): AccountFailure(.rejected, SocialLoginText.failed(provider, detail: detail))
        }
    }

    /// Meldungen von GoTrue beim Verbinden, die endgueltig sind. Alles andere
    /// geht wie ueberall nach `failure(for:)` - ein Funkloch bleibt ein Funkloch.
    static let linkTakenRejections = ["already linked", "identity_already_exists"]
    static let linkDisabledRejections = ["manual linking", "manual_linking_disabled"]

    /// Ablehnungen beim Anlegen des Profils (Phase 2.34 und der eindeutige
    /// `alias_normalized`, `phase_2_6_auth.sql`).
    static let nameTakenRejections = ["Spielername bereits vergeben", "alias_normalized", "duplicate key"]
    static let nameInvalidRejections = ["Ungueltiger Spielername"]

    private static func socialFailure(for error: Error, provider: SocialProvider) -> AccountFailure {
        switch error as? BackendFailure {
        case .unreachable?: AccountFailure(.offline, SocialLoginText.offline)
        case .rejected(let message)?: AccountFailure(.rejected, SocialLoginText.failed(provider, detail: message))
        case .notConfigured?: AccountFailure(.server, SocialLoginText.notConfigured(provider))
        default: failure(for: error)
        }
    }

    // MARK: Anmelden

    public func signIn(with credential: SocialCredential, online: Bool) async -> Result<SocialSignInOutcome, AccountFailure> {
        guard online else { return .failure(AccountFailure(.offline, SocialLoginText.offline)) }
        let backend = self.backend
        let session: AccountSession
        do {
            session = try await call { try await backend.signInWithIdToken(credential) }
        } catch {
            return .failure(Self.socialFailure(for: error, provider: credential.provider))
        }
        switch await loadProfile(session: session, createWithName: nil) {
        case .success(.loaded(let signedIn)): return .success(.signedIn(signedIn))
        case .success(.missing): return .success(.needsPlayerName(session))
        case .failure(let failure): return .failure(failure)
        }
    }

    // MARK: Namensschritt

    /// Legt das Profil mit dem gewaehlten Namen an. Erst danach ist der
    /// Spieler angemeldet.
    ///
    /// Die Verfuegbarkeit wird vorher gefragt wie beim Umbenennen
    /// (`is_player_name_available`): "vergeben" bekommt so einen eigenen
    /// Satz, und `initialize_profile_progress` prueft ohnehin noch einmal.
    public func choosePlayerName(session: AccountSession, name raw: String,
                                 online: Bool) async -> Result<SignedIn, AccountFailure>
    {
        let sanitized = PlayerName.sanitize(raw)
        guard !sanitized.isEmpty else { return .failure(AccountFailure(.validation, AccountText.nameMissing)) }
        guard let name = ProfileRules.renameTarget(sanitized) else {
            return .failure(AccountFailure(.validation, AccountText.renameInvalid))
        }
        guard online else { return .failure(AccountFailure(.offline, SocialLoginText.nameOffline)) }

        let backend = self.backend
        do {
            let available = try await call {
                try await backend.rpc("is_player_name_available", params: [
                    "p_player_name": .string(name),
                    "p_player_id": .string(session.userId),
                ])
            }
            guard available == .bool(true) else {
                return .failure(AccountFailure(.rejected, AccountText.renameTaken))
            }
        } catch {
            return .failure(Self.failure(for: error))
        }
        switch await loadProfile(session: session, createWithName: name) {
        case .success(.loaded(let signedIn)): return .success(signedIn)
        case .success(.missing): return .failure(AccountFailure(.server, AccountText.invalidResponse))
        case .failure(let failure): return .failure(Self.nameStepFailure(failure))
        }
    }

    /// Die bekannten Absagen beim Anlegen; Unbekanntes bleibt wie es ist.
    static func nameStepFailure(_ failure: AccountFailure) -> AccountFailure {
        guard failure.kind == .rejected else { return failure }
        if nameTakenRejections.contains(where: failure.message.contains) || failure.message == AccountText.nameTaken {
            return AccountFailure(.rejected, AccountText.renameTaken)
        }
        if nameInvalidRejections.contains(where: failure.message.contains) {
            return AccountFailure(.rejected, AccountText.renameInvalid)
        }
        return failure
    }

    /// Namensschritt abgebrochen (E9): zurueck zur Anmeldung. Die Sitzung
    /// endet, damit der naechste Start nicht ohne Profil im Namensschritt
    /// landet, ohne dass der Spieler das wollte. Lokal liegt nichts, was
    /// diesem Konto gehoert - ein Funkloch beim Abmelden aendert daran nichts.
    ///
    /// Vorher loescht der Server den Nutzer ohne Profil (Phase 2.80): Sonst
    /// belegte er die Apple- bzw. Google-Identitaet, und das spaetere
    /// Verbinden mit einem bestehenden Konto scheiterte an
    /// "identity_already_exists". Der Server loescht nur, wenn wirklich kein
    /// Profil und kein Name+PIN-Zugang daran haengt. Scheitert der Aufruf,
    /// raeumt der taegliche Lauf auf dem Server spaeter auf.
    public func abandonPlayerName() async {
        outbox.activeAccountId = nil
        let backend = self.backend
        _ = try? await call { try await backend.rpc(SocialLoginConfig.abandonFunction, params: [:]) }
        _ = try? await call { try await backend.signOut() }
    }

    // MARK: Start

    /// Start-Gate mit Namensschritt. Name+PIN-Konten und Konten, deren Profil
    /// schon auf diesem Geraet liegt, gehen wie bisher direkt ins Spiel - auch
    /// offline. Nur eine Apple/Google-Sitzung ohne geladenes Profil fragt den
    /// Server, ob es eins gibt; ohne Antwort geht es zur Anmeldung (ADR-0026:
    /// kein Spiel ohne Profil).
    public func resolveStartup(online: Bool) async -> StartupResolution {
        guard let session = await startupSession(online: online) else { return .signedOut(nil) }
        if session.isPinAccount || saveSystem.load().cloudId == session.userId { return .signedIn(session) }
        guard online else {
            outbox.activeAccountId = nil
            return .signedOut(AccountFailure(.offline, SocialLoginText.offline))
        }
        switch await loadProfile(session: session, createWithName: nil) {
        case .success(.loaded(let signedIn)): return .signedIn(signedIn.session)
        case .success(.missing): return .needsPlayerName(session)
        case .failure(let failure):
            outbox.activeAccountId = nil
            return .signedOut(failure)
        }
    }

    // MARK: Verbinden (Optionen -> Konto)

    /// Verbindet Apple oder Google mit dem angemeldeten Konto. Die Kennung
    /// bleibt - Fortschritt, Codes und `is_admin` bleiben also auch.
    public func link(_ credential: SocialCredential, session: AccountSession,
                     online: Bool) async -> Result<AccountSession, AccountFailure>
    {
        guard online else { return .failure(AccountFailure(.offline, SocialLoginText.linkOffline)) }
        let backend = self.backend
        let linked: AccountSession
        do {
            linked = try await call { try await backend.linkIdentity(credential) }
        } catch BackendFailure.rejected(let message) {
            let normalized = message.lowercased()
            if Self.linkTakenRejections.contains(where: normalized.contains) {
                return .failure(AccountFailure(.rejected, SocialLoginText.linkTaken(credential.provider)))
            }
            if Self.linkDisabledRejections.contains(where: normalized.contains) {
                return .failure(AccountFailure(.rejected, SocialLoginText.linkDisabled))
            }
            return .failure(AccountFailure(.rejected, SocialLoginText.failed(credential.provider, detail: message)))
        } catch {
            return .failure(Self.socialFailure(for: error, provider: credential.provider))
        }
        // Eine fremde Kennung hiesse: Supabase hat nicht verbunden, sondern
        // angemeldet. Dann nicht als Erfolg melden.
        guard linked.userId == session.userId else {
            return .failure(AccountFailure(.server, AccountText.invalidResponse))
        }
        // Die Antwort traegt die Anbieter je nach Server noch vom alten Stand;
        // eine Erneuerung liest den Nutzer frisch.
        if let refreshed = try? await call({ try await backend.refreshSession() }),
            refreshed.userId == session.userId, refreshed.isLinked(to: credential.provider)
        {
            return .success(refreshed)
        }
        if linked.isLinked(to: credential.provider) { return .success(linked) }
        // Leere Anbieterliste heisst "Name+PIN" - die muss erhalten bleiben.
        let known = linked.providers.isEmpty ? [SocialLoginConfig.pinProviderName] : linked.providers
        return .success(AccountSession(
            userId: linked.userId, metadataAlias: linked.metadataAlias, email: linked.email,
            expiresAt: linked.expiresAt, providers: known + [credential.provider.supabaseName],
            appleUserId: linked.appleUserId))
    }
}
