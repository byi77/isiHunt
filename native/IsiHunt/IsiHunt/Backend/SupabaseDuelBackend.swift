import Auth
import Foundation
import IsiHuntCore
import PostgREST
import Realtime

/// Das Online-Duell ueber supabase-swift: RPCs ueber PostgREST, Kanaele ueber
/// Realtime (`RealtimeClientV2`, Produkt `Realtime`). Alle Regeln - welche
/// Funktion, welche Nutzlast - stehen im Core; hier wird nur uebersetzt.
///
/// Zwei Abweichungen vom `SupabaseAccountBackend`, beide mit Grund:
/// - Eine Absage behaelt ihren Postgres-Code (`DuelRPCRejection`), weil
///   `create_duel_room` an `23505` eine Code-Kollision erkennt und
///   `get_duel_lobby_state` an `PGRST202` einen alten Server.
/// - Realtime meldet Presence als Zu- und Abgaenge je Schluessel. Das Web
///   liest bei `sync` den vollen Stand; den baut `PresenceBook` hier nach.
final class SupabaseDuelBackend: DuelBackend, @unchecked Sendable {
    private let rest: PostgrestClient
    private let realtime: RealtimeClientV2

    init(baseURL: URL, headers: [String: String], auth: AuthClient) {
        rest = PostgrestClient(configuration: .init(
            url: baseURL.appendingPathComponent("rest/v1"),
            headers: headers,
            fetch: { request in
                var request = request
                let token: String
                do {
                    token = try await auth.session.accessToken
                } catch {
                    throw SupabaseAccountBackend.failure(for: error)
                }
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                return try await URLSession.shared.data(for: request)
            },
            retryEnabled: false
        ))
        // Wie `SupabaseClient`: Schluessel als `apikey`, das Zugangstoken der
        // Sitzung je Verbindung - private Kanaele pruefen es per RLS
        // (`duel_channel_is_authorized`, phase_2_37).
        realtime = RealtimeClientV2(
            url: baseURL.appendingPathComponent("realtime/v1"),
            options: RealtimeClientOptions(
                headers: headers.filter { $0.key == "apikey" },
                accessToken: { try? await auth.session.accessToken }
            )
        )
    }

    func rpc(_ function: String, params: [String: RawJSON]) async throws -> RawJSON {
        do {
            let response = try await rest.rpc(function, params: params).execute()
            if response.data.isEmpty { return .null }
            return try JSONDecoder().decode(RawJSON.self, from: response.data)
        } catch let postgrest as PostgrestError {
            throw DuelRPCRejection(code: postgrest.code, message: postgrest.message)
        } catch {
            throw SupabaseAccountBackend.failure(for: error)
        }
    }

    func channel(
        topic: String, options: DuelChannelOptions, onSignal: @escaping @Sendable (DuelChannelSignal) -> Void
    ) -> DuelChannel {
        let channel = realtime.channel(topic) { config in
            config.isPrivate = options.isPrivate
            config.presence.key = options.presenceKey
            // Wie im Web ohne `ack` (siehe `DuelChannelOptions`).
            config.broadcast.acknowledgeBroadcasts = false
        }
        return SupabaseDuelChannel(client: realtime, channel: channel, onSignal: onSignal)
    }
}

/// Ein Realtime-Kanal hinter dem Core-Protokoll.
final class SupabaseDuelChannel: DuelChannel, @unchecked Sendable {
    private let client: RealtimeClientV2
    private let channel: RealtimeChannelV2
    private let onSignal: @Sendable (DuelChannelSignal) -> Void
    private let lock = NSLock()
    private var tokens: [RealtimeSubscription] = []
    private var presence = PresenceBook()
    /// Senden und Anmelden in Aufrufreihenfolge - ein `Task` je Aufruf
    /// garantierte die nicht.
    private var queue: Task<Void, Never>?
    private var closed = false

    init(client: RealtimeClientV2, channel: RealtimeChannelV2, onSignal: @escaping @Sendable (DuelChannelSignal) -> Void) {
        self.client = client
        self.channel = channel
        self.onSignal = onSignal
    }

    func subscribe() {
        // Rueckrufe vor dem Verbinden - danach nimmt das SDK keine Presence-
        // Rueckrufe mehr an.
        let broadcast = channel.onBroadcast(event: "*") { [weak self] message in
            guard let self, let event = message["event"]?.stringValue else { return }
            self.onSignal(.broadcast(event: event, payload: Self.raw(message["payload"]) ?? .object([:])))
        }
        let presence = channel.onPresenceChange { [weak self] action in
            self?.handlePresence(action)
        }
        let status = channel.onStatusChange { [weak self] status in
            guard let self, status == .unsubscribed, self.lock.withLock({ !self.closed }) else { return }
            // Vom Server geschlossen, nicht von uns.
            self.onSignal(.status(.closed, nil))
        }
        lock.withLock { tokens = [broadcast, presence, status] }
        let channel = self.channel
        let onSignal = self.onSignal
        enqueue {
            do {
                try await channel.subscribeWithError()
                onSignal(.status(.subscribed, nil))
            } catch is CancellationError {
            } catch {
                onSignal(.status(.channelError, error.localizedDescription))
            }
        }
    }

    func track(_ payload: [String: RawJSON], completion: @escaping @Sendable (String?) -> Void) {
        let channel = self.channel
        enqueue {
            guard let state = Self.object(payload) else { return completion("Presence nicht kodierbar") }
            await channel.track(state: state)
            completion(nil)
        }
    }

    func send(event: String, payload: [String: RawJSON], completion: @escaping @Sendable (String?) -> Void) {
        let channel = self.channel
        enqueue {
            guard channel.status == .subscribed else { return completion("Kanal nicht verbunden") }
            guard let message = Self.object(payload) else { return completion("Nutzlast nicht kodierbar") }
            await channel.broadcast(event: event, message: message)
            completion(nil)
        }
    }

    func unsubscribe() {
        lock.withLock {
            closed = true
            tokens = []
        }
        let client = self.client
        let channel = self.channel
        enqueue { await client.removeChannel(channel) }
    }

    private func enqueue(_ operation: @escaping @Sendable () async -> Void) {
        lock.withLock {
            let previous = queue
            queue = Task {
                await previous?.value
                await operation()
            }
        }
    }

    private func handlePresence(_ action: any PresenceAction) {
        let joins = action.joins.mapValues { Self.raw(.object($0.state)) ?? .object([:]) }
        let leaves = Array(action.leaves.keys)
        let isFullState = action.rawMessage.event == ChannelEvent.presenceState
        let (joined, state) = lock.withLock { () -> ([String], [String: [RawJSON]]) in
            let joined = presence.apply(joins: joins, leaves: leaves, replace: isFullState)
            return (joined, presence.state)
        }
        // Erst Abgaenge, dann Zugaenge: Ein Neuverbinden kommt als beides
        // im selben Diff, und nur in dieser Reihenfolge hebt das `join` die
        // Karenz des `leave` wieder auf.
        for key in leaves { onSignal(.presenceLeave(key: key)) }
        for key in joined { onSignal(.presenceJoin(key: key)) }
        onSignal(.presenceSync(state))
    }

    // MARK: JSON zwischen SDK und Core

    private static func raw(_ value: AnyJSON?) -> RawJSON? {
        guard let value, let data = try? JSONEncoder().encode(value) else { return nil }
        return try? JSONDecoder().decode(RawJSON.self, from: data)
    }

    private static func object(_ payload: [String: RawJSON]) -> JSONObject? {
        guard let data = try? JSONEncoder().encode(RawJSON.object(payload)) else { return nil }
        return try? JSONDecoder().decode(JSONObject.self, from: data)
    }
}

/// Der volle Presence-Stand aus Zu- und Abgaengen (`presenceState()` im Web).
///
/// Das SDK liefert je Schluessel nur die erste Meta-Angabe; ein Schluessel
/// steht hier deshalb mit genau einem Eintrag. Mehrere Geraete auf
/// demselben Schluessel - im Raum ausgeschlossen, in der Lobby zufaellig -
/// zeigt das Web als Liste, die App als den zuletzt gemeldeten.
struct PresenceBook {
    private(set) var entries: [String: RawJSON] = [:]

    var state: [String: [RawJSON]] { entries.mapValues { [$0] } }

    /// Liefert die Schluessel, die neu dazukamen.
    mutating func apply(joins: [String: RawJSON], leaves: [String], replace: Bool) -> [String] {
        if replace {
            let known = Set(entries.keys)
            entries = joins
            return joins.keys.filter { !known.contains($0) }.sorted()
        }
        for key in leaves { entries[key] = nil }
        for (key, value) in joins { entries[key] = value }
        return joins.keys.sorted()
    }
}
