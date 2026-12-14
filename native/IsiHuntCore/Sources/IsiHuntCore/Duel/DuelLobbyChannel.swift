import Foundation

/// Was die globale Bereitschaftslobby meldet (TS `DuelLobbyHandlers`).
public enum DuelLobbyEvent: Sendable, Equatable {
    /// Fremde Spieler, je Name einmal, alphabetisch.
    case players([DuelLobbyPlayer])
    /// Jemand hat genau diesen Spieler eingeladen - die Einladung selbst
    /// liegt in `list_duel_invitations`, der Broadcast ist nur die Abkuerzung.
    case invitationReceived(String)
    case channelError(String)
}

/// Der oeffentliche Kanal `duel-lobby` - Port von `subscribeToDuelLobby`
/// (`NetworkDuelSystem.ts` Zeilen 1233-1359).
///
/// Presence-Schluessel je Verbindung zufaellig: ein Spieler mit zwei
/// Geraeten erscheint so zweimal im Kanal, die Liste fasst ihn per Name
/// zusammen.
public final class DuelLobbyChannel: @unchecked Sendable {
    public let presenceKey: String
    public let localPlayerName: String

    private let lock = NSLock()
    private var onEvent: (@Sendable (DuelLobbyEvent) -> Void)?
    private var channel: DuelChannel?
    private var availability = DuelLobbyAvailability.available

    /// - Parameter presenceKeyBytes: Zufall fuer den Schluessel - in Tests fest.
    public init(
        backend: DuelBackend, localPlayerName: String, presenceKeyBytes: [UInt8],
        onEvent: @escaping @Sendable (DuelLobbyEvent) -> Void
    ) {
        self.presenceKey = DuelRules.hex(bytes: presenceKeyBytes)
        self.localPlayerName = DuelRules.cleanPlayerName(.string(localPlayerName)) ?? ""
        self.onEvent = onEvent
        let channel = backend.channel(
            topic: OnlineDuelConfig.lobbyTopic, options: DuelChannelOptions(isPrivate: false, presenceKey: presenceKey)
        ) { [weak self] signal in self?.handle(signal) }
        lock.withLock { self.channel = channel }
        channel.subscribe()
    }

    /// Bereit / beschaeftigt umschalten, ohne den Kanal neu zu oeffnen.
    public func setAvailability(_ availability: DuelLobbyAvailability) {
        let channel = lock.withLock { () -> DuelChannel? in
            self.availability = availability
            return self.channel
        }
        // Wie im Web: auch vor `SUBSCRIBED` wird sofort getrackt.
        channel?.track(presencePayload(availability)) { _ in }
    }

    /// TS `broadcastLobbyInvitation`: Abkuerzung fuer den Eingeladenen.
    public func announceInvitation(id: String, targetPlayerName: String) {
        guard let channel = lock.withLock({ self.channel }) else { return }
        channel.send(
            event: DuelEventName.invitation,
            payload: ["invitationId": .string(id), "targetPlayerName": .string(targetPlayerName)]
        ) { _ in }
    }

    public func unsubscribe() {
        let channel = lock.withLock { () -> DuelChannel? in
            onEvent = nil
            let channel = self.channel
            self.channel = nil
            return channel
        }
        channel?.unsubscribe()
    }

    private func presencePayload(_ availability: DuelLobbyAvailability) -> [String: RawJSON] {
        ["online": .bool(true), "playerName": .string(localPlayerName), "availability": .string(availability.rawValue)]
    }

    private func emit(_ event: DuelLobbyEvent) {
        guard let handler = lock.withLock({ onEvent }) else { return }
        handler(event)
    }

    private func handle(_ signal: DuelChannelSignal) {
        switch signal {
        case .presenceSync(let state):
            emit(.players(DuelRules.lobbyPlayers(state, localPresenceKey: presenceKey)))
        case .broadcast(let event, let payload) where event == DuelEventName.invitation:
            let fields = payload.fields
            let invitationId = DuelRules.stringValue(fields["invitationId"])
            guard !invitationId.isEmpty, let target = DuelRules.cleanPlayerName(fields["targetPlayerName"]),
                target.lowercased() == localPlayerName.lowercased()
            else { return }
            emit(.invitationReceived(invitationId))
        case .status(let status, let message):
            switch status {
            case .channelError, .timedOut:
                emit(.channelError(message ?? DuelRules.Message.channelStatusPrefix + status.rawValue))
            case .subscribed:
                let (channel, availability) = lock.withLock { (self.channel, self.availability) }
                channel?.track(presencePayload(availability)) { [weak self] error in
                    if error != nil { self?.emit(.channelError(DuelRules.Message.lobbyTrackFailed)) }
                }
            case .closed:
                break
            }
        default:
            break
        }
    }
}
