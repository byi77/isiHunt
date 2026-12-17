import Foundation
@testable import IsiHuntCore

/// Ein nachgebauter Duell-Server samt Realtime fuer zwei bis vier Geraete.
///
/// Die Raumregeln folgen den Migrationen (phase_2_38 Rematch, 2_42/2_55
/// Talentphase, 2_43 Verlassen, 2_65/2_66 Lobbyansicht) so weit, wie die
/// Tests sie brauchen - genug, damit mehrere `OnlineDuelSession`s
/// gegeneinander spielen. Fehler lassen sich gezielt einstreuen: Funkloch je
/// Geraet, verlorene, doppelte und verspaetete Broadcasts.
final class FakeDuelServer: @unchecked Sendable {
    struct Participant {
        var token: String
        var name: String
        var talentReady = false
        var draft: [String: RawJSON] = [:]
        var result: RawJSON?
        var rematchReady = false
    }

    struct Room {
        var code: String
        var seed: String
        var worldId: String
        var participants: [Int: Participant] = [:]
        var matchNumber = 1
        var talentDraftStartedAt: Double?
        var startAt: Double?
        var expired = false
    }

    struct Invitation {
        var id: String
        var code: String
        var inviter: String
        var target: String
        var status = "pending"
        /// Nur Push-Einladungen (Phase 2.79) haben eine Frist, die der
        /// Server hier prueft.
        var pushExpiresAt: Double?
        var searchId: String?
    }

    /// Duell-Liste fuer die Push-Einladung: Name -> was der Server weiss.
    var pushMembers: [String: DuelPushRecipient] = [:]
    /// Wer wem schon eine Push-Einladung geschickt hat (fuer die Limits).
    private(set) var pushHistory: [DuelPushSent] = []
    /// Kalenderzeit der Serveruhr - fuer Nachtruhe und Tageslimits.
    var pushDate: Date { Date(timeIntervalSince1970: serverNow / 1_000) }

    let clock: ManualDuelScheduler
    /// So weit geht die Serveruhr gegenueber den Geraeten vor.
    let serverSkewMs: Double
    private let lock = NSRecursiveLock()
    private var rooms: [String: Room] = [:]
    private var invitations: [String: Invitation] = [:]
    private var counter = 0
    private(set) var hub = FakeRealtimeHub()
    /// Funktionen, die dieser Server nicht kennt (alter Stand ohne Migration).
    var missingFunctions: Set<String> = []

    init(clock: ManualDuelScheduler, serverSkewMs: Double = 2_000) {
        self.clock = clock
        self.serverSkewMs = serverSkewMs
    }

    func client(_ name: String) -> FakeDuelClient { FakeDuelClient(server: self, name: name) }

    var serverNow: Double { clock.now() + serverSkewMs }

    func room(_ code: String) -> Room? { lock.withLock { rooms[code] } }

    /// Was `leave_duel_room` eines Aussteigers bewirkt, ohne dass dessen
    /// Kanal mitgeht - fuer den Fall "Presence weg, Raum zu".
    func closeRoom(_ code: String) { lock.withLock { rooms[code]?.expired = true } }

    private func nextHex(_ length: Int) -> String {
        counter += 1
        var text = ""
        var value = UInt64(counter) &* 0x9E37_79B9_7F4A_7C15
        while text.count < length {
            value = value &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            text += String(format: "%016llx", value)
        }
        return String(text.prefix(length))
    }

    private func nextCode() -> String {
        counter += 1
        return DuelRules.roomCode(bytes: (0..<OnlineDuelConfig.roomCodeLength).map { UInt8((counter * 37 + $0 * 11) % 256) })
    }

    static func iso(_ ms: Double) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: Date(timeIntervalSince1970: ms / 1_000))
    }

    struct Rejection: Error { let message: String; let code: String? }

    /// `duel_result_grace()` aus phase_2_46.
    static let resultGraceMs: Double = 10 * 60 * 1_000

    // MARK: - RPC

    // swiftlint:disable:next cyclomatic_complexity function_body_length
    func handle(_ function: String, _ params: [String: RawJSON], caller: String) throws -> RawJSON {
        try lock.withLock {
            if missingFunctions.contains(function) {
                throw Rejection(message: "Could not find the function public.\(function)", code: "PGRST202")
            }
            let code = params["p_code"]?.stringValue ?? ""
            let token = params["p_participant_token"]?.stringValue ?? ""
            func reject(_ message: String, _ code: String? = "P0001") -> Rejection { Rejection(message: message, code: code) }
            func liveRoom() throws -> Room {
                guard let room = rooms[code], !room.expired else { throw reject("Raum nicht gefunden oder abgelaufen") }
                return room
            }
            func slot(_ room: Room) throws -> Int {
                guard let index = room.participants.first(where: { $0.value.token == token })?.key else {
                    throw reject("Duell-Teilnehmer nicht autorisiert")
                }
                return index
            }

            if let answer = try handlePush(function, params, caller: caller, reject: reject) { return answer }

            switch function {
            case "get_server_time":
                return .string(Self.iso(serverNow))

            case "create_duel_room":
                let newCode = params["p_code"]!.stringValue!
                if rooms[newCode] != nil { throw reject("duplicate key", "23505") }
                var room = Room(code: newCode, seed: nextHex(64), worldId: params["p_world_id"]!.stringValue!)
                let hostToken = nextHex(64)
                room.participants[0] = Participant(token: hostToken, name: caller)
                rooms[newCode] = room
                return .string(try RawJSON.object([
                    "participantToken": .string(hostToken), "seed": .string(room.seed), "playerIndex": .number(0),
                    "playerCount": .number(1), "maxPlayers": .number(4),
                ]).stringified())

            case "create_duel_invitation":
                let target = params["p_target_player_name"]!.stringValue!
                var hostToken = ""
                var room: Room
                if let existing = rooms.values.first(where: { r in !r.expired && r.participants[0]?.name == caller }) {
                    room = existing
                } else {
                    room = Room(code: nextCode(), seed: nextHex(64), worldId: params["p_world_id"]!.stringValue!)
                    hostToken = nextHex(64)
                    room.participants[0] = Participant(token: hostToken, name: caller)
                    rooms[room.code] = room
                }
                let id = "inv-\(nextHex(8))"
                invitations[id] = Invitation(id: id, code: room.code, inviter: caller, target: target)
                return .object([
                    "invitationId": .string(id), "code": .string(room.code), "seed": .string(room.seed),
                    "worldId": .string(room.worldId), "participantToken": .string(hostToken),
                    "inviterName": .string(caller), "expiresAt": .string(Self.iso(serverNow + 90_000)),
                ])

            case "list_duel_invitations":
                let rows = invitations.values
                    .filter { $0.status == "pending" && $0.target.lowercased() == caller.lowercased() }
                    .sorted { $0.id < $1.id }
                    .map { inv -> RawJSON in
                        .object(["id": .string(inv.id), "inviter_name": .string(inv.inviter),
                                 "world_id": .string(rooms[inv.code]?.worldId ?? ""), "expires_at": .string("bald")])
                    }
                return .array(rows)

            case "accept_duel_invitation", "decline_duel_invitation", "cancel_duel_invitation":
                let id = params["p_invitation_id"]!.stringValue!
                guard var invitation = invitations[id], invitation.status == "pending" else {
                    throw reject("Einladung nicht mehr gueltig")
                }
                if let expires = invitation.pushExpiresAt {
                    if function == "cancel_duel_invitation", serverNow < expires { throw reject(DuelPushRules.Message.stillRunning) }
                    if function == "accept_duel_invitation", serverNow >= expires {
                        settlePush(id)
                        throw reject("Einladung abgelaufen")
                    }
                }
                if function == "decline_duel_invitation" || function == "cancel_duel_invitation" {
                    invitation.status = function == "decline_duel_invitation" ? "declined" : "cancelled"
                    invitations[id] = invitation
                    return .bool(true)
                }
                guard var room = rooms[invitation.code], !room.expired, room.talentDraftStartedAt == nil else {
                    throw reject("Raum nicht gefunden oder abgelaufen")
                }
                guard let free = (1..<4).first(where: { room.participants[$0] == nil }) else { throw reject("Raum bereits voll") }
                let guestToken = nextHex(64)
                room.participants[free] = Participant(token: guestToken, name: caller)
                rooms[room.code] = room
                invitation.status = "accepted"
                invitations[id] = invitation
                return .array([.object([
                    "code": .string(room.code), "seed": .string(room.seed), "world_id": .string(room.worldId),
                    "participant_token": .string(guestToken), "match_number": .number(Double(room.matchNumber)),
                    "player_index": .number(Double(free)), "player_count": .number(Double(room.participants.count)),
                    "max_players": .number(4),
                ])])

            case "join_duel_room":
                guard var room = rooms[code], !room.expired else { return .array([]) }
                guard let free = (1..<4).first(where: { room.participants[$0] == nil }) else { throw reject("Raum bereits voll") }
                let guestToken = nextHex(64)
                room.participants[free] = Participant(token: guestToken, name: caller)
                rooms[code] = room
                return .array([.object([
                    "seed": .string(room.seed), "world_id": .string(room.worldId), "participant_token": .string(guestToken),
                    "player_index": .number(Double(free)), "player_count": .number(Double(room.participants.count)),
                    "max_players": .number(4),
                ])])

            case "get_duel_lobby_state":
                var room = try liveRoom()
                _ = try slot(room)
                let phase = room.startAt != nil ? "started" : room.talentDraftStartedAt != nil ? "talent" : "open"
                let slots: [RawJSON] = (0..<4).map { index in
                    if let p = room.participants[index] {
                        return .object(["index": .number(Double(index)), "state": .string("connected"),
                                        "playerName": .string(p.name), "talentReady": .bool(p.talentReady)])
                    }
                    return .object(["index": .number(Double(index)), "state": .string("free"), "playerName": .null,
                                    "talentReady": .bool(false)])
                }
                let pending: [RawJSON] = invitations.values.filter { $0.code == code && $0.status == "pending" }
                    .sorted { $0.id < $1.id }
                    .map { .object(["id": .string($0.id), "inviteeName": .string($0.target), "expiresAt": .string("bald")]) }
                room.code = code
                return .object([
                    "code": .string(code), "phase": .string(phase), "playerCount": .number(Double(room.participants.count)),
                    "maxPlayers": .number(4), "slots": .array(slots), "pendingInvitations": .array(pending),
                ])

            case "get_duel_room":
                guard let room = rooms[code], !room.expired else { return .array([]) }
                _ = try slot(room)
                let results: [RawJSON] = (0..<4).map { room.participants[$0]?.result ?? .null }
                return .array([.object([
                    "seed": .string(room.seed), "world_id": .string(room.worldId),
                    "match_number": .number(Double(room.matchNumber)),
                    "host_ready": .bool(false), "guest_ready": .bool(false),
                    "guest_joined": .bool(room.participants.count > 1),
                    "host_talent_ready": .bool(room.participants[0]?.talentReady ?? false),
                    "guest_talent_ready": .bool(room.participants[1]?.talentReady ?? false),
                    "host_talent_draft": .object(room.participants[0]?.draft ?? [:]),
                    "guest_talent_draft": .object(room.participants[1]?.draft ?? [:]),
                    "talent_draft_started_at": room.talentDraftStartedAt.map { .string(Self.iso($0)) } ?? .null,
                    "talent_ready_count": .number(Double(room.participants.values.filter(\.talentReady).count)),
                    "start_at": room.startAt.map { .string(Self.iso($0)) } ?? .null,
                    "host_result": results[0], "guest_result": results[1],
                    "player_count": .number(Double(room.participants.count)), "max_players": .number(4),
                    "player_results": .array(results),
                ])])

            case "start_duel_talent_draft":
                var room = try liveRoom()
                guard try slot(room) == 0 else { throw reject("Nur der Host darf die Talentphase starten") }
                guard room.startAt == nil else { throw reject("Duell ist bereits gestartet") }
                guard room.participants.count >= 2 else { throw reject("Mindestens zwei Spieler benoetigt") }
                let started = room.talentDraftStartedAt ?? serverNow
                room.talentDraftStartedAt = started
                rooms[code] = room
                for (id, inv) in invitations where inv.code == code && inv.status == "pending" {
                    invitations[id]?.status = "cancelled"
                }
                return .string(Self.iso(started))

            case "submit_duel_talent_draft":
                var room = try liveRoom()
                let index = try slot(room)
                guard room.talentDraftStartedAt != nil else { throw reject("Talentphase noch nicht gestartet") }
                room.participants[index]?.talentReady = true
                room.participants[index]?.draft = params["p_draft"]?.fields ?? [:]
                rooms[code] = room
                return .bool(true)

            case "set_duel_start_time":
                var room = try liveRoom()
                guard try slot(room) == 0 else { throw reject("Nur der Host darf starten") }
                guard room.participants.values.allSatisfy(\.talentReady) else {
                    throw reject("Noch nicht alle Talent-Builds bestaetigt")
                }
                let start = room.startAt ?? (serverNow + OnlineDuelConfig.startLeadMs)
                room.startAt = start
                rooms[code] = room
                return .string(Self.iso(start))

            case "submit_duel_result":
                // phase_2_46: Ein verlassener (abgelaufener) Raum nimmt nach dem
                // Start noch Ergebnisse an - nur Lobby und Status sind sofort zu.
                guard var room = rooms[code],
                    !room.expired || room.startAt.map({ serverNow < $0 + Self.resultGraceMs }) == true
                else { throw reject("Duell nicht gefunden oder abgelaufen") }
                let index = try slot(room)
                guard room.startAt != nil else { throw reject("Duell noch nicht gestartet") }
                room.participants[index]?.result = params["p_result"]
                rooms[code] = room
                return .bool(true)

            case "request_duel_rematch":
                var room = try liveRoom()
                let index = try slot(room)
                guard room.participants.count == 2 else { throw reject("Rematch ist nur fuer zwei Spieler verfuegbar") }
                guard room.participants.values.allSatisfy({ $0.result != nil }) else {
                    throw reject("Rematch erst nach beiden Ergebnissen moeglich")
                }
                room.participants[index]?.draft = params["p_draft"]?.fields ?? [:]
                room.participants[index]?.rematchReady = true
                if room.participants.values.allSatisfy(\.rematchReady) {
                    room.seed = nextHex(64)
                    room.matchNumber += 1
                    room.startAt = nil
                    room.talentDraftStartedAt = nil
                    for key in room.participants.keys {
                        room.participants[key]?.talentReady = false
                        room.participants[key]?.rematchReady = false
                        room.participants[key]?.result = nil
                    }
                    rooms[code] = room
                    return .object(["ready": .bool(true), "matchNumber": .number(Double(room.matchNumber)),
                                    "seed": .string(room.seed)])
                }
                rooms[code] = room
                return .object(["ready": .bool(true), "matchNumber": .number(Double(room.matchNumber)), "seed": .null])

            case "leave_duel_room":
                guard var room = rooms[code], !room.expired, (try? slot(room)) != nil else { return .bool(false) }
                room.expired = true
                rooms[code] = room
                for (id, inv) in invitations where inv.code == code && inv.status == "pending" {
                    invitations[id]?.status = "cancelled"
                }
                return .bool(true)

            default:
                throw reject("Unbekannte Funktion \(function)", "PGRST202")
            }
        }
    }
}

// MARK: - Push-Einladung (Phase 2.79)

extension FakeDuelServer {
    /// Die Push-RPCs nach Phase 2.79 - so weit, wie die Session-Tests sie
    /// brauchen. Die Regeln (Liste, Nachtruhe, Limits) kommen aus dem Core,
    /// damit Test und Demo-Server dieselben pruefen.
    fileprivate func handlePush(
        _ function: String, _ params: [String: RawJSON], caller: String, reject: (String, String?) -> Rejection
    ) throws -> RawJSON? {
        switch function {
        case "invite_random_duel_opponent":
            let search = params["p_search_id"]?.stringValue ?? ""
            let tried = Set(invitations.values.filter { $0.searchId == search && $0.inviter == caller }.map(\.target))
            let candidate = pushMembers.values.sorted { $0.name < $1.name }.first { member in
                member.name != caller && !tried.contains(member.name) && isFree(member.name)
                    && DuelPushRules.blockReason(recipient: member, inviter: caller, at: pushDate, history: pushHistory) == nil
            }
            guard let candidate else { throw reject(DuelPushRules.Message.nobodyAvailable, "P0001") }
            return createPush(caller: caller, target: candidate, worldId: params["p_world_id"]?.stringValue ?? "", search: search)

        case "invite_duel_player_by_push":
            let name = params["p_target_player_name"]?.stringValue ?? ""
            guard let member = pushMembers.values.first(where: { $0.name.lowercased() == name.lowercased() }),
                isFree(member.name),
                DuelPushRules.blockReason(recipient: member, inviter: caller, at: pushDate, history: pushHistory) == nil
            else { throw reject(DuelPushRules.Message.playerUnreachable, "P0001") }
            return createPush(caller: caller, target: member, worldId: params["p_world_id"]?.stringValue ?? "", search: nil)

        case "get_duel_push_invitation":
            let id = params["p_invitation_id"]?.stringValue ?? ""
            guard let invitation = invitations[id], invitation.inviter == caller, invitation.pushExpiresAt != nil else {
                throw reject("Einladung nicht gefunden", "P0001")
            }
            settlePush(id)
            let settled = invitations[id]!
            return .object([
                "status": .string(settled.status), "inviteeName": .string(settled.target),
                "expiresAtMs": .number(settled.pushExpiresAt!), "serverNowMs": .number(serverNow),
            ])

        default:
            return nil
        }
    }

    private func isFree(_ name: String) -> Bool {
        !invitations.values.contains { $0.status == "pending" && $0.target == name }
            && !rooms.values.contains { room in !room.expired && room.participants.values.contains { $0.name == name } }
    }

    /// Wie Phase 2.79: immer ein frischer Raum, Frist `answerWindowSeconds`.
    private func createPush(caller: String, target: DuelPushRecipient, worldId: String, search: String?) -> RawJSON {
        for (code, room) in rooms where room.participants[0]?.name == caller && room.participants.count == 1 {
            rooms[code]?.expired = true
        }
        var room = Room(code: nextCode(), seed: nextHex(64), worldId: worldId)
        let hostToken = nextHex(64)
        room.participants[0] = Participant(token: hostToken, name: caller)
        rooms[room.code] = room
        let id = "push-\(nextHex(8))"
        let expires = serverNow + Double(DuelPushConfig.answerWindowSeconds) * 1_000
        invitations[id] = Invitation(id: id, code: room.code, inviter: caller, target: target.name,
                                     pushExpiresAt: expires, searchId: search)
        let zone = DuelPushRules.timeZone(target.timeZone)
        pushHistory.append(DuelPushSent(inviter: caller, invitee: target.name,
                                        recipientDay: DuelPushRules.recipientDay(at: pushDate, timeZone: zone)))
        return .object([
            "invitationId": .string(id), "code": .string(room.code), "seed": .string(room.seed),
            "worldId": .string(worldId), "participantToken": .string(hostToken), "inviterName": .string(caller),
            "expiresAt": .string(Self.iso(expires)), "inviteeName": .string(target.name),
            "expiresAtMs": .number(expires), "serverNowMs": .number(serverNow),
        ])
    }

    /// Frist abrechnen und den leeren Raum schliessen - wie `get_duel_push_invitation`.
    func settlePush(_ id: String) {
        guard let invitation = invitations[id], invitation.status == "pending",
            let expires = invitation.pushExpiresAt, serverNow >= expires
        else { return }
        invitations[id]?.status = "expired"
        rooms[invitation.code]?.expired = true
    }

    /// Offene Push-Einladung an `name` - fuer Tests, die das Geraet des
    /// Eingeladenen nicht nachbauen.
    func pendingPushInvitation(for name: String) -> String? {
        invitations.values.first { $0.target == name && $0.status == "pending" && $0.pushExpiresAt != nil }?.id
    }
}

/// Die Sicht eines Geraets auf den Server - mit eigenem Funkloch.
final class FakeDuelClient: DuelBackend, DuelPushBackend, @unchecked Sendable {
    let server: FakeDuelServer
    let name: String
    private let lock = NSLock()
    private var offline = false
    private(set) var rpcLog: [String] = []

    init(server: FakeDuelServer, name: String) {
        self.server = server
        self.name = name
    }

    func setOffline(_ value: Bool) { lock.withLock { offline = value } }

    func rpc(_ function: String, params: [String: RawJSON]) async throws -> RawJSON {
        let isOffline = lock.withLock { () -> Bool in
            rpcLog.append(function)
            return offline
        }
        if isOffline { throw BackendFailure.unreachable }
        do {
            return try server.handle(function, params, caller: name)
        } catch let rejection as FakeDuelServer.Rejection {
            throw DuelRPCRejection(code: rejection.code, message: rejection.message)
        }
    }

    func channel(
        topic: String, options: DuelChannelOptions, onSignal: @escaping @Sendable (DuelChannelSignal) -> Void
    ) -> DuelChannel {
        server.hub.open(topic: topic, options: options, owner: name, onSignal: onSignal)
    }

    func calls(_ function: String) -> Int { lock.withLock { rpcLog.filter { $0 == function }.count } }

    /// Der Versand per APNs ist hier nur ein Eintrag im Protokoll.
    func invokeFunction(_ name: String, body: [String: RawJSON]) async throws -> FunctionResponse {
        lock.withLock { rpcLog.append("fn:\(name)") }
        return FunctionResponse(status: 200, body: .object(["ok": .bool(true), "devices": .number(1)]))
    }
}

/// Realtime: Kanaele je Topic, Presence und Broadcast zwischen Geraeten.
final class FakeRealtimeHub: @unchecked Sendable {
    enum Fault {
        /// Broadcasts dieses Ereignisses gehen verloren.
        case drop(String)
        /// ... kommen zweimal an.
        case duplicate(String)
        /// ... werden zurueckgehalten, bis `releaseHeld()` sie zustellt.
        case hold(String)
    }

    private let lock = NSRecursiveLock()
    private var channels: [FakeRealtimeChannel] = []
    private var faults: [Fault] = []
    private var held: [(FakeRealtimeChannel, DuelChannelSignal)] = []

    func setFaults(_ faults: [Fault]) { lock.withLock { self.faults = faults } }

    func open(
        topic: String, options: DuelChannelOptions, owner: String,
        onSignal: @escaping @Sendable (DuelChannelSignal) -> Void
    ) -> FakeRealtimeChannel {
        let channel = FakeRealtimeChannel(hub: self, topic: topic, options: options, owner: owner, onSignal: onSignal)
        lock.withLock { channels.append(channel) }
        return channel
    }

    func peers(of channel: FakeRealtimeChannel) -> [FakeRealtimeChannel] {
        lock.withLock { channels.filter { $0 !== channel && $0.topic == channel.topic && $0.isSubscribed } }
    }

    func presenceState(topic: String) -> [String: [RawJSON]] {
        lock.withLock {
            var state: [String: [RawJSON]] = [:]
            for channel in channels where channel.topic == topic && channel.isSubscribed {
                if let presence = channel.presence { state[channel.options.presenceKey, default: []].append(.object(presence)) }
            }
            return state
        }
    }

    func joined(_ channel: FakeRealtimeChannel) {
        for peer in peers(of: channel) { peer.deliver(.presenceJoin(key: channel.options.presenceKey)) }
        syncAll(topic: channel.topic)
    }

    func left(_ channel: FakeRealtimeChannel) {
        for peer in peers(of: channel) { peer.deliver(.presenceLeave(key: channel.options.presenceKey)) }
        syncAll(topic: channel.topic)
    }

    func syncAll(topic: String) {
        let state = presenceState(topic: topic)
        let targets = lock.withLock { channels.filter { $0.topic == topic && $0.isSubscribed } }
        for channel in targets { channel.deliver(.presenceSync(state)) }
    }

    func broadcast(from channel: FakeRealtimeChannel, event: String, payload: [String: RawJSON]) {
        let active = lock.withLock { faults }
        if active.contains(where: { if case .drop(let e) = $0 { return e == event } else { return false } }) { return }
        let copies = active.contains(where: { if case .duplicate(let e) = $0 { return e == event } else { return false } }) ? 2 : 1
        let hold = active.contains(where: { if case .hold(let e) = $0 { return e == event } else { return false } })
        let signal = DuelChannelSignal.broadcast(event: event, payload: .object(payload))
        for peer in peers(of: channel) {
            for _ in 0..<copies {
                if hold { lock.withLock { held.append((peer, signal)) } } else { peer.deliver(signal) }
            }
        }
    }

    /// Stellt zurueckgehaltene Broadcasts zu - auch an inzwischen
    /// geschlossene Kanaele (eine verspaetete Nachricht kennt keinen Abmelder).
    func releaseHeld() {
        let pending = lock.withLock { () -> [(FakeRealtimeChannel, DuelChannelSignal)] in
            defer { held = [] }
            return held
        }
        for (channel, signal) in pending { channel.deliverForced(signal) }
    }

    /// Simuliert einen Verbindungsabriss: Presence-Abgang ohne Unsubscribe.
    func drop(_ channel: FakeRealtimeChannel) {
        channel.setSubscribed(false)
        left(channel)
    }

    /// ... und die Rueckkehr.
    func restore(_ channel: FakeRealtimeChannel) {
        channel.setSubscribed(true)
        joined(channel)
    }

    func channels(owner: String) -> [FakeRealtimeChannel] { lock.withLock { channels.filter { $0.owner == owner } } }
}

final class FakeRealtimeChannel: DuelChannel, @unchecked Sendable {
    let topic: String
    let options: DuelChannelOptions
    let owner: String
    private weak var hub: FakeRealtimeHub?
    private let onSignal: @Sendable (DuelChannelSignal) -> Void
    private let lock = NSLock()
    private var subscribed = false
    private var closed = false
    private(set) var presence: [String: RawJSON]?
    private(set) var sent: [(String, [String: RawJSON])] = []

    init(
        hub: FakeRealtimeHub, topic: String, options: DuelChannelOptions, owner: String,
        onSignal: @escaping @Sendable (DuelChannelSignal) -> Void
    ) {
        self.hub = hub
        self.topic = topic
        self.options = options
        self.owner = owner
        self.onSignal = onSignal
    }

    var isSubscribed: Bool { lock.withLock { subscribed && !closed } }
    func setSubscribed(_ value: Bool) { lock.withLock { subscribed = value } }

    func subscribe() {
        lock.withLock { subscribed = true }
        onSignal(.status(.subscribed, nil))
    }

    func track(_ payload: [String: RawJSON], completion: @escaping @Sendable (String?) -> Void) {
        let first = lock.withLock { () -> Bool in
            defer { presence = payload }
            return presence == nil
        }
        completion(nil)
        if first { hub?.joined(self) } else { hub?.syncAll(topic: topic) }
    }

    func send(event: String, payload: [String: RawJSON], completion: @escaping @Sendable (String?) -> Void) {
        guard isSubscribed else { return completion("kein Kanal") }
        lock.withLock { sent.append((event, payload)) }
        completion(nil)
        hub?.broadcast(from: self, event: event, payload: payload)
    }

    func unsubscribe() {
        let wasActive = isSubscribed
        lock.withLock { closed = true }
        if wasActive { hub?.left(self) }
    }

    func deliver(_ signal: DuelChannelSignal) {
        guard isSubscribed else { return }
        onSignal(signal)
    }

    func deliverForced(_ signal: DuelChannelSignal) { onSignal(signal) }

    func sentEvents(_ event: String) -> [[String: RawJSON]] { lock.withLock { sent.filter { $0.0 == event }.map(\.1) } }
}
