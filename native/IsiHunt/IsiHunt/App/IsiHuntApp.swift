import GoogleSignIn
import IsiHuntCore
import SwiftUI

@main
struct IsiHuntApp: App {
    /// Nur fuer das Geraete-Token der Duell-Einladung.
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()
    @StateObject private var account = AccountModel()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        NotificationRouter.shared.install()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(account)
                .environmentObject(model.reminders)
                .environmentObject(model.duel)
                .environmentObject(model.boosts)
                .environmentObject(model.push)
                // Rueckkehr aus dem Google-Blatt (umgekehrte Client-ID als
                // URL-Schema, generate-backend-config.sh).
                .onOpenURL { url in _ = GIDSignIn.sharedInstance.handle(url) }
                .task {
                    // Beide leben so lange wie die App; ein Kreis aus den
                    // zwei Rueckrufen wird nie abgebaut werden muessen.
                    let model = model
                    let account = account
                    account.onSaveChanged = { model.reloadSave() }
                    account.onLocalProfileCleared = {
                        model.endlessRecord.clear()
                        model.push.clearAccount()
                    }
                    account.onBeforeSignOut = { await model.push.signOut() }
                    model.onMenuReturn = { account.menuReturned() }
                    model.account = account
                    model.boosts.account = account
                    await account.start()
                }
        }
        .onChange(of: scenePhase) { _, phase in
            // Zurueck aus dem Hintergrund: gedrosselt abgleichen, wie das Web
            // bei jeder Rueckkehr ins Menue.
            if phase == .active {
                account.pullIfDue(force: false)
                // Gedrosselt ist nur das Lesen; wartende Laeufe gehen sofort.
                account.requestUpload()
            }
            // Beide Richtungen planen neu: Vorn zaehlt "war nach der ersten
            // Erinnerung in der App", beim Gehen der Spielstand von eben -
            // so greift ein gespielter Tageslauf, ohne dass das Rundenende
            // die Erinnerung kennen muss.
            if phase == .active || phase == .background {
                model.reminders.reschedule(save: SaveSystem.shared.load())
            }
        }
    }
}

/// Welcher Bildschirm gerade steht. Die Unterseiten des Menues (Talente, Shop,
/// ...) blendet `MenuView` selbst ueber ihrer Kulisse ein. Der Weg
/// Run -> Ergebnis -> zurueck bleibt.
enum Screen {
    case menu
    case run(RunSetup, id: UUID)
    case result(RunSummary)
    /// XP-Bonusrunde gespielt - die Seite bucht sie und zeigt dann das Ergebnis.
    case boostedResult(BoostedRunOutcome)
    case challengeResult(ChallengeSummary)
    /// Online-Duell ausserhalb der Runde: Lobby, Talentphase, Warten,
    /// Ergebnis, Rematch - ein Bildschirm, der der Phase der Session folgt.
    case onlineDuel
}

@MainActor
final class AppModel: ObservableObject {
    @Published var screen = Screen.menu
    /// Der Spielstand fuer die Anzeige. Geschrieben wird am Rundenende
    /// (`RunFinisher`) und bei Handlungen in den Menues (`change`).
    @Published private(set) var save: SaveData
    /// Seite, die das Menue beim naechsten Erscheinen oeffnet - etwa die
    /// Talentvergabe nach "Rematch" im Duellergebnis.
    @Published var pendingPage: MenuPage?

    /// Duellzustand ueber alle Bildschirme (Einfuehrung, Runde, Ergebnis) -
    /// wie das Modul `ChallengeSystem.ts`. Lebt nur, solange die App laeuft.
    /// Angemeldet heisst hier: Die Outbox hat ein Konto - dieselbe Quelle,
    /// aus der `awardBotVictory` entscheidet, ob eine Praemie nur lokal ist.
    let challenge = ChallengeSystem(
        save: .shared, bonuses: ProgressionChallengeBonuses(save: .shared),
        isSignedIn: { ProgressOutbox.shared.activeAccountId != nil })
    /// Rekord der Endlos-Serien auf diesem Geraet.
    let endlessRecord = EndlessRecordStore()
    /// Online-Duell (Phase 5b) - teilt sich `challenge` mit Bot und Tageslauf,
    /// wie im Web das eine Modul `ChallengeSystem.ts`.
    let duel = OnlineDuelModel()
    /// Laufeffekte und XP-Bonusrunden der Solo-Jagd.
    let boosts = RunBoostModel()
    /// Lokale Tageslauf-Erinnerung.
    let reminders = DailyReminderModel.shared
    /// Duell-Liste und Push-Einladung.
    let push = DuelPushModel.shared
    /// Rueckkehr ins Menue - das Konto prueft dort Sitzung und Abgleich.
    var onMenuReturn: (() -> Void)?
    /// Upload, Bestwert und Bot-Match. Schwach: Das Konto lebt ohnehin so
    /// lange wie die App.
    weak var account: AccountModel?

    init() {
        save = SaveSystem.shared.load()
        duel.onPhaseChange = { [weak self] old, new in self?.duelPhaseChanged(from: old, to: new) }
        reminders.onOpenDaily = { [weak self] in self?.openDailyFromReminder() }
        push.serviceProvider = { [weak self] in self?.pushService() }
        push.onDecline = { [weak self] id in await self?.declinePushInvitation(id) }
    }

    /// Antippen einer Tageslauf-Erinnerung. Ueber `pendingPage`, damit eine
    /// laufende Runde nicht abgebrochen wird: Das Menue oeffnet die Seite,
    /// sobald es steht.
    private func openDailyFromReminder() {
        pendingPage = .daily
    }

    /// WorldInfoScene.ts `startMode('jagd')`: Angemeldet holt der Start
    /// zuerst die Laufeffekte (`startEffects`); ohne Konto oder Server ist es
    /// ein normaler Lauf. Scheitert der Effektstart, bleibt bzw. geht es ins
    /// Menue, und die Zeile unter der Jagd sagt warum.
    func startRun(worldId: String) {
        let boosts = boosts
        Task {
            switch await boosts.prepareSolo(worldId: worldId) {
            case .success(let boost):
                launchSolo(worldId: worldId, boost: boost)
            case .failure:
                if case .menu = screen { return }
                backToMenu()
            }
        }
    }

    /// WorldInfoScene.ts `startBoostedMode`: Bonusrunde samt Laufeffekten.
    func startBoostedRun(worldId: String) {
        let boosts = boosts
        Task {
            guard let boost = await boosts.prepareBoosted(worldId: worldId) else { return }
            launchSolo(worldId: worldId, boost: boost)
        }
    }

    private func launchSolo(worldId: String, boost: RunBoost?) {
        boosts.clearStatus()
        account?.boostNotice = nil
        save = SaveSystem.shared.load()
        screen = .run(RunSetup.solo(worldId: worldId, dayKey: challenge.dailyKeyForToday(), save: save, boost: boost), id: UUID())
    }

    func showBoostedResult(_ outcome: BoostedRunOutcome) {
        screen = .boostedResult(outcome)
    }

    func showResult(_ summary: RunSummary) {
        save = SaveSystem.shared.load()
        screen = .result(summary)
        // ResultScene.ts: nur Solo meldet einen Bestwert, Endlos nicht.
        if summary.endless == nil { account?.submitBestScore(after: summary.stats) }
    }

    /// Laden: Kauf oder Ausruesten. Der Server bucht neue Kosmetik zum
    /// Katalogpreis und fuehrt den Besitz zusammen (`sync_profile_cosmetics`).
    func cosmeticsChanged() {
        ProgressOutbox.shared.queueCosmeticSync(SaveSystem.shared.load())
        account?.requestUpload()
    }

    /// Ein Rundenende hat Fortschritt eingereiht (`RunFinisher`) - hochladen,
    /// solange der Spieler noch auf das Ergebnis schaut.
    func progressQueued() {
        account?.requestUpload()
    }

    // MARK: Endlos

    /// MenuScene.ts `endless`: immer ab Runde 1 in der ersten Welt.
    func startEndless() {
        // Die Regel des Starttags gilt fuer die ganze Sitzung - auch ueber Mitternacht.
        startEndlessRound(EndlessSystem.newSession(
            id: UUID().uuidString.lowercased(),
            rule: ArenaRule.daily(dayKey: challenge.dailyKeyForToday())))
    }

    func startEndlessRound(_ state: EndlessState) {
        save = SaveSystem.shared.load()
        screen = .run(RunSetup.endless(state, save: save), id: UUID())
    }

    /// Ende einer Sitzung - Runde verfehlt oder am Checkpoint ausgestiegen.
    func finishEndless(_ summary: RunSummary) {
        if let state = summary.endless { endlessRecord.offer(state) }
        showResult(summary)
    }

    // MARK: Tageslauf und Duell

    /// WorldInfoScene.ts `tageslauf`. Schon verbucht heisst: nicht noch einmal.
    func startDaily(worldId: String) {
        let state = challenge.startDaily(worldId)
        guard state.dailyCompleted != true, let key = state.dailyKey else { return }
        save = SaveSystem.shared.load()
        screen = .run(RunSetup.daily(worldId: worldId, key: key, save: save), id: UUID())
    }

    /// DuelSelectScene.ts `startBotChallenge`. Das Web wartet vor dem Duell
    /// auf `start_bot_match`; hier laeuft die Anfrage neben der Talentvergabe
    /// und haengt die ID an, sobald sie da ist (`setBotMatchId` prueft, dass
    /// es noch dasselbe, ungewertete Duell ist). Kommt sie erst nach dem
    /// Rundenende, bleibt die Praemie wie im Web ohne ID nur lokal.
    func prepareBot(worldId: String) {
        let state = challenge.startBot(worldId, difficulty: ChallengeConfig.botDefaultDifficulty)
        requestBotMatch(seed: state.seed)
    }

    private func requestBotMatch(seed: String) {
        guard let account else { return }
        let challenge = challenge
        Task {
            guard let id = await account.startBotMatch() else { return }
            challenge.setBotMatchId(id, forSeed: seed)
        }
    }

    func startBotRun() {
        save = SaveSystem.shared.load()
        guard let setup = RunSetup.bot(challenge, save: save) else { return }
        screen = .run(setup, id: UUID())
    }

    /// ChallengeScene.ts `startRematch`: neuer Seed, der Build bleibt als Vorschlag.
    func rematchBot() {
        let state = challenge.rematch()
        // ChallengeScene.ts `startRematch`: Jedes Duell bekommt ein eigenes
        // Match - die alte ID ist verbucht oder gehoerte zur Niederlage.
        challenge.setBotMatchId(nil, forSeed: state.seed)
        requestBotMatch(seed: state.seed)
        pendingPage = .duel
        backToMenu()
    }

    // MARK: Online-Duell

    /// DuelSelectScene.ts, Karte "ONLINE": Bereitschaftslobby der Welt.
    func openOnlineDuel(worldId: String) {
        let account = account
        duel.open(worldId: worldId, challenge: challenge, makeBackend: {
            account?.makeDuelBackend(localName: SaveSystem.shared.load().playerName)
        }, makePushBackend: { account?.makeDuelPushBackend(duel: $0) })
        screen = .onlineDuel
    }

    private func pushService() -> DuelPushService? {
        guard let account else { return nil }
        return duel.pushService(makeBackend: {
            account.makeDuelBackend(localName: SaveSystem.shared.load().playerName)
        }, makePushBackend: { account.makeDuelPushBackend(duel: $0) })
    }

    /// "Annehmen" in der Mitteilung: direkt in den Kampf. Die Lobby steht
    /// dafuer kurz offen - die Einladung bringt ihre eigene Welt mit.
    func acceptPushInvitation(_ invitationId: String) {
        openOnlineDuel(worldId: ArenaStage.world(ArenaStage.stage(of: save.lastWorldId)).id)
        guard let session = duel.session else { return }
        Task { await session.acceptInvitation(id: invitationId) }
    }

    private func declinePushInvitation(_ invitationId: String) async {
        guard let account else { return }
        await duel.declineInvitation(id: invitationId, makeBackend: {
            account.makeDuelBackend(localName: SaveSystem.shared.load().playerName)
        }, makePushBackend: { account.makeDuelPushBackend(duel: $0) })
    }

    /// OnlineDuelScene.ts `beginRun`: Steht die Startzeit, geht es in die
    /// Runde - der Countdown dort zaehlt bis `startAtLocalMs`.
    private func duelPhaseChanged(from old: DuelSessionPhase, to new: DuelSessionPhase) {
        guard new == .running, old != .running, let session = duel.session else { return }
        save = SaveSystem.shared.load()
        guard let setup = RunSetup.online(challenge, session: session, save: save) else { return }
        screen = .run(setup, id: UUID())
    }

    /// Rundenende: zurueck auf den Duellbildschirm - er zeigt Warten oder
    /// Ergebnis, je nachdem, was schon da ist.
    func showOnlineDuel() {
        save = SaveSystem.shared.load()
        screen = .onlineDuel
    }

    /// Verlassen aus Lobby, Ergebnis oder abgebrochener Runde.
    func leaveOnlineDuel() {
        Task {
            await duel.leave()
            backToMenu()
        }
    }

    func showChallengeResult(_ summary: ChallengeSummary) {
        save = SaveSystem.shared.load()
        screen = .challengeResult(summary)
        // Tageslauf verbucht (`lastDailyKey`): heutige Erinnerungen streichen.
        if summary.kind == .daily { reminders.reschedule(save: save) }
    }

    func leaveChallenge() {
        challenge.clear()
        backToMenu()
    }

    /// Ergebnis einer Aenderung aus den Menues (Kauf, Ausruesten, Schalter).
    enum ChangeOutcome {
        /// Die Regel hat abgelehnt; der Spielstand blieb unberuehrt.
        case rejected
        case saved
        /// Gebucht, aber nicht in den Speicher gekommen - die Anzeige zeigt
        /// den neuen Stand, darf ihn aber nicht "gespeichert" nennen.
        case unsaved
    }

    /// Eine Handlung aus den Menues: frisch laden, die Core-Regel anwenden,
    /// genau einmal schreiben. Nur auf Tippen, nie im Frame-Takt (CLAUDE.md
    /// "Der Spielstand wird einmal pro Run geschrieben" gilt sinngemaess:
    /// kein Schreiben in einer Schleife).
    ///
    /// Frisch laden statt `save` zu veraendern: `save` ist nur die Anzeige und
    /// koennte hinter einem Rundenende zurueckliegen.
    @discardableResult
    func change(_ rule: (inout SaveData) -> Bool) -> ChangeOutcome {
        var next = SaveSystem.shared.load()
        guard rule(&next) else { return .rejected }
        let written = SaveSystem.shared.save(next)
        save = next
        return written ? .saved : .unsaved
    }

    /// Fuer Aufrufe, die schon selbst schreiben (`SaveSystem.markCosmeticsSeen`).
    func reloadSave() {
        save = SaveSystem.shared.load()
    }

    /// - Parameter notice: Satz fuer die Zeile unter der Jagd (GameScene.ts
    ///   `startError`).
    func backToMenu(notice: String? = nil) {
        if let notice { boosts.show(notice) }
        SoundPlayer.shared.suspend()
        save = SaveSystem.shared.load()
        screen = .menu
        onMenuReturn?()
    }
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var account: AccountModel

    var body: some View {
        ZStack {
            Color(hex: PaletteHex.panel).ignoresSafeArea()
            switch account.phase {
            case .starting:
                // Hoechstens `startupSessionTimeoutOnlineMs` - danach steht
                // Menue oder Anmeldung.
                Color(hex: PaletteHex.panel).ignoresSafeArea()
            case .signedOut:
                // Seit ADR-0026 wird nur angemeldet gespielt: kein Weg ins
                // Menue an diesem Bildschirm vorbei.
                AccountView()
                    .transition(.opacity)
            case .needsPlayerName:
                // Apple/Google ohne Profil: erst der Spielername.
                PlayerNameStepView()
                    .transition(.opacity)
            case .signedIn:
                gameScreen
            }
        }
        .animation(.easeInOut(duration: PageStyle.pageFadeSec), value: account.phase)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var gameScreen: some View {
        ZStack {
            switch model.screen {
            case .menu:
                MenuView()
            case let .run(setup, id):
                RunView(setup: setup).id(id)
            case let .result(summary):
                ResultView(summary: summary)
            case let .boostedResult(outcome):
                BoostedResultView(outcome: outcome)
            case let .challengeResult(summary):
                ChallengeResultView(summary: summary)
            case .onlineDuel:
                OnlineDuelView()
            }
        }
    }
}
