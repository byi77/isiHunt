import Foundation
@testable import IsiHuntCore

/// Gemeinsame Doppelgaenger fuer die Duell-Tests: eine virtuelle Uhr, ein
/// Server nach Drehbuch und ein Kanal, der alles aufzeichnet.

/// Virtuelle Uhr mit Zeitgebern - `advance` loest faellige Timer aus.
final class ManualDuelScheduler: DuelScheduler, @unchecked Sendable {
    private struct Entry {
        let id: Int
        var due: Double
        let interval: Double?
        let action: @Sendable () -> Void
    }

    private let lock = NSLock()
    private var current: Double
    private var entries: [Entry] = []
    private var nextId = 0

    init(now: Double) { current = now }

    func now() -> Double { lock.withLock { current } }

    func after(_ ms: Double, _ action: @escaping @Sendable () -> Void) -> DuelTimer {
        add(ms, interval: nil, action)
    }

    func every(_ ms: Double, _ action: @escaping @Sendable () -> Void) -> DuelTimer {
        add(ms, interval: ms, action)
    }

    private func add(_ ms: Double, interval: Double?, _ action: @escaping @Sendable () -> Void) -> DuelTimer {
        lock.withLock {
            nextId += 1
            entries.append(Entry(id: nextId, due: current + ms, interval: interval, action: action))
            return Handle(scheduler: self, id: nextId)
        }
    }

    fileprivate func cancel(_ id: Int) {
        lock.withLock { entries.removeAll { $0.id == id } }
    }

    /// Laesst die Zeit laufen; Timer feuern in Faelligkeitsreihenfolge.
    func advance(_ ms: Double) {
        let target = lock.withLock { current + ms }
        while true {
            let next = lock.withLock { () -> Entry? in
                guard let entry = entries.filter({ $0.due <= target }).min(by: { ($0.due, $0.id) < ($1.due, $1.id) })
                else { return nil }
                current = Swift.max(current, entry.due)
                if let interval = entry.interval, let index = entries.firstIndex(where: { $0.id == entry.id }) {
                    entries[index].due += interval
                } else {
                    entries.removeAll { $0.id == entry.id }
                }
                return entry
            }
            guard let next else { break }
            next.action()
        }
        lock.withLock { current = target }
    }

    var pendingCount: Int { lock.withLock { entries.count } }

    private struct Handle: DuelTimer {
        let scheduler: ManualDuelScheduler
        let id: Int
        func cancel() { scheduler.cancel(id) }
    }
}

/// Die feste Bytefolge der Fixtures (`nextByte` in duel.fixtures.ts).
final class FixtureBytes: @unchecked Sendable {
    private let lock = NSLock()
    private var counter = 0

    func next(_ count: Int) -> [UInt8] {
        lock.withLock {
            (0..<count).map { _ in
                defer { counter += 1 }
                return UInt8((counter * 73 + 41) % 256)
            }
        }
    }
}

/// Eine Antwort im Drehbuch.
enum ScriptedAnswer: Sendable {
    case ok(RawJSON, advanceMs: Double = 0)
    case reject(String, code: String? = nil)
    case offline
}

/// Server nach Drehbuch: zeichnet jeden Aufruf auf.
final class ScriptedDuelBackend: DuelBackend, @unchecked Sendable {
    struct Call: Equatable {
        let function: String
        let params: [String: RawJSON]
    }

    private let lock = NSLock()
    private var answers: [ScriptedAnswer]
    private(set) var calls: [Call] = []
    private(set) var channels: [RecordingChannel] = []
    let clock: ManualDuelScheduler?
    /// Status, den ein neuer Kanal beim `subscribe` meldet.
    var subscribeStatus: (DuelChannelStatus, String?) = (.subscribed, nil)

    init(_ answers: [ScriptedAnswer] = [], clock: ManualDuelScheduler? = nil) {
        self.answers = answers
        self.clock = clock
    }

    func rpc(_ function: String, params: [String: RawJSON]) async throws -> RawJSON {
        let answer = lock.withLock { () -> ScriptedAnswer in
            calls.append(Call(function: function, params: params))
            return answers.isEmpty ? .offline : answers.removeFirst()
        }
        switch answer {
        case .ok(let data, let advanceMs):
            if advanceMs > 0 { clock?.advance(advanceMs) }
            return data
        case .reject(let message, let code):
            throw DuelRPCRejection(code: code, message: message)
        case .offline:
            throw BackendFailure.unreachable
        }
    }

    func channel(
        topic: String, options: DuelChannelOptions, onSignal: @escaping @Sendable (DuelChannelSignal) -> Void
    ) -> DuelChannel {
        let status = lock.withLock { subscribeStatus }
        let channel = RecordingChannel(topic: topic, options: options, status: status, onSignal: onSignal)
        lock.withLock { channels.append(channel) }
        return channel
    }

    var recordedCalls: [Call] { lock.withLock { calls } }
}

/// Kanal, der Anmeldung und Gesendetes festhaelt und Signale einspielt.
final class RecordingChannel: DuelChannel, @unchecked Sendable {
    let topic: String
    let options: DuelChannelOptions
    private let status: (DuelChannelStatus, String?)
    private let onSignal: @Sendable (DuelChannelSignal) -> Void
    private let lock = NSLock()
    private(set) var tracks: [[String: RawJSON]] = []
    private(set) var sent: [(event: String, payload: [String: RawJSON])] = []
    private(set) var unsubscribed = false

    init(
        topic: String, options: DuelChannelOptions, status: (DuelChannelStatus, String?),
        onSignal: @escaping @Sendable (DuelChannelSignal) -> Void
    ) {
        self.topic = topic
        self.options = options
        self.status = status
        self.onSignal = onSignal
    }

    func subscribe() { onSignal(.status(status.0, status.1)) }

    func track(_ payload: [String: RawJSON], completion: @escaping @Sendable (String?) -> Void) {
        lock.withLock { tracks.append(payload) }
        completion(nil)
    }

    func send(event: String, payload: [String: RawJSON], completion: @escaping @Sendable (String?) -> Void) {
        lock.withLock { sent.append((event, payload)) }
        completion(nil)
    }

    func unsubscribe() { lock.withLock { unsubscribed = true } }

    func fire(_ signal: DuelChannelSignal) { onSignal(signal) }

    var sentCount: Int { lock.withLock { sent.count } }
}

/// Sammelt Ereignisse threadsicher.
final class EventLog<Event: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [Event] = []

    func append(_ event: Event) { lock.withLock { items.append(event) } }
    var all: [Event] { lock.withLock { items } }
    var count: Int { lock.withLock { items.count } }
}
