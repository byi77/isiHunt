import Foundation
import Testing
@testable import IsiHuntCore

/// Spielt die Drehbuecher aus `duel.json` (erzeugt vom ECHTEN
/// `NetworkDuelSystem.ts`, siehe fixtures/duel.fixtures.ts) gegen den
/// Swift-Port: dieselben Aufrufe mit denselben Parametern, dieselben
/// gelesenen Werte, dieselben Kanal-Nutzlasten. Das ist der Beleg, dass Web
/// und App im selben Raum spielen koennen.
@Suite("Online-Duell gegen die Web-Referenz")
struct DuelFixtureTests {
    static let root: RawJSON = try! RawJSON.parse(String(decoding: Fixtures.data("duel"), as: UTF8.self))
    static let now = RawJSON.toNumber(root.fields["now"])
    static let account = root.fields["account"]!.stringValue!

    static var scenarios: [RawJSON] {
        guard case .array(let items)? = root.fields["scenarios"] else { return [] }
        return items
    }

    static var channelScenarios: [RawJSON] {
        guard case .array(let items)? = root.fields["channels"] else { return [] }
        return items
    }

    static var scenarioNames: [String] { scenarios.map { $0.fields["name"]!.stringValue! } }
    static var channelNames: [String] { channelScenarios.map { $0.fields["name"]!.stringValue! } }

    // MARK: - Raumcodes

    @Test("normalizeRoomCode rechnet wie das Web")
    func normalize() {
        guard case .array(let items)? = Self.root.fields["normalized"] else { Issue.record("keine Daten"); return }
        #expect(!items.isEmpty)
        for item in items {
            let input = item.fields["input"]!.stringValue!
            #expect(DuelRules.normalizeRoomCode(input) == item.fields["output"]!.stringValue!, "\(input)")
        }
    }

    // MARK: - RPC-Drehbuecher

    @Test("RPC-Drehbuch", arguments: scenarioNames)
    func rpcScenario(_ name: String) async throws {
        let scenario = try #require(Self.scenarios.first { $0.fields["name"]?.stringValue == name })
        let fields = scenario.fields
        let clock = ManualDuelScheduler(now: Self.now)
        let backend = ScriptedDuelBackend(Self.answers(fields["answers"]), clock: clock)
        let storage = InMemorySaveStorage()
        let outboxKey = OnlineDuelConfig.resultOutboxPrefix + Self.account
        if let preset = fields["presetOutbox"], preset != .null {
            try storage.write(try preset.stringified(), for: outboxKey)
        }
        let bytes = FixtureBytes()
        let account = Self.account
        let service = DuelService(
            backend: backend, storage: storage, accountId: { account },
            nowMs: { clock.now() }, pause: { _ in }, randomBytes: { bytes.next($0) })

        let op = fields["op"]!.stringValue!
        let args: [RawJSON] = { if case .array(let a)? = fields["args"] { return a } else { return [] } }()
        let actual = await Self.run(op, args, service)

        // Dieselben Aufrufe in derselben Reihenfolge mit denselben Parametern.
        let expectedCalls: [ScriptedDuelBackend.Call] = {
            guard case .array(let items)? = fields["calls"] else { return [] }
            return items.map { ScriptedDuelBackend.Call(function: $0.fields["fn"]!.stringValue!, params: $0.fields["params"]!.fields) }
        }()
        #expect(backend.recordedCalls == expectedCalls)

        // Dasselbe Ergebnis.
        let expected = fields["result"]!
        if op == "getDuelLobbyState" {
            Self.compare(actual.fields["first"]!, expected.fields["first"]!, name)
            Self.compare(actual.fields["second"]!, expected.fields["second"]!, name)
        } else if op != "flushPendingRoundResults" {
            Self.compare(actual, expected, name)
        }

        // Dieselbe Outbox danach.
        let outbox = try storage.read(outboxKey).map { try RawJSON.parse($0) } ?? .null
        let expectedOutbox = fields["outbox"] ?? .null
        let normalizedOutbox: RawJSON = (expectedOutbox == .array([])) ? .null : expectedOutbox
        #expect(outbox == normalizedOutbox, "Outbox \(name)")
    }

    static func answers(_ raw: RawJSON?) -> [ScriptedAnswer] {
        guard case .array(let items)? = raw else { return [] }
        return items.map { item in
            let f = item.fields
            switch f["kind"]!.stringValue! {
            case "ok": return .ok(f["data"] ?? .null, advanceMs: RawJSON.toNumber(f["advanceMs"] ?? .number(0)))
            case "reject": return .reject(f["message"]!.stringValue!, code: f["code"]?.stringValue)
            default: return .offline
            }
        }
    }

    /// Ein Funkloch zeigt das Web als `TypeError: Failed to fetch` (oder mit
    /// Prefix); in der App ist es `BackendFailure.unreachable`. Verglichen
    /// wird dann die Art, sonst der Text.
    static func compare(_ actual: RawJSON, _ expected: RawJSON, _ name: String) {
        let expectedOk = expected.fields["ok"] == .bool(true)
        #expect((actual.fields["ok"] == .bool(true)) == expectedOk, "ok \(name): \(actual)")
        if expectedOk {
            #expect(actual.fields["value"] == expected.fields["value"], "Wert \(name)")
        } else {
            let message = expected.fields["error"]?.stringValue ?? ""
            if message.hasSuffix("Failed to fetch") || message.hasSuffix("Network request failed") {
                #expect(actual.fields["transport"] == .bool(true), "Funkloch \(name): \(actual)")
            } else {
                #expect(actual.fields["error"] == .string(message), "Fehler \(name)")
            }
        }
    }

    static func ok(_ value: RawJSON) -> RawJSON { .object(["ok": .bool(true), "value": value]) }

    static func encode<T>(_ result: Result<T, DuelFailure>, _ value: (T) -> RawJSON) -> RawJSON {
        switch result {
        case .success(let success): return ok(value(success))
        case .failure(let failure):
            return .object(["ok": .bool(false), "error": .string(failure.message), "transport": .bool(failure.isTransport)])
        }
    }

    static func access(_ a: DuelRoomAccess, _ keys: [String]) -> RawJSON {
        let all: [String: RawJSON] = [
            "code": .string(a.code), "seed": .string(a.seed), "worldId": .string(a.worldId),
            "participantToken": .string(a.participantToken), "playerIndex": .number(Double(a.playerIndex)),
            "playerCount": .number(Double(a.playerCount)), "maxPlayers": .number(Double(a.maxPlayers)),
            "matchNumber": a.matchNumber.map { .number(Double($0)) } ?? .null,
        ]
        return .object(all.filter { keys.contains($0.key) && $0.value != .null })
    }

    static func invitation(_ i: DuelInvitation) -> [String: RawJSON] {
        ["id": .string(i.id), "inviterName": .string(i.inviterName), "worldId": .string(i.worldId),
         "expiresAt": .string(i.expiresAt)]
    }

    static func round(_ r: DuelRoundResult?) -> RawJSON {
        guard let r else { return .null }
        return .object(r.json)
    }

    static func time(_ value: Double?) -> RawJSON {
        guard let value, !value.isNaN else { return .null }
        return .number(value)
    }

    static func ranks(_ r: TalentRanks) -> RawJSON { .object(r.raw.mapValues(RawJSON.number)) }

    static func status(_ s: DuelRoomStatus) -> RawJSON {
        .object([
            "seed": .string(s.seed), "worldId": .string(s.worldId), "matchNumber": .number(Double(s.matchNumber)),
            "hostReady": .bool(s.hostReady), "guestReady": .bool(s.guestReady), "guestJoined": .bool(s.guestJoined),
            "hostTalentReady": .bool(s.hostTalentReady), "guestTalentReady": .bool(s.guestTalentReady),
            "hostTalentDraft": ranks(s.hostTalentDraft), "guestTalentDraft": ranks(s.guestTalentDraft),
            "talentDraftStartedAtMs": time(s.talentDraftStartedAtMs),
            "talentReadyCount": .number(Double(s.talentReadyCount)), "startAtMs": time(s.startAtMs),
            "hostResult": round(s.hostResult), "guestResult": round(s.guestResult),
            "playerCount": .number(Double(s.playerCount)), "maxPlayers": .number(Double(s.maxPlayers)),
            "playerResults": .array(s.playerResults.map(round)),
        ])
    }

    static func lobby(_ l: DuelLobbyState?) -> RawJSON {
        guard let l else { return .null }
        return .object([
            "code": .string(l.code), "phase": .string(l.phase.rawValue), "playerCount": .number(Double(l.playerCount)),
            "maxPlayers": .number(Double(l.maxPlayers)),
            "slots": .array(l.slots.map {
                .object(["index": .number(Double($0.index)), "state": .string($0.state.rawValue),
                         "playerName": $0.playerName.map(RawJSON.string) ?? .null, "talentReady": .bool($0.talentReady)])
            }),
            "pendingInvitations": .array(l.pendingInvitations.map {
                .object(["id": .string($0.id), "inviteeName": .string($0.inviteeName), "expiresAt": .string($0.expiresAt)])
            }),
        ])
    }

    static func ranksArg(_ raw: RawJSON) -> TalentRanks {
        TalentRanks(raw: raw.fields.compactMapValues(\.numberValue))
    }

    static func resultArg(_ raw: RawJSON) -> DuelRoundResult {
        let f = raw.fields
        return DuelRoundResult(
            score: RawJSON.toNumber(f["score"]), bestCombo: RawJSON.toNumber(f["bestCombo"]),
            totalCollected: RawJSON.toNumber(f["totalCollected"]), durationMs: f["durationMs"]?.numberValue,
            collected: f["collected"].map { $0.fields.compactMapValues(\.numberValue) })
    }

    // swiftlint:disable:next cyclomatic_complexity
    static func run(_ op: String, _ args: [RawJSON], _ service: DuelService) async -> RawJSON {
        func text(_ index: Int) -> String { index < args.count ? (args[index].stringValue ?? "") : "" }
        let done: (Void) -> RawJSON = { _ in .bool(true) }
        switch op {
        case "createRoom":
            return encode(await service.createRoom(worldId: text(0))) {
                access($0, ["code", "seed", "participantToken", "playerIndex", "playerCount", "maxPlayers"])
            }
        case "createDuelInvitation":
            return encode(await service.createInvitation(worldId: text(0), targetPlayerName: text(1))) {
                var f = invitation($0.invitation)
                f["code"] = .string($0.code)
                f["seed"] = .string($0.seed)
                f["participantToken"] = .string($0.participantToken)
                return .object(f)
            }
        case "listDuelInvitations":
            return encode(await service.listInvitations()) { .array($0.map { .object(invitation($0)) }) }
        case "acceptDuelInvitation":
            return encode(await service.acceptInvitation(id: text(0))) {
                access($0, ["code", "seed", "worldId", "participantToken", "playerIndex", "playerCount", "maxPlayers", "matchNumber"])
            }
        case "declineDuelInvitation":
            return encode(await service.declineInvitation(id: text(0)), done)
        case "cancelDuelInvitation":
            return encode(await service.cancelInvitation(id: text(0)), done)
        case "joinRoom":
            return encode(await service.joinRoom(code: text(0))) {
                $0.map { access($0, ["seed", "worldId", "participantToken", "playerIndex", "playerCount", "maxPlayers"]) } ?? .null
            }
        case "markReady":
            return encode(await service.markReady(code: text(0), token: text(2)), done)
        case "submitTalentDraft":
            return encode(await service.submitTalentDraft(code: text(0), token: text(2), draft: ranksArg(args[1])), done)
        case "startTalentDraft":
            return encode(await service.startTalentDraft(code: text(0), token: text(1))) { .number($0) }
        case "setStartTime":
            return encode(await service.setStartTime(code: text(0), token: text(1))) { .number($0) }
        case "requestRematch":
            return encode(await service.requestRematch(code: text(0), token: text(2), draft: ranksArg(args[1]))) {
                .object(["ready": .bool($0.ready), "matchNumber": .number(Double($0.matchNumber)),
                         "seed": $0.seed.map(RawJSON.string) ?? .null])
            }
        case "getRoomStatus":
            return encode(await service.roomStatus(code: text(0), token: text(1))) { $0.map(status) ?? .null }
        case "getDuelLobbyState":
            let first = encode(await service.lobbyState(code: text(0), token: text(1)), lobby)
            let second = encode(await service.lobbyState(code: text(0), token: text(1)), lobby)
            return .object(["first": first, "second": second])
        case "leaveRoom":
            return encode(await service.leaveRoom(code: text(0), token: text(1)), done)
        case "measureClockOffset":
            return encode(await service.measureClockOffset()) { .number($0) }
        case "submitRoundResult":
            return encode(await service.submitRoundResult(code: text(0), token: text(3), result: resultArg(args[2])), done)
        case "flushPendingRoundResults":
            await service.flushPendingRoundResults()
            return .null
        default:
            Issue.record("Unbekannte Operation \(op)")
            return .null
        }
    }

    // MARK: - Raumkanal

    @Test("Kanal-Drehbuch", arguments: channelNames)
    func channelScenario(_ name: String) throws {
        let scenario = try #require(Self.channelScenarios.first { $0.fields["name"]?.stringValue == name })
        let f = scenario.fields
        let subscribe = f["subscribe"]!.fields
        let status = f["status"]!.fields
        let clock = ManualDuelScheduler(now: Self.now)
        let backend = ScriptedDuelBackend(clock: clock)
        backend.subscribeStatus = (
            DuelChannelStatus(rawValue: status["status"]!.stringValue!)!, status["error"]?.stringValue
        )
        let events = EventLog<RawJSON>()
        let room = DuelRoomChannel(
            backend: backend, code: subscribe["code"]!.stringValue!,
            localPlayerIndex: Int(RawJSON.toNumber(subscribe["localPlayerIndex"])),
            localPlayerName: subscribe["localPlayerName"]!.stringValue!,
            participantToken: subscribe["participantToken"]!.stringValue!,
            sharedChannelKey: subscribe["sharedChannelKey"]!.stringValue!,
            scheduler: clock
        ) { events.append(Self.webEvent($0)) }
        let channel = try #require(backend.channels.first)

        #expect(channel.topic == f["topic"]!.stringValue!)
        let config = f["config"]!.fields["config"]!.fields
        #expect(channel.options.isPrivate == (config["private"] == .bool(true)))
        #expect(channel.options.presenceKey == config["presence"]!.fields["key"]!.stringValue!)
        #expect(.array(channel.tracks.map(RawJSON.object)) == f["tracks"]!)
        #expect(Self.sent(channel, from: 0) == f["initialSent"]!)
        #expect(.array(events.all) == f["initialEvents"]!)

        guard case .array(let steps)? = f["steps"] else { return }
        for entry in steps {
            let step = entry.fields["step"]!.fields
            let sentBefore = channel.sentCount
            let eventsBefore = events.count
            if let event = step["fire"]?.stringValue {
                channel.fire(.broadcast(event: event, payload: step["payload"]!))
            } else if let kind = step["presence"]?.stringValue {
                let key = step["key"]!.stringValue!
                channel.fire(kind == "join" ? .presenceJoin(key: key) : .presenceLeave(key: key))
            } else if let sync = step["sync"] {
                channel.fire(.presenceSync(sync.fields.compactMapValues {
                    if case .array(let metas) = $0 { return metas } else { return nil }
                }))
            } else if let advance = step["advance"] {
                clock.advance(RawJSON.toNumber(advance))
            } else if let send = step["send"]?.stringValue {
                guard case .array(let a)? = step["args"] else { continue }
                switch send {
                case "broadcastReady": room.broadcastReady()
                case "broadcastTalentDraftStarted": room.broadcastTalentDraftStarted(RawJSON.toNumber(a[0]))
                case "broadcastStartTime": room.broadcastStartTime(RawJSON.toNumber(a[0]))
                case "broadcastRoundResult":
                    room.broadcastRoundResult(playerIndex: Int(RawJSON.toNumber(a[0])), result: Self.resultArg(a[1]))
                case "broadcastLiveState":
                    room.broadcastLiveState(
                        playerIndex: Int(RawJSON.toNumber(a[0])),
                        state: DuelLiveState(
                            score: RawJSON.toNumber(a[1].fields["score"]),
                            activity: DuelActivity(rawValue: a[1].fields["activity"]!.stringValue!)!))
                default: Issue.record("Unbekannte Sendung \(send)")
                }
            }
            let newEvents = Array(events.all.dropFirst(eventsBefore))
            #expect(.array(newEvents) == entry.fields["events"]!, "Ereignisse nach \(step)")
            #expect(Self.sent(channel, from: sentBefore) == entry.fields["sent"]!, "Gesendet nach \(step)")
        }
        room.unsubscribe()
        #expect(channel.unsubscribed)
        #expect(clock.pendingCount == 0)
    }

    static func sent(_ channel: RecordingChannel, from start: Int) -> RawJSON {
        .array(channel.sent.dropFirst(start).map {
            .object(["type": .string("broadcast"), "event": .string($0.event), "payload": .object($0.payload)])
        })
    }

    /// Das Ereignis in der Form, in der die Fixture die Web-Handler aufzeichnet.
    static func webEvent(_ event: DuelRoomEvent) -> RawJSON {
        func call(_ handler: String, _ args: [RawJSON]) -> RawJSON {
            .object(["handler": .string(handler), "args": .array(args)])
        }
        func names(_ list: [String?]) -> RawJSON { .array(list.map { $0.map(RawJSON.string) ?? .null }) }
        switch event {
        case .opponentReady: return call("onOpponentReady", [])
        case .talentDraftStarted(let ms): return call("onTalentDraftStarted", [.number(ms)])
        case .startTimeSet(let ms): return call("onStartTimeSet", [.number(ms)])
        case .opponentDisconnected(let index): return call("onOpponentDisconnected", [.number(Double(index))])
        case .channelError(let message): return call("onChannelError", [.string(message)])
        case .opponentRoundResult(let index, let result):
            return call("onOpponentRoundResult", [.number(Double(index)), .object(result.json)])
        case .opponentLiveState(let index, let state):
            return call("onOpponentLiveState", [
                .object(["score": .number(state.score), "activity": .string(state.activity.rawValue)]),
                .number(Double(index)),
            ])
        case .playerNames(let list, let full):
            return call("onPresenceSync", full ? [names(list), .bool(true)] : [names(list)])
        }
    }

    // MARK: - Globale Lobby

    @Test("Lobby-Drehbuch: Presence, Einladungs-Broadcast, Status")
    func lobbyScenario() async throws {
        let f = Self.root.fields["lobby"]!.fields
        let clock = ManualDuelScheduler(now: Self.now)
        let created = f["created"]!.fields["value"]!.fields
        let backend = ScriptedDuelBackend([
            .ok(.object([
                "invitationId": created["id"]!, "code": created["code"]!, "seed": created["seed"]!,
                "worldId": created["worldId"]!, "participantToken": created["participantToken"]!,
                "inviterName": created["inviterName"]!, "expiresAt": created["expiresAt"]!,
            ])),
        ], clock: clock)
        let bytes = FixtureBytes()
        let events = EventLog<RawJSON>()
        let lobby = DuelLobbyChannel(backend: backend, localPlayerName: " alice! ", presenceKeyBytes: bytes.next(OnlineDuelConfig.presenceKeyByteCount)) { event in
            switch event {
            case .players(let players):
                events.append(.object(["handler": .string("onPlayersSync"), "args": .array([.array(players.map {
                    .object(["presenceKey": .string($0.presenceKey), "playerName": .string($0.playerName),
                             "availability": .string($0.availability.rawValue)])
                })])]))
            case .invitationReceived(let id):
                events.append(.object(["handler": .string("onInvitationReceived"), "args": .array([.string(id)])]))
            case .channelError(let message):
                events.append(.object(["handler": .string("onChannelError"), "args": .array([.string(message)])]))
            }
        }
        let channel = try #require(backend.channels.first)
        #expect(channel.topic == f["topic"]!.stringValue!)
        let config = f["config"]!.fields["config"]!.fields
        #expect(channel.options.isPrivate == (config["private"] == .bool(true)))
        #expect(channel.options.presenceKey == config["presence"]!.fields["key"]!.stringValue!)

        let key = lobby.presenceKey
        func metas(_ entries: [[String: RawJSON]]) -> [RawJSON] { entries.map(RawJSON.object) }
        channel.fire(.presenceSync([
            key: metas([["playerName": .string("Alice"), "availability": .string("available")]]),
            "tab1": metas([["playerName": .string("Bob"), "availability": .string("busy")]]),
            "tab2": metas([["playerName": .string("bob"), "availability": .string("available")]]),
            "tab3": metas([["playerName": .string("Cara!"), "availability": .string("available")]]),
            "tab4": metas([["playerName": .string("!!"), "availability": .string("available")]]),
            "tab5": metas([["playerName": .string("Dan"), "availability": .string("irgendwas")]]),
            "tab6": metas([["playerName": .string("Eve"), "availability": .string("busy")], ["playerName": .string("eve")]]),
            "tab7": [],
        ]))
        for (id, target) in [("invite-1", "ALICE"), ("invite-2", "Bob"), ("", "Alice"), ("invite-3", "alice!!")] {
            channel.fire(.broadcast(event: DuelEventName.invitation, payload: .object([
                "invitationId": .string(id), "targetPlayerName": .string(target),
            ])))
        }
        lobby.setAvailability(.busy)
        let service = DuelService(backend: backend, storage: nil, accountId: { nil }, pause: { _ in })
        let result = await service.createInvitation(worldId: "silberhain", targetPlayerName: "bob")
        let invitation = try result.get()
        lobby.announceInvitation(id: invitation.invitation.id, targetPlayerName: invitation.targetPlayerName)

        #expect(.array(channel.tracks.map(RawJSON.object)) == f["tracks"]!)
        #expect(Self.sent(channel, from: 0) == f["sent"]!)
        #expect(.array(events.all) == f["events"]!)
        #expect(invitation.participantToken == created["participantToken"]!.stringValue!)
        lobby.unsubscribe()
        #expect(channel.unsubscribed)
    }
}
