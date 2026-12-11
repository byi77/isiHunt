import Foundation

/// Laedt die Outbox zum Server hoch - Port von `ProgressSyncSystem.flush()`
/// samt der Upload-Teile aus `CloudSystem.ts` (Kosmetik, Bestwert,
/// Login-Bonus, Talente, Bot-Match).
///
/// Der Server fuehrt: Nach jeder bestaetigten Buchung wird seine Antwort
/// uebernommen (`adoptProfileProgress`). Der lokale Stand ist bis dahin nur
/// die vorlaeufige Anzeige.
///
/// Ein Aktor, weil mehrere Ausloeser (Rundenende, Netz zurueck, Vordergrund,
/// Menue) gleichzeitig hochladen wollen. Wie im Web teilen sie sich einen
/// laufenden Durchgang (`flush()` gibt dessen Ergebnis an alle), damit kein
/// Lauf zweimal gleichzeitig unterwegs ist.
public actor ProgressSync {
    /// Ob nach diesem Durchgang noch etwas wartet, das einen spaeteren
    /// Versuch lohnt - der Aufrufer plant dann `SYNC_RETRY_DELAYS_MS`.
    public enum Outcome: Sendable, Equatable {
        case settled
        case retryLater
    }

    private let backend: AccountBackend
    private let outbox: ProgressOutbox
    private let saveSystem: SaveSystem
    private let timeoutMs: Double
    private let nowMs: @Sendable () -> Double
    private let dailyKeyWithinWindow: @Sendable (String) -> Bool
    private let pause: @Sendable (Double) async -> Void
    private var running: Task<Outcome, Never>?
    /// Ob der letzte Upload am Netz scheiterte (Funkloch, Zeitueberschreitung)
    /// - die Anzeige sagt dann "offline" statt nur "wartet".
    public private(set) var lastFailureWasNetwork = false
    /// TS `console.warn` / Debug-Protokoll.
    private var warn: @Sendable (String) -> Void = { _ in }

    public init(
        backend: AccountBackend, outbox: ProgressOutbox, saveSystem: SaveSystem,
        timeoutMs: Double = AccountConfig.backendTimeoutMs,
        nowMs: @escaping @Sendable () -> Double = { Date().timeIntervalSince1970 * 1_000 },
        dailyKeyWithinWindow: @escaping @Sendable (String) -> Bool = {
            ChallengeSystem.isDailyKeyWithinClientWindow($0)
        },
        pause: @escaping @Sendable (Double) async -> Void = { ms in
            try? await Task.sleep(nanoseconds: UInt64(Swift.max(0, ms) * 1_000_000))
        }
    ) {
        self.backend = backend
        self.outbox = outbox
        self.saveSystem = saveSystem
        self.timeoutMs = timeoutMs
        self.nowMs = nowMs
        self.dailyKeyWithinWindow = dailyKeyWithinWindow
        self.pause = pause
    }

    public func setWarningHandler(_ handler: @escaping @Sendable (String) -> Void) {
        warn = handler
    }

    // MARK: Hilfen

    private func call(_ request: SyncPayloads.Call) async throws -> RawJSON {
        let backend = self.backend
        do {
            let raw = try await withDeadline(ms: timeoutMs) {
                try await backend.rpc(request.function, params: request.params)
            }
            lastFailureWasNetwork = false
            return raw
        } catch {
            switch error as? BackendFailure {
            case .unreachable?, .timeout?: lastFailureWasNetwork = true
            default: lastFailureWasNetwork = false
            }
            throw error
        }
    }

    /// TS: `AuthSystem.currentUserId() !== accountId` nach jedem `await`. Ein
    /// Kontowechsel waehrend eines Aufrufs darf weder Laeufe des alten Kontos
    /// an das neue senden noch dessen Stand uebernehmen.
    private func isCurrent(_ account: String) -> Bool {
        outbox.activeAccountId == account
    }

    private func canUpload(_ account: String) -> Bool {
        isCurrent(account) && !saveSystem.isTestProfileActive()
    }

    @discardableResult
    private func adopt(_ raw: RawJSON) -> SaveData? {
        guard let profile = ProfileSync.normalize(raw) else { return nil }
        return saveSystem.adoptProfileProgress(profile.data)
    }

    private func clearPendingDaily() {
        saveSystem.update { data in
            data.pendingDailyKey = nil
            data.pendingDailyEventId = nil
            data.pendingDailyCoins = 0
            data.pendingDailyScore = 0
        }
    }

    // MARK: Outbox (`ProgressSyncSystem.flush`)

    /// Laeufe, dann Bot-Siege, dann der Tagesbonus. Ein laufender Durchgang
    /// wird geteilt, nicht verdoppelt.
    @discardableResult
    public func flush() async -> Outcome {
        if let running { return await running.value }
        let task = Task { await self.flushPending() }
        running = task
        let outcome = await task.value
        running = nil
        return outcome
    }

    private func flushPending() async -> Outcome {
        guard let account = outbox.activeAccountId, !saveSystem.isTestProfileActive() else { return .settled }

        let pending = outbox.pendingEvents(account: account)
        // Erledigt heisst: angenommen ODER dauerhaft abgelehnt. Nur ein
        // voruebergehender Fehler haelt die Schlange an.
        var settled = Set<String>()
        var rejected: [ProgressEvent] = []
        var blocked = false

        for event in pending {
            guard canUpload(account) else {
                blocked = true
                break
            }
            do {
                let raw = try await call(SyncPayloads.submit(event))
                guard isCurrent(account) else {
                    blocked = true
                    break
                }
                settled.insert(event.eventId)
                adopt(raw)
            } catch {
                guard isCurrent(account) else {
                    blocked = true
                    break
                }
                // Ein Netzfehler betrifft alle folgenden Laeufe genauso. Eine
                // bekannte fachliche Ablehnung wiederholt sich dagegen bei
                // jedem Versuch - vorn liegen gelassen, kaeme kein spaeterer
                // Lauf mehr durch. Sie wandert in die Quarantaene.
                guard SyncRejections.matches(error, SyncRejections.progressEvent) else {
                    blocked = true
                    break
                }
                warn("[ProgressSync] Ereignis dauerhaft abgelehnt: \(SyncRejections.serverMessage(error) ?? "")")
                settled.insert(event.eventId)
                rejected.append(event)
            }
        }

        outbox.quarantine(account: account, events: rejected)
        let remaining = outbox.removeSettled(account: account, eventIds: settled)

        if blocked { return remaining.isEmpty ? .settled : .retryLater }

        // Waehrend der Schleife angehaengte Laeufe gehen sofort hinterher.
        if !remaining.isEmpty, !settled.isEmpty {
            let before = remaining.count
            let nested = await flushPending()
            if outbox.pendingEvents(account: account).count < before { return nested }
        }
        // Der Tagesbonus darf erst kommen, wenn alle Laeufe angekommen sind -
        // sonst stiege das Level, obwohl die Spielzeit noch fehlt.
        if !remaining.isEmpty { return .retryLater }

        let botVictoriesDone = await flushBotVictories(account: account)
        guard isCurrent(account) else { return .settled }
        // Nur ein offener Rest haelt den Tagesbonus zurueck; Quarantaene nicht.
        if !botVictoriesDone, !outbox.botVictories(account: account).isEmpty { return .retryLater }

        return await claimPendingDaily(account: account)
    }

    /// TS `flushBotVictories`. `true`, wenn nichts mehr wartet, wofuer sich
    /// ein Retry lohnt.
    private func flushBotVictories(account: String) async -> Bool {
        var quarantined: [String] = []
        var booked = false

        // Eine Schlange, die nach sehr vielen Anlaeufen nichts loswird, gibt
        // auf - sonst sperrte sie ueber `hasPendingData` fuer immer das
        // Abmelden. Die IDs wandern in die Quarantaene, nicht ins Nichts.
        if outbox.botVictoryAttempts(account: account) >= SyncConfig.botVictoryMaxFailedAttempts {
            let abandoned = outbox.botVictories(account: account)
            if !abandoned.isEmpty {
                warn("[ProgressSync] \(abandoned.count) Bot-Sieg(e) nach \(SyncConfig.botVictoryMaxFailedAttempts) erfolglosen Anlaeufen aufgegeben.")
                outbox.quarantineBotVictories(account: account, abandoned)
                outbox.setBotVictories(account: account, [])
            }
            outbox.setBotVictoryAttempts(account: account, 0)
            return true
        }

        for matchId in outbox.botVictories(account: account) {
            guard isCurrent(account) else { return false }
            do {
                let raw = try await call(SyncPayloads.claimBotVictory(matchId: matchId))
                guard isCurrent(account) else { return false }
                booked = true
                outbox.setBotVictories(account: account, outbox.botVictories(account: account).filter { $0 != matchId })
                adopt(raw)
            } catch {
                guard isCurrent(account) else { return false }
                if SyncRejections.matches(error, SyncRejections.botVictory) {
                    warn("[ProgressSync] Bot-Sieg dauerhaft abgelehnt: \(SyncRejections.serverMessage(error) ?? "")")
                    quarantined.append(matchId)
                    outbox.setBotVictories(
                        account: account, outbox.botVictories(account: account).filter { $0 != matchId })
                    continue
                }
                // Der Server erkennt einen erneuten Aufruf ueber dieselbe ID.
                outbox.quarantineBotVictories(account: account, quarantined)
                // Nur ein Durchgang ganz ohne Buchung zaehlt als Fehlversuch.
                outbox.setBotVictoryAttempts(
                    account: account, booked ? 0 : outbox.botVictoryAttempts(account: account) + 1)
                return false
            }
        }
        outbox.quarantineBotVictories(account: account, quarantined)
        outbox.setBotVictoryAttempts(account: account, 0)
        return true
    }

    /// Der Tagesbonus aus `pendingDaily*` - zuletzt, wenn alles andere da ist.
    private func claimPendingDaily(account: String) async -> Outcome {
        let local = saveSystem.load()
        guard let key = local.pendingDailyKey, !key.isEmpty,
            let eventId = local.pendingDailyEventId, !eventId.isEmpty, local.pendingDailyCoins > 0
        else { return .settled }

        // Ein Tag ausserhalb des Serverfensters wird dort dauerhaft abgelehnt.
        // Der Lauf selbst ist laengst gezaehlt, nur der Bonus verfaellt.
        guard dailyKeyWithinWindow(key) else {
            clearPendingDaily()
            return .settled
        }

        do {
            let raw = try await call(SyncPayloads.claimDailyBonus(dailyKey: key, eventId: eventId))
            guard isCurrent(account) else { return .settled }
            // Ohne Nutzdaten ist nicht entscheidbar, ob gebucht wurde; der
            // Claim ist serverseitig idempotent, also spaeter erneut.
            guard adopt(raw) != nil else { return .retryLater }
            clearPendingDaily()
            return .settled
        } catch {
            guard isCurrent(account) else { return .settled }
            if SyncRejections.matches(error, SyncRejections.progressEvent) {
                warn("[ProgressSync] Tagesbonus dauerhaft abgelehnt: \(SyncRejections.serverMessage(error) ?? "")")
                clearPendingDaily()
                return .settled
            }
            return .retryLater
        }
    }

    // MARK: Kosmetik (`CloudSystem.flushPendingCosmetics`)

    /// Uebertraegt Besitz und Auswahl. Bei einem Fehler bleibt der Stand
    /// liegen; der Server vereinigt Besitzlisten und bucht neue Kaeufe zum
    /// Katalogpreis.
    @discardableResult
    public func flushCosmetics() async -> Bool {
        guard let account = outbox.activeAccountId, let pending = outbox.pendingCosmetics(account: account)
        else { return true }
        do {
            let raw = try await call(SyncPayloads.cosmetics(pending))
            guard isCurrent(account), adopt(raw) != nil else { return false }
            outbox.clearCosmetics(account: account, ifUnchanged: pending)
            return true
        } catch {
            return false
        }
    }

    // MARK: Bestwert (`CloudSystem.submitScoreSafely`)

    /// Meldet einen Solo-Bestwert. Wie im Web erst nach dem Laufereignis: Der
    /// Server verlangt fuer jeden Eintrag einen bestaetigten Lauf als Beleg.
    @discardableResult
    public func submitBestScore(_ score: PendingBestScore) async -> Bool {
        guard let account = outbox.activeAccountId else { return false }
        var pending = score
        pending.belegVersuche = nil
        pending.recordedAt = SyncPayloads.recordTimestamp(pending.recordedAt, nowMs: nowMs())
        let accessToken = saveSystem.load().cloudId == pending.playerId
            ? saveSystem.ensureCloudAccessToken() : saveSystem.getCloudAccessToken()
        guard let request = SyncPayloads.bestScore(pending, accessToken: accessToken, nowMs: nowMs()) else {
            outbox.savePendingBestScore(account: account, pending)
            return false
        }
        do {
            _ = try await call(request)
            let existing = outbox.pendingBestScore(account: account)
            if existing == nil || (existing!.playerId == pending.playerId && existing!.score <= pending.score) {
                outbox.clearPendingBestScore(account: account)
            }
            return true
        } catch {
            let message = SyncRejections.serverMessage(error) ?? ""
            if SyncRejections.matches(error, SyncRejections.bestScore) {
                // Kaeme identisch zurueck und verdraengte jeden spaeteren,
                // niedrigeren Bestwert aus der Warteschlange.
                outbox.clearPendingBestScore(account: account)
            } else if message.contains(SyncRejections.bestScoreMissingEvidence) {
                let attempts = (outbox.pendingBestScore(account: account)?.belegVersuche ?? 0) + 1
                if attempts >= SyncConfig.bestScoreMaxEvidenceAttempts {
                    warn("[ProgressSync] Bestwert aufgegeben: \(attempts) Versuche ohne Laufbeleg")
                    outbox.clearPendingBestScore(account: account)
                } else {
                    pending.belegVersuche = attempts
                    outbox.savePendingBestScore(account: account, pending)
                }
            } else {
                outbox.savePendingBestScore(account: account, pending)
            }
            return false
        }
    }

    /// TS `flushPendingLeaderboardScore`.
    public func flushPendingBestScore() async {
        guard let account = outbox.activeAccountId, let pending = outbox.pendingBestScore(account: account)
        else { return }
        let ok = await submitBestScore(pending)
        guard isCurrent(account) else { return }
        if ok { outbox.clearPendingBestScore(account: account) }
    }

    // MARK: Login-Bonus (`MenuScene.claimDailyLoginBonus`)

    /// `true`, wenn heute zum ersten Mal abgeholt wurde - dann zeigt die App
    /// den Bonus. Der Server erlaubt ihn einmal je UTC-Tag.
    public func claimDailyLoginBonus() async -> Bool {
        guard let account = outbox.activeAccountId else { return false }
        guard let raw = try? await call(SyncPayloads.claimDailyLoginBonus()), isCurrent(account) else { return false }
        // TS: `typeof raw !== 'object'` ist ein Fehler; ein Array ist dort
        // aber ein Objekt und liefert schlicht kein `claimed`.
        let fields: [String: RawJSON]
        switch raw {
        case .object(let object): fields = object
        case .array: fields = [:]
        default: return false
        }
        // MenuScene: ohne Profilstand weder uebernehmen noch anzeigen.
        guard let profile = ProfileSync.normalize(fields["profile"]) else { return false }
        saveSystem.adoptProfileProgress(profile.data)
        return fields["claimed"] == .bool(true)
    }

    // MARK: Talente (`TalentScene.purchase` / `reset`)

    /// Erst offene Laeufe hochladen, dann auf genau dem Stand kaufen, den der
    /// Server verwendet - sonst zeigte die App mehr Punkte als der Server.
    public func purchaseTalent(_ id: TalentId) async -> Result<SaveData, AccountFailure> {
        _ = await flush()
        do {
            guard let current = ProfileSync.normalize(try await call(SyncPayloads.fetchProfile())) else {
                return .failure(AccountFailure(.server, SyncText.profileMissing))
            }
            saveSystem.adoptProfileProgress(current.data)
            guard let bought = adopt(try await call(SyncPayloads.purchaseTalent(id))) else {
                return .failure(AccountFailure(.server, SyncText.profileMissing))
            }
            return .success(bought)
        } catch {
            return .failure(AccountFlow.failure(for: error))
        }
    }

    /// Kostenlos; der Server erstattet die Punkte. Wie im Web ohne vorherigen
    /// Upload - am Talentstand aendert ein offener Lauf nichts.
    public func resetTalents() async -> Result<SaveData, AccountFailure> {
        do {
            guard let reset = adopt(try await call(SyncPayloads.resetTalents())) else {
                return .failure(AccountFailure(.server, SyncText.profileMissing))
            }
            return .success(reset)
        } catch {
            return .failure(AccountFlow.failure(for: error))
        }
    }

    // MARK: Bot-Duell (`CloudSystem.startBotMatch`)

    /// Die Match-ID, an die der Server die Siegpraemie bindet. Ein Fehlversuch
    /// wird kurz wiederholt: Ohne ID gaebe es keine nachlieferbare Praemie.
    /// Der Server gibt innerhalb seiner Sperrfrist denselben offenen Datensatz
    /// zurueck - ein Retry erzeugt keine Karteileiche.
    public func startBotMatch() async -> String? {
        guard outbox.activeAccountId != nil else { return nil }
        let delays = SyncConfig.botMatchStartRetryDelaysMs
        for attempt in 0...delays.count {
            if attempt > 0 { await pause(delays[attempt - 1]) }
            do {
                if case .string(let id) = try await call(SyncPayloads.startBotMatch()) { return id }
            } catch {
                if SyncRejections.serverMessage(error)?.contains(SyncRejections.signInRequired) == true { return nil }
            }
        }
        return nil
    }
}

/// Texte des Uploads, wo das Web eigene Saetze hat.
public enum SyncText {
    /// `TalentScene.ts`, wenn die Antwort keinen Profilstand traegt.
    public static let profileMissing = "Profilstand nicht erhalten."
    /// `ProfileScene.signOutAccount`.
    public static let signOutSaving = "Ausstehende \u{00C4}nderungen werden gesichert ..."
    public static let signOutPending = "Abmelden erst m\u{00F6}glich, wenn der Profilstand abgeglichen wurde."
    /// `resultContent.ts` - Bot-Praemie ohne Server-Match.
    public static let botRewardLocalOnly = "Nur auf diesem Ger\u{00E4}t - nicht im Konto gesichert."

    public static func pendingChanges(_ count: Int) -> String {
        "\(count) ausstehende \u{00C4}nderung\(count == 1 ? "" : "en")."
    }
}

/// Sichtbarer Zustand des Abgleichs - Port von `SyncStatusSystem.ts`.
public enum DataSyncStatus: String, Sendable, Equatable {
    case upToDate = "up-to-date"
    case syncing
    case offline
    case pending
    case localOnly = "local-only"

    /// TS `dataSyncStatusLabel` - die Profilzeile des Webs.
    public func label(outboxSaveFailed: Bool = false, localSaveFailed: Bool = false) -> String {
        if outboxSaveFailed { return "LAUF NOCH NICHT GESICHERT - SEITE OFFEN LASSEN" }
        if localSaveFailed { return "SPIELSTAND: LOKAL NICHT GESICHERT" }
        switch self {
        case .upToDate: return "DATENSYNC: DATEN SIND AKTUELL"
        case .syncing: return "DATENSYNC: WIRD ABGEGLICHEN"
        case .offline: return "DATENSYNC: NOCH NICHT AKTUELL (OFFLINE)"
        case .localOnly: return "DATENSYNC: NUR LOKAL GESPEICHERT"
        case .pending: return "DATENSYNC: NOCH NICHT AKTUELL"
        }
    }

    /// Kurzfassung fuer den kleinen Hinweis im Menue (nur nativ).
    public var shortLabel: String {
        switch self {
        case .upToDate: return "Fortschritt gesichert"
        case .syncing: return "Wird hochgeladen"
        case .offline: return "Offline \u{00B7} wird nachgereicht"
        case .localOnly: return "Nur auf diesem Ger\u{00E4}t"
        case .pending: return "Wartet auf Upload"
        }
    }
}
