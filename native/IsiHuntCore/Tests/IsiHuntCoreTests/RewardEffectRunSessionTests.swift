import Foundation
import Testing
@testable import IsiHuntCore

/// Speicher im Arbeitsspeicher; `failSet`/`failRemove` ersetzen die
/// `Storage.prototype`-Spies der Vitest-Fassung.
private final class MemoryStore: KeyValueStore, @unchecked Sendable {
    struct Failure: Error {}
    private let lock = NSLock()
    private var values: [String: String] = [:]
    private var failSet = false
    private var failRemove = false

    func setFailures(set: Bool = false, remove: Bool = false) {
        lock.withLock { failSet = set; failRemove = remove }
    }

    func string(forKey key: String) -> String? { lock.withLock { values[key] } }

    func set(_ value: String, forKey key: String) throws {
        try lock.withLock {
            if failSet { throw Failure() }
            values[key] = value
        }
    }

    func remove(forKey key: String) throws {
        try lock.withLock {
            if failRemove { throw Failure() }
            values[key] = nil
        }
    }
}

/// Zaehlt Aufrufe und merkt sich die `requestId`s.
private final class Recorder: @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [String] = []
    var ids: [String] { lock.withLock { recorded } }
    func record(_ id: String) { lock.withLock { recorded.append(id) } }
}

private func sequentialUuid() -> @Sendable () -> String {
    let counter = Recorder()
    return {
        counter.record("x")
        return String(format: "00000000-0000-4000-8000-%012d", counter.ids.count)
    }
}

private let speed = RunEffects(speed: 1.3)

private func makeSession(_ store: MemoryStore = MemoryStore()) -> (RewardEffectRunSession, MemoryStore) {
    (RewardEffectRunSession(store: store, makeUuid: sequentialUuid()), store)
}

@Suite("RewardEffectRunSession")
struct RewardEffectRunSessionTests {
    @Test("reuses one persisted request after a lost response and until game consumption")
    func reusesRequest() async {
        let (session, _) = makeSession()
        let recorder = Recorder()
        let request: @Sendable (String) async -> CloudResult<RunEffects?> = { id in
            recorder.record(id)
            return recorder.ids.count == 1 ? .failure("timeout") : .ok(speed)
        }

        let first = await session.start(accountId: "a", worldId: "silberhain", request: request)
        guard case .failure = first else { Issue.record("erste Antwort sollte scheitern"); return }
        let second = await session.start(accountId: "a", worldId: "silberhain", request: request)
        guard case .ok = second else { Issue.record("zweite Antwort sollte gelingen"); return }
        _ = await session.start(accountId: "a", worldId: "silberhain", request: request)
        #expect(recorder.ids.count == 2)
        #expect(recorder.ids[0] == recorder.ids[1])

        #expect(session.consume(accountId: "a", worldId: "silberhain", effects: speed))
        _ = await session.start(accountId: "a", worldId: "silberhain", request: request)
        #expect(recorder.ids.count == 3)
        #expect(recorder.ids[2] != recorder.ids[0])
    }

    @Test("coalesces simultaneous taps before transport resolves")
    func coalesces() async {
        let (session, _) = makeSession()
        let calls = Recorder()
        let (entered, enteredContinuation) = AsyncStream<Void>.makeStream()
        let (gate, gateContinuation) = AsyncStream<Void>.makeStream()
        let request: @Sendable (String) async -> CloudResult<RunEffects?> = { id in
            calls.record(id)
            enteredContinuation.yield()
            for await _ in gate { break }
            return .ok(RunEffects(magnetism: 1.3))
        }

        async let first = session.start(accountId: "a", worldId: "silberhain", request: request)
        for await _ in entered { break }
        // Die erste Anfrage haengt im Transport; der zweite Tipp muss sich anhaengen.
        async let second = session.start(accountId: "a", worldId: "silberhain", request: request)
        try? await Task.sleep(for: .milliseconds(50))
        gateContinuation.yield()

        let (a, b) = await (first, second)
        guard case .ok(let left) = a, case .ok(let right) = b else { Issue.record("beide sollten gelingen"); return }
        #expect(left == right)
        #expect(left == RunEffects(magnetism: 1.3))
        #expect(calls.ids.count == 1)
    }

    @Test("isolates accounts and rejects a world switch with an unresolved request")
    func isolatesAccounts() async {
        let (session, _) = makeSession()
        _ = await session.start(accountId: "a", worldId: "silberhain") { _ in .failure("offline") }
        let calls = Recorder()
        let request: @Sendable (String) async -> CloudResult<RunEffects?> = { id in calls.record(id); return .ok(nil) }

        let switched = await session.start(accountId: "a", worldId: "glutmark", request: request)
        guard case .failure(let message) = switched else { Issue.record("Weltwechsel sollte scheitern"); return }
        #expect(message == "Bitte den ausstehenden Start in silberhain wiederholen.")
        #expect(calls.ids.isEmpty)

        let other = await session.start(accountId: "b", worldId: "glutmark", request: request)
        guard case .ok = other else { Issue.record("anderes Konto sollte gelingen"); return }
    }

    @Test("does not consume rights when a stable request cannot be persisted")
    func persistFailure() async {
        let (session, store) = makeSession()
        store.setFailures(set: true)
        let calls = Recorder()
        let result = await session.start(accountId: "a", worldId: "silberhain") { id in
            calls.record(id)
            return .ok(nil)
        }
        guard case .failure = result else { Issue.record("sollte scheitern"); return }
        #expect(calls.ids.isEmpty)
    }

    @Test("does not reuse a consumed effect and fails closed if consumption cannot be persisted")
    func consumeFailsClosed() async {
        let (session, store) = makeSession()
        _ = await session.start(accountId: "a", worldId: "silberhain") { _ in .ok(speed) }

        store.setFailures(remove: true)
        #expect(!session.consume(accountId: "a", worldId: "silberhain", effects: speed))
        store.setFailures()
        #expect(session.consume(accountId: "a", worldId: "silberhain", effects: speed))
        #expect(!session.consume(accountId: "a", worldId: "silberhain", effects: speed))
    }

    @Test("rejects malformed stored requests and empty or array effect records before transport")
    func malformedStorage() async {
        let valid = "11111111-1111-4111-8111-111111111111"
        let stored = [
            #"{"worldId":"silberhain","requestId":"\#(String(repeating: "-", count: 36))"}"#,
            #"{"worldId":"silberhain","requestId":"\#(valid)","effects":{}}"#,
            #"{"worldId":"silberhain","requestId":"\#(valid)","effects":[]}"#,
            // Zusaetzliche Pruefungen, die in der Vitest-Fassung fehlen:
            #"{"worldId":"silberhain","requestId":"\#(valid)","effects":{"luck":1.3}}"#,
            #"{"worldId":"silberhain","requestId":"\#(valid)","effects":{"speed":1.5}}"#,
            #"{"worldId":"silberhain","requestId":"11111111-1111-3111-8111-111111111111"}"#,
            #"{"worldId":"silberhain","requestId":"11111111-1111-4111-7111-111111111111"}"#,
            "kein json",
        ]
        for pending in stored {
            let (session, store) = makeSession()
            try? store.set(pending, forKey: "isihunt.effect-start.v1.a")
            let calls = Recorder()
            let result = await session.start(accountId: "a", worldId: "silberhain") { id in
                calls.record(id)
                return .ok(nil)
            }
            guard case .failure = result else { Issue.record("sollte scheitern: \(pending)"); continue }
            #expect(calls.ids.isEmpty, "\(pending)")
        }
    }

    @Test("akzeptiert gespeicherte Anfrage mit gueltigen Effekten und gibt sie ohne Transport zurueck")
    func storedEffectsServedWithoutTransport() async {
        let store = MemoryStore()
        try? store.set(
            #"{"worldId":"silberhain","requestId":"11111111-1111-4111-8111-111111111111","effects":{"combo_grace":1.3,"speed":1.3}}"#,
            forKey: "isihunt.effect-start.v1.a")
        let (session, _) = makeSession(store)
        let calls = Recorder()
        let result = await session.start(accountId: "a", worldId: "silberhain") { id in
            calls.record(id)
            return .ok(nil)
        }
        guard case .ok(let effects) = result else { Issue.record("sollte gelingen"); return }
        #expect(effects == RunEffects(speed: 1.3, comboGrace: 1.3))
        #expect(calls.ids.isEmpty)
    }

    @Test("verbraucht nichts ohne Konto oder bei abweichenden Effekten, und ohne Effekte immer")
    func consumeGuards() async {
        let (session, _) = makeSession()
        _ = await session.start(accountId: "a", worldId: "silberhain") { _ in .ok(speed) }
        #expect(session.consume(accountId: nil, worldId: "silberhain", effects: nil))
        #expect(!session.consume(accountId: nil, worldId: "silberhain", effects: speed))
        #expect(!session.consume(accountId: "a", worldId: "glutmark", effects: speed))
        #expect(!session.consume(accountId: "a", worldId: "silberhain", effects: RunEffects(magnetism: 1.3)))
        #expect(session.consume(accountId: "a", worldId: "silberhain", effects: speed))
    }
}
