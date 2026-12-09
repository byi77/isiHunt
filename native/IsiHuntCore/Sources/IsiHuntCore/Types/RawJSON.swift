import Foundation

/// Ein JSON-Wert mit JavaScript-Zuordnung - das, was `JSON.parse` liefert.
///
/// Warum nicht `[String: Any]`: `JSONSerialization` verpackt Zahlen und
/// Wahrheitswerte beide in `NSNumber`. Der Spielstand-Abgleich (`reconcile`)
/// muss aber `typeof x === 'number'` von `typeof x === 'boolean'` trennen
/// koennen, sonst wuerde `true` als Rang 1 gelten. "undefined" ist hier ein
/// fehlender Schluessel bzw. `nil` am Aufrufer, nicht ein eigener Fall.
public enum RawJSON: Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([RawJSON])
    case object([String: RawJSON])

    public subscript(key: String) -> RawJSON? {
        guard case .object(let fields) = self else { return nil }
        return fields[key]
    }

    /// TS `asRecord`: alles, was kein Objekt ist, zaehlt als leeres Objekt.
    public var fields: [String: RawJSON] {
        if case .object(let fields) = self { return fields }
        return [:]
    }

    /// JavaScript-Wahrheitswert (`if (value)`).
    public var isTruthy: Bool {
        switch self {
        case .null: false
        case .bool(let value): value
        case .number(let value): !(value == 0 || value.isNaN)
        case .string(let value): !value.isEmpty
        case .array, .object: true
        }
    }

    public static func parse(_ text: String) throws -> RawJSON {
        try JSONDecoder().decode(RawJSON.self, from: Data(text.utf8))
    }

    /// `JSON.stringify`: nicht endliche Zahlen werden `null`.
    public func stringified() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return String(decoding: try encoder.encode(self), as: UTF8.self)
    }
}

extension RawJSON: Equatable {
    /// Wie `SameValueZero`: NaN gleicht NaN. Sonst waere ein beschaedigter
    /// Eingabewert nie mit sich selbst gleich, und Tests koennten Eingaben
    /// nicht vergleichen.
    public static func == (lhs: RawJSON, rhs: RawJSON) -> Bool {
        switch (lhs, rhs) {
        case (.null, .null): true
        case (.bool(let a), .bool(let b)): a == b
        case (.number(let a), .number(let b)): a == b || (a.isNaN && b.isNaN)
        case (.string(let a), .string(let b)): a == b
        case (.array(let a), .array(let b)): a == b
        case (.object(let a), .object(let b)): a == b
        default: false
        }
    }
}

extension RawJSON: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([RawJSON].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: RawJSON].self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .number(let value): value.isFinite ? try container.encode(value) : try container.encodeNil()
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }
}

extension RawJSON: ExpressibleByBooleanLiteral, ExpressibleByIntegerLiteral,
    ExpressibleByFloatLiteral, ExpressibleByStringLiteral, ExpressibleByArrayLiteral,
    ExpressibleByDictionaryLiteral
{
    public init(booleanLiteral value: Bool) { self = .bool(value) }
    public init(integerLiteral value: Int) { self = .number(Double(value)) }
    public init(floatLiteral value: Double) { self = .number(value) }
    public init(stringLiteral value: String) { self = .string(value) }
    public init(arrayLiteral elements: RawJSON...) { self = .array(elements) }
    public init(dictionaryLiteral elements: (String, RawJSON)...) {
        self = .object(Dictionary(elements, uniquingKeysWith: { _, last in last }))
    }
}

// MARK: - JavaScript-Umwandlungen

extension RawJSON {
    /// `typeof value === 'number'` - Wahrheitswerte zaehlen nicht.
    public var numberValue: Double? {
        if case .number(let value) = self { return value }
        return nil
    }

    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    /// JavaScript `Number(value)`. `nil` steht fuer `undefined` und ergibt NaN.
    public static func toNumber(_ value: RawJSON?) -> Double {
        guard let value else { return .nan }
        switch value {
        case .null: return 0
        case .bool(let flag): return flag ? 1 : 0
        case .number(let number): return number
        case .string(let text): return JSStringNumber.parse(text)
        case .array, .object: return JSStringNumber.parse(value.jsString)
        }
    }

    /// JavaScript `String(value)` fuer die Faelle, die `Number()` durchlaufen.
    var jsString: String {
        switch self {
        case .null: "null"
        case .bool(let flag): flag ? "true" : "false"
        case .number(let number): JS.numberToString(number)
        case .string(let text): text
        // `Array.prototype.join(",")`: null und undefined werden zu "".
        case .array(let items): items.map { $0 == .null ? "" : $0.jsString }.joined(separator: ",")
        case .object: "[object Object]"
        }
    }
}

/// `Number("...")` fuer Text.
enum JSStringNumber {
    /// JavaScript-Leerraum: Unicode-Leerzeichen, Zeilenenden und die BOM.
    private static let trimmed: CharacterSet = {
        var set = CharacterSet.whitespacesAndNewlines
        set.insert("\u{FEFF}")
        return set
    }()

    static func parse(_ raw: String) -> Double {
        let text = raw.trimmingCharacters(in: trimmed)
        if text.isEmpty { return 0 }
        switch text {
        case "Infinity", "+Infinity": return .infinity
        case "-Infinity": return -.infinity
        default: break
        }
        if let radix = prefixRadix(text) {
            let digits = String(text.dropFirst(2))
            return parseRadix(digits, radix: radix)
        }
        guard isDecimalLiteral(text) else { return .nan }
        return Double(text) ?? .nan
    }

    private static func prefixRadix(_ text: String) -> Int? {
        let lower = text.lowercased()
        if lower.hasPrefix("0x") { return 16 }
        if lower.hasPrefix("0o") { return 8 }
        if lower.hasPrefix("0b") { return 2 }
        return nil
    }

    private static func parseRadix(_ digits: String, radix: Int) -> Double {
        if digits.isEmpty { return .nan }
        var value = 0.0
        for scalar in digits.unicodeScalars {
            guard let digit = Int(String(scalar), radix: radix) else { return .nan }
            value = value * Double(radix) + Double(digit)
        }
        return value
    }

    /// `StrDecimalLiteral`: [+-] (Ziffern [. Ziffern] | . Ziffern) [e[+-]Ziffern].
    private static func isDecimalLiteral(_ text: String) -> Bool {
        var chars = Array(text.unicodeScalars)[...]
        func isDigit(_ scalar: Unicode.Scalar) -> Bool { scalar.value >= 48 && scalar.value <= 57 }
        if let first = chars.first, first == "+" || first == "-" { chars = chars.dropFirst() }
        let integerDigits = chars.prefix(while: isDigit).count
        chars = chars.dropFirst(integerDigits)
        var fractionDigits = 0
        if chars.first == "." {
            chars = chars.dropFirst()
            fractionDigits = chars.prefix(while: isDigit).count
            chars = chars.dropFirst(fractionDigits)
        }
        if integerDigits + fractionDigits == 0 { return false }
        if let marker = chars.first, marker == "e" || marker == "E" {
            chars = chars.dropFirst()
            if let sign = chars.first, sign == "+" || sign == "-" { chars = chars.dropFirst() }
            let exponentDigits = chars.prefix(while: isDigit).count
            if exponentDigits == 0 { return false }
            chars = chars.dropFirst(exponentDigits)
        }
        return chars.isEmpty
    }
}
