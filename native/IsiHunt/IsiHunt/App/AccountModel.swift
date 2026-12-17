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
    /// Apple/Google ohne Profil: Erst der gewaehlte Spielername legt es an
    /// (SOCIAL_LOGIN_PLAN.md Schritt 3). Ohne Profil kein Spiel (ADR-0026).
    case needsPlayerName(AccountSession)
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
    /// Zeile unter dem Namensfeld der Profilseite (ProfileScene.ts `status`).
    @Published private(set) var renameStatus: AccountStatus?
    /// Ein offline gewaehlter Name wurde beim Abgleich endgueltig abgelehnt -
    /// die Profilseite sagt es einmal.
    @Published private(set) var pendingNameNotice: String?
    /// Name und PIN sind nachrangig (E1): Das Formular erscheint erst nach
    /// dem Link "Mit Name und PIN".
    @Published private(set) var showsPinForm = false
    /// Zeile unter dem Namensschritt.
    @Published private(set) var nameStatus: AccountStatus?
    /// Zeile unter "Anmelden mit" in Optionen -> Konto.
    @Published private(set) var linkStatus: AccountStatus?

    /// Wird nach jeder Uebernahme vom Server gerufen - das Menue zeigt dann
    /// den neuen Stand.
    var onSaveChanged: (() -> Void)?
    /// Nach Abmelden oder Loeschen ist das Geraet wieder ohne Profil. Was
    /// ausserhalb des Spielstands liegt (Endlos-Rekord), raeumt der Besitzer
    /// dabei mit ab - sonst saehe das naechste Konto den Rekord des vorigen.
    var onLocalProfileCleared: (() -> Void)?
    /// Vor dem Abmelden, solange die Sitzung noch gilt - meldet das
    /// Geraete-Token der Duell-Einladung ab (`DuelPushModel.signOut`).
    var onBeforeSignOut: (() async -> Void)?

    private let flow: AccountFlow?
    /// Belohnungscodes (Phase 4c) - ueber dasselbe Backend wie `flow`.
    private let rewardCodes: RewardCodeRedemption?
    /// XP-Bonusrunden und Laufeffekte (`boosted-run`) - `nil` ohne Server.
    let boostedRuns: BoostedRunService?
    /// Ein liegengebliebener Bonusabschluss wurde gebucht oder ist endgueltig
    /// verfallen - das Menue sagt es einmal.
    @Published var boostNotice: String?
    /// Zeile der Codeseite: laufend, Fehler oder Hinweis nach dem Erfolg.
    @Published private(set) var rewardStatus: AccountStatus?
    /// Der zuletzt bestaetigte Beleg - die Seite zeigt, was gutgeschrieben wurde.
    @Published private(set) var rewardReceipt: RewardRedemptionReceipt?
    private let backend: AccountBackend?
    /// Bestenlisten - `nil` ohne eingerichteten Server.
    let leaderboard: LeaderboardService?
    private let network = NetworkMonitor()
    private var lastPullAt: Double = 0
    /// Sichtbar fuer die Profilseite: Waehrend eines Abgleichs wird nicht
    /// umbenannt - ein Profilstand, der vor `update_profile_identity`
    /// gelesen wurde, setzte beim Uebernehmen den alten Namen zurueck.
    @Published private(set) var pullBusy = false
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
    /// Apple- und Google-Blatt - in der Vorfuehrung Schein-Blaetter.
    private let social: SocialCredentialProvider
    private var revokeObserver: NSObjectProtocol?
    #if DEBUG
    private let demo = AccountDemo.current
    /// Die Vorfuehrung sendet ihre Eingabe nur einmal ab - nicht nach jedem
    /// Abmelden erneut.
    private var demoSubmitted = false
    #endif

    init() {
        let backend: AccountBackend?
        let readBackend: LeaderboardBackend?
        #if DEBUG
        if let demo = AccountDemo.current {
            social = DebugSocialSignIn(demo: demo)
        } else {
            social = SystemSocialSignIn()
        }
        #else
        social = SystemSocialSignIn()
        #endif
        #if DEBUG
        if let demo = AccountDemo.current {
            backend = DebugAccountBackend(demo: demo)
        } else {
            backend = SupabaseAccountBackend(url: BackendEnvironment.url, publishableKey: BackendEnvironment.publishableKey)
        }
        // Ein Demo-Konto darf nie den echten Server lesen: Seine Kennung
        // gibt es dort nicht, und gemischt waere die Vorfuehrung irrefuehrend.
        if let demo = LeaderboardDemo.current ?? (AccountDemo.current != nil ? .filled : nil) {
            readBackend = DebugLeaderboardBackend(demo: demo, account: backend as? DebugAccountBackend)
        } else {
            readBackend = backend as? LeaderboardBackend
        }
        #else
        backend = SupabaseAccountBackend(url: BackendEnvironment.url, publishableKey: BackendEnvironment.publishableKey)
        readBackend = backend as? LeaderboardBackend
        #endif
        self.backend = backend
        leaderboard = readBackend.map { LeaderboardService(backend: $0) }
        let flow = backend.map {
            AccountFlow(backend: $0, saveSystem: .shared, backendURL: BackendEnvironment.url, outbox: .shared)
        }
        self.flow = flow
        // Im selben Speicher wie Spielstand und Outbox: Ein abgelegter Code
        // ueberlebt einen Neustart wie im Web `localStorage`.
        rewardCodes = flow.map { RewardCodeRedemption(flow: $0, storage: UserDefaultsSaveStorage()) }
        boostedRuns = flow.map { BoostedRunService(flow: $0, storage: UserDefaultsSaveStorage()) }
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

    var currentSession: AccountSession? {
        if case .signedIn(let session) = phase { return session }
        return nil
    }

    /// Vorpruefung fuer Bonusrunden und Laufeffekte (`NetworkMonitor`).
    var isOnline: Bool { network.online }

    /// Der Name, unter dem das Konto erscheint und den die Loeschung
    /// verlangt: der Spielername, bei Name+PIN notfalls der Login-Alias. Bei
    /// Apple waere der Alias der Teil einer Weiterleitungsadresse.
    var signedInAlias: String? {
        guard case .signedIn(let session) = phase else { return nil }
        return AccountRules.displayName(profileName: SaveSystem.shared.load().playerName, session: session)
    }

    func isAvailable(_ provider: SocialProvider) -> Bool {
        flow != nil && social.isAvailable(provider)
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
        switch await flow.resolveStartup(online: network.online) {
        case .signedIn(let session):
            phase = .signedIn(session)
            refreshSyncStatus()
            resendPendingBoostFinish()
            pullIfDue(force: false)
            watchAppleCredential(session)
        case .needsPlayerName(let session):
            nameStatus = nil
            phase = .needsPlayerName(session)
        case .signedOut(let failure):
            showSignedOut()
            if let failure { status = AccountStatus(text: failure.message, tone: .warning) }
        }
    }

    private func showSignedOut() {
        phase = .signedOut
        busy = false
        status = nil
        renameStatus = nil
        pendingNameNotice = nil
        rewardStatus = nil
        rewardReceipt = nil
        nameStatus = nil
        linkStatus = nil
        showsPinForm = false
        #if DEBUG
        if let demo {
            showsPinForm = demo.startsInPinForm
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
        if let status { return status }
        if !showsPinForm { return AccountStatus(text: SocialLoginText.hint, tone: .hint) }
        return AccountStatus(text: mode == .signUp ? AccountText.signUpHint : AccountText.signInHint, tone: .hint)
    }

    /// Link "Mit Name und PIN" bzw. zurueck zu Apple und Google.
    func showPinForm(_ visible: Bool) {
        guard !busy else { return }
        showsPinForm = visible
        status = nil
    }

    // MARK: Apple und Google (SOCIAL_LOGIN_PLAN.md Schritt 3/4)

    func signIn(with provider: SocialProvider) async {
        guard !busy, let flow else { return }
        busy = true
        status = nil
        let credential: SocialCredential
        do {
            credential = try await social.credential(for: provider)
        } catch {
            busy = false
            let failure = (error as? SocialAuthFailure) ?? .failed(error.localizedDescription)
            if let shown = AccountFlow.failure(for: failure, provider: provider) {
                status = AccountStatus(text: shown.message, tone: .warning)
            }
            return
        }
        status = AccountStatus(text: SocialLoginText.checking(provider), tone: .working)
        let result = await flow.signIn(with: credential, online: network.online)
        busy = false
        switch result {
        case .success(.signedIn(let signedIn)):
            finish(.success(signedIn))
        case .success(.needsPlayerName(let session)):
            status = nil
            nameStatus = nil
            phase = .needsPlayerName(session)
        case .failure(let failure):
            status = AccountStatus(text: failure.message, tone: .warning)
        }
    }

    /// Namensschritt: Profil mit diesem Namen anlegen, dann ins Menue.
    func choosePlayerName(_ name: String) async {
        guard !busy, let flow, case .needsPlayerName(let session) = phase else { return }
        busy = true
        nameStatus = AccountStatus(text: SocialLoginText.nameChecking, tone: .working)
        let result = await flow.choosePlayerName(session: session, name: name, online: network.online)
        busy = false
        switch result {
        case .success(let signedIn):
            nameStatus = nil
            finish(.success(signedIn))
        case .failure(let failure):
            nameStatus = AccountStatus(text: failure.message, tone: .warning)
        }
    }

    /// Namensschritt abgebrochen (E9): abmelden, zurueck zur Anmeldung.
    func cancelPlayerName() async {
        guard !busy, let flow, case .needsPlayerName = phase else { return }
        busy = true
        await flow.abandonPlayerName()
        busy = false
        showSignedOut()
    }

    /// Optionen -> Konto: Apple oder Google mit diesem Konto verbinden.
    func link(_ provider: SocialProvider) async {
        guard !busy, let flow, case .signedIn(let session) = phase else { return }
        busy = true
        linkStatus = nil
        let credential: SocialCredential
        do {
            credential = try await social.credential(for: provider)
        } catch {
            busy = false
            let failure = (error as? SocialAuthFailure) ?? .failed(error.localizedDescription)
            if let shown = AccountFlow.failure(for: failure, provider: provider) {
                linkStatus = AccountStatus(text: shown.message, tone: .warning)
            }
            return
        }
        linkStatus = AccountStatus(text: SocialLoginText.linking(provider), tone: .working)
        let result = await flow.link(credential, session: session, online: network.online)
        busy = false
        switch result {
        case .success(let linked):
            phase = .signedIn(linked)
            linkStatus = AccountStatus(text: SocialLoginText.linked(provider), tone: .hint)
            watchAppleCredential(linked)
        case .failure(let failure):
            linkStatus = AccountStatus(text: failure.message, tone: .warning)
        }
    }

    /// TN3194: Entfernt der Spieler die App unter "Anmelden mit Apple", endet
    /// die Sitzung. Beim Start einmal gefragt, danach per Mitteilung.
    private func watchAppleCredential(_ session: AccountSession) {
        guard let appleUserId = session.appleUserId else { return }
        #if DEBUG
        // Die Vorfuehrung hat keine echte Apple-Kennung.
        if demo != nil { return }
        #endif
        if revokeObserver == nil {
            revokeObserver = NotificationCenter.default.addObserver(
                forName: AppleCredentialWatch.revokedNotification, object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in await self?.appleCredentialRevoked() }
            }
        }
        Task {
            if await AppleCredentialWatch.isRevoked(appleUserId: appleUserId) { await appleCredentialRevoked() }
        }
    }

    private func appleCredentialRevoked() async {
        guard case .signedIn(let session) = phase, session.isLinked(to: .apple), !session.isPinAccount else { return }
        await signOut()
        if case .signedOut = phase { status = AccountStatus(text: SocialLoginText.appleRevoked, tone: .warning) }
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
            watchAppleCredential(signedIn.session)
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
                adoptPendingName(report.pendingName)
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

    // MARK: Online-Duell (Phase 5)

    /// Zugang fuer das Online-Duell; er teilt die Sitzung dieses Kontos.
    /// `nil` ohne eingerichteten Server.
    ///
    /// - Parameter localName: Name, unter dem die Vorfuehrung den eigenen
    ///   Platz fuehrt - der echte Server kennt ihn aus dem Profil.
    func makeDuelBackend(localName: String) -> DuelBackend? {
        #if DEBUG
        if let duelDemo = DuelDemo.current { return DebugDuelBackend(demo: duelDemo, localName: localName) }
        // Ein Demo-Konto darf nie den echten Server ansprechen: Seine Kennung
        // gibt es dort nicht. Ohne Duell-Vorfuehrung bleibt es deshalb offline.
        if demo != nil { return DebugDuelBackend(demo: .offline, localName: localName) }
        #endif
        return (backend as? SupabaseAccountBackend)?.makeDuelBackend()
    }

    /// Duell-Liste und Push-Einladung (Phase 2.79): RPCs ueber die
    /// Duell-Verbindung, der Versand ueber die Edge-Funktion dieses Kontos.
    /// Die Vorfuehrung baut beides selbst nach.
    func makeDuelPushBackend(duel: DuelBackend) -> DuelPushBackend? {
        #if DEBUG
        if let demoBackend = duel as? DebugDuelBackend { return demoBackend }
        #endif
        guard let backend else { return nil }
        return AccountDuelPushBackend(duel: duel, account: backend)
    }

    // MARK: Bestenliste (LeaderboardScene.loadList)

    /// Laeufe dieses Kontos, die noch auf den Upload warten und deshalb in
    /// der Liste fehlen.
    func pendingLeaderboardCount(_ mode: LeaderboardMode) -> Int {
        guard case .signedIn(let session) = phase else { return 0 }
        return LeaderboardRules.pendingCount(outbox.pendingEvents(account: session.userId), mode: mode)
    }

    /// Vor dem Laden hochschicken, was wartet - sonst fehlt der eigene
    /// letzte Lauf in der Liste, obwohl er gespielt ist.
    func flushBeforeLeaderboard() async {
        guard isSignedIn, let flow else { return }
        _ = await flow.sync.flush()
        onSaveChanged?()
        refreshSyncStatus()
    }

    /// Wie `p_access_token` im Web: erkennt alte anonyme Eintraege als eigene.
    var leaderboardAccessToken: String? {
        SaveSystem.shared.getCloudAccessToken()
    }

    // MARK: Namensaenderung (ProfileScene.saveProfile)

    /// `true`, wenn der Server umbenannt hat (oder das Testprofil lokal) -
    /// dann geht es wie im Web zurueck ins Menue. Bei `false` bleibt die
    /// Seite offen und zeigt `renameStatus`.
    func rename(to name: String) async -> Bool {
        guard !busy, !pullBusy, let flow, case .signedIn(let session) = phase else { return false }
        busy = true
        renameStatus = AccountStatus(text: AccountText.renameWorking, tone: .working)
        let result = await flow.renamePlayer(session: session, name: name, online: renameOnline)
        busy = false
        // Der Spielstand ist in jedem Erfolgsfall geschrieben - auch wenn die
        // Seite inzwischen geschlossen wurde.
        onSaveChanged?()
        switch result {
        case .success(.renamed(let renamed, _)):
            renameStatus = nil
            pendingNameNotice = nil
            phase = .signedIn(renamed)
            refreshSyncStatus()
            return true
        case .success(.savedLocally):
            renameStatus = nil
            return true
        case .success(.savedOffline):
            renameStatus = AccountStatus(text: AccountText.renameSavedOffline, tone: .warning)
            return false
        case .failure(let failure):
            renameStatus = AccountStatus(text: failure.message, tone: .warning)
            return false
        }
    }

    func clearRenameStatus() {
        renameStatus = nil
    }

    func clearPendingNameNotice() {
        pendingNameNotice = nil
    }

    /// Netzstatus fuer die Namensaenderung. Die Vorfuehrung `renameOffline`
    /// spielt ein Geraet ohne Netz - den Simulator vom Netz zu nehmen, geht
    /// von aussen nicht.
    private var renameOnline: Bool {
        #if DEBUG
        if demo == .renameOffline { return false }
        #endif
        return network.online
    }

    /// Ergebnis eines offline gewaehlten Namens aus dem Abgleich.
    private func adoptPendingName(_ outcome: PendingNameOutcome) {
        switch outcome {
        case .confirmed(let renamed):
            // Nur, wenn dasselbe Konto noch angemeldet ist.
            if case .signedIn(let current) = phase, current.userId == renamed.userId { phase = .signedIn(renamed) }
        case .rejected(let name):
            pendingNameNotice = AccountText.pendingNameRejected(name: name)
        case .none, .deferred:
            break
        }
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
            resendPendingBoostFinish()
            pullIfDue(force: false)
        }
    }

    // MARK: Bonusrunden (boosted-run)

    /// Ein Bonusabschluss, der vor der Buchung liegen blieb (App beendet,
    /// Funkloch auf der Ergebnisseite), geht beim Start und bei jeder
    /// Rueckkehr ins Menue erneut raus. Gefahrlos: `finish_boosted_run_internal`
    /// bucht denselben Inhalt nur einmal (Fingerabdruck, Phase 2.60). Das Web
    /// sendete nur von der Ergebnisseite aus.
    func resendPendingBoostFinish() {
        guard let boostedRuns, case .signedIn(let session) = phase,
            boostedRuns.pendingFinish(account: session.userId) != nil
        else { return }
        let online = network.online
        Task {
            switch await boostedRuns.finish(session: session, online: online) {
            case .settled:
                boostNotice = BoostedRunText.resentSettled
                onSaveChanged?()
            case .lost(let message):
                boostNotice = message
            case .pending, .nothingPending, .inProgress:
                break
            }
        }
    }

    /// ResultScene.ts `createBoostedResult`: abgelegten Abschluss buchen.
    func settleBoostedRun(fallback: PendingBoostedFinish?) async -> BoostedFinishResult {
        guard let boostedRuns, case .signedIn(let session) = phase else { return .pending(AccountText.sessionLost) }
        let result = await boostedRuns.finish(session: session, online: network.online, fallback: fallback)
        onSaveChanged?()
        refreshSyncStatus()
        return result
    }

    // MARK: Belohnungscode (RewardCodeScene.redeem)

    /// Ein abgelegter, noch nicht bestaetigter Code dieses Kontos - die Seite
    /// setzt ihn wieder ins Feld, damit er nach einem Funkloch nicht neu
    /// getippt werden muss.
    var pendingRewardCode: String? {
        guard case .signedIn(let session) = phase else { return nil }
        return rewardCodes?.pending(account: session.userId)?.code
    }

    /// `true`, wenn der Server gutgeschrieben hat; `rewardReceipt` zeigt was.
    @discardableResult
    func redeemRewardCode(_ code: String) async -> Bool {
        guard !busy, let rewardCodes, case .signedIn(let session) = phase else { return false }
        busy = true
        rewardReceipt = nil
        rewardStatus = AccountStatus(text: RewardCodeText.redeeming, tone: .working)
        let result = await rewardCodes.redeem(session: session, code: code, online: network.online)
        busy = false
        // Auch ein Fehlschlag kann den Spielstand geaendert haben (Upload
        // der Outbox vor dem Einloesen).
        onSaveChanged?()
        refreshSyncStatus()
        switch result {
        case .success(let success):
            rewardReceipt = success.receipt
            if success.save == nil {
                rewardStatus = AccountStatus(text: RewardCodeText.profileReloadFailed, tone: .warning)
                pullIfDue(force: true)
            } else {
                rewardStatus = nil
            }
            return true
        case .failure(let failure):
            rewardStatus = AccountStatus(text: failure.message, tone: .warning)
            return false
        }
    }

    /// Wartungsbereich (E4) ueber dieselbe Sitzung - `nil` ohne Server. Ob
    /// das Konto Admin ist, entscheidet der Server bei jedem Aufruf.
    func makeAdminService() -> AdminService? {
        backend.map { AdminService(backend: $0) }
    }

    func clearRewardStatus() {
        rewardStatus = nil
        rewardReceipt = nil
    }

    // MARK: Abmelden (ProfileScene.signOutAccount)

    func signOut() async {
        guard !busy, let flow else { return }
        busy = true
        signOutError = nil
        signOutNote = SyncText.signOutSaving
        await onBeforeSignOut?()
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
        // Mit Apple verbunden: vorher eine frische Bestaetigung holen - ihr
        // einmaliger Code erlaubt dem Server den Widerruf (TN3194, E6).
        var appleCode: String?
        if session.isLinked(to: .apple) {
            do {
                appleCode = try await social.credential(for: .apple).authorizationCode
            } catch {
                busy = false
                let failure = (error as? SocialAuthFailure) ?? .failed(error.localizedDescription)
                deleteError = failure == .canceled ? SocialLoginText.deleteAppleCanceled
                    : AccountFlow.failure(for: failure, provider: .apple)?.message
                refreshSyncStatus()
                return false
            }
            guard appleCode != nil else {
                busy = false
                deleteError = SocialLoginText.failed(.apple, detail: "kein Autorisierungscode")
                return false
            }
        }
        let result = await flow.deleteAccount(session: session, confirmation: confirmation, online: network.online,
                                              appleAuthorizationCode: appleCode)
        busy = false
        switch result {
        case .success(let deletion):
            rewardCodes?.clearAll(account: session.userId)
            boostedRuns?.clearAll(account: session.userId)
            pullFailure = nil
            lastPullAt = 0
            signOutError = nil
            mode = .signUp
            showSignedOut()
            // Nach `showSignedOut`, das den Status leert: Der Konto-Bildschirm
            // bestaetigt, was passiert ist.
            status = deletion.appleRevoked == false
                ? AccountStatus(text: SocialLoginText.deleteRevokeFailed, tone: .warning)
                : AccountStatus(text: AccountText.deleteDone, tone: .hint)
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

/// Steckt Duell-Verbindung und Funktions-Zugang des Kontos zusammen.
private struct AccountDuelPushBackend: DuelPushBackend {
    let duel: DuelBackend
    let account: AccountBackend

    func rpc(_ function: String, params: [String: RawJSON]) async throws -> RawJSON {
        try await duel.rpc(function, params: params)
    }

    func invokeFunction(_ name: String, body: [String: RawJSON]) async throws -> FunctionResponse {
        try await account.invokeFunction(name, body: body)
    }
}
