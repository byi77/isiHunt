import Foundation
import Testing
@testable import IsiHuntCore

/// Prueft den Nachbau gegen Folgen, die der echte Phaser-Code erzeugt hat.
@Suite("RandomDataGenerator gegen Phaser")
struct RandomDataGeneratorTests {
    static let cases = Fixtures.rng["seedCases"].array
    static let pickArray = ["a", "b", "c", "d", "e", "f", "g"]
    static let shuffleArray = Array(0..<10)

    static var labels: [String] { cases.map { $0["label"].string } }

    static func seedCase(_ label: String) -> JSONValue {
        cases.first { $0["label"].string == label }!
    }

    static func seeds(_ c: JSONValue) -> [String] { c["seeds"].strings }

    /// Fuehrt `fn` so oft aus, wie die Fixture Werte hat, und vergleicht Werte und Endzustand.
    static func check<T: Equatable>(
        _ entry: JSONValue, seeds: [String], decode: (JSONValue) -> T, _ fn: (RandomDataGenerator) -> T
    ) {
        let rng = RandomDataGenerator(seeds: seeds)
        let expected = entry["values"].array.map(decode)
        let actual = expected.map { _ in fn(rng) }
        #expect(actual == expected)
        #expect(rng.state() == entry["finalState"].string)
    }

    @Test("Startzustand nach sow", arguments: labels)
    func initialState(label: String) {
        let c = Self.seedCase(label)
        #expect(RandomDataGenerator(seeds: Self.seeds(c)).state() == c["initialState"].string)
    }

    @Test("Einzelmethoden", arguments: labels)
    func methods(label: String) {
        let c = Self.seedCase(label)
        let s = Self.seeds(c)
        let m = c["methods"]
        Self.check(m["frac"], seeds: s, decode: \.double) { $0.frac() }
        Self.check(m["integer"], seeds: s, decode: \.double) { $0.integer() }
        Self.check(m["real"], seeds: s, decode: \.double) { $0.real() }
        Self.check(m["normal"], seeds: s, decode: \.double) { $0.normal() }
        Self.check(m["uuid"], seeds: s, decode: \.string) { $0.uuid() }
        Self.check(m["pick"], seeds: s, decode: \.string) { $0.pick(Self.pickArray)! }
        Self.check(m["sign"], seeds: s, decode: \.double) { $0.sign() }
        Self.check(m["weightedPick"], seeds: s, decode: \.string) { $0.weightedPick(Self.pickArray)! }
        Self.check(m["timestamp"], seeds: s, decode: \.double) { $0.timestamp() }
        Self.check(m["timestampRange"], seeds: s, decode: \.double) { $0.timestamp(1_000, 2_000) }
        Self.check(m["angle"], seeds: s, decode: \.int) { $0.angle() }
        Self.check(m["rotation"], seeds: s, decode: \.double) { $0.rotation() }
        Self.check(m["shuffle"], seeds: s, decode: { $0.array.map(\.int) }) { rng in
            var array = Self.shuffleArray
            rng.shuffle(&array)
            return array
        }
        for entry in m["integerInRange"].array {
            let (lo, hi) = (entry["min"].double, entry["max"].double)
            Self.check(entry, seeds: s, decode: \.double) { $0.integerInRange(lo, hi) }
        }
        for entry in m["between"].array {
            let (lo, hi) = (entry["min"].int, entry["max"].int)
            Self.check(entry, seeds: s, decode: \.int) { $0.between(lo, hi) }
        }
        for entry in m["realInRange"].array {
            let (lo, hi) = (entry["min"].double, entry["max"].double)
            Self.check(entry, seeds: s, decode: \.double) { $0.realInRange(lo, hi) }
        }
    }

    @Test("Gemischte Folge auf einem Generator", arguments: labels)
    func mixed(label: String) {
        let c = Self.seedCase(label)
        let rng = RandomDataGenerator(seeds: Self.seeds(c))
        for (index, op) in c["mixed"].array.enumerated() {
            let result = op["result"]
            switch op["op"].string {
            case "frac": #expect(rng.frac() == result.double, "Schritt \(index)")
            case "between:60:660": #expect(rng.between(60, 660) == result.int, "Schritt \(index)")
            case "realInRange:0.8:1.2": #expect(rng.realInRange(0.8, 1.2) == result.double, "Schritt \(index)")
            case "pick": #expect(rng.pick(Self.pickArray) == result.string, "Schritt \(index)")
            case "weightedPick": #expect(rng.weightedPick(Self.pickArray) == result.string, "Schritt \(index)")
            case "uuid": #expect(rng.uuid() == result.string, "Schritt \(index)")
            case "angle": #expect(rng.angle() == result.int, "Schritt \(index)")
            case "state": #expect(rng.state() == result.string, "Schritt \(index)")
            default: Issue.record("Unbekannte Operation \(op["op"].string)")
            }
        }
    }

    @Test("Hash ueber UTF-16", arguments: labels)
    func hash(label: String) {
        let c = Self.seedCase(label)
        let rng = RandomDataGenerator(seeds: Self.seeds(c))
        let actual = c["hash"]["inputs"].strings.map { rng.hash($0) }
        #expect(actual == c["hash"]["results"].doubles)
    }

    @Test("String-Konstruktor und state()")
    func stringInit() {
        let entries = Fixtures.rng["stringInit"].array
        // Phaser-Eigenheit: ohne `!rnd` bleibt der Generator im Nullzustand.
        #expect(RandomDataGenerator(state: entries[0]["input"].string).state() == entries[0]["state"].string)
        let restored = RandomDataGenerator(state: entries[1]["input"].string)
        #expect(restored.state() == entries[1]["state"].string)
        #expect((0..<10).map { _ in restored.frac() } == entries[1]["fracs"].doubles)
    }

    @Test("Leere Arrays liefern nil statt eines Absturzes")
    func emptyArrays() {
        let rng = RandomDataGenerator(seeds: ["x"])
        #expect(rng.pick([Int]()) == nil)
        #expect(rng.weightedPick([Int]()) == nil)
    }
}

@Suite("JS-Zahlsemantik")
struct JSNumberTests {
    @Test("Number.prototype.toString")
    func numberStrings() {
        for entry in Fixtures.rng["numberStrings"].array {
            #expect(JS.numberToString(entry["value"].double) == entry["text"].string)
        }
    }

    @Test("ToInt32 und ToUint32")
    func intConversions() {
        for entry in Fixtures.rng["intConversions"].array {
            let value = entry["value"].double
            #expect(JS.toInt32(value) == entry["int32"].double, "\(value) | 0")
            #expect(JS.toUint32(value) == entry["uint32"].double, "\(value) >>> 0")
        }
    }

    @Test("Math.round")
    func rounding() {
        for entry in Fixtures.rng["rounds"].array {
            #expect(JS.round(entry["value"].double) == entry["rounded"].double, "\(entry["value"].double)")
        }
    }

    @Test("Linear und Clamp wie Phaser")
    func phaserMath() {
        #expect(PhaserMath.linear(1, 0.55, 0.5) == (0.55 - 1) * 0.5 + 1)
        #expect(PhaserMath.clamp(1.5, 0, 1) == 1)
        #expect(PhaserMath.clamp(-0.5, 0, 1) == 0)
        #expect(PhaserMath.clamp(0.25, 0, 1) == 0.25)
    }
}
