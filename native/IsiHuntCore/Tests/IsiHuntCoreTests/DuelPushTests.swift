import Foundation
import Testing
@testable import IsiHuntCore

/// Duell-Einladung per Push (Phase 2.79): Nachtruhe, Tageslimits, das Warten
/// ohne Abbrechen, der Wechsel zum naechsten Zufallsgegner und der Weg ueber
/// die Mitteilung.
@Suite("Duell-Einladung per Push")
struct DuelPushRuleTests {
    static let berlin = TimeZone(identifier: "Europe/Berlin")!

    static func utc(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    // MARK: Nachtruhe und Zeitzone

    @Test("Nachtruhe 22-08 Uhr in der Ortszeit des Empfaengers, Grenzen eingeschlossen bzw. ausgeschlossen")
    func quietHours() {
        // Dezember: Berlin = UTC+1.
        #expect(!DuelPushRules.isQuiet(at: Self.utc(2026, 12, 17, 20, 59), timeZone: Self.berlin))
        #expect(DuelPushRules.isQuiet(at: Self.utc(2026, 12, 17, 21, 0), timeZone: Self.berlin), "22:00 ist still")
        #expect(DuelPushRules.isQuiet(at: Self.utc(2026, 12, 17, 23, 30), timeZone: Self.berlin), "ueber Mitternacht")
        #expect(DuelPushRules.isQuiet(at: Self.utc(2026, 12, 18, 6, 59), timeZone: Self.berlin), "07:59 ist still")
        #expect(!DuelPushRules.isQuiet(at: Self.utc(2026, 12, 18, 7, 0), timeZone: Self.berlin), "08:00 ist wach")
        // Dieselbe Weltzeit ist in New York noch Nachmittag.
        let newYork = TimeZone(identifier: "America/New_York")!
        #expect(!DuelPushRules.isQuiet(at: Self.utc(2026, 12, 17, 21, 0), timeZone: newYork))
    }

    @Test("Unbekannte oder fehlende Zeitzone faellt auf Berlin zurueck")
    func timeZoneFallback() {
        #expect(DuelPushRules.timeZone(nil).identifier == DuelPushConfig.fallbackTimeZone)
        #expect(DuelPushRules.timeZone("Mars/Olympus").identifier == DuelPushConfig.fallbackTimeZone)
        #expect(DuelPushRules.timeZone("Asia/Tokyo").identifier == "Asia/Tokyo")
    }

    @Test("Der Tag fuer die Limits ist der Kalendertag des Empfaengers")
    func recipientDay() {
        // 23:30 UTC ist in Berlin schon der naechste Tag.
        let late = Self.utc(2026, 12, 17, 23, 30)
        #expect(DuelPushRules.recipientDay(at: late, timeZone: Self.berlin) == "2026-12-18")
        #expect(DuelPushRules.recipientDay(at: late, timeZone: TimeZone(secondsFromGMT: 0)!) == "2026-12-17")
    }

    // MARK: Limits

    static let noon = utc(2026, 12, 17, 11, 0)
    static let lena = DuelPushRecipient(name: "Lena", listed: true, hasDevice: true, timeZone: "Europe/Berlin")

    static func sent(_ inviter: String, to invitee: String = "Lena", day: String = "2026-12-17") -> DuelPushSent {
        DuelPushSent(inviter: inviter, invitee: invitee, recipientDay: day)
    }

    @Test("Ohne Ja zur Duell-Liste und ohne Geraet keine Einladung")
    func consentAndDevice() {
        var off = Self.lena
        off.listed = false
        #expect(DuelPushRules.blockReason(recipient: off, inviter: "Ben", at: Self.noon, history: []) == .notListed)
        var noDevice = Self.lena
        noDevice.hasDevice = false
        #expect(DuelPushRules.blockReason(recipient: noDevice, inviter: "Ben", at: Self.noon, history: []) == .noDevice)
        #expect(DuelPushRules.blockReason(recipient: Self.lena, inviter: "Ben", at: Self.noon, history: []) == nil)
        let night = Self.utc(2026, 12, 17, 22, 0)
        #expect(DuelPushRules.blockReason(recipient: Self.lena, inviter: "Ben", at: night, history: []) == .quietHours)
    }

    @Test("Hoechstens 6 am Tag je Empfaenger, davon 2 vom selben Herausforderer")
    func dailyLimits() {
        let two = [Self.sent("Ben"), Self.sent("Ben")]
        #expect(DuelPushRules.blockReason(recipient: Self.lena, inviter: "ben", at: Self.noon, history: two) == .challengerLimit)
        #expect(DuelPushRules.blockReason(recipient: Self.lena, inviter: "Cleo", at: Self.noon, history: two) == nil)

        let five = two + ["Cleo", "Dan", "Eli"].map { Self.sent($0) }
        #expect(DuelPushRules.blockReason(recipient: Self.lena, inviter: "Fay", at: Self.noon, history: five) == nil)
        let six = five + [Self.sent("Fay")]
        #expect(DuelPushRules.blockReason(recipient: Self.lena, inviter: "Gus", at: Self.noon, history: six) == .recipientLimit)

        // Gestern und an andere zaehlt nicht.
        let other = [Self.sent("Ben", day: "2026-12-16"), Self.sent("Ben", to: "Mira")]
        #expect(DuelPushRules.blockReason(recipient: Self.lena, inviter: "Ben", at: Self.noon, history: other) == nil)
    }

    @Test("Die Zahlen der Limits stehen so in der Config")
    func configValues() {
        #expect(DuelPushConfig.answerWindowSeconds == 30)
        #expect(DuelPushConfig.maxInvitesPerRecipientPerDay == 6)
        #expect(DuelPushConfig.maxInvitesPerChallengerPerDay == 2)
        #expect(DuelPushConfig.quietStart == ReminderTime(hour: 22, minute: 0))
        #expect(DuelPushConfig.quietEnd == ReminderTime(hour: 8, minute: 0))
        #expect(DuelPushText.notificationSubtitle == "Noch 30 Sekunden")
        #expect(DuelPushText.promptDetail.contains("30 Sekunden"))
        #expect(DuelPushText.promptDetail.contains("22-8 Uhr"))
    }

    // MARK: Warten

    static func wait(_ mode: DuelPushMode, expiresAt: Double = 100_000, offset: Double = 0) -> DuelPushWait {
        DuelPushWait(mode: mode, invitationId: "inv", inviteeName: "Lena", expiresAtServerMs: expiresAt,
                     clockOffsetMs: offset, attempt: 1)
    }

    @Test("Zufallssuche: Ablauf und Absage fuehren zum naechsten Gegner")
    func randomSteps() {
        let wait = Self.wait(.random(searchId: "s"))
        #expect(wait.step(for: .pending) == .keepWaiting)
        #expect(wait.step(for: .accepted) == .enterRoom)
        #expect(wait.step(for: .expired) == .inviteNext)
        #expect(wait.step(for: .declined) == .inviteNext)
        #expect(wait.step(for: .cancelled) == .inviteNext)
    }

    @Test("Gezielt: Ablauf heisst 'hat nicht angenommen', Absage 'hat abgelehnt'")
    func targetedSteps() {
        let wait = Self.wait(.targeted)
        #expect(wait.step(for: .expired) == .giveUp(.pushNotAnswered("Lena")))
        #expect(wait.step(for: .declined) == .giveUp(.pushDeclined("Lena")))
        #expect(DuelNotice.pushNotAnswered("Lena").text == "Lena hat nicht angenommen.")
    }

    @Test("Countdown rechnet mit der Serveruhr und rundet auf")
    func countdown() {
        // Server geht 2 s vor: lokal endet die Frist 2 s frueher als die Serverzahl.
        let wait = Self.wait(.targeted, expiresAt: 32_000, offset: 2_000)
        #expect(wait.expiresAtLocalMs == 30_000)
        #expect(wait.remainingSeconds(localNowMs: 0) == 30)
        #expect(wait.remainingSeconds(localNowMs: 29_001) == 1)
        #expect(wait.remainingSeconds(localNowMs: 30_000) == 0)
        #expect(wait.remainingMs(localNowMs: 40_000) == 0)
    }

    @Test("Funkstille: erst lange nach Fristende aufgeben, ohne ein Ergebnis zu behaupten")
    func noAnswer() {
        let wait = Self.wait(.random(searchId: "s"), expiresAt: 30_000)
        #expect(wait.stepWithoutAnswer(localNowMs: 30_000) == .keepWaiting)
        #expect(wait.stepWithoutAnswer(localNowMs: 30_000 + DuelPushConfig.offlineGiveUpMs) == .giveUp(.pushStateUnknown))
    }

    // MARK: Mitteilung

    @Test("Antippen = Annehmen, 'Ablehnen' sagt ab, Wegwischen und fremde Mitteilungen tun nichts")
    func routes() {
        let kind = DuelPushConfig.payloadKind
        #expect(DuelPushRules.route(actionIdentifier: "x", isDefaultAction: true, kind: kind, invitationId: "i")
            == .accept(invitationId: "i"))
        #expect(DuelPushRules.route(actionIdentifier: DuelPushConfig.acceptActionIdentifier, isDefaultAction: false,
                                    kind: kind, invitationId: "i") == .accept(invitationId: "i"))
        #expect(DuelPushRules.route(actionIdentifier: DuelPushConfig.declineActionIdentifier, isDefaultAction: false,
                                    kind: kind, invitationId: "i") == .decline(invitationId: "i"))
        #expect(DuelPushRules.route(actionIdentifier: "com.apple.UNNotificationDismissActionIdentifier",
                                    isDefaultAction: false, kind: kind, invitationId: "i") == nil)
        #expect(DuelPushRules.route(actionIdentifier: "x", isDefaultAction: true, kind: "daily", invitationId: "i") == nil)
        #expect(DuelPushRules.route(actionIdentifier: "x", isDefaultAction: true, kind: kind, invitationId: "") == nil)
    }

    @Test("Geraete-Token als Hex, Suchkennung als UUID")
    func formats() {
        let token = DuelPushRules.deviceTokenHex(Data((0..<32).map { UInt8($0) }))
        #expect(token.count == 64 && token.hasPrefix("000102"))
        #expect(DuelPushRules.isDeviceToken(token))
        #expect(!DuelPushRules.isDeviceToken("ABC"))
        #expect(!DuelPushRules.isDeviceToken(token.uppercased()))
        let search = DuelPushRules.searchId(bytes: (0..<16).map { UInt8($0 * 3) })
        #expect(search.count == 36)
        #expect(search.split(separator: "-").map(\.count) == [8, 4, 4, 4, 12])
    }

    @Test("Annahme: nur bekannte Absagen sind endgueltig, ein Funkloch nicht")
    func acceptAllowlist() {
        #expect(DuelPushRules.isFinalAcceptRejection(DuelFailure(.rejected, "Einladung abgelaufen")))
        #expect(!DuelPushRules.isFinalAcceptRejection(DuelFailure(.offline)))
        #expect(!DuelPushRules.isFinalAcceptRejection(DuelFailure(.rejected, "irgendwas Neues")))
    }
}

/// Nachgebauter Push-Zugang fuer die Service-Tests: Antworten nach Drehbuch.
private final class ScriptedPushBackend: DuelPushBackend, @unchecked Sendable {
    private let lock = NSLock()
    private var rpcAnswers: [Result<RawJSON, Error>]
    private var functionAnswers: [Result<FunctionResponse, Error>]
    private(set) var rpcCalls = 0
    private(set) var functionCalls = 0

    init(rpc: [Result<RawJSON, Error>] = [], functions: [Result<FunctionResponse, Error>] = []) {
        rpcAnswers = rpc
        functionAnswers = functions
    }

    func rpc(_ function: String, params: [String: RawJSON]) async throws -> RawJSON {
        try lock.withLock {
            rpcCalls += 1
            return try rpcAnswers.removeFirst().get()
        }
    }

    func invokeFunction(_ name: String, body: [String: RawJSON]) async throws -> FunctionResponse {
        try lock.withLock {
            functionCalls += 1
            return try functionAnswers.removeFirst().get()
        }
    }
}

@Suite("Duell-Push: Netz")
struct DuelPushServiceTests {
    static let token = String(repeating: "ab", count: 32)

    @Test("Abmelden des Tokens wird nach Funkloch wiederholt")
    func unregisterRetries() async {
        let backend = ScriptedPushBackend(rpc: [.failure(BackendFailure.unreachable), .success(.bool(true))])
        let service = DuelPushService(backend: backend, pause: { _ in })
        let result = await service.unregisterDevice(token: Self.token)
        #expect((try? result.get()) != nil)
        #expect(backend.rpcCalls == 2)
    }

    @Test("Eine Absage des Servers wird nicht wiederholt")
    func unregisterRejected() async {
        let backend = ScriptedPushBackend(rpc: [.failure(DuelRPCRejection(code: "P0001", message: "Anmeldung erforderlich"))])
        let service = DuelPushService(backend: backend, pause: { _ in })
        let result = await service.unregisterDevice(token: Self.token)
        guard case .failure(let failure) = result else {
            Issue.record("Absage nicht gemeldet")
            return
        }
        #expect(failure == DuelFailure(.rejected, "Anmeldung erforderlich"))
        #expect(backend.rpcCalls == 1)
    }

    @Test("Versand: 503 wird wiederholt, 'schon verschickt' nicht")
    func delivery() async {
        let ok = FunctionResponse(status: 200, body: .object(["ok": .bool(true), "devices": .number(2)]))
        let busy = FunctionResponse(status: 503, body: .object(["ok": .bool(false), "retryable": .bool(true)]))
        let backend = ScriptedPushBackend(functions: [.success(busy), .success(ok)])
        let service = DuelPushService(backend: backend, pause: { _ in })
        #expect(await service.deliver(invitationId: "i") == .sent(devices: 2))
        #expect(backend.functionCalls == 2)

        let claimed = FunctionResponse(status: 200, body: .object(["ok": .bool(false), "reason": .string("already_claimed")]))
        let once = ScriptedPushBackend(functions: [.success(claimed)])
        #expect(await DuelPushService(backend: once, pause: { _ in }).deliver(invitationId: "i")
            == .skipped(reason: "already_claimed"))
        #expect(once.functionCalls == 1)
    }

    @Test("Antwort ohne eigenen Raum ist unbrauchbar")
    func createdNeedsRoom() {
        var fields: [String: RawJSON] = [
            "invitationId": .string("i"), "code": .string("ABCDEF"), "seed": .string("s"), "worldId": .string("w"),
            "participantToken": .string(String(repeating: "a", count: 64)), "inviterName": .string("Ben"),
            "expiresAt": .string("x"), "inviteeName": .string("Lena"), "expiresAtMs": .number(5),
            "serverNowMs": .number(4),
        ]
        guard case .success(let created) = DuelPushRules.parseCreated(.object(fields)) else {
            Issue.record("gueltige Antwort abgelehnt")
            return
        }
        #expect(created.inviteeName == "Lena" && created.expiresAtMs == 5)
        fields["participantToken"] = .null
        #expect((try? DuelPushRules.parseCreated(.object(fields)).get()) == nil)
    }
}

/// Herausforderer und Eingeladene gegen den nachgebauten Server.
@MainActor
@Suite("Duell-Push: Ablauf")
struct DuelPushSessionTests {
    /// 2026-12-17 12:00 UTC - in Berlin 13 Uhr, also keine Nachtruhe.
    static let start: Double = 1_797_508_800_000

    final class Device {
        let name: String
        let client: FakeDuelClient
        let session: OnlineDuelSession

        @MainActor
        init(_ name: String, server: FakeDuelServer, withPush: Bool = true) {
            self.name = name
            client = server.client(name)
            let clock = server.clock
            let service = DuelService(backend: client, storage: InMemorySaveStorage(), accountId: { "acc-\(name)" },
                                      nowMs: { clock.now() }, pause: { _ in })
            let challenge = ChallengeSystem(save: SaveSystem(storage: InMemorySaveStorage()), bonuses: NoChallengeBonuses())
            session = OnlineDuelSession(
                service: service, backend: client, challenge: challenge, scheduler: clock,
                playerName: { name }, isSignedIn: { true },
                push: withPush ? DuelPushService(backend: client, pause: { _ in }) : nil)
        }

        @MainActor var snap: DuelSessionSnapshot { session.snapshot }
    }

    let clock = ManualDuelScheduler(now: start)
    let server: FakeDuelServer

    init() {
        server = FakeDuelServer(clock: clock)
        for name in ["Jonas", "Lena"] {
            server.pushMembers[name] = DuelPushRecipient(name: name, listed: true, hasDevice: true, timeZone: "Europe/Berlin")
        }
        server.pushMembers["Kai"] = DuelPushRecipient(name: "Kai", listed: false, hasDevice: true, timeZone: nil)
    }

    func settle(_ devices: [Device]) async {
        for _ in 0..<6 {
            for device in devices { await device.session.waitUntilIdle() }
            await Task.yield()
        }
    }

    func advance(_ ms: Double, _ devices: [Device], step: Double = 250) async {
        var left = ms
        while left > 0 {
            let chunk = Swift.min(step, left)
            clock.advance(chunk)
            left -= chunk
            await settle(devices)
        }
    }

    var window: Double { Double(DuelPushConfig.answerWindowSeconds) * 1_000 }

    @Test("Zufallssuche: Countdown ohne Abbrechen, Ablauf, naechster Gegner nimmt an")
    func randomSearch() async {
        let ben = Device("Ben", server: server)
        let jonas = Device("Jonas", server: server)
        let all = [ben, jonas]
        ben.session.openLobby(worldId: "silberhain")
        await settle(all)

        await ben.session.inviteRandomOpponent()
        await settle(all)
        // Die Liste ist alphabetisch: zuerst Jonas, Kai steht nicht drin.
        #expect(ben.snap.phase == .awaitingOpponent)
        #expect(ben.snap.pushWait?.inviteeName == "Jonas")
        #expect(!ben.snap.canLeave)
        #expect(ben.snap.pushWait?.remainingSeconds(localNowMs: clock.now()) == DuelPushConfig.answerWindowSeconds)
        #expect(ben.client.calls("fn:\(DuelPushConfig.deliveryFunction)") == 1, "Versand angestossen")

        // Verlassen ist waehrend der Frist wirkungslos.
        await ben.session.leave()
        #expect(ben.snap.phase == .awaitingOpponent, "Herausforderer darf nicht abbrechen")

        // Jonas reagiert nicht: nach 30 s kommt Lena dran.
        await advance(window + DuelPushConfig.statusPollIntervalMs, all)
        #expect(ben.snap.phase == .awaitingOpponent)
        #expect(ben.snap.pushWait?.inviteeName == "Lena")
        #expect(ben.snap.pushWait?.attempt == 2)

        // Lena ist nicht als Geraet nachgebaut - der Server bucht ihre Annahme
        // ueber ein eigenes Geraet.
        let lena = Device("Lena", server: server)
        lena.session.openLobby(worldId: "silberhain")
        await settle([ben, lena])
        let id = server.pendingPushInvitation(for: "Lena")
        #expect(id != nil)
        await lena.session.acceptInvitation(id: id ?? "")
        await settle([ben, lena])
        await advance(DuelPushConfig.statusPollIntervalMs + OnlineDuelConfig.startPollIntervalMs, [ben, lena])
        #expect(ben.snap.phase == .roomLobby)
        #expect(ben.snap.isHost && ben.snap.playerCount == 2)
        #expect(lena.snap.phase == .roomLobby && lena.snap.roomCode == ben.snap.roomCode)
        #expect(ben.snap.canLeave)
    }

    @Test("Zufallssuche ohne weitere Kandidaten endet in der Lobby")
    func randomRunsOut() async {
        server.pushMembers["Lena"] = nil
        let ben = Device("Ben", server: server)
        ben.session.openLobby(worldId: "silberhain")
        await ben.session.inviteRandomOpponent()
        await settle([ben])
        #expect(ben.snap.pushWait?.inviteeName == "Jonas")
        await advance(window + DuelPushConfig.statusPollIntervalMs, [ben])
        #expect(ben.snap.phase == .browsing)
        #expect(ben.snap.notice == .noFurtherOpponent)
        #expect(ben.snap.canLeave)
    }

    @Test("Gezielt per Name: Ablauf fuehrt zurueck mit 'hat nicht angenommen'")
    func targetedExpires() async {
        let ben = Device("Ben", server: server)
        ben.session.openLobby(worldId: "silberhain")
        await settle([ben])
        await ben.session.invitePlayer(named: "lena")
        await settle([ben])
        #expect(ben.snap.phase == .awaitingOpponent && ben.snap.pushWait?.inviteeName == "Lena")
        await advance(window - DuelPushConfig.statusPollIntervalMs, [ben])
        #expect(ben.snap.phase == .awaitingOpponent, "vor Fristende wird gewartet")
        await advance(DuelPushConfig.statusPollIntervalMs * 2, [ben])
        #expect(ben.snap.phase == .browsing)
        #expect(ben.snap.notice.text == "Lena hat nicht angenommen.")
    }

    @Test("Gezielt: Ablehnen beendet das Warten sofort")
    func targetedDeclined() async {
        let ben = Device("Ben", server: server)
        let lena = Device("Lena", server: server)
        ben.session.openLobby(worldId: "silberhain")
        await settle([ben, lena])
        await ben.session.invitePlayer(named: "Lena")
        await settle([ben, lena])
        let id = server.pendingPushInvitation(for: "Lena") ?? ""
        _ = await DuelService(backend: lena.client, storage: nil, accountId: { nil }).declineInvitation(id: id)
        await advance(DuelPushConfig.statusPollIntervalMs, [ben, lena])
        #expect(ben.snap.phase == .browsing)
        #expect(ben.snap.notice == .pushDeclined("Lena"))
    }

    @Test("Nicht in der Liste: keine Push-Einladung")
    func notListed() async {
        let ben = Device("Ben", server: server)
        ben.session.openLobby(worldId: "silberhain")
        await settle([ben])
        await ben.session.invitePlayer(named: "Kai")
        await settle([ben])
        #expect(ben.snap.phase == .browsing)
        #expect(ben.snap.notice == .failure(DuelFailure(.rejected, DuelPushRules.Message.playerUnreachable)))
    }

    @Test("Annehmen nach Fristende scheitert serverseitig - die Uhr des Geraets zaehlt nicht")
    func acceptAfterDeadline() async {
        let ben = Device("Ben", server: server)
        let lena = Device("Lena", server: server)
        ben.session.openLobby(worldId: "silberhain")
        await settle([ben, lena])
        await ben.session.invitePlayer(named: "Lena")
        await settle([ben, lena])
        let id = server.pendingPushInvitation(for: "Lena") ?? ""
        // Ben fragt nicht ab (sein Poll laeuft erst danach): Die Frist rechnet
        // der Server bei der Annahme selbst ab.
        clock.advance(window)
        lena.session.openLobby(worldId: "silberhain")
        await lena.session.acceptInvitation(id: id)
        await settle([ben, lena])
        #expect(lena.snap.phase == .browsing)
        #expect(lena.snap.notice == .pushInvitationGone)
    }

    @Test("Ohne Push-Zugang laedt 'per Name' wie bisher ueber die Lobby ein")
    func withoutPush() async {
        let ben = Device("Ben", server: server, withPush: false)
        ben.session.openLobby(worldId: "silberhain")
        await settle([ben])
        #expect(!ben.session.supportsPushInvitations)
        await ben.session.invitePlayer(named: "Lena")
        await settle([ben])
        #expect(ben.snap.phase == .roomLobby)
        #expect(ben.client.calls("invite_duel_player_by_push") == 0)
    }
}
