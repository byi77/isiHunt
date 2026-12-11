import Foundation
import IsiHuntCore
import SwiftUI

/// Wo die App mit dem Konto steht.
enum AccountPhase: Equatable {
    /// Start: gespeicherte Sitzung wird geprueft (BootScene.ts).
    case starting
    /// Keine gueltige Sitzung - Konto-Bildschirm statt Menue (ADR-0026).
    case signedOut
    case signedIn(AccountSession)
}

enum AccountMode: Equatable {
    case signIn, signUp
}

/// Zeile unter dem Formular: Hinweis, Ladezustand oder Fehler.
struct AccountStatus: Hashable {
    enum Tone: Hashable {
        case hint, working, warning
    }

    let text: String
    let tone: Tone
}

/// Konto, Start-Gate, Profilabgleich und Upload fuer die Oberflaeche.
///
/// Die Regeln stehen in `AccountFlow` und `ProgressSync` (Core, getestet);
/// hier bleibt nur, was die Oberflaeche braucht: Zustand fuer SwiftUI,
/// Netzstatus, Drossel und Wiederholung (`MenuScene.synchronizeData`,
/// `ProgressSyncSystem.scheduleRetry`).
@MainActor
final class AccountModel: ObservableObject {
    @Published private(set) var phase = AccountPhase.starting
    @Published var mode = AccountMode.signUp
    @Published private(set) var busy = false
    @Published private(set) var status: AccountStatus?
    @Published private(set) var signOutError: String?
    /// "Ausstehende Aenderungen werden gesichert ..." waehrend des Abmeldens.
    @Published private(set) var signOutNote: String?
    /// Warum die Kontoloeschung nicht durchging - im Dialog angezeigt.
    @Published private(set) var deleteError: String?
    /// Zustand des Uploads - TS `SyncStatusSystem`.
    @Published private(set) var syncStatus = DataSyncStatus.upToDate
    /// Wie viele Laeufe noch auf den Server warten (ProfileScene.ts).
    @Published private(set) var pendingRuns = 0
    /// Ein Lauf steht nur im Arbeitsspeicher (Speicher voll).
    @Published private(set) var outboxSaveFailed = false
    /// Gerade zum ersten Mal heute gebuchter Login-Bonus - das Menue zeigt
    /// ihn einmal an und setzt ihn zurueck.
    @Published var loginBonusClaimed = false

    /// Wird nach jeder Uebernahme vom Server gerufen - das Menue zeigt dann
    /// den neuen Stand.
    var onSaveChanged: (() -> Void)?
    /// Nach Abmelden oder Loeschen ist das Geraet wieder ohne Profil. Was
    /// ausserhalb des Spielstands liegt (Endlos-Rekord), raeumt der Besitzer
    /// dabei mit ab - sonst saehe das naechste Konto den Rekord des vorigen.
    var onLocalProfileCleared: (() -> Void)?

    private let flow: AccountFlow?
    private let backend: AccountBackend?
    private let network = NetworkMonitor()
    private var lastPullAt: Double = 0
    private var pullBusy = false
    private var retryAttempt = 0
    private var retryTask: Task<Void, Never>?
    private var uploadBusy = false
    /// Der letzte Profilabgleich kam nicht durch - der Stand auf dem Geraet
    /// ist dann "noch nicht aktuell", auch wenn nichts hochzuladen ist.
    private var pullFailure: AccountFailure.Kind?
    private var uploadAgain = false
    private var uploadRetryAttempt = 0
    private var uploadRetryTask: Task<Void, Never>?
    private let outbox = ProgressOutbox.shared
    #if DEBUG
    private let demo = AccountDemo.current
    /// Die Vorfuehrung sendet ihre Eingabe nur einmal ab - nicht nach jedem
    /// Abmelden erneut.
    private var demoSubmitted = false
    #endif

    init() {
        let backend: AccountBackend?
        #if DEBUG
        if let demo = AccountDemo.current {
            backend = DebugAccountBackend(demo: demo)
        } else {
            backend = SupabaseAccountBackend(url: BackendEnvironment.url, publishableKey: BackendEnvironment.publishableKey)
        }
        #else
        backend = SupabaseAccountBackend(url: BackendEnvironment.url, publishableKey: BackendEnvironment.publishableKey)
        #endif
        self.backend = backend
        flow = backend.map {
            AccountFlow(backend: $0, saveSystem: .shared, backendURL: BackendEnvironment.url, outbox: .shared)
        }
        network.onReconnect = { [weak self] in
            self?.pullIfDue(force: true)
            self?.refreshSyncStatus()
        }
        outbox.onChange = { [weak self] in
            Task { @MainActor in self?.refreshSyncStatus() }
        }
        #if DEBUG
        if let flow {
            Task { await flow.sync.setWarningHandler { print($0) } }
        }
        #endif
    }

    /// Die Upload-Seite fuer Talente, Bestwert und Bot-Match - `nil` ohne
    /// eingerichteten Server.
    var sync: ProgressSync? { flow?.sync }

    var isSignedIn: Bool {
        if case .signedIn = phase { return true }
        return false
    }

    var signedInAlias: String? {
        if case .signedIn(let session) = phase { return session.alias }
        return nil
    }

    private static func nowMs() -> Double { Date().timeIntervalSince1970 * 1_000 }

    // MARK: Start (BootScene.ts)

    func start() async {
        guard phase == .starting else { return }
        guard let flow else {
            // Wie im Web ohne Zugangsdaten: Niemand ist angemeldet, also
            // bleibt nur der Konto-Bildschirm - mit dem Grund.
            phase = .signedOut
            status = AccountStatus(text: AccountText.notConfigured, tone: .warning)
            return
        }
        if let session = await flow.startupSession(online: network.online) {
            phase = .signedIn(session)
            refreshSyncStatus()
            pullIfDue(force: false)
        } else {
            showSignedOut()
        }
    }

    private func showSignedOut() {
        phase = .signedOut
        busy = false
        status = nil
        #if DEBUG
        if let demo {
            mode = demo.startsInSignUp ? .signUp : .signIn
            if let input = demo.autoSubmit, !demoSubmitted {
                demoSubmitted = true
                Task {
                    if mode == .signUp {
                        await signUp(alias: input.alias, pin: input.pin, confirmation: input.pin)
                    } else {
                        await signIn(alias: input.alias, pin: input.pin)
                    }
                }
            }
        }
        #endif
    }

    /// Hinweis unter dem Formular, solange nichts anderes zu sagen ist.
    var hint: AccountStatus {
        status ?? AccountStatus(text: mode == .signUp ? AccountText.signUpHint : AccountText.signInHint, tone: .hint)
    }

    func switchMode(_ next: AccountMode) {
        guard !busy, mode != next else { return }
        mode = next
        status = nil
    }

    // MARK: Anmelden und Registrieren (AccountScene.ts)

    func signIn(alias: String, pin: String) async {
        guard !busy, let flow else { return }
        busy = true
        status = AccountStatus(text: AccountText.signInChecking, tone: .working)
        finish(await flow.signIn(alias: alias, pin: pin, online: network.online))
    }

    func signUp(alias: String, pin: String, confirmation: String) async {
        guard !busy, let flow else { return }
        busy = true
        status = AccountStatus(text: AccountText.signUpCreating, tone: .working)
        finish(await flow.signUp(alias: alias, pin: pin, confirmation: confirmation, online: network.online))
    }

    private func finish(_ result: Result<SignedIn, AccountFailure>) {
        busy = false
        switch result {
        case .success(let signedIn):
            status = nil
            phase = .signedIn(signedIn.session)
            // Gerade frisch vom Server gelesen - ein zweiter Abruf beim
            // Betreten des Menues braechte nichts Neues.
            lastPullAt = Self.nowMs()
            onSaveChanged?()
            refreshSyncStatus()
        case .failure(let failure):
            status = AccountStatus(text: failure.message, tone: .warning)
        }
    }

    // MARK: Abgleich (MenuScene.synchronizeData / checkCloudSave)

    /// Erst hochladen, dann Profil lesen, wenn die Drossel es erlaubt.
    /// `force` fuer ausdrueckliche Anlaesse (Netz zurueck, Wiederholung,
    /// "Profil abgleichen").
    func pullIfDue(force: Bool) {
        guard case .signedIn(let session) = phase, let flow else { return }
        let decision = SyncGate.decide(.init(
            busy: pullBusy, cloudAvailable: true, testProfile: SaveSystem.shared.isTestProfileActive(),
            online: network.online, force: force, lastStartedAt: lastPullAt, now: Self.nowMs()))
        guard decision == .run else {
            refreshSyncStatus()
            return
        }
        lastPullAt = Self.nowMs()
        pullBusy = true
        refreshSyncStatus()
        Task {
            let result = await flow.synchronize(session: session)
            pullBusy = false
            switch result {
            case .success(let report):
                // Der Server hat geantwortet; was dabei liegen blieb, holt
                // der Upload-Retry nach.
                pullFailure = nil
                cancelRetry()
                onSaveChanged?()
                if report.loginBonusClaimed { loginBonusClaimed = true }
                if report.needsRetry { scheduleUploadRetry() } else { cancelUploadRetry() }
            case .failure(let failure):
                // Eine verlorene Sitzung beendet keinen laufenden Run; der
                // Waechter in `menuReturned` fuehrt beim naechsten Menue zur
                // Anmeldung. Alles andere ist voruebergehend.
                if failure.kind != .session { scheduleRetry() }
                pullFailure = failure.kind
                // Die Outbox ist vor dem Lesen gelaufen und hat womoeglich
                // schon Server-Stand uebernommen.
                onSaveChanged?()
            }
            refreshSyncStatus()
        }
    }

    /// Wie `scheduleProfileRetry`: Ein Timeout direkt nach dem Start darf ein
    /// serverseitig gesetztes Level nicht bis zum naechsten Start verstecken.
    private func scheduleRetry() {
        guard retryTask == nil else { return }
        let delays = AccountConfig.syncRetryDelaysMs
        let delay = delays[min(retryAttempt, delays.count - 1)]
        retryAttempt += 1
        retryTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000))
            guard !Task.isCancelled, let self else { return }
            self.retryTask = nil
            self.pullIfDue(force: true)
        }
    }

    private func cancelRetry() {
        retryTask?.cancel()
        retryTask = nil
        retryAttempt = 0
    }

    // MARK: Upload (ProgressSyncSystem.flush)

    /// Nach Rundenende, Bot-Sieg oder Ladenkauf: Outbox hochladen. Ein
    /// laufender Upload wird nicht verdoppelt, aber einmal nachgeholt - der
    /// neue Lauf soll nicht bis zum naechsten Ausloeser warten.
    func requestUpload() {
        guard isSignedIn, let flow else {
            refreshSyncStatus()
            return
        }
        if uploadBusy {
            uploadAgain = true
            return
        }
        uploadBusy = true
        refreshSyncStatus()
        Task {
            var outcome = await flow.sync.flush()
            while uploadAgain {
                uploadAgain = false
                outcome = await flow.sync.flush()
            }
            // Das Web schickt die Kosmetik erst beim naechsten Menue-Abgleich;
            // hier gleich mit, damit die Anzeige nicht bis dahin "wartet"
            // zeigt. Der Server fuehrt Besitz zusammen - ein frueher Aufruf
            // aendert am Ergebnis nichts.
            if !(await flow.sync.flushCosmetics()) { outcome = .retryLater }
            uploadBusy = false
            onSaveChanged?()
            if outcome == .retryLater { scheduleUploadRetry() } else { cancelUploadRetry() }
            refreshSyncStatus()
        }
    }

    /// ResultScene.ts: Nach einem Solo-Lauf erst die Outbox, dann der
    /// Bestwert - der Server verlangt fuer jeden Eintrag einen bestaetigten
    /// Lauf als Beleg. Gemeldet wird jeder Solo-Lauf; der Server behaelt den
    /// besten.
    func submitBestScore(after stats: RunStats) {
        guard case .signedIn(let session) = phase, let flow, !SaveSystem.shared.isTestProfileActive() else { return }
        Task {
            await flow.sync.flush()
            let save = SaveSystem.shared.load()
            guard !PlayerName.sanitize(save.playerName).isEmpty else { return }
            let pending = PendingBestScore(
                playerId: session.userId, playerName: save.playerName, worldId: stats.worldId, level: save.level,
                score: stats.score, bestCombo: stats.bestCombo, durationMs: stats.durationMs ?? 0,
                collected: stats.collected,
                recordedAt: stats.completedAt ?? JSDate.isoString(ms: Self.nowMs()) ?? "")
            await flow.sync.submitBestScore(pending)
            refreshSyncStatus()
        }
    }

    /// DuelSelectScene.ts `startBotChallenge`: Die Match-ID, an die der Server
    /// die Siegpraemie bindet. `nil` ohne Konto oder ohne Antwort - dann
    /// bleibt eine Praemie nur auf dem Geraet.
    func startBotMatch() async -> String? {
        guard isSignedIn, !SaveSystem.shared.isTestProfileActive(), let flow else { return nil }
        return await flow.sync.startBotMatch()
    }

    /// Wie `ProgressSyncSystem.scheduleRetry`: 5 s, 15 s, dann jede Minute.
    private func scheduleUploadRetry() {
        guard uploadRetryTask == nil else { return }
        let delays = AccountConfig.syncRetryDelaysMs
        let delay = delays[min(uploadRetryAttempt, delays.count - 1)]
        uploadRetryAttempt += 1
        uploadRetryTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000))
            guard !Task.isCancelled, let self else { return }
            self.uploadRetryTask = nil
            self.requestUpload()
        }
    }

    private func cancelUploadRetry() {
        uploadRetryTask?.cancel()
        uploadRetryTask = nil
        uploadRetryAttempt = 0
    }

    /// TS `SyncStatusSystem`: aktuell, wird abgeglichen, offline, wartet oder
    /// (Testprofil) nur lokal.
    func refreshSyncStatus() {
        guard case .signedIn(let session) = phase else { return }
        let account = session.userId
        pendingRuns = outbox.pendingCount(account: account)
        outboxSaveFailed = outbox.hasVolatileData
        Task {
            let networkFailure = await flow?.sync.lastFailureWasNetwork ?? false
            let next: DataSyncStatus
            if SaveSystem.shared.isTestProfileActive() {
                next = .localOnly
            } else if uploadBusy || pullBusy {
                next = .syncing
            } else if !outbox.hasAnythingPending(account: account), pullFailure == nil {
                next = .upToDate
            } else if !network.online || networkFailure || pullFailure == .offline {
                next = .offline
            } else {
                next = .pending
            }
            if syncStatus != next { syncStatus = next }
        }
    }

    /// Rueckkehr ins Menue: zweiter Waechter wie in `MenuScene.create` - eine
    /// serverseitig beendete Sitzung fuehrt zur Anmeldung - und gedrosselter
    /// Abgleich.
    func menuReturned() {
        guard case .signedIn = phase, let backend else { return }
        Task {
            if await backend.storedSession() == nil {
                flow?.sessionLost()
                showSignedOut()
                return
            }
            pullIfDue(force: false)
        }
    }

    // MARK: Abmelden (ProfileScene.signOutAccount)

    func signOut() async {
        guard !busy, let flow else { return }
        busy = true
        signOutError = nil
        signOutNote = SyncText.signOutSaving
        let result = await flow.signOut(online: network.online)
        busy = false
        signOutNote = nil
        switch result {
        case .success:
            cancelRetry()
            cancelUploadRetry()
            pullFailure = nil
            lastPullAt = 0
            // Wie im Web nach dem Abmelden: Erststart-Bildschirm.
            mode = .signUp
            showSignedOut()
            onLocalProfileCleared?()
            onSaveChanged?()
        case .failure(let failure):
            signOutError = failure.message
            onSaveChanged?()
            refreshSyncStatus()
        }
    }

    // MARK: Konto loeschen (Apple 5.1.1(v), `delete_own_account`)

    /// `true`, wenn das Konto geloescht ist - dann steht der Konto-Bildschirm.
    /// Bei `false` bleibt der Dialog offen und zeigt `deleteError`.
    @discardableResult
    func deleteAccount(confirmation: String) async -> Bool {
        guard !busy, let flow, case .signedIn(let session) = phase else { return false }
        busy = true
        deleteError = nil
        // Kein Wiederholversuch darf waehrenddessen hochladen: Was der Server
        // gleich loescht, soll nicht noch gebucht werden.
        cancelRetry()
        cancelUploadRetry()
        let result = await flow.deleteAccount(session: session, confirmation: confirmation, online: network.online)
        busy = false
        switch result {
        case .success:
            pullFailure = nil
            lastPullAt = 0
            signOutError = nil
            mode = .signUp
            showSignedOut()
            // Nach `showSignedOut`, das den Status leert: Der Konto-Bildschirm
            // bestaetigt, was passiert ist.
            status = AccountStatus(text: AccountText.deleteDone, tone: .hint)
            onLocalProfileCleared?()
            onSaveChanged?()
            return true
        case .failure(let failure):
            deleteError = failure.message
            refreshSyncStatus()
            return false
        }
    }

    func clearDeleteError() {
        deleteError = nil
    }
}
