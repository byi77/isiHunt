import Foundation

/// Reine Regeln des Netzwerk-Duells - Port der Lese- und Pruefteile von
/// `src/systems/NetworkDuelSystem.ts`.
///
/// Jede Funktion hier rechnet wie ihr TS-Vorbild, auch an schiefen Stellen
/// (`Number("77")` ist 77, `String(undefined)` ist "undefined"). Das ist
/// Absicht: Web und App lesen dieselbe Serverantwort, und eine Abweichung
/// zeigte zwei Spielern im selben Raum unterschiedliche Zustaende.
/// `duel.json` aus dem echten TS-Code haelt das fest.
public enum DuelRules {
    /// Ein RPC-Aufruf, wie das Web ihn absendet.
    public struct Call: Sendable, Equatable {
        public let function: String
        public let params: [String: RawJSON]

        public init(_ function: String, _ params: [String: RawJSON] = [:]) {
            self.function = function
            self.params = params
        }
    }

    // MARK: - Texte der eigenen Pruefungen (wortgleich mit dem Web)

    public enum Message {
        public static let invalidToken = "Ungueltiges Teilnehmer-Token vom Server"
        public static let noFreeCode = "Kein freier Code gefunden - bitte erneut versuchen"
        public static let invalidPlayerName = "Ungueltiger Spielername"
        public static let invalidInvitationResponse = "Ungueltige Einladungsantwort vom Server"
        public static let invalidInvitation = "Ungueltige Einladung"
        public static let invalidJoinResponse = "Ungueltige Beitrittsantwort vom Server"
        public static let invalidTalentStart = "Ungueltiger Start der Talentphase vom Server"
        public static let invalidRematchResponse = "Ungueltige Rematch-Antwort vom Server"
        public static let invalidMatchNumber = "Ungueltige Duell-Generation vom Server"
        public static let invalidStartTime = "Ungueltige Startzeit vom Server"
        public static let invalidLobbyPhase = "Ungueltige Lobbyphase vom Server"
        public static let invalidLobbyCapacity = "Ungueltige Lobbykapazitaet vom Server"
        public static let invalidServerTime = "Ungueltige Serverzeit erhalten"
        public static let resultNotSubmitted = "Ergebnis konnte nicht abgegeben werden"
        public static let resultSubmitPrefix = "Ergebnis abgeben: "
        public static let channelStatusPrefix = "Kanalstatus: "
        public static let lobbyTrackFailed = "Duell-Lobby konnte nicht betreten werden"

        public static func codeLength(_ length: Int) -> String { "Ein Code hat \(length) Zeichen" }
    }

    // MARK: - Codes, Seeds, Tokens

    /// TS `normalizeRoomCode`: gross, ohne Leerraum, O->0, I/L->1, gekappt.
    public static func normalizeRoomCode(_ raw: String) -> String {
        var result = ""
        // `toUpperCase()` vor dem Entfernen von Leerraum, wie im Web.
        for character in raw.uppercased() {
            if character.unicodeScalars.allSatisfy({ isJSWhitespace($0) }) { continue }
            switch character {
            case "O": result.append("0")
            case "I", "L": result.append("1")
            default: result.append(character)
            }
        }
        return String(result.prefix(OnlineDuelConfig.roomCodeLength))
    }

    /// JavaScript `\s`: Unicode-Leerraum, Zeilenenden und die BOM.
    private static func isJSWhitespace(_ scalar: Unicode.Scalar) -> Bool {
        scalar == "\u{FEFF}" || scalar.properties.isWhitespace
    }

    /// TS `createRoomCode`: je Byte ein Zeichen, `byte % 33`.
    public static func roomCode(bytes: [UInt8]) -> String {
        let alphabet = OnlineDuelConfig.codeAlphabet
        return String(bytes.map { alphabet[Int($0) % alphabet.count] })
    }

    /// TS `createSeed` / `createPresenceKey`: Kleinbuchstaben-Hex.
    public static func hex(bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02x", $0) }.joined()
    }

    /// TS `/^[a-f0-9]{64}$/i`.
    public static func isParticipantToken(_ value: String) -> Bool {
        value.utf8.count == OnlineDuelConfig.participantTokenLength
            && value.unicodeScalars.allSatisfy { $0.properties.isASCIIHexDigit }
    }

    /// Topic des Raumkanals: `CODE:SEED` (phase_2_37). Ohne Seed faellt das
    /// Web auf das Token zurueck - nur fuer isolierte Tests.
    public static func roomTopic(code: String, sharedChannelKey: String, participantToken: String) -> String {
        code + OnlineDuelConfig.topicSeparator + (sharedChannelKey.isEmpty ? participantToken : sharedChannelKey)
    }

    // MARK: - JavaScript-Hilfen

    /// TS `a ?? b ?? c`: der erste Wert, der weder fehlt noch `null` ist -
    /// sonst der letzte.
    static func coalesce(_ values: RawJSON?...) -> RawJSON? {
        for value in values.dropLast() where value != nil && value != .null { return value }
        return values.last ?? nil
    }

    /// TS `objectFrom`: Text wird als JSON gelesen; was dann ein Objekt (oder
    /// im Text eine Liste) ist, gilt als Datensatz.
    static func objectFrom(_ raw: RawJSON?) -> [String: RawJSON]? {
        guard let raw else { return nil }
        switch raw {
        case .string(let text): return parseJSONObject(text)
        case .object(let fields): return fields
        default: return nil
        }
    }

    /// TS `parseJsonObject`: `typeof [] === 'object'` - eine Liste zaehlt als
    /// Datensatz ohne Felder.
    static func parseJSONObject(_ text: String) -> [String: RawJSON]? {
        guard let parsed = try? RawJSON.parse(text) else { return nil }
        switch parsed {
        case .object(let fields): return fields
        case .array: return [:]
        default: return nil
        }
    }

    /// TS `stringValue`: nur echter Text, sonst leer.
    static func stringValue(_ raw: RawJSON?) -> String {
        raw?.stringValue ?? ""
    }

    /// TS `String(value)` - `undefined` fuer ein fehlendes Feld.
    static func jsString(_ raw: RawJSON?) -> String {
        raw?.jsString ?? "undefined"
    }

    /// TS `Number.isInteger(x)` fuer eine bereits umgewandelte Zahl.
    static func isInteger(_ value: Double) -> Bool {
        value.isFinite && value.rounded(.towardZero) == value
    }

    /// TS `Number.isInteger(raw)` ohne Umwandlung: nur echte Zahlen.
    static func strictInteger(_ raw: RawJSON?) -> Int? {
        guard let number = raw?.numberValue, isInteger(number) else { return nil }
        return Int(exactly: number)
    }

    /// TS `Number.isInteger(Number(raw)) ? Number(raw) : fallback`.
    static func integer(_ raw: RawJSON?, fallback: Int) -> Int {
        let number = RawJSON.toNumber(raw)
        guard isInteger(number), let value = Int(exactly: number) else { return fallback }
        return value
    }

    /// TS `Date.parse(String(raw))`; `nil` steht fuer `NaN`.
    static func parseDate(_ raw: RawJSON?) -> Double? {
        JSDate.parse(jsString(raw))
    }

    /// TS `cleanPresencePlayerName`: nur Text, bereinigt, nie leer.
    public static func cleanPlayerName(_ raw: RawJSON?) -> String? {
        guard let text = raw?.stringValue else { return nil }
        let clean = PlayerName.sanitize(text)
        return clean.isEmpty ? nil : clean
    }

    /// TS `Math.round`: halbe Werte nach oben, auch im Negativen.
    static func jsRound(_ value: Double) -> Double {
        (value + 0.5).rounded(.down)
    }

    // MARK: - Aufrufe (dieselben Funktionen und Parameter wie das Web)

    public static func createRoom(worldId: String, code: String, seed: String) -> Call {
        Call("create_duel_room", [
            "p_world_id": .string(worldId), "p_code": .string(code), "p_seed": .string(seed),
            "p_max_players": .number(Double(OnlineDuelConfig.maxPlayerCount)),
        ])
    }

    public static func createInvitation(worldId: String, targetName: String) -> Call {
        Call("create_duel_invitation", ["p_world_id": .string(worldId), "p_target_player_name": .string(targetName)])
    }

    public static let listInvitations = Call("list_duel_invitations")

    public static func invitationCall(_ function: String, invitationId: String) -> Call {
        Call(function, ["p_invitation_id": .string(invitationId)])
    }

    public static func joinRoom(code: String) -> Call {
        Call("join_duel_room", ["p_code": .string(code)])
    }

    /// Die Raumfunktionen, die nur Code und Teilnehmer-Token brauchen.
    public static func room(_ function: String, code: String, token: String) -> Call {
        Call(function, ["p_code": .string(code), "p_participant_token": .string(token)])
    }

    /// `submit_duel_talent_draft` / `request_duel_rematch`: Build immer auf
    /// das Duellbudget begrenzt, wie `normalizeTalentRanks(draft, 10)`.
    public static func roomWithDraft(_ function: String, code: String, token: String, draft: TalentRanks) -> Call {
        let normalized = TalentAllocationSystem.normalizeTalentRanks(
            draft, budget: ChallengeConfig.duelTalentPointBudget)
        return Call(function, [
            "p_code": .string(code), "p_participant_token": .string(token),
            "p_draft": .object(normalized.raw.mapValues(RawJSON.number)),
        ])
    }

    public static func submitResult(code: String, token: String, result: DuelRoundResult) -> Call {
        Call("submit_duel_result", [
            "p_code": .string(code), "p_participant_token": .string(token), "p_result": .object(result.json),
        ])
    }

    public static let serverTime = Call("get_server_time")

    // MARK: - Antworten lesen

    /// TS `createRoom` nach erfolgreichem Aufruf.
    public static func parseCreatedRoom(
        _ data: RawJSON, code: String, worldId: String, seed: String
    ) -> Result<DuelRoomAccess, DuelFailure> {
        // `String(result.value.data ?? '')`.
        let rawRoom: String = (data == .null) ? "" : data.jsString
        var participantToken = rawRoom
        var serverSeed = seed
        var playerIndex = OnlineDuelConfig.hostPlayerIndex
        var playerCount = 1
        var maxPlayers = OnlineDuelConfig.maxPlayerCount
        // Alte Servermigration: Die Antwort war direkt das Teilnehmer-Token.
        if case .object(let parsed)? = try? RawJSON.parse(rawRoom) {
            if let token = parsed["participantToken"]?.stringValue { participantToken = token }
            if let value = parsed["seed"]?.stringValue, !value.isEmpty { serverSeed = value }
            if let value = strictInteger(parsed["playerIndex"]) { playerIndex = value }
            if let value = strictInteger(parsed["playerCount"]) { playerCount = value }
            if let value = strictInteger(parsed["maxPlayers"]) { maxPlayers = value }
        }
        guard isParticipantToken(participantToken) else {
            return .failure(DuelFailure(.invalidResponse, Message.invalidToken))
        }
        return .success(DuelRoomAccess(
            code: code, seed: serverSeed, worldId: worldId, participantToken: participantToken,
            playerIndex: playerIndex, playerCount: playerCount, maxPlayers: maxPlayers))
    }

    /// TS `createDuelInvitation` nach erfolgreichem Aufruf.
    public static func parseCreatedInvitation(_ data: RawJSON, targetPlayerName: String) -> Result<CreatedDuelInvitation, DuelFailure> {
        guard let record = objectFrom(data) else {
            return .failure(DuelFailure(.invalidResponse, Message.invalidInvitationResponse))
        }
        let invitationId = stringValue(coalesce(record["invitationId"], record["invitation_id"]))
        let code = stringValue(record["code"])
        let seed = stringValue(record["seed"])
        let worldId = stringValue(coalesce(record["worldId"], record["world_id"]))
        let token = stringValue(coalesce(record["participantToken"], record["participant_token"]))
        let inviterName = PlayerName.sanitize(stringValue(coalesce(record["inviterName"], record["inviter_name"])))
        let expiresAt = stringValue(coalesce(record["expiresAt"], record["expires_at"]))
        guard !invitationId.isEmpty, !code.isEmpty, !seed.isEmpty, !worldId.isEmpty, !inviterName.isEmpty,
            !expiresAt.isEmpty, token.isEmpty || isParticipantToken(token)
        else {
            return .failure(DuelFailure(.invalidResponse, Message.invalidInvitationResponse))
        }
        return .success(CreatedDuelInvitation(
            invitation: DuelInvitation(id: invitationId, inviterName: inviterName, worldId: worldId, expiresAt: expiresAt),
            code: code, seed: seed, participantToken: token, targetPlayerName: targetPlayerName))
    }

    /// TS `listDuelInvitations`: unbrauchbare Zeilen fallen still heraus.
    public static func parseInvitations(_ data: RawJSON) -> [DuelInvitation] {
        guard case .array(let rows) = data else { return [] }
        return rows.compactMap { raw in
            guard let record = objectFrom(raw) else { return nil }
            let id = stringValue(record["id"])
            let inviterName = PlayerName.sanitize(stringValue(coalesce(record["inviterName"], record["inviter_name"])))
            let worldId = stringValue(coalesce(record["worldId"], record["world_id"]))
            let expiresAt = stringValue(coalesce(record["expiresAt"], record["expires_at"]))
            guard !id.isEmpty, !inviterName.isEmpty, !worldId.isEmpty, !expiresAt.isEmpty else { return nil }
            return DuelInvitation(id: id, inviterName: inviterName, worldId: worldId, expiresAt: expiresAt)
        }
    }

    /// TS `acceptDuelInvitation` nach erfolgreichem Aufruf.
    public static func parseAcceptedInvitation(_ data: RawJSON) -> Result<DuelRoomAccess, DuelFailure> {
        let invalid = DuelFailure(.invalidResponse, Message.invalidJoinResponse)
        guard case .array(let rows) = data, let first = rows.first, let row = objectFrom(first) else {
            return .failure(invalid)
        }
        let code = stringValue(row["code"])
        let seed = stringValue(row["seed"])
        let worldId = stringValue(coalesce(row["worldId"], row["world_id"]))
        let token = stringValue(coalesce(row["participantToken"], row["participant_token"]))
        let matchNumber = RawJSON.toNumber(coalesce(row["matchNumber"], row["match_number"], .number(1)))
        let playerIndex = RawJSON.toNumber(coalesce(
            row["playerIndex"], row["player_index"], .number(Double(OnlineDuelConfig.fallbackGuestIndex))))
        let playerCount = RawJSON.toNumber(coalesce(
            row["playerCount"], row["player_count"], .number(Double(OnlineDuelConfig.defaultPlayerCount))))
        let maxPlayers = RawJSON.toNumber(coalesce(
            row["maxPlayers"], row["max_players"], .number(Double(OnlineDuelConfig.maxPlayerCount))))
        let maxCount = Double(OnlineDuelConfig.maxPlayerCount)
        guard !code.isEmpty, !seed.isEmpty, !worldId.isEmpty, isParticipantToken(token),
            isInteger(playerIndex), playerIndex >= 1, playerIndex < maxCount,
            isInteger(playerCount), playerCount >= Double(OnlineDuelConfig.defaultPlayerCount), playerCount <= maxCount,
            isInteger(maxPlayers), maxPlayers >= playerCount, maxPlayers <= maxCount
        else { return .failure(invalid) }
        return .success(DuelRoomAccess(
            code: code, seed: seed, worldId: worldId, participantToken: token, playerIndex: Int(playerIndex),
            playerCount: Int(playerCount), maxPlayers: Int(maxPlayers),
            matchNumber: isInteger(matchNumber) && matchNumber > 0 ? Int(matchNumber) : nil))
    }

    /// TS `joinRoom` nach erfolgreichem Aufruf; `nil` = Code unbekannt.
    public static func parseJoinedRoom(_ data: RawJSON, code: String) -> Result<DuelRoomAccess?, DuelFailure> {
        guard case .array(let rows) = data, let row = rows.first, row.isTruthy else { return .success(nil) }
        let fields = row.fields
        let token = jsString(coalesce(fields["participant_token"], .string("")))
        guard isParticipantToken(token) else {
            return .failure(DuelFailure(.invalidResponse, Message.invalidToken))
        }
        return .success(DuelRoomAccess(
            code: code, seed: jsString(fields["seed"]), worldId: jsString(fields["world_id"]),
            participantToken: token,
            playerIndex: integer(fields["player_index"], fallback: OnlineDuelConfig.fallbackGuestIndex),
            playerCount: integer(fields["player_count"], fallback: OnlineDuelConfig.defaultPlayerCount),
            maxPlayers: integer(fields["max_players"], fallback: OnlineDuelConfig.maxPlayerCount)))
    }

    /// TS `startTalentDraft` / `setStartTime`: ein Zeitstempel in ms.
    public static func parseTimestamp(_ data: RawJSON, invalidMessage: String) -> Result<Double, DuelFailure> {
        guard let ms = parseDate(data) else { return .failure(DuelFailure(.invalidResponse, invalidMessage)) }
        return .success(ms)
    }

    /// TS `requestRematch` nach erfolgreichem Aufruf.
    public static func parseRematch(_ data: RawJSON) -> Result<DuelRematchResponse, DuelFailure> {
        let record: [String: RawJSON]?
        switch data {
        case .string(let text): record = parseJSONObject(text)
        case .object(let fields): record = fields
        case .array: record = [:]
        default: record = nil
        }
        guard let record else { return .failure(DuelFailure(.invalidResponse, Message.invalidRematchResponse)) }
        let matchNumber = RawJSON.toNumber(coalesce(record["matchNumber"], record["match_number"]))
        guard isInteger(matchNumber), matchNumber >= 1 else {
            return .failure(DuelFailure(.invalidResponse, Message.invalidMatchNumber))
        }
        let seed = record["seed"]?.stringValue
        return .success(DuelRematchResponse(
            ready: record["ready"]?.isTruthy ?? false, matchNumber: Int(matchNumber),
            seed: (seed?.isEmpty ?? true) ? nil : seed))
    }

    /// TS `parseTalentDraft`: nur ein Objekt, auf das Duellbudget begrenzt.
    /// `Number.isFinite` wandelt nicht um - Text-Raenge zaehlen als 0.
    static func parseTalentDraft(_ raw: RawJSON?) -> TalentRanks {
        guard case .object(let fields)? = raw else { return TalentRanks() }
        var ranks = TalentRanks()
        for (key, value) in fields {
            if let number = value.numberValue { ranks.raw[key] = number }
        }
        return TalentAllocationSystem.normalizeTalentRanks(ranks, budget: ChallengeConfig.duelTalentPointBudget)
    }

    /// TS `parseRoundResult`: ein halb gelesenes Ergebnis ist schlimmer als
    /// keines - dann `nil` wie "noch nicht abgegeben".
    public static func parseRoundResult(_ raw: RawJSON?) -> DuelRoundResult? {
        guard let raw else { return nil }
        let fields: [String: RawJSON]
        switch raw {
        case .object(let value): fields = value
        case .array: fields = [:]
        default: return nil
        }
        let score = RawJSON.toNumber(fields["score"])
        let bestCombo = RawJSON.toNumber(fields["bestCombo"])
        let totalCollected = RawJSON.toNumber(fields["totalCollected"])
        guard score.isFinite, bestCombo.isFinite, totalCollected.isFinite else { return nil }
        return DuelRoundResult(score: score, bestCombo: bestCombo, totalCollected: totalCollected)
    }

    /// TS `parsePlayerResults`: feste Positionen, Host/Gast als Rueckfall.
    static func parsePlayerResults(_ raw: RawJSON?, host: RawJSON?, guest: RawJSON?) -> [DuelRoundResult?] {
        var results = [DuelRoundResult?](repeating: nil, count: OnlineDuelConfig.maxPlayerCount)
        if case .array(let items)? = raw {
            for (index, value) in items.prefix(OnlineDuelConfig.maxPlayerCount).enumerated() {
                results[index] = parseRoundResult(value)
            }
        }
        if results[0] == nil { results[0] = parseRoundResult(host) }
        if results[1] == nil { results[1] = parseRoundResult(guest) }
        return results
    }

    /// TS `getRoomStatus` nach erfolgreichem Aufruf; `nil` = kein Raum.
    public static func parseRoomStatus(_ data: RawJSON) -> DuelRoomStatus? {
        guard case .array(let rows) = data, let first = rows.first, first.isTruthy else { return nil }
        let row = first.fields
        func flag(_ key: String) -> Bool { row[key]?.isTruthy ?? false }
        func time(_ key: String) -> Double? {
            guard row[key]?.isTruthy ?? false else { return nil }
            return parseDate(row[key]) ?? .nan
        }
        return DuelRoomStatus(
            seed: jsString(row["seed"]), worldId: jsString(row["world_id"]),
            matchNumber: integer(row["match_number"], fallback: OnlineDuelConfig.firstMatchNumber),
            hostReady: flag("host_ready"), guestReady: flag("guest_ready"), guestJoined: flag("guest_joined"),
            hostTalentReady: flag("host_talent_ready"), guestTalentReady: flag("guest_talent_ready"),
            hostTalentDraft: parseTalentDraft(row["host_talent_draft"]),
            guestTalentDraft: parseTalentDraft(row["guest_talent_draft"]),
            talentDraftStartedAtMs: time("talent_draft_started_at"),
            talentReadyCount: integer(row["talent_ready_count"], fallback: 0),
            startAtMs: time("start_at"),
            hostResult: parseRoundResult(row["host_result"]), guestResult: parseRoundResult(row["guest_result"]),
            playerCount: integer(row["player_count"], fallback: OnlineDuelConfig.defaultPlayerCount),
            maxPlayers: integer(row["max_players"], fallback: OnlineDuelConfig.maxPlayerCount),
            playerResults: parsePlayerResults(row["player_results"], host: row["host_result"], guest: row["guest_result"]))
    }

    /// Ob eine Absage von `get_duel_lobby_state` einen alten Server ohne
    /// Lobbyvertrag verraet (TS `getDuelLobbyState`).
    public static func isMissingLobbyContract(code: String?, message: String) -> Bool {
        code == OnlineDuelConfig.missingFunctionCode
            || OnlineDuelConfig.missingLobbyContractMarkers.contains { message.contains($0) }
    }

    /// TS `getDuelLobbyState` nach erfolgreichem Aufruf; `nil` = keine Ansicht.
    public static func parseLobbyState(_ data: RawJSON, code: String) -> Result<DuelLobbyState?, DuelFailure> {
        guard let record = objectFrom(data) else { return .success(nil) }
        guard let phaseText = record["phase"]?.stringValue, let phase = DuelLobbyState.Phase(rawValue: phaseText) else {
            return .failure(DuelFailure(.invalidResponse, Message.invalidLobbyPhase))
        }
        var slots: [DuelLobbySlot] = []
        if case .array(let items)? = record["slots"] {
            for raw in items {
                guard let slot = objectFrom(raw) else { continue }
                let index = RawJSON.toNumber(slot["index"])
                guard isInteger(index), index >= 0, index < Double(OnlineDuelConfig.maxPlayerCount),
                    let stateText = slot["state"]?.stringValue, let state = DuelLobbySlot.State(rawValue: stateText)
                else { continue }
                let name = slot["playerName"]?.stringValue.map(PlayerName.sanitize)
                slots.append(DuelLobbySlot(
                    index: Int(index), state: state, playerName: (name?.isEmpty ?? true) ? nil : name,
                    talentReady: slot["talentReady"] == .bool(true)))
            }
        }
        var pending: [PendingDuelInvitation] = []
        if case .array(let items)? = record["pendingInvitations"] {
            for raw in items {
                guard let invitation = objectFrom(raw) else { continue }
                let id = stringValue(invitation["id"])
                let invitee = PlayerName.sanitize(stringValue(coalesce(invitation["inviteeName"], invitation["invitee_name"])))
                let expiresAt = stringValue(coalesce(invitation["expiresAt"], invitation["expires_at"]))
                if !id.isEmpty, !invitee.isEmpty, !expiresAt.isEmpty {
                    pending.append(PendingDuelInvitation(id: id, inviteeName: invitee, expiresAt: expiresAt))
                }
            }
        }
        let playerCount = RawJSON.toNumber(record["playerCount"])
        let maxPlayers = RawJSON.toNumber(record["maxPlayers"])
        guard isInteger(playerCount), isInteger(maxPlayers), playerCount >= 1,
            maxPlayers >= Double(OnlineDuelConfig.minLobbyCapacity),
            maxPlayers <= Double(OnlineDuelConfig.maxPlayerCount), playerCount <= maxPlayers
        else { return .failure(DuelFailure(.invalidResponse, Message.invalidLobbyCapacity)) }
        let serverCode = stringValue(record["code"])
        return .success(DuelLobbyState(
            code: serverCode.isEmpty ? code : serverCode, phase: phase, playerCount: Int(playerCount),
            maxPlayers: Int(maxPlayers), slots: slots, pendingInvitations: pending))
    }

    /// TS `measureClockOffset`: Median der NTP-artigen Schaetzungen.
    public static func clockOffset(samples: [(requestStart: Double, requestEnd: Double, serverTime: Double)]) -> Double {
        let offsets = samples.map { sample -> Double in
            let roundTrip = sample.requestEnd - sample.requestStart
            return jsRound(sample.serverTime - (sample.requestStart + roundTrip / 2))
        }.sorted()
        return offsets.isEmpty ? 0 : offsets[offsets.count / 2]
    }

    // MARK: - Ergebnis-Outbox

    /// TS `isPermanentDuelResultRejection`: Allowlist, keine Heuristik.
    public static func isPermanentResultRejection(_ message: String) -> Bool {
        OnlineDuelConfig.permanentResultRejections.contains { message.contains($0) }
    }

    /// TS `validDuelResult`: dieselben Grenzen wie `submit_duel_result`.
    static func isValidStoredResult(_ raw: RawJSON?) -> Bool {
        guard case .object(let record)? = raw else { return false }
        func integer(_ value: RawJSON?, _ min: Double, _ max: Double) -> Bool {
            guard let number = value?.numberValue else { return false }
            return isInteger(number) && number >= min && number <= max
        }
        guard integer(record["score"], 0, OnlineDuelConfig.maxResultScore),
            integer(record["bestCombo"], 0, OnlineDuelConfig.maxResultCombo),
            integer(record["totalCollected"], 0, OnlineDuelConfig.maxResultCollected)
        else { return false }
        if let duration = record["durationMs"],
            !integer(duration, OnlineDuelConfig.minResultDurationMs, OnlineDuelConfig.maxResultDurationMs)
        {
            return false
        }
        if let collected = record["collected"] {
            guard case .object = collected else { return false }
        }
        return true
    }

    /// TS `/^[0-9A-HJKMNP-Z]{6}$/`.
    static func isStoredRoomCode(_ code: String) -> Bool {
        code.count == OnlineDuelConfig.roomCodeLength && code.allSatisfy { OnlineDuelConfig.codeAlphabet.contains($0) }
    }

    // MARK: - Kanal-Nutzlasten

    /// TS `readPresencePlayerNames`: Name je Spielerposition aus `sync`.
    public static func presencePlayerNames(_ state: [String: [RawJSON]]) -> [String?] {
        (0..<OnlineDuelConfig.maxPlayerCount).map { index in
            guard let latest = state[String(index)]?.last, case .object(let fields) = latest else { return nil }
            return cleanPlayerName(fields["playerName"])
        }
    }

    /// TS `readDuelLobbyPlayers`: fremde Spieler, je Name einmal, sichtbar
    /// bleibt der guenstigere Status; sortiert wie `localeCompare(_, 'de')`.
    public static func lobbyPlayers(_ state: [String: [RawJSON]], localPresenceKey: String) -> [DuelLobbyPlayer] {
        var byName: [String: DuelLobbyPlayer] = [:]
        var order: [String] = []
        // Die Reihenfolge der Schluessel entscheidet bei Gleichstand, wer
        // bleibt - im Web die Einfuegereihenfolge des Objekts. Sortiert ist
        // sie hier wenigstens stabil.
        for presenceKey in state.keys.sorted() {
            guard presenceKey != localPresenceKey, let latest = state[presenceKey]?.last,
                case .object(let record) = latest, let playerName = cleanPlayerName(record["playerName"])
            else { continue }
            let availability: DuelLobbyAvailability =
                record["availability"] == .string(DuelLobbyAvailability.available.rawValue) ? .available : .busy
            let key = playerName.lowercased()
            if let existing = byName[key] {
                guard availability == .available, existing.availability == .busy else { continue }
            } else {
                order.append(key)
            }
            byName[key] = DuelLobbyPlayer(presenceKey: presenceKey, playerName: playerName, availability: availability)
        }
        let german = Locale(identifier: "de")
        return order.compactMap { byName[$0] }.sorted {
            $0.playerName.compare($1.playerName, locale: german) == .orderedAscending
        }
    }

    /// Spielerposition aus einer Nutzlast: ganze Zahl in 0..<4 (`Number()`).
    static func playerIndex(_ raw: RawJSON?) -> Int? {
        let number = RawJSON.toNumber(raw)
        guard isInteger(number), number >= 0, number < Double(OnlineDuelConfig.maxPlayerCount) else { return nil }
        return Int(number)
    }

    /// `Number(x) || 0` aus dem `round-result`-Empfang.
    static func numberOrZero(_ raw: RawJSON?) -> Double {
        let number = RawJSON.toNumber(raw)
        return number.isNaN ? 0 : number
    }
}
