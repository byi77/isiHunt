import Foundation

/// Was der Raumkanal meldet (TS `DuelChannelHandlers`).
public enum DuelRoomEvent: Sendable, Equatable {
    /// `ready` - nur noch Teil des Vertrags, der Ablauf haengt am Polling.
    case opponentReady
    /// Der Host hat die Talentphase geoeffnet (Serverzeit in ms).
    case talentDraftStarted(Double)
    /// Gemeinsame Startzeit (Serverzeit in ms).
    case startTimeSet(Double)
    /// Ein anderer Spieler ist nach der Karenzfrist nicht zurueckgekehrt;
    /// `-1`, wenn sein Presence-Schluessel unlesbar war.
    case opponentDisconnected(Int)
    case channelError(String)
    case opponentRoundResult(Int, DuelRoundResult)
    case opponentLiveState(Int, DuelLiveState)
    /// Namen je Spielerposition. `isFullSync` = vollstaendiger Presence-Stand
    /// (fehlende Namen duerfen alte ersetzen); sonst ein einzelner
    /// `player-info`-Eintrag, der nur ergaenzt.
    case playerNames([String?], isFullSync: Bool)
}

/// Der Realtime-Kanal eines Duellraums - Port von `subscribeToRoom` und den
/// `broadcast*`-Funktionen aus `NetworkDuelSystem.ts` (Zeilen 1420-1946).
///
/// Eine Instanz je Kanal statt Modulzustand wie im Web: Karenzfristen und
/// Diagnosemarken gehoeren so automatisch zum Kanal und koennen nicht in
/// den naechsten hineinlaufen (im Web per `clearPendingDisconnects` erzwungen).
public final class DuelRoomChannel: @unchecked Sendable {
    public let topic: String
    public let localPlayerIndex: Int

    private let lock = NSLock()
    private let scheduler: DuelScheduler
    private let log: @Sendable (DuelLogEntry) -> Void
    private let localName: String?
    private var onEvent: (@Sendable (DuelRoomEvent) -> Void)?
    private var channel: DuelChannel?
    private var pendingDisconnects: [String: DuelTimer] = [:]
    private var lastPresenceKeys: String?
    private var firstLiveLogged = false
    private var reportedLiveDrops: Set<String> = []
    private var closed = false

    /// Oeffnet und verbindet den Kanal `CODE:SEED`.
    ///
    /// - Parameters:
    ///   - localPlayerName: wird bereinigt; leer heisst ohne Namen in
    ///     Presence und ohne `player-info` (wie im Web).
    ///   - sharedChannelKey: der Raum-Seed. Leer faellt auf das Token zurueck.
    public init(
        backend: DuelBackend, code: String, localPlayerIndex: Int, localPlayerName: String,
        participantToken: String, sharedChannelKey: String,
        scheduler: DuelScheduler = SystemDuelScheduler(),
        log: @escaping @Sendable (DuelLogEntry) -> Void = { _ in },
        onEvent: @escaping @Sendable (DuelRoomEvent) -> Void
    ) {
        self.topic = DuelRules.roomTopic(code: code, sharedChannelKey: sharedChannelKey, participantToken: participantToken)
        self.localPlayerIndex = localPlayerIndex
        self.scheduler = scheduler
        self.log = log
        self.localName = DuelRules.cleanPlayerName(.string(localPlayerName))
        self.onEvent = onEvent
        let channel = backend.channel(
            topic: topic, options: DuelChannelOptions(isPrivate: true, presenceKey: String(localPlayerIndex))
        ) { [weak self] signal in self?.handle(signal) }
        lock.withLock { self.channel = channel }
        channel.subscribe()
    }

    deinit {
        for timer in pendingDisconnects.values { timer.cancel() }
    }

    // MARK: - Senden

    public func broadcastReady() { send(DuelEventName.ready, [:]) }

    public func broadcastTalentDraftStarted(_ startedAtMs: Double) {
        send(DuelEventName.talentDraftStart, ["startedAtMs": .number(startedAtMs)])
    }

    public func broadcastStartTime(_ startAtMs: Double) {
        send(DuelEventName.start, ["startAtMs": .number(startAtMs)])
    }

    /// Einmal direkt nach Rundenende; die verlaessliche Abgabe ist
    /// `DuelService.submitRoundResult`.
    public func broadcastRoundResult(playerIndex: Int, result: DuelRoundResult) {
        var payload: [String: RawJSON] = ["playerIndex": .number(Double(playerIndex))]
        payload.merge(result.json) { _, new in new }
        send(DuelEventName.roundResult, payload)
    }

    /// Zwischenstand im 400-ms-Takt - fluechtig, der naechste Takt liefert nach.
    public func broadcastLiveState(playerIndex: Int, state: DuelLiveState) {
        send(DuelEventName.live, [
            "playerIndex": .number(Double(playerIndex)), "score": .number(state.score),
            "activity": .string(state.activity.rawValue),
        ])
    }

    /// Verlaesst den Kanal und beendet alle Karenzfristen - wirft nie.
    public func unsubscribe() {
        let (channel, timers) = lock.withLock { () -> (DuelChannel?, [DuelTimer]) in
            closed = true
            onEvent = nil
            let timers = Array(pendingDisconnects.values)
            pendingDisconnects.removeAll()
            let channel = self.channel
            self.channel = nil
            return (channel, timers)
        }
        timers.forEach { $0.cancel() }
        channel?.unsubscribe()
    }

    private func send(_ event: String, _ payload: [String: RawJSON]) {
        guard let channel = lock.withLock({ self.channel }) else {
            log(DuelLogEntry(label: "duel:send/\(event)", detail: "kein aktiver Kanal - Nachricht verworfen", isError: true))
            return
        }
        let log = self.log
        channel.send(event: event, payload: payload) { error in
            if let error { log(DuelLogEntry(label: "duel:send/\(event)", detail: error, isError: true)) }
        }
    }

    /// Der eigene Name per Broadcast - Presence-Metadaten fehlten in realen
    /// Kanalstaenden; deshalb bei jedem `sync` und `join` erneut.
    private func broadcastLocalName() {
        guard let localName else { return }
        send(DuelEventName.playerInfo, ["playerIndex": .number(Double(localPlayerIndex)), "playerName": .string(localName)])
    }

    // MARK: - Empfangen

    private func emit(_ event: DuelRoomEvent) {
        guard let handler = lock.withLock({ closed ? nil : onEvent }) else { return }
        handler(event)
    }

    private func handle(_ signal: DuelChannelSignal) {
        guard !lock.withLock({ closed }) else { return }
        switch signal {
        case .status(let status, let message):
            handleStatus(status, message)
        case .broadcast(let event, let payload):
            handleBroadcast(event, payload.fields)
        case .presenceJoin(let key):
            // Der Gegenpart zur Karenz: kehrt derselbe Schluessel zurueck,
            // war das `leave` ein Kanalwechsel und kein Abbruch.
            guard key != String(localPlayerIndex) else { return }
            cancelPendingDisconnect(key)
            broadcastLocalName()
        case .presenceLeave(let key):
            // Presence meldet auch den eigenen Abgang beim Neuverbinden.
            guard key != String(localPlayerIndex) else { return }
            scheduleDisconnect(key)
        case .presenceSync(let state):
            let keys = state.keys.sorted().joined(separator: ",")
            emit(.playerNames(DuelRules.presencePlayerNames(state), isFullSync: true))
            broadcastLocalName()
            let changed = lock.withLock { () -> Bool in
                guard keys != lastPresenceKeys else { return false }
                lastPresenceKeys = keys
                return true
            }
            if changed {
                log(DuelLogEntry(
                    label: "duel:presence-sync", detail: keys.isEmpty ? "niemand anwesend" : "anwesend: \(keys)",
                    isError: false))
            }
        }
    }

    private func handleStatus(_ status: DuelChannelStatus, _ message: String?) {
        log(DuelLogEntry(
            label: "duel:kanalstatus", detail: message.map { "\(status.rawValue): \($0)" } ?? status.rawValue,
            isError: status != .subscribed))
        switch status {
        case .channelError, .timedOut:
            emit(.channelError(message ?? DuelRules.Message.channelStatusPrefix + status.rawValue))
        case .subscribed:
            guard let channel = lock.withLock({ self.channel }) else { return }
            var presence: [String: RawJSON] = ["online": .bool(true)]
            if let localName { presence["playerName"] = .string(localName) }
            let log = self.log
            // Ohne erfolgreiches `track` entsteht fuer die anderen nie ein
            // `join` - deshalb wird auch der Erfolg mitgeschrieben.
            channel.track(presence) { error in
                log(DuelLogEntry(label: "duel:presence-track", detail: error ?? "ok", isError: error != nil))
            }
            broadcastLocalName()
        case .closed:
            break
        }
    }

    private func handleBroadcast(_ event: String, _ payload: [String: RawJSON]) {
        switch event {
        case DuelEventName.ready:
            emit(.opponentReady)
        case DuelEventName.talentDraftStart:
            let startedAtMs = RawJSON.toNumber(payload["startedAtMs"])
            if startedAtMs.isFinite { emit(.talentDraftStarted(startedAtMs)) }
        case DuelEventName.start:
            let startAtMs = RawJSON.toNumber(payload["startAtMs"])
            if startAtMs.isFinite { emit(.startTimeSet(startAtMs)) }
        case DuelEventName.roundResult:
            guard let index = DuelRules.playerIndex(payload["playerIndex"]) else { return }
            emit(.opponentRoundResult(index, DuelRoundResult(
                score: DuelRules.numberOrZero(payload["score"]),
                bestCombo: DuelRules.numberOrZero(payload["bestCombo"]),
                totalCollected: DuelRules.numberOrZero(payload["totalCollected"]))))
        case DuelEventName.live:
            handleLive(payload)
        case DuelEventName.playerInfo:
            guard let index = DuelRules.playerIndex(payload["playerIndex"]),
                let name = DuelRules.cleanPlayerName(payload["playerName"])
            else { return }
            var names = [String?](repeating: nil, count: OnlineDuelConfig.maxPlayerCount)
            names[index] = name
            emit(.playerNames(names, isFullSync: false))
        default:
            break
        }
    }

    private func handleLive(_ payload: [String: RawJSON]) {
        // Der eigene Broadcast kommt auf demselben Kanal zurueck - der
        // einzige stille Verwurf, er tritt bei jedem eigenen Takt ein.
        guard let index = DuelRules.playerIndex(payload["playerIndex"]), index != localPlayerIndex else { return }
        let score = RawJSON.toNumber(payload["score"])
        guard score.isFinite, let activityText = payload["activity"]?.stringValue,
            let activity = DuelActivity(rawValue: activityText)
        else {
            let detail = (try? RawJSON.object(payload).stringified()) ?? ""
            logLiveDropOnce("unbrauchbare Nutzlast", detail)
            return
        }
        let first = lock.withLock { () -> Bool in
            defer { firstLiveLogged = true }
            return !firstLiveLogged
        }
        if first {
            log(DuelLogEntry(
                label: "duel:live-empfangen", detail: "erster Stand des Gegners: \(JS.numberToString(score))",
                isError: false))
        }
        emit(.opponentLiveState(index, DuelLiveState(score: score, activity: activity)))
    }

    /// Ein Grund je Kanal genuegt - der 400-ms-Takt fluetete sonst das Protokoll.
    private func logLiveDropOnce(_ reason: String, _ detail: String) {
        let fresh = lock.withLock { reportedLiveDrops.insert(reason).inserted }
        guard fresh else { return }
        log(DuelLogEntry(label: "duel:live-verworfen", detail: detail.isEmpty ? reason : "\(reason): \(detail)", isError: true))
    }

    // MARK: - Karenz

    /// Ein `leave` ist beim Wechsel Lobby -> Runde der Normalfall; erst wer
    /// nach der Karenz nicht zurueck ist, gilt als getrennt (Bericht 2026-08-25).
    private func scheduleDisconnect(_ key: String) {
        let alreadyPending = lock.withLock { pendingDisconnects[key] != nil }
        guard !alreadyPending else { return }
        log(DuelLogEntry(label: "duel:presence-leave", detail: "Schluessel \(key) - Karenz laeuft", isError: false))
        let timer = scheduler.after(OnlineDuelConfig.presenceGraceMs) { [weak self] in
            self?.disconnectExpired(key)
        }
        lock.withLock { pendingDisconnects[key] = timer }
    }

    private func disconnectExpired(_ key: String) {
        let stillPending = lock.withLock { pendingDisconnects.removeValue(forKey: key) != nil }
        guard stillPending else { return }
        log(DuelLogEntry(
            label: "duel:presence-weg", detail: "Schluessel \(key) - keine Rueckkehr, Trennung gemeldet", isError: true))
        let number = JSStringNumber.parse(key)
        let index = DuelRules.isInteger(number) ? Int(exactly: number) ?? OnlineDuelConfig.unknownPlayerIndex
            : OnlineDuelConfig.unknownPlayerIndex
        emit(.opponentDisconnected(index))
    }

    private func cancelPendingDisconnect(_ key: String) {
        let pending = lock.withLock { pendingDisconnects.removeValue(forKey: key) }
        log(DuelLogEntry(
            label: "duel:presence-join",
            detail: pending == nil ? "Schluessel \(key) - angemeldet (join)"
                : "Schluessel \(key) - zurueck (join), Karenz aufgehoben",
            isError: false))
        pending?.cancel()
    }
}
