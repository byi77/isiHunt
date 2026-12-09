import Foundation

/// Schluessel-Wert-Speicher unter dem Spielstand - Ersatz fuer `localStorage`.
///
/// Wie `localStorage` darf jede Operation scheitern (voller Speicher,
/// gesperrter Zugriff). `SaveSystem` faengt das ab und meldet es, statt den
/// Start zu blockieren.
public protocol SaveStorage: AnyObject, Sendable {
    func read(_ key: String) throws -> String?
    func write(_ value: String, for key: String) throws
    func remove(_ key: String) throws
}

public struct SaveStorageError: Error, Equatable, Sendable {
    public let message: String
    public init(_ message: String) { self.message = message }
}

/// Fluechtiger Speicher fuer Tests. `failsWrites` laesst gezielt Schluessel
/// scheitern, wie ein volles Kontingent es taete.
public final class InMemorySaveStorage: SaveStorage, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: String] = [:]
    private var writeFailure: (@Sendable (String) -> Bool)?

    public init(values: [String: String] = [:]) {
        self.values = values
    }

    public var failsWrites: (@Sendable (String) -> Bool)? {
        get { lock.withLock { writeFailure } }
        set { lock.withLock { writeFailure = newValue } }
    }

    public func read(_ key: String) throws -> String? {
        lock.withLock { values[key] }
    }

    public func write(_ value: String, for key: String) throws {
        try lock.withLock {
            if writeFailure?(key) == true { throw SaveStorageError("Schreiben abgelehnt: \(key)") }
            values[key] = value
        }
    }

    public func remove(_ key: String) throws {
        lock.withLock { values[key] = nil }
    }
}

/// Der Speicher der App. `UserDefaults` ist selbst threadsicher.
public final class UserDefaultsSaveStorage: SaveStorage, @unchecked Sendable {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func read(_ key: String) throws -> String? {
        defaults.string(forKey: key)
    }

    public func write(_ value: String, for key: String) throws {
        defaults.set(value, forKey: key)
    }

    public func remove(_ key: String) throws {
        defaults.removeObject(forKey: key)
    }
}
