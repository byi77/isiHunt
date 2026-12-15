#if DEBUG
import Foundation
import IsiHuntCore

/// Nachgebautes Online-Duell mit Bots - nur im Debug-Build.
///
/// Warum es den braucht: Der Server ist Produktion, und ein Duell braucht
/// ein zweites Geraet. So laesst sich die ganze Kette - Lobby, Einladung,
/// Talentphase, Countdown, Live-Stand, Ergebnis, Rematch - im Simulator
/// allein durchspielen. Die Bots sprechen dieselben RPCs und Kanal-
/// Nachrichten wie ein Web-Client; die Regeln dahinter sind nur so weit
/// nachgebaut, wie die Vorfuehrung sie braucht.
///
/// Eingeschaltet per Startargument, z. B.
/// `xcrun simctl launch <Geraet> io.github.byi77.isihunt.native -IsiHuntAccountDemo signedIn -IsiHuntDuelDemo host`.
enum DuelDemo: String, CaseIterable {
    /// Drei Bots stehen in der Lobby; wer eingeladen wird, nimmt an.
    case host
    /// Ein Bot laedt nach zwei Sekunden ein und ist Host des Raums.
    case guest
    /// Wie `host`, aber alle drei Bots nehmen an - Vierer-Duell.
    case full
    /// Kein Netz: jeder Aufruf scheitert, Kanaele melden Fehler.
    case offline
    /// Wie `host`, aber der erste Bot steigt mitten in der Runde aus
    /// (`left`, dann Presence-Abgang) - zu zweit Sieg durch Aufgabe, mit
    /// mehr Bots spielen die uebrigen weiter.
    case leave

    static let argument = "-IsiHuntDuelDemo"

    static var current: DuelDemo? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: argument), arguments.indices.contains(index + 1) else { return nil }
        return DuelDemo(rawValue: arguments[index + 1])
    }
}

/// Zeiten der Vorfuehrung - bewusst kurz, damit man nicht wartet.
private enum DemoTiming {
    static let acceptDelay: TimeInterval = 1.5
    static let inviteDelay: TimeInterval = 2
    static let talentDelay: TimeInterval = 3
    static let liveInterval: TimeInterval = OnlineDuelConfig.scoreBroadcastIntervalMs / 1_000
    /// Punkte je Live-Takt, je Bot leicht verschieden.
    static let scorePerTick: [Double] = [9, 12, 15]
    static let botNames = ["Mira", "Tobi", "Ole"]
    /// Ab Rundenstart, bis der erste Bot in `leave` aussteigt.
    static let leaveAfterMs: Double = 12_000
}

final class DebugDuelBackend: DuelBackend, @unchecked Sendable {
    private struct Room {
        var code: String
        var seed: String
        var worldId: String
        var players: [Int: String] = [:]
        var tokens: [Int: String] = [:]
        var drafts: [Int: [String: RawJSON]] = [:]
        var talentReady: Set<Int> = []
        var results: [Int: RawJSON] = [:]
        var rematchReady: Set<Int> = []
        var matchNumber = 1
        var talentStartedAt: Double?
        var startAt: Double?
        var expired = false
    }

    private let demo: DuelDemo
    private let localName: String
    private let lock = NSRecursiveLock()
    private var room: Room?
    private var invitation: (id: String, from: String)?
    private var channels: [DemoChannel] = []
    private var botTimers: [Timer] = []
    private var counter = 0

    init(demo: DuelDemo, localName: String) {
        self.demo = demo
        self.localName = localName
        if demo == .guest {
            after(DemoTiming.inviteDelay) { [weak self] in self?.botInvites() }
        }
    }

    private var now: Double { Date().timeIntervalSince1970 * 1_000 }

    private func hex(_ length: Int) -> String {
        counter += 1
        return String((0..<length).map { index in
            Array("0123456789abcdef")[(counter * 7 + index * 13) % 16]
        })
    }

    /// Ein gueltiger Code (ohne I, L, O) - sonst verwuerfe die Outbox das
    /// Ergebnis als unlesbar.
    private func demoCode() -> String {
        counter += 1
        return DuelRules.roomCode(bytes: (0..<OnlineDuelConfig.roomCodeLength).map { UInt8((counter * 31 + $0 * 17) % 256) })
    }

    private func iso(_ ms: Double) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: Date(timeIntervalSince1970: ms / 1_000))
    }

    /// Bot-Reaktionen laufen im Zeitraffer der UI-Tests mit (`DebugTimeScale`).
    private func after(_ seconds: TimeInterval, _ action: @escaping @Sendable () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds / DebugTimeScale.factor) { action() }
    }

    private func log(_ text: String) { print("[DemoDuel] \(text)") }

    // MARK: - RPC

    func rpc(_ function: String, params: [String: RawJSON]) async throws -> RawJSON {
        log(function)
        if demo == .offline { throw BackendFailure.unreachable }
        try? await Task.sleep(nanoseconds: 150_000_000)
        return try lock.withLock { try handle(function, params) }
    }

    // swiftlint:disable:next cyclomatic_complexity function_body_length
    private func handle(_ function: String, _ params: [String: RawJSON]) throws -> RawJSON {
        func reject(_ message: String) -> DuelRPCRejection { DuelRPCRejection(code: "P0001", message: message) }
        switch function {
        case "get_server_time":
            return .string(iso(now))

        case "create_duel_invitation":
            let target = params["p_target_player_name"]?.stringValue ?? ""
            var hostToken = ""
            if room == nil || room?.expired == true {
                var fresh = Room(code: demoCode(), seed: hex(64), worldId: params["p_world_id"]?.stringValue ?? "")
                hostToken = hex(64)
                fresh.players[0] = localName
                fresh.tokens[0] = hostToken
                room = fresh
            }
            let id = "demo-\(hex(6))"
            after(DemoTiming.acceptDelay) { [weak self] in self?.botAccepts(target) }
            return .object([
                "invitationId": .string(id), "code": .string(room!.code), "seed": .string(room!.seed),
                "worldId": .string(room!.worldId), "participantToken": .string(hostToken),
                "inviterName": .string(localName), "expiresAt": .string(iso(now + 90_000)),
            ])

        case "list_duel_invitations":
            guard let invitation, let room else { return .array([]) }
            return .array([.object(["id": .string(invitation.id), "inviter_name": .string(invitation.from),
                                    "world_id": .string(room.worldId), "expires_at": .string(iso(now + 90_000))])])

        case "accept_duel_invitation":
            guard var current = room, invitation != nil else { throw reject("Einladung nicht mehr gueltig") }
            invitation = nil
            let token = hex(64)
            current.players[1] = localName
            current.tokens[1] = token
            room = current
            broadcastToLocal(event: DuelEventName.playerInfo, payload: ["playerIndex": .number(0), "playerName": .string(current.players[0]!)])
            after(DemoTiming.talentDelay) { [weak self] in self?.botHostStartsTalent() }
            return .array([.object([
                "code": .string(current.code), "seed": .string(current.seed), "world_id": .string(current.worldId),
                "participant_token": .string(token), "match_number": .number(Double(current.matchNumber)),
                "player_index": .number(1), "player_count": .number(2), "max_players": .number(4),
            ])])

        case "decline_duel_invitation", "cancel_duel_invitation", "mark_duel_ready":
            invitation = nil
            return .bool(true)

        case "get_duel_lobby_state":
            guard let room, !room.expired else { throw reject("Raum nicht gefunden oder abgelaufen") }
            let phase = room.startAt != nil ? "started" : room.talentStartedAt != nil ? "talent" : "open"
            return .object([
                "code": .string(room.code), "phase": .string(phase), "playerCount": .number(Double(room.players.count)),
                "maxPlayers": .number(4),
                "slots": .array((0..<4).map { index in
                    .object(["index": .number(Double(index)),
                             "state": .string(room.players[index] == nil ? "free" : room.talentReady.contains(index) ? "ready" : "connected"),
                             "playerName": room.players[index].map(RawJSON.string) ?? .null,
                             "talentReady": .bool(room.talentReady.contains(index))])
                }),
                "pendingInvitations": .array([]),
            ])

        case "get_duel_room":
            guard let room, !room.expired else { return .array([]) }
            let results = (0..<4).map { room.results[$0] ?? .null }
            return .array([.object([
                "seed": .string(room.seed), "world_id": .string(room.worldId),
                "match_number": .number(Double(room.matchNumber)), "guest_joined": .bool(room.players.count > 1),
                "host_talent_draft": .object(room.drafts[0] ?? [:]), "guest_talent_draft": .object(room.drafts[1] ?? [:]),
                "talent_draft_started_at": room.talentStartedAt.map { .string(iso($0)) } ?? .null,
                "talent_ready_count": .number(Double(room.talentReady.count)),
                "start_at": room.startAt.map { .string(iso($0)) } ?? .null,
                "host_result": results[0], "guest_result": results[1],
                "player_count": .number(Double(room.players.count)), "max_players": .number(4),
                "player_results": .array(results),
            ])])

        case "start_duel_talent_draft":
            guard var current = room else { throw reject("Raum nicht gefunden oder abgelaufen") }
            guard current.players.count >= 2 else { throw reject("Mindestens zwei Spieler benoetigt") }
            let started = current.talentStartedAt ?? now
            current.talentStartedAt = started
            room = current
            after(DemoTiming.talentDelay) { [weak self] in self?.botsConfirmTalent() }
            return .string(iso(started))

        case "submit_duel_talent_draft":
            guard var current = room, let index = slot(params) else { throw reject("Duell-Teilnehmer nicht autorisiert") }
            current.talentReady.insert(index)
            current.drafts[index] = params["p_draft"]?.fields ?? [:]
            room = current
            if index != 0 { after(1) { [weak self] in self?.botHostStartsRun() } }
            return .bool(true)

        case "set_duel_start_time":
            guard var current = room else { throw reject("Raum nicht gefunden oder abgelaufen") }
            guard current.talentReady.count == current.players.count else { throw reject("Noch nicht alle Talent-Builds bestaetigt") }
            let start = current.startAt ?? (now + OnlineDuelConfig.startLeadMs / DebugTimeScale.factor)
            current.startAt = start
            room = current
            scheduleBotRun(startAt: start)
            return .string(iso(start))

        case "submit_duel_result":
            guard var current = room, let index = slot(params) else { throw reject("Duell-Teilnehmer nicht autorisiert") }
            guard current.startAt != nil else { throw reject("Duell noch nicht gestartet") }
            current.results[index] = params["p_result"]
            room = current
            return .bool(true)

        case "request_duel_rematch":
            guard var current = room, let index = slot(params) else { throw reject("Duell-Teilnehmer nicht autorisiert") }
            guard current.players.count == OnlineDuelConfig.rematchPlayerCount else {
                throw reject("Rematch ist nur fuer zwei Spieler verfuegbar")
            }
            // Der Bot will immer noch einmal.
            current.rematchReady = [0, 1]
            current.drafts[index] = params["p_draft"]?.fields ?? [:]
            current.seed = hex(64)
            current.matchNumber += 1
            current.startAt = nil
            current.talentStartedAt = nil
            current.talentReady = []
            current.results = [:]
            current.rematchReady = []
            room = current
            if current.tokens[0] == nil {
                after(DemoTiming.talentDelay) { [weak self] in self?.botHostStartsTalent() }
            }
            return .object(["ready": .bool(true), "matchNumber": .number(Double(current.matchNumber)), "seed": .string(current.seed)])

        case "leave_duel_room":
            room?.expired = true
            stopBots()
            return .bool(true)

        default:
            throw DuelRPCRejection(code: OnlineDuelConfig.missingFunctionCode, message: "Could not find the function \(function)")
        }
    }

    private func slot(_ params: [String: RawJSON]) -> Int? {
        let token = params["p_participant_token"]?.stringValue
        return room?.tokens.first { $0.value == token }?.key
    }

    // MARK: - Bots

    private func botAccepts(_ target: String) {
        lock.withLock {
            guard var current = room, !current.expired, current.talentStartedAt == nil,
                let name = DemoTiming.botNames.first(where: { $0.lowercased() == target.lowercased() }),
                !current.players.values.contains(name),
                let free = (1..<OnlineDuelConfig.maxPlayerCount).first(where: { current.players[$0] == nil })
            else { return }
            current.players[free] = name
            room = current
            presenceJoin(key: String(free), name: name)
            let lobbyState = lobbyPresence()
            for channel in channels where channel.isActive && channel.topic == OnlineDuelConfig.lobbyTopic {
                channel.deliver(.presenceSync(lobbyState))
            }
            broadcastToLocal(event: DuelEventName.playerInfo, payload: ["playerIndex": .number(Double(free)), "playerName": .string(name)])
            if demo == .full {
                for other in DemoTiming.botNames where !current.players.values.contains(other) {
                    after(DemoTiming.acceptDelay) { [weak self] in self?.botAccepts(other) }
                    break
                }
            }
        }
    }

    private func botInvites() {
        lock.withLock {
            let host = DemoTiming.botNames[0]
            var fresh = Room(code: demoCode(), seed: hex(64), worldId: "silberhain")
            fresh.players[0] = host
            room = fresh
            invitation = (id: "demo-\(hex(6))", from: host)
            broadcastToLobby(event: DuelEventName.invitation,
                             payload: ["invitationId": .string(invitation!.id), "targetPlayerName": .string(localName)])
            presenceJoin(key: "0", name: host)
        }
    }

    private func botHostStartsTalent() {
        lock.withLock {
            guard var current = room, current.tokens[0] == nil, current.talentStartedAt == nil else { return }
            current.talentStartedAt = now
            room = current
            broadcastToLocal(event: DuelEventName.talentDraftStart, payload: ["startedAtMs": .number(current.talentStartedAt!)])
            after(DemoTiming.talentDelay) { [weak self] in self?.botsConfirmTalent() }
        }
    }

    private func botsConfirmTalent() {
        lock.withLock {
            guard var current = room else { return }
            for index in current.players.keys where current.tokens[index] == nil {
                current.talentReady.insert(index)
                current.drafts[index] = ["reach": .number(3), "swiftness": .number(4), "luck": .number(3)]
            }
            room = current
        }
        botHostStartsRun()
    }

    /// Ist der Bot Host, setzt er die Startzeit, sobald alle bestaetigt haben.
    private func botHostStartsRun() {
        lock.withLock {
            guard var current = room, current.tokens[0] == nil, current.startAt == nil,
                current.talentReady.count == current.players.count
            else { return }
            let start = now + OnlineDuelConfig.startLeadMs / DebugTimeScale.factor
            current.startAt = start
            room = current
            broadcastToLocal(event: DuelEventName.start, payload: ["startAtMs": .number(start)])
            scheduleBotRun(startAt: start)
        }
    }

    private func scheduleBotRun(startAt: Double) {
        let bots = (room?.players ?? [:]).filter { room?.tokens[$0.key] == nil }.keys.sorted()
        let delay = Swift.max(0, (startAt - now) / 1_000)
        // Zeitraffer der UI-Tests: Die Bots enden zusammen mit der lokalen Runde.
        let end = startAt + Double(ChallengeConfig.durationMs) / DebugTimeScale.factor
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            var scores = [Int: Double]()
            var leaver = self.demo == .leave ? bots.first : nil
            var remaining = bots
            let timer = Timer.scheduledTimer(withTimeInterval: DemoTiming.liveInterval, repeats: true) { [weak self] timer in
                guard let self else { return timer.invalidate() }
                let finished = self.now >= end
                if let index = leaver, self.now >= startAt + DemoTiming.leaveAfterMs / DebugTimeScale.factor {
                    leaver = nil
                    remaining.removeAll { $0 == index }
                    self.botLeaves(index, score: scores[index] ?? 0)
                }
                for (offset, index) in bots.enumerated() where remaining.contains(index) {
                    scores[index, default: 0] += DemoTiming.scorePerTick[offset % DemoTiming.scorePerTick.count]
                    self.broadcastToLocal(event: DuelEventName.live, payload: [
                        "playerIndex": .number(Double(index)), "score": .number(scores[index]!),
                        "activity": .string(finished ? DuelActivity.finished.rawValue : DuelActivity.playing.rawValue),
                    ])
                }
                guard finished else { return }
                timer.invalidate()
                self.botsFinish(remaining, scores)
            }
            self.lock.withLock { self.botTimers.append(timer) }
        }
    }

    private func botsFinish(_ bots: [Int], _ scores: [Int: Double]) {
        lock.withLock {
            guard var current = room, !current.expired else { return }
            for index in bots {
                let result = DuelRoundResult(score: scores[index] ?? 0, bestCombo: 4, totalCollected: 60, durationMs: Double(ChallengeConfig.durationMs))
                current.results[index] = .object(result.json)
                var payload: [String: RawJSON] = ["playerIndex": .number(Double(index))]
                payload.merge(result.json) { _, new in new }
                broadcastToLocal(event: DuelEventName.roundResult, payload: payload)
            }
            room = current
        }
    }

    /// Wie `GameScene.abortRun` + `leave()` eines echten Geraets: erst der
    /// Live-Status `left`, dann verschwindet der Bot aus Presence.
    private func botLeaves(_ index: Int, score: Double) {
        broadcastToLocal(event: DuelEventName.live, payload: [
            "playerIndex": .number(Double(index)), "score": .number(score),
            "activity": .string(DuelActivity.left.rawValue),
        ])
        for channel in liveChannels(lobby: false) { channel.deliver(.presenceLeave(key: String(index))) }
        log("Bot \(index) steigt aus")
    }

    private func stopBots() {
        let timers = lock.withLock { () -> [Timer] in
            defer { botTimers = [] }
            return botTimers
        }
        DispatchQueue.main.async { timers.forEach { $0.invalidate() } }
    }

    // MARK: - Realtime

    func channel(
        topic: String, options: DuelChannelOptions, onSignal: @escaping @Sendable (DuelChannelSignal) -> Void
    ) -> DuelChannel {
        let channel = DemoChannel(topic: topic, options: options, offline: demo == .offline, onSignal: onSignal) { [weak self] channel in
            self?.subscribed(channel)
        }
        lock.withLock { channels.append(channel) }
        return channel
    }

    private func subscribed(_ channel: DemoChannel) {
        lock.withLock {
            if channel.topic == OnlineDuelConfig.lobbyTopic {
                channel.deliver(.presenceSync(lobbyPresence()))
            } else if let room {
                var state: [String: [RawJSON]] = [:]
                // Wie Supabase: Presence enthaelt auch den eigenen `track`.
                // Ohne ihn loescht der volle Abgleich den eigenen Namen.
                for (index, name) in room.players {
                    state[String(index)] = [.object(["online": .bool(true), "playerName": .string(name)])]
                }
                channel.deliver(.presenceSync(state))
            }
        }
    }

    /// Wie die echte Lobby: Wer im Raum sitzt, meldet sich als belegt und
    /// faellt aus der Einladeliste. Aufruf unter `lock`.
    private func lobbyPresence() -> [String: [RawJSON]] {
        var state: [String: [RawJSON]] = [:]
        let seated = Set(room?.players.values.map { $0 } ?? [])
        for (index, name) in DemoTiming.botNames.enumerated() {
            let availability: DuelLobbyAvailability = seated.contains(name) ? .busy : .available
            state["bot\(index)"] = [.object(["online": .bool(true), "playerName": .string(name),
                                            "availability": .string(availability.rawValue)])]
        }
        return state
    }

    private func liveChannels(lobby: Bool) -> [DemoChannel] {
        lock.withLock { channels.filter { $0.isActive && ($0.topic == OnlineDuelConfig.lobbyTopic) == lobby } }
    }

    private func broadcastToLocal(event: String, payload: [String: RawJSON]) {
        for channel in liveChannels(lobby: false) { channel.deliver(.broadcast(event: event, payload: .object(payload))) }
    }

    private func broadcastToLobby(event: String, payload: [String: RawJSON]) {
        for channel in liveChannels(lobby: true) { channel.deliver(.broadcast(event: event, payload: .object(payload))) }
    }

    private func presenceJoin(key: String, name: String) {
        for channel in liveChannels(lobby: false) {
            channel.deliver(.presenceJoin(key: key))
            var state: [String: [RawJSON]] = [:]
            for (index, player) in room?.players ?? [:] {
                state[String(index)] = [.object(["online": .bool(true), "playerName": .string(player)])]
            }
            channel.deliver(.presenceSync(state))
        }
    }
}

/// Ein Kanal der Vorfuehrung: Zustellung auf dem Hauptthread.
private final class DemoChannel: DuelChannel, @unchecked Sendable {
    let topic: String
    let options: DuelChannelOptions
    private let offline: Bool
    private let onSignal: @Sendable (DuelChannelSignal) -> Void
    private let onSubscribed: @Sendable (DemoChannel) -> Void
    private let lock = NSLock()
    private var active = false

    init(
        topic: String, options: DuelChannelOptions, offline: Bool,
        onSignal: @escaping @Sendable (DuelChannelSignal) -> Void,
        onSubscribed: @escaping @Sendable (DemoChannel) -> Void
    ) {
        self.topic = topic
        self.options = options
        self.offline = offline
        self.onSignal = onSignal
        self.onSubscribed = onSubscribed
    }

    var isActive: Bool { lock.withLock { active } }

    func subscribe() {
        DispatchQueue.main.async { [self] in
            if offline { return onSignal(.status(.timedOut, nil)) }
            lock.withLock { active = true }
            onSignal(.status(.subscribed, nil))
            onSubscribed(self)
        }
    }

    func track(_ payload: [String: RawJSON], completion: @escaping @Sendable (String?) -> Void) {
        completion(offline ? "offline" : nil)
    }

    func send(event: String, payload: [String: RawJSON], completion: @escaping @Sendable (String?) -> Void) {
        completion(isActive ? nil : "kein Kanal")
    }

    func unsubscribe() { lock.withLock { active = false } }

    func deliver(_ signal: DuelChannelSignal) {
        DispatchQueue.main.async { [self] in
            guard isActive else { return }
            onSignal(signal)
        }
    }
}
#endif
