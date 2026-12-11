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

/// Konto, Start-Gate und Profilabgleich fuer die Oberflaeche.
///
/// Die Regeln stehen in `AccountFlow` (Core, getestet); hier bleibt nur, was
/// die Oberflaeche braucht: Zustand fuer SwiftUI, Netzstatus, Drossel und
/// Wiederholung des Start-Abgleichs (`MenuScene.synchronizeData`).
@MainActor
final class AccountModel: ObservableObject {
    @Published private(set) var phase = AccountPhase.starting
    @Published var mode = AccountMode.signUp
    @Published private(set) var busy = false
    @Published private(set) var status: AccountStatus?
    @Published private(set) var signOutError: String?

    /// Wird nach jeder Uebernahme vom Server gerufen - das Menue zeigt dann
    /// den neuen Stand.
    var onSaveChanged: (() -> Void)?

    private let flow: AccountFlow?
    private let backend: AccountBackend?
    private let network = NetworkMonitor()
    private var lastPullAt: Double = 0
    private var pullBusy = false
    private var retryAttempt = 0
    private var retryTask: Task<Void, Never>?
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
        flow = backend.map { AccountFlow(backend: $0, saveSystem: .shared, backendURL: BackendEnvironment.url) }
        network.onReconnect = { [weak self] in self?.pullIfDue(force: true) }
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
        case .failure(let failure):
            status = AccountStatus(text: failure.message, tone: .warning)
        }
    }

    // MARK: Abgleich (MenuScene.synchronizeData / checkCloudSave)

    /// Profil vom Server lesen, wenn die Drossel es erlaubt. `force` fuer
    /// ausdrueckliche Anlaesse (Netz zurueck, Wiederholung).
    func pullIfDue(force: Bool) {
        guard case .signedIn(let session) = phase, let flow else { return }
        let decision = SyncGate.decide(.init(
            busy: pullBusy, cloudAvailable: true, testProfile: SaveSystem.shared.isTestProfileActive(),
            online: network.online, force: force, lastStartedAt: lastPullAt, now: Self.nowMs()))
        guard decision == .run else { return }
        lastPullAt = Self.nowMs()
        pullBusy = true
        Task {
            let result = await flow.pullProfile(session: session)
            pullBusy = false
            switch result {
            case .success(let pull):
                cancelRetry()
                if case .adopted(_, _, let visibleChange) = pull, visibleChange { onSaveChanged?() }
                // PHASE 4b: Hier laedt das Web Kosmetik, Bestenliste und den
                // Login-Bonus (`claim_daily_login_bonus`) - alles Schreibzugriffe.
            case .failure(let failure):
                // Eine verlorene Sitzung beendet keinen laufenden Run; der
                // Waechter in `menuReturned` fuehrt beim naechsten Menue zur
                // Anmeldung. Alles andere ist voruebergehend.
                if failure.kind != .session { scheduleRetry() }
            }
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

    /// Rueckkehr ins Menue: zweiter Waechter wie in `MenuScene.create` - eine
    /// serverseitig beendete Sitzung fuehrt zur Anmeldung - und gedrosselter
    /// Abgleich.
    func menuReturned() {
        guard case .signedIn = phase, let backend else { return }
        Task {
            if await backend.storedSession() == nil {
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
        let result = await flow.signOut(online: network.online)
        busy = false
        switch result {
        case .success:
            cancelRetry()
            lastPullAt = 0
            // Wie im Web nach dem Abmelden: Erststart-Bildschirm.
            mode = .signUp
            showSignedOut()
            onSaveChanged?()
        case .failure(let failure):
            signOutError = failure.message
        }
    }
}
