import Foundation

/// Ergebnis einer Namensaenderung auf der Profilseite.
public enum RenameOutcome: Sendable, Equatable {
    /// Der Server hat umbenannt. Die Sitzung traegt Namen und Adresse, wie
    /// der Server sie jetzt fuehrt.
    case renamed(session: AccountSession, save: SaveData)
    /// Ohne Netz: lokal uebernommen und vorgemerkt; der naechste Abgleich
    /// prueft ihn (`SaveSystem.setOfflinePlayerName`).
    case savedOffline(SaveData)
    /// Testprofil mit Netz: nur lokal, wie im Web - das Testprofil schreibt
    /// nie auf den Server.
    case savedLocally(SaveData)
}

/// Was beim Abgleich aus einem offline vorgemerkten Namen wurde
/// (`MenuScene.synchronizePendingIdentity`).
public enum PendingNameOutcome: Sendable, Equatable {
    /// Es wartete kein Name.
    case none
    /// Der Server hat umbenannt.
    case confirmed(session: AccountSession)
    /// Der Server hat endgueltig abgelehnt (Allowlist). Lokal gilt wieder der
    /// Name vom Server.
    case rejected(name: String)
    /// Funkloch, Zeitueberschreitung oder unbekannte Meldung - bleibt
    /// vorgemerkt und wird beim naechsten Abgleich wiederholt.
    case deferred
}

/// Namensaenderung - Port von `ProfileScene.saveProfile` (angemeldeter Zweig)
/// und `MenuScene.synchronizePendingIdentity` mit denselben Aufrufen:
///
/// 1. `is_player_name_available(p_player_name, p_player_id)` - die eigene
///    Kennung zaehlt nicht als Belegung, der bisherige Name ist also frei.
/// 2. `update_profile_identity(p_name)` - schreibt Anzeigename, Login-Alias,
///    `auth.users.email` samt `user_metadata.alias`, den Profilstand und die
///    Bestenliste in **einer** Serverfunktion (Phase 2.9/2.34).
/// 3. Outbox hochladen, dann den Namen lokal uebernehmen.
///
/// Warum kein `auth.updateUser` wie bei einer gewoehnlichen E-Mail-Aenderung:
/// Den Wechsel der Login-Adresse erledigt `update_profile_identity` selbst in
/// derselben Transaktion. Ein zweiter Schritt im Client koennte nach dem
/// ersten scheitern und Anzeigename und Login auseinanderlaufen lassen - genau
/// der Fehler, den Phase 2.9 repariert hat ("Konto ausgesperrt"). Das Web ruft
/// deshalb nur die beiden RPCs; die App ebenso.
///
/// Schritt 1 ist streng genommen doppelt (Schritt 2 prueft selbst), aber das
/// Web fragt ihn vorher ab und zeigt bei "vergeben" einen eigenen Satz. Die
/// App behaelt Aufrufe und Reihenfolge bei, damit beide Clients denselben
/// Server sehen.
extension AccountFlow {
    /// Endgueltige Ablehnungen der beiden Funktionen - Wortlaut aus
    /// `phase_2_34_player_name_rules.sql`. Nur diese verwerfen einen offline
    /// vorgemerkten Namen; alles andere (Funkloch, Zeitueberschreitung,
    /// unbekannte Meldung) wird wiederholt (CLAUDE.md "Wiederkehrende
    /// Fallen", ARCHITECTURE 8.3). Ein faelschlich behaltener Name kostet
    /// einen Versuch, ein faelschlich verworfener die Wahl des Spielers.
    static let renameTakenRejections = ["Dieser Name ist bereits vergeben"]
    static let renameFormatRejections = ["Name: 3-16 Zeichen"]
    /// Ohne `auth.uid()` - keine Aussage ueber den Namen, also kein Verwerfen.
    static let renameSessionRejection = "Anmeldung erforderlich"

    /// Uebersetzt einen Fehler der Namensaenderung. Nur `kind == .rejected`
    /// ist eine endgueltige Absage des Servers.
    static func renameFailure(for error: Error) -> AccountFailure {
        switch error as? BackendFailure {
        case .unreachable?: return AccountFailure(.offline, AccountText.renameUnreachable)
        case .timeout?: return AccountFailure(.server, AccountText.renameTimeout)
        case .missingSession?: return AccountFailure(.session, AccountText.sessionLost)
        case .rejected(let message)?:
            if renameTakenRejections.contains(where: message.contains) {
                return AccountFailure(.rejected, AccountText.renameTaken)
            }
            if renameFormatRejections.contains(where: message.contains) {
                return AccountFailure(.rejected, AccountText.renameInvalid)
            }
            if message.contains(renameSessionRejection) {
                return AccountFailure(.session, AccountText.sessionLost)
            }
            // Unbekannt: die echte Meldung zeigen, damit ein Fehlerbericht
            // sie traegt - aber nicht als endgueltig werten.
            return AccountFailure(.server, message.isEmpty ? AccountText.invalidResponse : message)
        case .notConfigured?: return AccountFailure(.server, AccountText.notConfigured)
        case .invalidResponse?, nil: return AccountFailure(.server, AccountText.invalidResponse)
        }
    }

    // MARK: Profilseite (ProfileScene.saveProfile)

    /// - Parameter online: der Netzstatus des Geraets (`navigator.onLine`).
    ///   Ohne Netz wird gar nicht erst gesendet, sondern vorgemerkt - wie im
    ///   Web. Bricht die Verbindung erst waehrend des Aufrufs ab, bleibt der
    ///   alte Name stehen und der Spieler sieht den Grund.
    public func renamePlayer(session: AccountSession, name raw: String,
                             online: Bool) async -> Result<RenameOutcome, AccountFailure>
    {
        let sanitized = PlayerName.sanitize(raw)
        guard !sanitized.isEmpty else { return .failure(AccountFailure(.validation, AccountText.nameMissing)) }
        // Abweichung vom Web: Das Web schickt auch zu kurze Namen und zeigt
        // die Absage des Servers. Offline merkte es sie sogar vor - ein Name,
        // den der Server bei jedem Abgleich wieder ablehnt.
        guard let name = ProfileRules.renameTarget(sanitized) else {
            return .failure(AccountFailure(.validation, AccountText.renameInvalid))
        }

        guard online else { return .success(.savedOffline(saveSystem.setOfflinePlayerNameReturning(name))) }
        if saveSystem.isTestProfileActive() {
            saveSystem.setPlayerName(name)
            return .success(.savedLocally(saveSystem.load()))
        }

        switch await changeIdentity(session: session, name: name) {
        case .failure(let failure):
            // Erst nach bestaetigter Aenderung lokal uebernehmen: Bei einem
            // Konflikt bleibt der Name unveraendert (ProfileScene.ts).
            return .failure(failure)
        case .success:
            break
        }
        // Wie das Web: erst hochladen, dann den Namen lokal setzen. Eine
        // Antwort des Uploads uebernimmt den Serverstand, der den neuen Namen
        // schon traegt.
        await sync.flush()
        let save = adoptConfirmedName(name, account: session.userId)
        return .success(.renamed(session: await sessionAfterRename(session, name: name), save: save))
    }

    // MARK: Abgleich (MenuScene.synchronizePendingIdentity)

    /// Versucht einen offline vorgemerkten Namen. Laeuft vor dem Upload, wie
    /// im Web (`checkCloudSave`).
    func syncPendingName(session: AccountSession) async -> PendingNameOutcome {
        guard let pending = saveSystem.load().pendingPlayerName else { return .none }
        let name = PlayerName.sanitize(pending)
        guard !name.isEmpty else { return .none }
        // Ein Name, den der Server ohnehin ablehnt, muss nicht erst gesendet
        // werden (alte Staende vor der Laengenpruefung).
        guard ProfileRules.renameTarget(name) != nil else { return .rejected(name: name) }

        switch await changeIdentity(session: session, name: name) {
        case .success:
            adoptConfirmedName(name, account: session.userId)
            return .confirmed(session: await sessionAfterRename(session, name: name))
        case .failure(let failure):
            return failure.kind == .rejected ? .rejected(name: name) : .deferred
        }
    }

    /// Ein abgelehnter Vormerk raeumt das Feld erst, wenn der Name vom Server
    /// bekannt ist - sonst stuende lokal der abgelehnte Name ohne Vormerk und
    /// bliebe fuer immer stehen.
    func dropRejectedPendingName(remote: RemoteProfileProgress?) {
        let serverName = remote?.data["playerName"]?.stringValue.map(PlayerName.sanitize) ?? ""
        saveSystem.update { data in
            data.pendingPlayerName = nil
            if !serverName.isEmpty { data.playerName = serverName }
        }
    }

    // MARK: Gemeinsame Schritte

    /// Schritt 1 und 2 - ohne lokale Wirkung.
    private func changeIdentity(session: AccountSession, name: String) async -> Result<Void, AccountFailure> {
        let backend = self.backend
        do {
            let available = try await call {
                try await backend.rpc("is_player_name_available", params: [
                    "p_player_name": .string(name),
                    "p_player_id": .string(session.userId),
                ])
            }
            // Wie `result.value.data === true`: alles andere gilt als belegt.
            guard available == .bool(true) else {
                return .failure(AccountFailure(.rejected, AccountText.renameTaken))
            }
            _ = try await call {
                try await backend.rpc("update_profile_identity", params: ["p_name": .string(name)])
            }
            return .success(())
        } catch {
            return .failure(Self.renameFailure(for: error))
        }
    }

    /// Lokal uebernehmen, was der Server bestaetigt hat.
    @discardableResult
    private func adoptConfirmedName(_ name: String, account: String) -> SaveData {
        saveSystem.setPlayerName(name)
        // Abweichung vom Web: Ein wartender Bestwert traegt noch den alten
        // Namen. `submit_best_score` setzt `scores.player_name` auf den
        // eingereichten Namen - er holte den alten in die Bestenliste zurueck,
        // oder scheiterte ewig, sobald ein anderer den alten Namen nimmt.
        if var pending = outbox.pendingBestScore(account: account), pending.playerName != name {
            pending.playerName = name
            outbox.savePendingBestScore(account: account, pending)
        }
        return saveSystem.load()
    }

    /// Die Sitzung nach dem Umbenennen. Abweichung vom Web: Die App erneuert
    /// sie einmal, damit Name und Adresse im Schluesselbund dem Server folgen -
    /// sonst zeigte sie bis zur naechsten Erneuerung (bis zu einer Stunde,
    /// auch ueber einen Neustart) den alten Namen, und "Konto loeschen"
    /// verlangte ihn. Scheitert das, traegt die App den Stand selbst nach,
    /// den `update_profile_identity` geschrieben hat; die Sitzung bleibt
    /// davon unberuehrt gueltig.
    private func sessionAfterRename(_ session: AccountSession, name: String) async -> AccountSession {
        let expected = ProfileRules.renamedSession(session, name: name)
        let backend = self.backend
        if let refreshed = try? await call({ try await backend.refreshSession() }),
            refreshed.userId == session.userId, refreshed.alias == expected.alias
        {
            return refreshed
        }
        return expected
    }
}

extension SaveSystem {
    /// `setOfflinePlayerName` mit dem Stand danach.
    func setOfflinePlayerNameReturning(_ name: String) -> SaveData {
        setOfflinePlayerName(name)
        return load()
    }
}
