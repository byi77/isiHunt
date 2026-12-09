import Foundation
import Testing
@testable import IsiHuntCore

/// Gemeinsame Helfer der Spielstand-Tests (Referenzdaten aus `save.fixtures.ts`).
///
/// Sonderwerte kommen als Marken an, weil JSON weder NaN noch `undefined`
/// kennt: `{"$num": "NaN"}` und `{"$undefined": true}`.
extension JSONValue {
    /// `nil` steht fuer `undefined`.
    var revivedRaw: RawJSON? {
        switch self {
        case .null: return .null
        case .bool(let value): return .bool(value)
        case .number(let value): return .number(value)
        case .string(let value): return .string(value)
        case .array(let items): return .array(items.map { $0.revivedRaw ?? .null })
        case .object(let fields):
            if fields["$undefined"] != nil { return nil }
            if case .string(let name)? = fields["$num"], fields.count == 1 {
                switch name {
                case "NaN": return .number(.nan)
                case "Infinity": return .number(.infinity)
                default: return .number(-.infinity)
                }
            }
            return .object(fields.compactMapValues { $0.revivedRaw })
        }
    }
}

enum SaveFixtures {
    static let all: JSONValue = Fixtures.load("save")
}

/// Ein Spielstand als `RawJSON`, wie ihn der Speicher haelt.
func saveRaw(_ save: SaveData) -> RawJSON {
    let data = try! JSONEncoder().encode(save)
    return try! JSONDecoder().decode(RawJSON.self, from: data)
}

/// Vergleicht zwei Staende Feld fuer Feld, damit ein Fehler das Feld nennt
/// statt zweier Riesen-Objekte.
func expectSameSave(_ actual: RawJSON, _ expected: RawJSON?, _ label: String, sourceLocation: SourceLocation = #_sourceLocation) {
    guard case .object(let have) = actual, case .object(let want)? = expected else {
        #expect(actual == expected, "\(label)", sourceLocation: sourceLocation)
        return
    }
    #expect(Set(have.keys) == Set(want.keys), "\(label): Schluessel", sourceLocation: sourceLocation)
    for key in want.keys.sorted() where have[key] != want[key] {
        Issue.record("\(label): \(key) = \(String(describing: have[key])), erwartet \(String(describing: want[key]))", sourceLocation: sourceLocation)
    }
}

func makeTestSaveSystem(_ values: [String: String] = [:]) -> (SaveSystem, InMemorySaveStorage) {
    let storage = InMemorySaveStorage(values: values)
    return (SaveSystem(storage: storage), storage)
}
