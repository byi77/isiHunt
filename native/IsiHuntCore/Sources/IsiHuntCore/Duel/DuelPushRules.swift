import Foundation

// Regeln der Duell-Einladung per Push (Phase 2.79): wer eine Einladung
// bekommen darf, wie das Warten des Herausforderers verlaeuft und wie die
// RPCs aussehen. Ohne Netz und ohne Oberflaeche, damit `swift test` sie
// pruefen kann - entschieden wird auf dem Server, die Regeln hier spiegeln
// ihn fuer Texte, Countdown und den Demo-Server des Debug-Builds.

/// Ist der Spieler in der Duell-Liste? `answered == false` heisst: Die
/// Frage "Moechtest du herausgefordert werden?" kam noch nie - dann zeigt
/// die App einmal die Karte.
public struct DuelListMembership: Sendable, Equatable {
    public var answered: Bool
    public var optedIn: Bool

    public init(answered: Bool, optedIn: Bool) {
        self.answered = answered
        self.optedIn = optedIn
    }
}

/// Warum ein Spieler gerade keine Push-Einladung bekommt. Dieselben
/// Kennungen liefert `duel_push_block_reason()` in Phase 2.79.
public enum DuelPushBlock: String, Sendable, Equatable, CaseIterable {
    /// Nicht in der Duell-Liste (nie "Ja" gesagt oder ausgeschaltet).
    case notListed = "not_listed"
    /// Kein aktives Geraete-Token - die Mitteilung kaeme nirgends an.
    case noDevice = "no_device"
    /// Nachtruhe in seiner Ortszeit.
    case quietHours = "quiet_hours"
    /// Heute schon so viele Push-Einladungen wie erlaubt.
    case recipientLimit = "recipient_limit"
    /// Heute schon so viele vom selben Herausforderer.
    case challengerLimit = "challenger_limit"
}

/// Was der Server ueber einen moeglichen Empfaenger weiss.
public struct DuelPushRecipient: Sendable, Equatable {
    public var name: String
    public var listed: Bool
    public var hasDevice: Bool
    /// IANA-Kennung des zuletzt gemeldeten Geraets, sonst `nil`.
    public var timeZone: String?

    public init(name: String, listed: Bool, hasDevice: Bool, timeZone: String?) {
        self.name = name
        self.listed = listed
        self.hasDevice = hasDevice
        self.timeZone = timeZone
    }
}

/// Eine schon verschickte Push-Einladung - fuer die Tageslimits.
public struct DuelPushSent: Sendable, Equatable {
    public var inviter: String
    public var invitee: String
    /// Kalendertag des Empfaengers (`yyyy-MM-dd` in seiner Zeitzone).
    public var recipientDay: String

    public init(inviter: String, invitee: String, recipientDay: String) {
        self.inviter = inviter
        self.invitee = invitee
        self.recipientDay = recipientDay
    }
}

/// Stand einer Push-Einladung, wie `get_duel_push_invitation` ihn meldet.
public enum DuelPushStatus: String, Sendable, Equatable, CaseIterable {
    case pending, accepted, declined, expired, cancelled
}

/// Antwort von `invite_random_duel_opponent` bzw. `invite_duel_player_by_push`.
public struct CreatedDuelPushInvitation: Sendable, Equatable {
    /// Raum und Einladung wie bei `create_duel_invitation` - die Push-
    /// Einladung IST eine normale Einladung, nur mit kurzer Frist.
    public var created: CreatedDuelInvitation
    public var inviteeName: String
    public var expiresAtMs: Double
    public var serverNowMs: Double
}

/// Antwort von `get_duel_push_invitation`.
public struct DuelPushInvitationState: Sendable, Equatable {
    public var status: DuelPushStatus
    public var inviteeName: String
    public var expiresAtMs: Double
    public var serverNowMs: Double
}

/// Antippen einer Duell-Mitteilung.
public enum DuelPushRoute: Sendable, Equatable {
    /// Antippen oder "Annehmen": direkt in den Kampf.
    case accept(invitationId: String)
    /// "Ablehnen": im Hintergrund absagen, der Herausforderer wartet dann
    /// nicht weiter.
    case decline(invitationId: String)
}

/// Wie gesucht wird.
public enum DuelPushMode: Sendable, Equatable {
    /// Zufall aus der Duell-Liste; `searchId` haelt fest, wer in dieser
    /// Suche schon dran war - der Server laedt ihn nicht noch einmal ein.
    case random(searchId: String)
    /// Ein bestimmter Spieler (aus dem Warteraum oder per Name).
    case targeted
}

/// Was nach einer Statusabfrage passiert.
public enum DuelPushStep: Sendable, Equatable {
    case keepWaiting
    /// Angenommen: in den Raum, den die Einladung angelegt hat.
    case enterRoom
    /// Zufallssuche: den naechsten aus der Liste einladen.
    case inviteNext
    /// Gezielte Einladung (oder Funkstille): zurueck in die Lobby, mit Hinweis.
    case giveUp(DuelNotice)
}

/// Das Warten des Herausforderers auf eine Push-Einladung.
///
/// Ein Abbrechen gibt es hier bewusst nicht: Die Einladung laeuft genau
/// `DuelPushConfig.answerWindowSeconds`, und so lange wartet der
/// Herausforderer (Vorgabe des Nutzers). Enden kann das Warten nur durch die
/// Antwort des Eingeladenen oder durch die Frist - beides entscheidet der
/// Server.
public struct DuelPushWait: Sendable, Equatable {
    public var mode: DuelPushMode
    public var invitationId: String
    public var inviteeName: String
    /// Serverzeit (ms), zu der die Einladung verfaellt.
    public var expiresAtServerMs: Double
    /// Serveruhr minus lokale Uhr (wie `DuelSessionSnapshot.clockOffsetMs`) -
    /// aus der Antwort der Einladung geschaetzt, Mitte der Anfrage.
    public var clockOffsetMs: Double
    /// Der wievielte Gegner dieser Suche (ab 1).
    public var attempt: Int

    public init(mode: DuelPushMode, invitationId: String, inviteeName: String, expiresAtServerMs: Double,
                clockOffsetMs: Double, attempt: Int) {
        self.mode = mode
        self.invitationId = invitationId
        self.inviteeName = inviteeName
        self.expiresAtServerMs = expiresAtServerMs
        self.clockOffsetMs = clockOffsetMs
        self.attempt = attempt
    }

    public var isRandom: Bool {
        if case .random = mode { return true }
        return false
    }

    /// Lokale Uhr, zu der die Frist endet - fuer den Countdown.
    public var expiresAtLocalMs: Double { expiresAtServerMs - clockOffsetMs }

    /// Restzeit, nie negativ.
    public func remainingMs(localNowMs: Double) -> Double {
        Swift.max(0, expiresAtLocalMs - localNowMs)
    }

    /// Ganze Sekunden fuer die Anzeige - aufgerundet, damit "0" erst
    /// erscheint, wenn die Frist wirklich um ist.
    public func remainingSeconds(localNowMs: Double) -> Int {
        let msPerSecond = 1_000.0
        return Int((remainingMs(localNowMs: localNowMs) / msPerSecond).rounded(.up))
    }

    /// Antwort des Servers auf die Statusabfrage.
    public func step(for status: DuelPushStatus) -> DuelPushStep {
        switch status {
        case .pending:
            // Auch nach lokalem Fristende: Ob jemand in letzter Sekunde
            // angenommen hat, weiss nur der Server.
            return .keepWaiting
        case .accepted:
            return .enterRoom
        case .declined:
            return isRandom ? .inviteNext : .giveUp(.pushDeclined(inviteeName))
        case .expired, .cancelled:
            return isRandom ? .inviteNext : .giveUp(.pushNotAnswered(inviteeName))
        }
    }

    /// Keine Antwort vom Server: Erst lange nach Fristende aufgeben, und
    /// dann ohne Behauptung, ob angenommen wurde (ADR-0047 - ein Funkloch
    /// ist kein "abgelaufen").
    public func stepWithoutAnswer(localNowMs: Double) -> DuelPushStep {
        localNowMs - expiresAtLocalMs >= DuelPushConfig.offlineGiveUpMs ? .giveUp(.pushStateUnknown) : .keepWaiting
    }
}

public enum DuelPushRules {
    /// Wortgleich mit den Meldungen aus Phase 2.79.
    public enum Message {
        public static let nobodyAvailable = "Gerade ist niemand aus der Duell-Liste erreichbar"
        public static let playerUnreachable = "Spieler ist gerade nicht erreichbar"
        public static let stillRunning = "Die Einladung laeuft noch"
        public static let invalidResponse = "Ungueltige Antwort zur Push-Einladung vom Server"
        public static let invalidMembership = "Ungueltige Antwort zur Duell-Liste vom Server"
    }

    /// Absagen beim Annehmen, nach denen ein erneuter Versuch nichts mehr
    /// aendert (Phase 2.39/2.65). Alles andere - auch Unbekanntes - darf
    /// wiederholt werden.
    public static let finalAcceptRejections = [
        "Einladung abgelaufen",
        "Einladung ist nicht mehr offen",
        "Einladung nicht gefunden",
        "Duellraum ist nicht mehr verfuegbar",
        "Die Duell-Lobby ist bereits geschlossen",
    ]

    public static func isFinalAcceptRejection(_ failure: DuelFailure) -> Bool {
        failure.kind == .rejected && finalAcceptRejections.contains { failure.message.contains($0) }
    }

    /// Niemand (mehr) in der Liste zu haben - kein Fehler, das Ende der Suche.
    public static func isNobodyAvailable(_ failure: DuelFailure) -> Bool {
        failure.kind == .rejected && failure.message.contains(Message.nobodyAvailable)
    }

    // MARK: - Zeit und Limits

    public static func timeZone(_ identifier: String?, limits: DuelPushLimits = DuelPushConfig.standardLimits) -> TimeZone {
        if let identifier, let zone = TimeZone(identifier: identifier) { return zone }
        return TimeZone(identifier: limits.fallbackTimeZone) ?? TimeZone(secondsFromGMT: 0)!
    }

    private static func calendar(_ zone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar
    }

    /// Nachtruhe in der Ortszeit des Empfaengers?
    public static func isQuiet(at date: Date, timeZone: TimeZone, limits: DuelPushLimits = DuelPushConfig.standardLimits) -> Bool {
        let parts = calendar(timeZone).dateComponents([.hour, .minute], from: date)
        let time = ReminderTime(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
        let quiet = DailyReminderSchedule(slots: [], quietStart: limits.quietStart, quietEnd: limits.quietEnd,
                                          plannedDays: 0, maxPerDay: 0)
        return quiet.isQuiet(time)
    }

    /// Kalendertag des Empfaengers - die Tageslimits zaehlen in seiner Zeit,
    /// genau wie die Nachtruhe.
    public static func recipientDay(at date: Date, timeZone: TimeZone) -> String {
        let parts = calendar(timeZone).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Darf `inviter` diesem Empfaenger jetzt eine Push-Einladung schicken?
    /// `nil` heisst ja. Dieselbe Reihenfolge wie `duel_push_block_reason()`.
    public static func blockReason(
        recipient: DuelPushRecipient, inviter: String, at date: Date, history: [DuelPushSent],
        limits: DuelPushLimits = DuelPushConfig.standardLimits
    ) -> DuelPushBlock? {
        guard recipient.listed else { return .notListed }
        guard recipient.hasDevice else { return .noDevice }
        let zone = timeZone(recipient.timeZone, limits: limits)
        if isQuiet(at: date, timeZone: zone, limits: limits) { return .quietHours }
        let day = recipientDay(at: date, timeZone: zone)
        let today = history.filter { $0.invitee.lowercased() == recipient.name.lowercased() && $0.recipientDay == day }
        if today.count >= limits.maxPerRecipientPerDay { return .recipientLimit }
        if today.filter({ $0.inviter.lowercased() == inviter.lowercased() }).count >= limits.maxPerChallengerPerDay {
            return .challengerLimit
        }
        return nil
    }

    // MARK: - Geraete-Token und Mitteilung

    /// Apple liefert das Token als Bytes; Server und APNs erwarten Hex.
    public static func deviceTokenHex(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }

    public static func isDeviceToken(_ value: String) -> Bool {
        (DuelPushConfig.deviceTokenMinLength...DuelPushConfig.deviceTokenMaxLength).contains(value.count)
            && value.allSatisfy { $0.isHexDigit && !$0.isUppercase }
    }

    /// Kennung einer Suche in UUID-Form - der Server speichert sie als `uuid`.
    public static func searchId(bytes: [UInt8]) -> String {
        let hex = DuelRules.hex(bytes: Array(bytes.prefix(16)) + Array(repeating: 0, count: Swift.max(0, 16 - bytes.count)))
        let parts = [hex.prefix(8), hex.dropFirst(8).prefix(4), hex.dropFirst(12).prefix(4), hex.dropFirst(16).prefix(4),
                     hex.dropFirst(20)]
        return parts.map(String.init).joined(separator: "-")
    }

    /// Was beim Antippen passiert. `isDefaultAction` = die Mitteilung selbst
    /// wurde angetippt (zaehlt wie "Annehmen"); Wegwischen fuehrt nirgendwohin.
    public static func route(actionIdentifier: String, isDefaultAction: Bool, kind: String?,
                             invitationId: String?) -> DuelPushRoute? {
        guard kind == DuelPushConfig.payloadKind, let invitationId, !invitationId.isEmpty else { return nil }
        if isDefaultAction || actionIdentifier == DuelPushConfig.acceptActionIdentifier {
            return .accept(invitationId: invitationId)
        }
        if actionIdentifier == DuelPushConfig.declineActionIdentifier { return .decline(invitationId: invitationId) }
        return nil
    }

    // MARK: - Aufrufe

    public static let membership = DuelRules.Call("get_duel_list_membership")

    public static func setMembership(_ optedIn: Bool) -> DuelRules.Call {
        DuelRules.Call("set_duel_list_membership", ["p_opted_in": .bool(optedIn)])
    }

    public static func registerDevice(token: String, environment: String, appVersion: String, timeZone: String) -> DuelRules.Call {
        DuelRules.Call("register_duel_push_device", [
            "p_token": .string(token), "p_environment": .string(environment),
            "p_app_version": .string(appVersion), "p_time_zone": .string(timeZone),
        ])
    }

    public static func unregisterDevice(token: String) -> DuelRules.Call {
        DuelRules.Call("unregister_duel_push_device", ["p_token": .string(token)])
    }

    public static func inviteRandom(worldId: String, searchId: String) -> DuelRules.Call {
        DuelRules.Call("invite_random_duel_opponent", ["p_world_id": .string(worldId), "p_search_id": .string(searchId)])
    }

    public static func invite(worldId: String, playerName: String) -> DuelRules.Call {
        DuelRules.Call("invite_duel_player_by_push", [
            "p_world_id": .string(worldId), "p_target_player_name": .string(playerName),
        ])
    }

    public static func invitationState(id: String) -> DuelRules.Call {
        DuelRules.Call("get_duel_push_invitation", ["p_invitation_id": .string(id)])
    }

    // MARK: - Antworten

    public static func parseMembership(_ data: RawJSON) -> Result<DuelListMembership, DuelFailure> {
        guard let record = DuelRules.objectFrom(data), case .bool(let answered)? = record["answered"],
            case .bool(let optedIn)? = record["optedIn"]
        else { return .failure(DuelFailure(.invalidResponse, Message.invalidMembership)) }
        return .success(DuelListMembership(answered: answered, optedIn: optedIn))
    }

    public static func parseCreated(_ data: RawJSON) -> Result<CreatedDuelPushInvitation, DuelFailure> {
        let invalid = DuelFailure(.invalidResponse, Message.invalidResponse)
        guard let record = DuelRules.objectFrom(data) else { return .failure(invalid) }
        let inviteeName = PlayerName.sanitize(DuelRules.stringValue(record["inviteeName"]))
        let expiresAt = RawJSON.toNumber(record["expiresAtMs"])
        let serverNow = RawJSON.toNumber(record["serverNowMs"])
        guard !inviteeName.isEmpty, expiresAt.isFinite, expiresAt > 0, serverNow.isFinite, serverNow > 0,
            case .success(let created) = DuelRules.parseCreatedInvitation(data, targetPlayerName: inviteeName),
            // Ohne eigenen Raum kann der Herausforderer nach der Annahme
            // nicht hinein - der Server legt fuer Push-Einladungen immer
            // einen frischen an.
            !created.participantToken.isEmpty
        else { return .failure(invalid) }
        return .success(CreatedDuelPushInvitation(created: created, inviteeName: inviteeName,
                                                  expiresAtMs: expiresAt, serverNowMs: serverNow))
    }

    public static func parseState(_ data: RawJSON) -> Result<DuelPushInvitationState, DuelFailure> {
        let invalid = DuelFailure(.invalidResponse, Message.invalidResponse)
        guard let record = DuelRules.objectFrom(data),
            let status = DuelPushStatus(rawValue: DuelRules.stringValue(record["status"]))
        else { return .failure(invalid) }
        let expiresAt = RawJSON.toNumber(record["expiresAtMs"])
        let serverNow = RawJSON.toNumber(record["serverNowMs"])
        guard expiresAt.isFinite, serverNow.isFinite else { return .failure(invalid) }
        return .success(DuelPushInvitationState(
            status: status, inviteeName: PlayerName.sanitize(DuelRules.stringValue(record["inviteeName"])),
            expiresAtMs: expiresAt, serverNowMs: serverNow))
    }

    /// Antwort der Edge-Funktion `duel-push`. Wiederholt wird nur, was nach
    /// Funkloch oder Serverstoerung aussieht; ein `ok: false` mit Grund ist
    /// eine Antwort (schon verschickt, nicht mehr offen) und endgueltig.
    public static func deliveryIsRetryable(_ response: FunctionResponse) -> Bool {
        if response.status >= 500 { return true }
        if case .bool(true)? = response.body?.fields["retryable"] { return true }
        return false
    }
}
