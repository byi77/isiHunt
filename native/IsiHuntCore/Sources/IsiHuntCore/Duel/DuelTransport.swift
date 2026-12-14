import Foundation

/// Die Naht zwischen Duell-Regeln und Netz.
///
/// Der Core kennt kein Supabase (ADR-0043): Die App setzt hier supabase-swift
/// ein (`SupabaseDuelBackend`, Produkte PostgREST und Realtime), die Tests
/// einen nachgebauten Server mit zwei bis vier Teilnehmern, der Debug-Build
/// eine Vorfuehrung mit Bots. Alles, was Regeln hat - welche Funktion mit
/// welchen Parametern, welche Nutzlast auf welchem Ereignis -, liegt in
/// `DuelRules`, `DuelService` und den Kanal-Klassen und ist damit ohne Netz
/// pruefbar.
public protocol DuelBackend: Sendable {
    /// Aufruf einer Postgres-Funktion mit der Sitzung des Nutzers.
    ///
    /// Wirft `BackendFailure` fuer Netzprobleme und `DuelRPCRejection` (oder
    /// `BackendFailure.rejected`) fuer eine Absage des Servers.
    func rpc(_ function: String, params: [String: RawJSON]) async throws -> RawJSON

    /// Oeffnet einen Realtime-Kanal. Alles, was auf ihm ankommt - Status,
    /// Broadcasts, Presence -, geht an `onSignal`, in Ankunftsreihenfolge.
    /// Verbunden wird erst mit `subscribe()`.
    func channel(
        topic: String, options: DuelChannelOptions,
        onSignal: @escaping @Sendable (DuelChannelSignal) -> Void
    ) -> DuelChannel
}

/// Eine Absage des Servers mit Postgres-Fehlercode.
///
/// Eigener Typ neben `BackendFailure.rejected`, weil `create_duel_room` am
/// Code `23505` erkennt, dass nur der Raumcode kollidierte - die Meldung
/// allein waere dafuer zu unsicher.
public struct DuelRPCRejection: Error, Sendable, Equatable {
    public let code: String?
    public let message: String

    public init(code: String?, message: String) {
        self.code = code
        self.message = message
    }
}

/// Kanal-Konfiguration wie `supabase.channel(topic, { config })` im Web.
///
/// Bewusst ohne `broadcast.ack`: In v0.1.255 kurz gesetzt, liess es den
/// Lobby-Ablauf am Geraet haengen (`NetworkDuelSystem.subscribeToRoom`).
public struct DuelChannelOptions: Sendable, Equatable {
    public let isPrivate: Bool
    public let presenceKey: String

    public init(isPrivate: Bool, presenceKey: String) {
        self.isPrivate = isPrivate
        self.presenceKey = presenceKey
    }
}

/// Die Status, die `channel.subscribe(callback)` im Web meldet.
public enum DuelChannelStatus: String, Sendable, Equatable {
    case subscribed = "SUBSCRIBED"
    case channelError = "CHANNEL_ERROR"
    case timedOut = "TIMED_OUT"
    case closed = "CLOSED"
}

/// Alles, was ein Kanal meldet.
public enum DuelChannelSignal: Sendable, Equatable {
    /// Statuswechsel; die Meldung ist der Fehlertext, falls es einen gibt.
    case status(DuelChannelStatus, String?)
    /// Ein Broadcast mit seiner Nutzlast (`{ payload }` im Web).
    case broadcast(event: String, payload: RawJSON)
    /// Presence `join`/`leave` fuer einen Schluessel.
    case presenceJoin(key: String)
    case presenceLeave(key: String)
    /// Presence `sync`: der VOLLSTAENDIGE Stand - Schluessel auf Metadaten,
    /// die letzte Meta-Angabe ist die neueste (wie `presenceState()`).
    case presenceSync([String: [RawJSON]])
}

/// Ein geoeffneter Realtime-Kanal.
public protocol DuelChannel: AnyObject, Sendable {
    /// Verbindet; das Ergebnis kommt als `.status` ueber `onSignal`.
    func subscribe()
    /// Meldet dieses Geraet als anwesend. `completion` bekommt `nil` bei
    /// Erfolg, sonst den Fehlertext - fuer die Diagnose wie `track().then`.
    ///
    /// Rueckruf statt `async`: Das Web feuert und vergisst; die Reihenfolge
    /// der Aufrufe muss aber erhalten bleiben, und ein `Task` je Aufruf
    /// garantiert die nicht.
    func track(_ payload: [String: RawJSON], completion: @escaping @Sendable (String?) -> Void)
    /// Sendet einen Broadcast. `completion` bekommt `nil`, wenn er abgeschickt
    /// wurde - wie im Web ohne `ack` belegt das den Versuch, nicht die
    /// Zustellung -, sonst den Fehlertext.
    func send(event: String, payload: [String: RawJSON], completion: @escaping @Sendable (String?) -> Void)
    /// Verlaesst den Kanal - wirft nie.
    func unsubscribe()
}

/// Spur fuer die Ferndiagnose (TS `DebugSystem.pushProtectedLogEntry`).
///
/// Dieselben Bezeichnungen wie im Web (`duel:presence-leave` usw.), damit
/// ein Bericht aus der App neben einem aus dem Browser lesbar bleibt.
public struct DuelLogEntry: Sendable, Equatable {
    public let label: String
    public let detail: String
    public let isError: Bool

    public init(label: String, detail: String, isError: Bool) {
        self.label = label
        self.detail = detail
        self.isError = isError
    }
}

/// Zeitgeber hinter einem Protokoll, damit Karenzfristen und Takte in Tests
/// ohne Warten pruefbar sind.
public protocol DuelScheduler: Sendable {
    /// Lokale Uhr in ms seit 1970 (`Date.now()`).
    func now() -> Double
    /// Fuehrt `action` einmal nach `ms` aus.
    func after(_ ms: Double, _ action: @escaping @Sendable () -> Void) -> DuelTimer
    /// Fuehrt `action` alle `ms` aus, bis abgebrochen wird.
    func every(_ ms: Double, _ action: @escaping @Sendable () -> Void) -> DuelTimer
}

public protocol DuelTimer: Sendable {
    func cancel()
}

/// Echte Zeit ueber `Task.sleep`.
public struct SystemDuelScheduler: DuelScheduler {
    public init() {}

    public func now() -> Double { Date().timeIntervalSince1970 * 1_000 }

    public func after(_ ms: Double, _ action: @escaping @Sendable () -> Void) -> DuelTimer {
        TaskTimer(Task {
            try? await Task.sleep(nanoseconds: UInt64(Swift.max(0, ms) * 1_000_000))
            if !Task.isCancelled { action() }
        })
    }

    public func every(_ ms: Double, _ action: @escaping @Sendable () -> Void) -> DuelTimer {
        TaskTimer(Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(Swift.max(0, ms) * 1_000_000))
                if Task.isCancelled { return }
                action()
            }
        })
    }

    private struct TaskTimer: DuelTimer {
        let task: Task<Void, Never>
        init(_ task: Task<Void, Never>) { self.task = task }
        func cancel() { task.cancel() }
    }
}
