import Foundation

/// Beliebiger JSON-Wert aus den Fixtures.
///
/// Die Tests vergleichen auf das letzte Bit. Laese der Decoder eine Zahl
/// falsch ein, fiele das dort als Abweichung auf - gruene Tests belegen also
/// auch das Einlesen.
enum JSONValue: Decodable, Equatable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null; return }
        if let v = try? c.decode(Bool.self) { self = .bool(v); return }
        if let v = try? c.decode(Double.self) { self = .number(v); return }
        if let v = try? c.decode(String.self) { self = .string(v); return }
        if let v = try? c.decode([JSONValue].self) { self = .array(v); return }
        self = .object(try c.decode([String: JSONValue].self))
    }

    subscript(key: String) -> JSONValue {
        guard case .object(let o) = self, let v = o[key] else {
            fatalError("Fixture-Schluessel fehlt: \(key)")
        }
        return v
    }

    var double: Double {
        guard case .number(let v) = self else { fatalError("keine Zahl: \(self)") }
        return v
    }

    var int: Int { Int(double) }

    var string: String {
        guard case .string(let v) = self else { fatalError("kein Text: \(self)") }
        return v
    }

    var optionalString: String? {
        if case .null = self { return nil }
        return string
    }

    var bool: Bool {
        guard case .bool(let v) = self else { fatalError("kein Wahrheitswert: \(self)") }
        return v
    }

    var array: [JSONValue] {
        guard case .array(let v) = self else { fatalError("keine Liste: \(self)") }
        return v
    }

    var object: [String: JSONValue] {
        guard case .object(let v) = self else { fatalError("kein Objekt: \(self)") }
        return v
    }

    var doubles: [Double] { array.map(\.double) }
    var strings: [String] { array.map(\.string) }
}

/// Die Referenzdaten sind seit ADR-0050 eingefroren: Der TypeScript-Code, der
/// sie erzeugte, wird mit dem Web geloescht. Die Generatoren
/// (`native/IsiHuntCore/fixtures/*.fixtures.ts`) stehen zuletzt in Commit
/// 24de5c0; die `*.fixtures.ts`-Verweise in den Tests zeigen dorthin.
enum Fixtures {
    static func url(_ name: String) -> URL {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures") else {
            fatalError("Fixture \(name).json fehlt - eingefroren seit ADR-0050, aus Git wiederherstellen")
        }
        return url
    }

    static func data(_ name: String) -> Data {
        try! Data(contentsOf: url(name))
    }

    static func load(_ name: String) -> JSONValue {
        try! JSONDecoder().decode(JSONValue.self, from: data(name))
    }

    static let rng = load("rng")
    static let config = load("config")
}
