import Foundation

/// `KeyValueStore` ueber einem `SaveStorage` - damit die Effekt-Sitzung im
/// selben Speicher liegt wie Spielstand und Outbox (in der App die
/// UserDefaults) und einen Neustart ueberlebt wie im Web `localStorage`.
public final class SaveStorageKeyValueStore: KeyValueStore, @unchecked Sendable {
    private let storage: SaveStorage

    public init(_ storage: SaveStorage) {
        self.storage = storage
    }

    public func string(forKey key: String) -> String? { (try? storage.read(key)) ?? nil }
    public func set(_ value: String, forKey key: String) throws { try storage.write(value, for: key) }
    public func remove(forKey key: String) throws { try storage.remove(key) }
}

/// Bestaetigter Start: die Runde samt den Laufeffekten, die mit ihr gelten.
public struct BoostedLaunch: Sendable, Equatable {
    public let run: BoostedRunStart
    public let effects: RunEffects?
}

/// Was eine Buchung gebracht hat - Grundlage der Ergebnisseite.
public struct BoostedFinishReport: Sendable, Equatable {
    public let settlement: BoostedRunSettlement
    public let factor: Double
    public let input: BoostedRunFinishInput
    public let worldId: String?
    /// Spielstand vor und nach der Uebernahme des Profils.
    public let before: SaveData
    public let after: SaveData
}

public enum BoostedFinishResult: Sendable, Equatable {
    case settled(BoostedFinishReport)
    /// Nicht gebucht, aber wiederholbar - der Auftrag bleibt liegen.
    case pending(String)
    /// Endgueltige Absage; der Auftrag ist geraeumt.
    case lost(String)
    case nothingPending
    /// Ein anderer Aufruf bucht gerade denselben Auftrag.
    case inProgress
}

/// XP-Bonusrunden und Laufeffekte ueber die Edge-Funktion `boosted-run` -
/// Port von `CloudSystem.ts` (`fetchBoostBalance`, `startBoostedRun`,
/// `finishBoostedRun`, `abandonBoostedRun`, `startRewardEffectRun`),
/// `BoostedRunSession.ts` und den Ablaeufen aus `WorldInfoScene.ts` und
/// `ResultScene.ts`. Gleiches Muster wie `RewardCodeRedemption`: erst
/// ablegen, dann senden; nur bekannte Codes mit `retryable: false` raeumen
/// eine Ablage (ADR-0047).
///
/// Was der Server garantiert (`phase_2_60_boosted_runs.sql`):
///
/// - `start` ist je Request-ID idempotent: Eine bekannte ID liefert dieselbe
///   Runde, ohne erneut abzubuchen. Deshalb bleibt der Start abgelegt, bis
///   die Runde wirklich losgeht.
/// - `finish` bucht genau einmal: Ein zweiter Aufruf mit demselben Inhalt
///   (Fingerabdruck) liefert die erste Buchung, ein anderer Inhalt `conflict`.
///   Deshalb wird der Abschluss vor dem Senden abgelegt und unveraendert
///   wiederholt.
///
/// Abweichungen vom Web:
///
/// - Ablagen je Konto statt einer fuer das Geraet.
/// - Endgueltige Absagen und ein Start, dessen Runde schon vorbei ist,
///   raeumen die Ablage; das Web liess sie liegen und bot sie ewig wieder an.
/// - Ein liegengebliebener Abschluss (App beendet vor der Buchung) wird beim
///   naechsten Start und bei jeder Rueckkehr ins Menue erneut gesendet
///   (`finish`). Gefahrlos, weil der Server ihn per Fingerabdruck nur einmal
///   bucht; das Web wartete, bis der Spieler zufaellig die Ergebnisseite sah.
/// - Laufeffekte: Ohne Netz (oder ohne Verbindung zum Server) startet die
///   Jagd ohne Effekte, statt wie im Web gar nicht. Verloren geht nichts: Die
///   Request-ID bleibt abgelegt, und ein spaeterer Start holt dieselben
///   Effekte ab.
public final class BoostedRunService: @unchecked Sendable {
    private let flow: AccountFlow
    private let storage: SaveStorage
    /// Die Effekt-Sitzung (Port von `RewardEffectRunSession.ts`).
    public let effectSession: RewardEffectRunSession
    private let makeUuid: @Sendable () -> String
    private let lock = NSLock()
    private var finishing = Set<String>()

    public init(flow: AccountFlow, storage: SaveStorage,
                makeUuid: @escaping @Sendable () -> String = { UUID().uuidString.lowercased() })
    {
        self.flow = flow
        self.storage = storage
        self.makeUuid = makeUuid
        effectSession = RewardEffectRunSession(store: SaveStorageKeyValueStore(storage), makeUuid: makeUuid)
    }

    // MARK: Ablage (BoostedRunSession.ts)

    static func startKey(_ account: String) -> String { BoostedRunConfig.pendingStartKeyPrefix + account }
    static func finishKey(_ account: String) -> String { BoostedRunConfig.pendingFinishKeyPrefix + account }

    private func read<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let raw = try? storage.read(key) else { return nil }
        return try? JSONDecoder().decode(type, from: Data(raw.utf8))
    }

    private func write<T: Encodable>(_ value: T, key: String) -> Bool {
        guard let data = try? JSONEncoder().encode(value) else { return false }
        return (try? storage.write(String(decoding: data, as: UTF8.self), for: key)) != nil
    }

    /// TS `readPendingStart`: nur fuer diese Welt und mit gueltiger ID.
    public func pendingStart(account: String, worldId: String) -> PendingBoostedStart? {
        lock.withLock {
            guard let value = read(PendingBoostedStart.self, key: Self.startKey(account)),
                value.worldId == worldId, RewardCodeRules.isRequestId(value.requestId)
            else { return nil }
            return value
        }
    }

    /// `readPendingStart(worldId) ?? prepareStart(worldId)`. `nil`, wenn die
    /// neue ID nicht gesichert werden konnte - dann wird nicht gesendet: Ein
    /// Start, dessen Antwort verloren geht, liesse sich sonst nicht mehr
    /// derselben Abbuchung zuordnen.
    func prepareStart(account: String, worldId: String) -> PendingBoostedStart? {
        if let existing = pendingStart(account: account, worldId: worldId) { return existing }
        let pending = PendingBoostedStart(worldId: worldId, requestId: makeUuid())
        return lock.withLock { write(pending, key: Self.startKey(account)) ? pending : nil }
    }

    func clearStart(account: String, requestId: String) {
        lock.withLock {
            guard read(PendingBoostedStart.self, key: Self.startKey(account))?.requestId == requestId else { return }
            try? storage.remove(Self.startKey(account))
        }
    }

    /// TS `readPendingFinish`: Runde und Auftrag muessen zusammengehoeren.
    public func pendingFinish(account: String) -> PendingBoostedFinish? {
        lock.withLock { readFinish(account: account) }
    }

    private func readFinish(account: String) -> PendingBoostedFinish? {
        guard let value = read(PendingBoostedFinish.self, key: Self.finishKey(account)),
            RewardCodeRules.isRequestId(value.run.runId), value.run.runId == value.input.runId
        else { return nil }
        return value
    }

    /// GameScene.ts `endRun`: vor dem Wechsel zum Ergebnis sichern.
    public func savePendingFinish(account: String, _ value: PendingBoostedFinish) -> Bool {
        lock.withLock { write(value, key: Self.finishKey(account)) }
    }

    func clearFinish(account: String, runId: String) {
        lock.withLock {
            guard readFinish(account: account)?.run.runId == runId else { return }
            try? storage.remove(Self.finishKey(account))
        }
    }

    /// Konto geloescht: Offene Auftraege gehoeren zu niemandem mehr.
    public func clearAll(account: String) {
        lock.withLock {
            try? storage.remove(Self.startKey(account))
            try? storage.remove(Self.finishKey(account))
        }
        try? SaveStorageKeyValueStore(storage).remove(forKey: RewardEffectRunSession.keyPrefix + account)
    }

    // MARK: Bestand (fetchBoostBalance)

    /// `nil`, wenn der Bestand nicht gelesen werden konnte.
    public func fetchBalance() async -> BoostBalance? {
        let backend = flow.backend
        let query = BoostedRunRules.balanceQuery
        guard let rows = try? await flow.call({ try await backend.select(query) }) else { return nil }
        return BoostedRunRules.balance(rows: rows)
    }

    // MARK: Start (WorldInfoScene.startBoostedMode)

    public func start(session: AccountSession, worldId: String,
                      online: Bool) async -> Result<BoostedLaunch, AccountFailure>
    {
        let account = session.userId
        guard online else { return .failure(AccountFailure(.offline, BoostedRunText.offline)) }
        // Wie das Web: Der Server bucht den Abschluss in den Profilstand -
        // was noch wartet, soll vorher dort sein.
        await flow.sync.flush()
        if flow.outbox.hasPendingData(account: account) {
            return .failure(AccountFailure(.pendingUpload, BoostedRunText.pendingUpload))
        }
        guard let pending = prepareStart(account: account, worldId: worldId) else {
            return .failure(AccountFailure(.server, BoostedRunText.storageFailed))
        }
        let response: FunctionResponse
        do {
            response = try await invoke(BoostedRunRules.startBody(worldId: worldId, requestId: pending.requestId))
        } catch {
            return .failure(Self.transportFailure(for: error))
        }
        switch BoostedRunRules.classifyStart(response) {
        case .started(let run):
            // Wie das Web: Die Bonusrunde startet auch die Laufeffekte. Scheitert
            // das, bleibt der Start abgelegt - der naechste Tipp bekommt
            // dieselbe Runde, ohne ein zweites Recht zu verbrauchen.
            switch await startEffects(session: session, worldId: worldId, online: online) {
            case .failure(let failure): return .failure(failure)
            case .success(let effects):
                clearStart(account: account, requestId: pending.requestId)
                return .success(BoostedLaunch(run: run, effects: effects))
            }
        case .ended:
            clearStart(account: account, requestId: pending.requestId)
            return .failure(AccountFailure(.rejected, BoostedRunText.alreadyEnded))
        case .finalRejection(let code):
            // Fuer diese Request-ID gibt es keine Runde - abgebucht ist nichts.
            clearStart(account: account, requestId: pending.requestId)
            return .failure(AccountFailure(.rejected, BoostedRunText.rejection(code: code)))
        case .unauthorized:
            return .failure(AccountFailure(.session, AccountText.sessionLost))
        case .retryable(let code):
            return .failure(AccountFailure(.server, BoostedRunText.rejection(code: code)))
        }
    }

    // MARK: Laufeffekte (startRewardEffectRun)

    private final class TransportNote: @unchecked Sendable {
        private let lock = NSLock()
        private var failure: BackendFailure?
        var value: BackendFailure? { lock.withLock { failure } }
        func set(_ value: BackendFailure) { lock.withLock { failure = value } }
    }

    /// Effekte fuer den Start einer Solo-Jagd. `nil` heisst: ohne Effekte
    /// starten.
    public func startEffects(session: AccountSession, worldId: String,
                             online: Bool) async -> Result<RunEffects?, AccountFailure>
    {
        let note = TransportNote()
        let result = await effectSession.start(accountId: session.userId, worldId: worldId) { [self] requestId in
            guard online else {
                note.set(.unreachable)
                return .failure(BoostedRunText.offline)
            }
            do {
                let response = try await invoke(BoostedRunRules.effectsBody(worldId: worldId, requestId: requestId))
                switch BoostedRunRules.classifyEffects(response) {
                case .effects(let effects): return .ok(effects)
                case .failure(let message): return .failure(message)
                }
            } catch {
                note.set(error as? BackendFailure ?? .invalidResponse)
                return .failure(Self.transportFailure(for: error).message)
            }
        }
        switch result {
        case .ok(let effects): return .success(effects)
        case .failure(let message):
            if note.value == .unreachable { return .success(nil) }
            return .failure(AccountFailure(.server, message))
        }
    }

    /// GameScene.ts `startRun`: verbraucht die abgelegten Effekte.
    public func consumeEffects(account: String?, worldId: String, effects: RunEffects?) -> Bool {
        effectSession.consume(accountId: account, worldId: worldId, effects: effects)
    }

    // MARK: Abbruch (GameScene.abortRun)

    /// Ohne Rueckerstattung; `false`, wenn der Server es nicht bestaetigt hat.
    /// Bleibt die Runde dann aktiv, laeuft sie nach der Serverfrist ab.
    @discardableResult
    public func abandon(runId: String) async -> Bool {
        guard let response = try? await invoke(BoostedRunRules.abandonBody(runId: runId)) else { return false }
        guard response.isSuccess, response.body?["ok"] == .bool(true) else { return false }
        return response.body?["status"] == .string("abandoned") || response.body?["status"] == .string("expired")
    }

    // MARK: Abschluss (ResultScene.createBoostedResult)

    /// Sendet den abgelegten Abschluss, laedt danach den Profilstand und
    /// uebernimmt ihn. Die Ablage wird erst geraeumt, wenn beides geklappt
    /// hat - ein erneuter Abschluss ist gefahrlos (siehe oben).
    ///
    /// - Parameter fallback: der Auftrag aus dem Arbeitsspeicher, falls er
    ///   nicht gesichert werden konnte (Web: `pending?.input ?? data.boostedFinish`).
    public func finish(session: AccountSession, online: Bool,
                       fallback: PendingBoostedFinish? = nil) async -> BoostedFinishResult
    {
        let account = session.userId
        guard lock.withLock({ finishing.insert(account).inserted }) else { return .inProgress }
        defer { lock.withLock { _ = finishing.remove(account) } }
        guard let pending = pendingFinish(account: account) ?? fallback else { return .nothingPending }
        guard online else { return .pending(BoostedRunText.offline) }

        let before = flow.saveSystem.load()
        let response: FunctionResponse
        do {
            response = try await invoke(BoostedRunRules.finishBody(pending.input))
        } catch {
            return .pending(Self.transportFailure(for: error).message)
        }
        switch BoostedRunRules.classifyFinish(response) {
        case .settled(let settlement):
            guard let after = await reloadProfile() else { return .pending(BoostedRunText.profileReloadFailed) }
            clearFinish(account: account, runId: pending.run.runId)
            return .settled(BoostedFinishReport(
                settlement: settlement, factor: pending.run.factor, input: pending.input, worldId: pending.worldId,
                before: before, after: after))
        case .finalRejection(let code):
            clearFinish(account: account, runId: pending.run.runId)
            return .lost(BoostedRunText.bookingLost(BoostedRunText.finishRejection(code: code)))
        case .unauthorized:
            return .pending(AccountText.sessionLost)
        case .retryable(let code):
            return .pending(BoostedRunText.rejection(code: code))
        }
    }

    private func reloadProfile() async -> SaveData? {
        let backend = flow.backend
        guard let raw = try? await flow.call({ try await backend.rpc("get_profile_progress", params: [:]) }),
            let remote = ProfileSync.normalize(raw)
        else { return nil }
        // Ein lokaler Teststand wird nie mit dem Server abgeglichen.
        if flow.saveSystem.isTestProfileActive() { return flow.saveSystem.load() }
        return flow.saveSystem.adoptProfileProgress(remote.data)
    }

    // MARK: Netz

    private func invoke(_ body: [String: RawJSON]) async throws -> FunctionResponse {
        let backend = flow.backend
        return try await flow.call { try await backend.invokeFunction(BoostedRunConfig.function, body: body) }
    }

    static func transportFailure(for error: Error) -> AccountFailure {
        switch error as? BackendFailure {
        case .unreachable?: AccountFailure(.offline, BoostedRunText.offline)
        case .missingSession?: AccountFailure(.session, AccountText.sessionLost)
        case .notConfigured?: AccountFailure(.server, AccountText.notConfigured)
        case .timeout?, .rejected?, .invalidResponse?, nil: AccountFailure(.server, BoostedRunText.timeout)
        }
    }
}
