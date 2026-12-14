import Foundation

/// Die Raum-RPCs des Netzwerk-Duells - Port der Request/Response-Haelfte von
/// `NetworkDuelSystem.ts`: nie werfen, Frist je Aufruf, Ergebnisobjekt.
///
/// Ein Aktor, weil zwei Dinge geteilt werden: die Merkung "alter Server ohne
/// Lobbyvertrag" (im Web ein Modulwert) und der laufende Outbox-Durchgang,
/// den sich gleichzeitige Ausloeser teilen wie `pendingDuelFlush` im Web.
public actor DuelService {
    private let backend: DuelBackend
    private let storage: SaveStorage?
    private let accountId: @Sendable () -> String?
    private let timeoutMs: Double
    private let nowMs: @Sendable () -> Double
    private let pause: @Sendable (Double) async -> Void
    private let randomBytes: @Sendable (Int) -> [UInt8]

    private var lobbyContractUnavailable = false
    private var runningFlush: Task<Void, Never>?

    /// - Parameters:
    ///   - storage: Ablage der Ergebnis-Outbox; `nil` heisst ohne Outbox.
    ///   - accountId: Konto fuer den Outbox-Schluessel (TS `currentUserId`).
    ///   - randomBytes: Zufall fuer Raumcode und Seed - in Tests fest.
    public init(
        backend: DuelBackend, storage: SaveStorage?,
        accountId: @escaping @Sendable () -> String?,
        timeoutMs: Double = AccountConfig.backendTimeoutMs,
        nowMs: @escaping @Sendable () -> Double = { Date().timeIntervalSince1970 * 1_000 },
        pause: @escaping @Sendable (Double) async -> Void = { ms in
            try? await Task.sleep(nanoseconds: UInt64(Swift.max(0, ms) * 1_000_000))
        },
        randomBytes: @escaping @Sendable (Int) -> [UInt8] = { count in
            var generator = SystemRandomNumberGenerator()
            return (0..<count).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
        }
    ) {
        self.backend = backend
        self.storage = storage
        self.accountId = accountId
        self.timeoutMs = timeoutMs
        self.nowMs = nowMs
        self.pause = pause
        self.randomBytes = randomBytes
    }

    // MARK: - Aufruf und Fehler

    private func call(_ request: DuelRules.Call) async throws -> RawJSON {
        let backend = self.backend
        return try await withDeadline(ms: timeoutMs) {
            try await backend.rpc(request.function, params: request.params)
        }
    }

    /// Ordnet einen Fehler ein - ein Funkloch ist nie "abgelehnt".
    public static func failure(_ error: Error) -> DuelFailure {
        if let rejection = error as? DuelRPCRejection { return DuelFailure(.rejected, rejection.message) }
        switch error as? BackendFailure {
        case .unreachable?: return DuelFailure(.offline)
        case .timeout?: return DuelFailure(.timeout)
        case .rejected(let message)?: return DuelFailure(.rejected, message)
        case .missingSession?: return DuelFailure(.session)
        case .invalidResponse?: return DuelFailure(.invalidResponse)
        case .notConfigured?: return DuelFailure(.notConfigured)
        case nil:
            // Unbekannte Fehlerart: wie ein Funkloch behandeln, damit nichts
            // Wiederholbares als endgueltig verbucht wird.
            return DuelFailure(.offline, String(describing: error))
        }
    }

    private static func rejectionCode(_ error: Error) -> String? {
        (error as? DuelRPCRejection)?.code
    }

    private func perform<T: Sendable>(
        _ request: DuelRules.Call, _ parse: (RawJSON) -> Result<T, DuelFailure>
    ) async -> Result<T, DuelFailure> {
        do {
            return parse(try await call(request))
        } catch {
            return .failure(Self.failure(error))
        }
    }

    // MARK: - Raum erzeugen, beitreten, Einladungen

    /// TS `createRoom`: Kompatibilitaets-Seed vom Client, bei Code-Kollision
    /// (23505) bis zu dreimal ein neuer Code.
    public func createRoom(worldId: String) async -> Result<DuelRoomAccess, DuelFailure> {
        let seed = DuelRules.hex(bytes: randomBytes(OnlineDuelConfig.seedByteCount))
        for _ in 0..<OnlineDuelConfig.createRoomAttempts {
            let code = DuelRules.roomCode(bytes: randomBytes(OnlineDuelConfig.roomCodeLength))
            do {
                let data = try await call(DuelRules.createRoom(worldId: worldId, code: code, seed: seed))
                return DuelRules.parseCreatedRoom(data, code: code, worldId: worldId, seed: seed)
            } catch {
                guard Self.rejectionCode(error) == OnlineDuelConfig.uniqueViolationCode else {
                    return .failure(Self.failure(error))
                }
            }
        }
        return .failure(DuelFailure(.rejected, DuelRules.Message.noFreeCode))
    }

    /// TS `createDuelInvitation` (ohne den Lobby-Broadcast - den sendet
    /// `DuelLobbyChannel.announceInvitation`, wenn die Lobby offen ist).
    public func createInvitation(worldId: String, targetPlayerName: String) async -> Result<CreatedDuelInvitation, DuelFailure> {
        let target = PlayerName.sanitize(targetPlayerName)
        guard !target.isEmpty else { return .failure(DuelFailure(.invalidInput, DuelRules.Message.invalidPlayerName)) }
        return await perform(DuelRules.createInvitation(worldId: worldId, targetName: target),
                             { DuelRules.parseCreatedInvitation($0, targetPlayerName: target) })
    }

    public func listInvitations() async -> Result<[DuelInvitation], DuelFailure> {
        await perform(DuelRules.listInvitations) { .success(DuelRules.parseInvitations($0)) }
    }

    public func acceptInvitation(id: String) async -> Result<DuelRoomAccess, DuelFailure> {
        guard !id.isEmpty else { return .failure(DuelFailure(.invalidInput, DuelRules.Message.invalidInvitation)) }
        return await perform(DuelRules.invitationCall("accept_duel_invitation", invitationId: id),
                             DuelRules.parseAcceptedInvitation)
    }

    public func declineInvitation(id: String) async -> Result<Void, DuelFailure> {
        await respond(id: id, function: "decline_duel_invitation")
    }

    /// Bricht eine eigene, noch nicht angenommene Einladung ab.
    public func cancelInvitation(id: String) async -> Result<Void, DuelFailure> {
        await respond(id: id, function: "cancel_duel_invitation")
    }

    private func respond(id: String, function: String) async -> Result<Void, DuelFailure> {
        guard !id.isEmpty else { return .failure(DuelFailure(.invalidInput, DuelRules.Message.invalidInvitation)) }
        return await perform(DuelRules.invitationCall(function, invitationId: id)) { _ in .success(()) }
    }

    /// TS `joinRoom`; `nil` = Code unbekannt oder abgelaufen. Der sichtbare
    /// Code-Einstieg ist im Web entfernt (ADR-0022), bleibt aber fuer Tests.
    public func joinRoom(code rawCode: String) async -> Result<DuelRoomAccess?, DuelFailure> {
        let code = DuelRules.normalizeRoomCode(rawCode)
        guard code.count == OnlineDuelConfig.roomCodeLength else {
            return .failure(DuelFailure(.invalidInput, DuelRules.Message.codeLength(OnlineDuelConfig.roomCodeLength)))
        }
        return await perform(DuelRules.joinRoom(code: code)) { DuelRules.parseJoinedRoom($0, code: code) }
    }

    // MARK: - Lobby, Talentphase, Start

    /// TS `markReady` - vom aktuellen Ablauf nicht mehr genutzt, aber Teil
    /// des Vertrags.
    public func markReady(code: String, token: String) async -> Result<Void, DuelFailure> {
        await perform(DuelRules.room("mark_duel_ready", code: code, token: token)) { _ in .success(()) }
    }

    public func submitTalentDraft(code: String, token: String, draft: TalentRanks) async -> Result<Void, DuelFailure> {
        await perform(DuelRules.roomWithDraft("submit_duel_talent_draft", code: code, token: token, draft: draft)) { _ in
            .success(())
        }
    }

    /// Oeffnet die Talentphase; nur der Host darf das. Liefert die Serverzeit.
    public func startTalentDraft(code: String, token: String) async -> Result<Double, DuelFailure> {
        await perform(DuelRules.room("start_duel_talent_draft", code: code, token: token)) {
            DuelRules.parseTimestamp($0, invalidMessage: DuelRules.Message.invalidTalentStart)
        }
    }

    /// Setzt die gemeinsame Startzeit; der Server prueft Host und Bestaetigungen.
    public func setStartTime(code: String, token: String) async -> Result<Double, DuelFailure> {
        await perform(DuelRules.room("set_duel_start_time", code: code, token: token)) {
            DuelRules.parseTimestamp($0, invalidMessage: DuelRules.Message.invalidStartTime)
        }
    }

    public func requestRematch(code: String, token: String, draft: TalentRanks) async -> Result<DuelRematchResponse, DuelFailure> {
        await perform(DuelRules.roomWithDraft("request_duel_rematch", code: code, token: token, draft: draft),
                      DuelRules.parseRematch)
    }

    public func roomStatus(code: String, token: String) async -> Result<DuelRoomStatus?, DuelFailure> {
        await perform(DuelRules.room("get_duel_room", code: code, token: token)) { .success(DuelRules.parseRoomStatus($0)) }
    }

    /// TS `getDuelLobbyState`. Ein alter Server ohne Lobbyvertrag wird einmal
    /// erkannt und danach nicht mehr gefragt; `get_duel_room` bleibt dann die
    /// Rueckfallebene.
    public func lobbyState(code: String, token: String) async -> Result<DuelLobbyState?, DuelFailure> {
        if lobbyContractUnavailable { return .success(nil) }
        do {
            let data = try await call(DuelRules.room("get_duel_lobby_state", code: code, token: token))
            return DuelRules.parseLobbyState(data, code: code)
        } catch {
            let failure = Self.failure(error)
            if failure.kind == .rejected,
                DuelRules.isMissingLobbyContract(code: Self.rejectionCode(error), message: failure.message)
            {
                lobbyContractUnavailable = true
                return .success(nil)
            }
            return .failure(failure)
        }
    }

    /// TS `leaveRoom`: ohne Code oder Token nichts zu tun.
    public func leaveRoom(code: String, token: String) async -> Result<Void, DuelFailure> {
        guard !code.isEmpty, !token.isEmpty else { return .success(()) }
        return await perform(DuelRules.room("leave_duel_room", code: code, token: token)) { _ in .success(()) }
    }

    /// TS `measureClockOffset`: Median mehrerer NTP-artiger Messungen.
    /// `lokale Zeit + Offset` = geschaetzte Serverzeit.
    public func measureClockOffset() async -> Result<Double, DuelFailure> {
        var samples: [(requestStart: Double, requestEnd: Double, serverTime: Double)] = []
        for _ in 0..<OnlineDuelConfig.clockSyncSamples {
            let start = nowMs()
            let data: RawJSON
            do {
                data = try await call(DuelRules.serverTime)
            } catch {
                return .failure(Self.failure(error))
            }
            let end = nowMs()
            guard let serverTime = DuelRules.parseDate(data) else {
                return .failure(DuelFailure(.invalidResponse, DuelRules.Message.invalidServerTime))
            }
            samples.append((start, end, serverTime))
        }
        return .success(DuelRules.clockOffset(samples: samples))
    }

    // MARK: - Rundenergebnis

    /// TS `submitRoundResult`: erst in die Outbox, dann mit Wiederholung
    /// abgeben. Ein Funkloch beim Rundenende darf die Wertung des ganzen
    /// Matches nicht kosten (AUDIT_2026-09-05, Befund 4).
    public func submitRoundResult(code: String, token: String, result: DuelRoundResult) async -> Result<Void, DuelFailure> {
        let account = accountId()
        let payload = RawJSON.object(result.json)
        queue(code: code, token: token, result: payload, account: account)
        let response = await submitWithRetry(code: code, token: token, result: payload)
        if case .failure(let failure) = response, Self.isRetryable(failure) { return response }
        removeQueued(code: code, token: token, account: account)
        return response
    }

    /// TS `flushPendingRoundResults`: gleichzeitige Aufrufe teilen sich einen
    /// Durchgang; das erste wiederholbare Scheitern beendet ihn.
    public func flushPendingRoundResults() async {
        if let running = runningFlush {
            await running.value
            return
        }
        let task = Task { await self.flushOnce() }
        runningFlush = task
        await task.value
        runningFlush = nil
    }

    private func flushOnce() async {
        let account = accountId()
        for item in readPending(account: account) {
            let response = await submitWithRetry(code: item.code, token: item.token, result: item.result)
            if case .failure(let failure) = response, Self.isRetryable(failure) { break }
            removeQueued(code: item.code, token: item.token, account: account)
        }
    }

    /// Wie viele Ergebnisse noch auf die Abgabe warten.
    public func pendingResultCount() -> Int {
        readPending(account: accountId()).count
    }

    /// TS `isRetryableDuelResultError`: alles ausser einer belegten Ablehnung.
    public static func isRetryable(_ failure: DuelFailure) -> Bool {
        !(failure.kind == .rejected && DuelRules.isPermanentResultRejection(failure.message))
    }

    private func submitWithRetry(code: String, token: String, result: RawJSON) async -> Result<Void, DuelFailure> {
        let request = DuelRules.Call("submit_duel_result", [
            "p_code": .string(code), "p_participant_token": .string(token), "p_result": result,
        ])
        var last = DuelFailure(.offline, DuelRules.Message.resultNotSubmitted)
        let delays = OnlineDuelConfig.resultRetryDelaysMs
        for attempt in 0...delays.count {
            if attempt > 0 { await pause(delays[attempt - 1]) }
            do {
                _ = try await call(request)
                return .success(())
            } catch {
                let failure = Self.failure(error)
                if failure.kind == .rejected {
                    // Eine fachliche Ablehnung faellt beim naechsten Versuch
                    // identisch aus. Jede andere Absage wird wiederholt - auch
                    // eine, die nach "noch nicht gestartet" klingt: das
                    // Rundenende kann den Raumstart ueberholen.
                    if DuelRules.isPermanentResultRejection(failure.message) { return .failure(failure) }
                    last = DuelFailure(.rejected, DuelRules.Message.resultSubmitPrefix + failure.message)
                } else {
                    last = failure
                }
            }
        }
        return .failure(last)
    }

    // MARK: - Outbox-Speicher

    struct PendingResult: Equatable {
        let code: String
        let token: String
        let result: RawJSON
        let queuedAt: Double
    }

    private static func key(_ account: String?) -> String {
        OnlineDuelConfig.resultOutboxPrefix + (account ?? OnlineDuelConfig.resultOutboxAnonymous)
    }

    /// TS `readPendingDuelResults`: Unlesbares faellt heraus, hoechstens die
    /// letzten acht.
    private func readPending(account: String?) -> [PendingResult] {
        guard let storage, let text = try? storage.read(Self.key(account)),
            case .array(let entries)? = try? RawJSON.parse(text)
        else { return [] }
        let valid = entries.compactMap { entry -> PendingResult? in
            guard case .object(let fields) = entry,
                let code = fields["code"]?.stringValue, DuelRules.isStoredRoomCode(code),
                let token = fields["participantToken"]?.stringValue,
                (1...OnlineDuelConfig.outboxTokenMaxLength).contains(token.count),
                DuelRules.isValidStoredResult(fields["result"]), let result = fields["result"],
                let queuedAt = fields["queuedAt"]?.numberValue, queuedAt.isFinite
            else { return nil }
            return PendingResult(code: code, token: token, result: result, queuedAt: queuedAt)
        }
        return Array(valid.suffix(OnlineDuelConfig.resultOutboxMax))
    }

    @discardableResult
    private func writePending(_ entries: [PendingResult], account: String?) -> Bool {
        guard let storage else { return false }
        do {
            if entries.isEmpty {
                try storage.remove(Self.key(account))
            } else {
                let json = RawJSON.array(entries.map {
                    ["code": .string($0.code), "participantToken": .string($0.token), "result": $0.result,
                     "queuedAt": .number($0.queuedAt)]
                })
                try storage.write(try json.stringified(), for: Self.key(account))
            }
            return true
        } catch {
            return false
        }
    }

    /// TS `queueDuelResult`: derselbe Raum und Slot ersetzt seinen Eintrag;
    /// ist die Outbox voll, wird nicht gespeichert (der Versuch laeuft trotzdem).
    @discardableResult
    private func queue(code: String, token: String, result: RawJSON, account: String?) -> Bool {
        var next = readPending(account: account).filter { !($0.code == code && $0.token == token) }
        guard next.count < OnlineDuelConfig.resultOutboxMax else { return false }
        next.append(PendingResult(code: code, token: token, result: result, queuedAt: nowMs()))
        return writePending(next, account: account)
    }

    private func removeQueued(code: String, token: String, account: String?) {
        writePending(readPending(account: account).filter { !($0.code == code && $0.token == token) }, account: account)
    }
}
