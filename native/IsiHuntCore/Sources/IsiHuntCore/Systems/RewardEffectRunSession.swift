import Foundation

/// Ergebnis einer Cloud-Anfrage - `CloudResult<T>` aus `BackendTransport.ts`.
public enum CloudResult<Value: Sendable>: Sendable {
    case ok(Value)
    case failure(String)
}

/// Bonus-Effekte einer Jagd (`RunEffects` in TS); jeder Faktor ist 1.3.
public struct RunEffects: Codable, Equatable, Sendable {
    public var speed: Double?
    public var magnetism: Double?
    public var comboGrace: Double?

    public init(speed: Double? = nil, magnetism: Double? = nil, comboGrace: Double? = nil) {
        self.speed = speed
        self.magnetism = magnetism
        self.comboGrace = comboGrace
    }

    private enum CodingKeys: String, CodingKey {
        case speed, magnetism
        case comboGrace = "combo_grace"
    }
}

/// Schluessel-Wert-Speicher, wie `window.localStorage` ihn bietet. `set` darf
/// werfen (Kontingent voll, Privatmodus) - die Sitzung behandelt das als
/// "nicht gesichert".
public protocol KeyValueStore: Sendable {
    func string(forKey key: String) -> String?
    func set(_ value: String, forKey key: String) throws
    func remove(forKey key: String) throws
}

/// Eine einmal ausgestellte Bonus-Anfrage pro Konto, ueber Neustarts stabil -
/// Port von `src/systems/RewardEffectRunSession.ts`.
///
/// Warum so aufwendig: Geht die Antwort auf `start` verloren, darf der naechste
/// Versuch dieselbe `requestId` wiederholen, sonst bekaemen Spieler den Bonus
/// doppelt oder gar nicht. Erst das Spiel selbst verbraucht ihn (`consume`).
public actor RewardEffectRunSession {
    private struct PendingStart: Codable {
        var worldId: String
        var requestId: String
        var effects: [String: Double]?
    }

    private struct StoredRequestError: Error {}

    private static let keyPrefix = "isihunt.effect-start.v1."
    private static let allowedEffectKeys: Set<String> = ["speed", "magnetism", "combo_grace"]
    private static let storedStartFailure = "Bonusstart konnte nicht gesichert werden. Bitte erneut versuchen."

    private let store: KeyValueStore
    private let makeUuid: @Sendable () -> String
    private var inFlight: [String: (worldId: String, token: Int, task: Task<CloudResult<RunEffects?>, Never>)] = [:]
    private var nextToken = 0

    public init(store: KeyValueStore, makeUuid: @escaping @Sendable () -> String = { UUID().uuidString.lowercased() }) {
        self.store = store
        self.makeUuid = makeUuid
    }

    private static func pendingWorldMessage(_ worldId: String) -> String {
        "Bitte den ausstehenden Start in \(worldId) wiederholen."
    }

    /// Wie `/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i`.
    static func isRequestId(_ value: String) -> Bool {
        let parts = value.split(separator: "-", omittingEmptySubsequences: false)
        let lengths = [8, 4, 4, 4, 12]
        guard parts.count == lengths.count, zip(parts, lengths).allSatisfy({ $0.count == $1 }) else { return false }
        guard value.unicodeScalars.allSatisfy({ $0 == "-" || ($0.isASCII && Character($0).isHexDigit) }) else {
            return false
        }
        return parts[2].first == "4" && "89abAB".contains(parts[3].first!)
    }

    private static func read(_ store: KeyValueStore, accountId: String) throws -> PendingStart? {
        guard let raw = store.string(forKey: keyPrefix + accountId), !raw.isEmpty else { return nil }
        let value = try JSONDecoder().decode(PendingStart.self, from: Data(raw.utf8))
        guard isRequestId(value.requestId) else { throw StoredRequestError() }
        if let effects = value.effects {
            guard !effects.isEmpty,
                effects.allSatisfy({ allowedEffectKeys.contains($0.key) && $0.value == RewardCodes.runEffectFactor })
            else { throw StoredRequestError() }
        }
        return value
    }

    private static func runEffects(from dictionary: [String: Double]) -> RunEffects {
        RunEffects(
            speed: dictionary["speed"], magnetism: dictionary["magnetism"], comboGrace: dictionary["combo_grace"])
    }

    private static func dictionary(from effects: RunEffects) -> [String: Double] {
        var result: [String: Double] = [:]
        if let speed = effects.speed { result["speed"] = speed }
        if let magnetism = effects.magnetism { result["magnetism"] = magnetism }
        if let comboGrace = effects.comboGrace { result["combo_grace"] = comboGrace }
        return result
    }

    private func write(_ pending: PendingStart, accountId: String) throws {
        let data = try JSONEncoder().encode(pending)
        try store.set(String(decoding: data, as: UTF8.self), forKey: Self.keyPrefix + accountId)
    }

    /// Startet (oder setzt fort) die Bonus-Anfrage dieses Kontos.
    ///
    /// Gleichzeitige Aufrufe fuer dieselbe Welt teilen sich eine Anfrage; ein
    /// Aufruf fuer eine andere Welt wird abgewiesen, solange die erste laeuft.
    public func start(
        accountId: String,
        worldId: String,
        request: @escaping @Sendable (String) async -> CloudResult<RunEffects?>
    ) async -> CloudResult<RunEffects?> {
        if let running = inFlight[accountId] {
            if running.worldId == worldId { return await running.task.value }
            return .failure(Self.pendingWorldMessage(running.worldId))
        }
        nextToken += 1
        let token = nextToken
        // Der Eintrag steht, bevor die Anfrage den Aktor erreicht: Ein zweiter
        // Tipp sieht sie also schon laufen.
        let task = Task { await self.perform(accountId: accountId, worldId: worldId, request: request) }
        inFlight[accountId] = (worldId, token, task)
        let result = await task.value
        if inFlight[accountId]?.token == token { inFlight[accountId] = nil }
        return result
    }

    private func perform(
        accountId: String,
        worldId: String,
        request: @Sendable (String) async -> CloudResult<RunEffects?>
    ) async -> CloudResult<RunEffects?> {
        do {
            var pending = try Self.read(store, accountId: accountId)
            if let existing = pending, existing.worldId != worldId {
                return .failure(Self.pendingWorldMessage(existing.worldId))
            }
            if let effects = pending?.effects { return .ok(Self.runEffects(from: effects)) }
            if pending == nil { pending = PendingStart(worldId: worldId, requestId: makeUuid(), effects: nil) }
            guard var current = pending else { return .failure(Self.storedStartFailure) }
            try write(current, accountId: accountId)
            let result = await request(current.requestId)
            guard case .ok(let value) = result else { return result }
            if let value {
                current.effects = Self.dictionary(from: value)
                try write(current, accountId: accountId)
            } else {
                try store.remove(forKey: Self.keyPrefix + accountId)
            }
            return result
        } catch {
            return .failure(Self.storedStartFailure)
        }
    }

    /// Verbraucht die gespeicherten Effekte beim Start der Jagd. `false`, wenn
    /// sie nicht (mehr) passen oder das Loeschen nicht gesichert werden kann -
    /// lieber ohne Bonus starten als ihn zweimal vergeben.
    public nonisolated func consume(accountId: String?, worldId: String, effects: RunEffects?) -> Bool {
        guard let effects else { return true }
        guard let accountId else { return false }
        do {
            guard let pending = try Self.read(store, accountId: accountId),
                pending.worldId == worldId,
                let stored = pending.effects, Self.runEffects(from: stored) == effects
            else { return false }
            try store.remove(forKey: Self.keyPrefix + accountId)
            return store.string(forKey: Self.keyPrefix + accountId) == nil
        } catch {
            return false
        }
    }
}
