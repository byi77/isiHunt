import Foundation
import IsiHuntCore

/// Was eine Solo-Jagd vom Server mitbringt: Laufeffekte und/oder eine
/// XP-Bonusrunde. `nil` im `RunSetup` heisst: normaler Lauf.
struct RunBoost {
    let accountId: String
    /// Ausschliesslich vom serverbestaetigten Effektstart geliefert.
    let effects: IsiHuntCore.RunEffects?
    /// Serverbestaetigte Bonusrunde; ihr Recht ist bereits verbraucht.
    let run: BoostedRunStart?
    let service: BoostedRunService

    /// GameScene.ts `startRun`: Effekte werden erst am Ende des Countdowns
    /// verbraucht. Hat das Konto gewechselt oder laesst sich der Verbrauch
    /// nicht sichern, startet der Lauf nicht - lieber kein Bonus als ein
    /// doppelter.
    func mayStart(worldId: String) -> Bool {
        guard let effects else { return true }
        return ProgressOutbox.shared.activeAccountId == accountId
            && service.consumeEffects(account: accountId, worldId: worldId, effects: effects)
    }

    /// GameScene.ts `abortRun`: Die Bonusrunde endet ohne Rueckerstattung.
    func abandonRun() {
        guard let run else { return }
        let service = service
        Task {
            if !(await service.abandon(runId: run.runId)) {
                print("[BoostedRun] Abbruch nicht bestaetigt - die Runde laeuft serverseitig ab")
            }
        }
    }
}

/// Startknopf der Bonusrunde im Menue - WorldInfoScene.ts
/// `offerBoostedRun`/`startBoostedMode` und der Effektstart aus `startMode`.
///
/// Nur Solo-Jagd: Tageslauf, Endlos und Duelle bekommen weder Effekte noch
/// Bonusrunden (wie im Web, `mode: 'solo'` in Phase 2.60).
@MainActor
final class RunBoostModel: ObservableObject {
    /// Bestand der Bonusrechte - `nil`, solange unbekannt (offline, Fehler).
    @Published private(set) var balance: BoostBalance?
    @Published private(set) var busy = false
    /// Zeile unter den Startknoepfen: laufend oder Fehler.
    @Published private(set) var status: AccountStatus?

    weak var account: AccountModel?

    /// Angemeldet, Server vorhanden, kein lokaler Teststand: Rechte des
    /// Kontos fuer einen Lauf auszugeben, der nie hochgeladen wird, waere
    /// Verschwendung.
    private var service: (BoostedRunService, AccountSession)? {
        guard let account, let service = account.boostedRuns, let session = account.currentSession,
            !SaveSystem.shared.isTestProfileActive()
        else { return nil }
        return (service, session)
    }

    func clearStatus() {
        status = nil
    }

    func show(_ text: String) {
        status = AccountStatus(text: text, tone: .warning)
    }

    /// `fetchBoostBalance` beim Erscheinen des Menues.
    func refresh() {
        guard let (service, _) = self.service else {
            balance = nil
            return
        }
        Task {
            let fetched = await service.fetchBalance()
            balance = fetched
        }
    }

    /// Beschriftung des Bonusknopfs fuer diese Welt, `nil` ohne Knopf. Ein
    /// offener Start zaehlt mit: Sein Recht ist womoeglich schon abgebucht,
    /// der Bestand steht dann auf 0, und genau dieser Start muss sich wieder
    /// aufnehmen lassen.
    func offerLabel(worldId: String) -> String? {
        guard let (service, session) = self.service else { return nil }
        let remaining = balance?.remaining ?? 0
        if remaining > 0 {
            return BoostedRunText.offerLabel(factor: balance?.nextFactor ?? BoostedRunConfig.minimumFactor,
                                             remaining: remaining)
        }
        return service.pendingStart(account: session.userId, worldId: worldId) != nil
            ? BoostedRunText.resumeLabel : nil
    }

    /// WorldInfoScene.ts `startMode('jagd')`: Effekte holen, dann starten.
    /// Ohne Konto oder Server unveraendert ein normaler Lauf.
    func prepareSolo(worldId: String) async -> Result<RunBoost?, AccountFailure> {
        guard !busy else { return .failure(AccountFailure(.validation, BoostedRunText.reserving)) }
        guard let (service, session) = self.service, let account else { return .success(nil) }
        busy = true
        defer { busy = false }
        status = nil
        let result = await service.startEffects(session: session, worldId: worldId, online: account.isOnline)
        guard account.currentSession?.userId == session.userId else {
            return .failure(AccountFailure(.session, AccountText.sessionLost))
        }
        switch result {
        case .failure(let failure):
            show(failure.message)
            return .failure(failure)
        case .success(let effects):
            return .success(effects.map {
                RunBoost(accountId: session.userId, effects: $0, run: nil, service: service)
            })
        }
    }

    /// WorldInfoScene.ts `startBoostedMode`.
    func prepareBoosted(worldId: String) async -> RunBoost? {
        guard !busy, let (service, session) = self.service, let account else { return nil }
        busy = true
        defer { busy = false }
        status = AccountStatus(text: BoostedRunText.reserving, tone: .working)
        let result = await service.start(session: session, worldId: worldId, online: account.isOnline)
        // Auch eine Absage kann die Outbox hochgeladen haben.
        account.onSaveChanged?()
        refresh()
        guard account.currentSession?.userId == session.userId else {
            status = nil
            return nil
        }
        switch result {
        case .failure(let failure):
            show(failure.message)
            return nil
        case .success(let launch):
            status = nil
            return RunBoost(accountId: session.userId, effects: launch.effects, run: launch.run, service: service)
        }
    }
}
