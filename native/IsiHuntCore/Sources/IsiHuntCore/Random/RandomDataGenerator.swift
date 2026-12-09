import Foundation

/// Bitgenauer Nachbau von `Phaser.Math.RandomDataGenerator` (Phaser 4.2.1).
///
/// Warum nachbauen statt Swifts eigenen Generator nehmen: Duelle und der
/// Tageslauf geben allen Geraeten denselben Seed, damit alle dieselben Relikte
/// zur selben Sekunde sehen (`config/challenge.ts`, Regel 1). Solange die
/// eingefrorene Web-Version mitspielt, muss ein Seed in Swift exakt dieselbe
/// Folge liefern wie im Browser (ADR-0043). Die Fixtures unter
/// `Tests/IsiHuntCoreTests/Fixtures/rng.json` stammen aus dem echten Phaser-Code.
///
/// Klasse statt Struct, weil der Generator in TS als geteilte Referenz
/// zwischen Scene, SpawnSystem und `rollRarity` herumgereicht wird - jeder
/// Aufruf verschiebt den gemeinsamen Zustand.
public final class RandomDataGenerator {
    // 2^-32 und 2^-53 exakt wie im Phaser-Quelltext, nicht neu berechnet.
    private static let twoPowMinus32 = 2.3283064365386963e-10
    private static let twoPowMinus53 = 1.1102230246251565e-16
    private static let twoPow32: Double = 4_294_967_296
    private static let twoPow21: Double = 2_097_152
    private static let rndMultiplier: Double = 2_091_639
    private static let hashMultiplier = 0.02519603282416938
    private static let defaultHashState: Double = 0xefc8_249d
    // Vorgaben von `timestamp()` (2000-01-01 bis 2020-01-01) und `rotation()`.
    private static let timestampDefaultMin: Double = 946_684_800_000
    private static let timestampDefaultMax: Double = 1_577_862_000_000
    private static let rotationLimit = 3.1415926
    private static let angleLimit = 180
    private static let statePrefix = "!rnd"

    public private(set) var c: Double = 1
    public private(set) var s0: Double = 0
    public private(set) var s1: Double = 0
    public private(set) var s2: Double = 0
    /// Interner Zustand der Hashfunktion; `state()` enthaelt ihn nicht.
    public private(set) var n: Double = 0

    private let signs: [Double] = [-1, 1]

    /// `new RandomDataGenerator([seed, ...])` - der Weg, den `GameScene` geht.
    public init(seeds: [String]) {
        sow(seeds)
    }

    /// `new RandomDataGenerator("text")`.
    ///
    /// Achtung, Phaser-Eigenheit: Ein String ohne `!rnd`-Praefix setzt keinen
    /// Seed, der Generator bleibt im Nullzustand (c = 1, s = 0). Nachgebaut,
    /// nicht korrigiert - sonst waeren die Folgen nicht mehr gleich.
    public init(state: String) {
        _ = self.state(state)
    }

    /// Ohne Seed: wie Phaser ein zufaelliger Text als Seed.
    public convenience init() {
        let seed = JS.numberToString(Date().timeIntervalSince1970 * 1000 * Double.random(in: 0..<1))
        self.init(seeds: [seed])
    }

    // MARK: - Kern

    private func rnd() -> Double {
        let t = Self.rndMultiplier * s0 + c * Self.twoPowMinus32
        c = JS.toInt32(t)
        s0 = s1
        s1 = s2
        s2 = t - c
        return s2
    }

    /// Hasht Text ueber UTF-16-Codeeinheiten - wie `charCodeAt` in JS.
    @discardableResult
    public func hash(_ data: String) -> Double {
        var h: Double
        var n = self.n
        for unit in data.utf16 {
            n += Double(unit)
            h = Self.hashMultiplier * n
            n = JS.toUint32(h)
            h -= n
            h *= n
            n = JS.toUint32(h)
            h -= n
            n += h * Self.twoPow32
        }
        self.n = n
        return JS.toUint32(n) * Self.twoPowMinus32
    }

    /// Setzt den Generator zurueck und saet die Seeds neu ein.
    ///
    /// JS bricht beim ersten `null` ab; Swift-Seeds sind nie `nil`. Zahlen-Seeds
    /// vorher mit `JS.numberToString` umwandeln, dann hasht es wie Phaser.
    public func sow(_ seeds: [String]) {
        n = Self.defaultHashState
        s0 = hash(" ")
        s1 = hash(" ")
        s2 = hash(" ")
        c = 1
        for seed in seeds {
            s0 -= hash(seed)
            s0 += s0 < 0 ? 1 : 0
            s1 -= hash(seed)
            s1 += s1 < 0 ? 1 : 0
            s2 -= hash(seed)
            s2 += s2 < 0 ? 1 : 0
        }
    }

    // MARK: - Oeffentliche Ziehungen

    /// Zahl in [0, 2^32).
    public func integer() -> Double {
        rnd() * Self.twoPow32
    }

    /// Zahl in [0, 1) mit 53 Bit Aufloesung.
    public func frac() -> Double {
        let high = rnd()
        let low = JS.toInt32(rnd() * Self.twoPow21)
        return high + low * Self.twoPowMinus53
    }

    /// Zahl in [0, 2^32).
    public func real() -> Double {
        let whole = integer()
        return whole + frac()
    }

    /// Ganze Zahl in [min, max], Grenzen eingeschlossen.
    public func integerInRange(_ min: Double, _ max: Double) -> Double {
        (realInRange(0, max - min + 1) + min).rounded(.down)
    }

    public func integerInRange(_ min: Int, _ max: Int) -> Int {
        Int(integerInRange(Double(min), Double(max)))
    }

    /// Phaser-Alias von `integerInRange`.
    public func between(_ min: Double, _ max: Double) -> Double {
        integerInRange(min, max)
    }

    public func between(_ min: Int, _ max: Int) -> Int {
        integerInRange(min, max)
    }

    public func realInRange(_ min: Double, _ max: Double) -> Double {
        frac() * (max - min) + min
    }

    /// Zahl in (-1, 1].
    public func normal() -> Double {
        1 - (2 * frac())
    }

    /// RFC4122-Version-4-UUID, Zeichen fuer Zeichen wie Phasers Einzeiler.
    public func uuid() -> String {
        var result = ""
        // Die Konstanten sind die des JS-Einzeilers: 36 Zeichen, Bindestriche
        // an den Stellen, an denen `~a % 5 | a * 3 & 4` null ergibt, die
        // Versionsziffer 4 an Stelle 15, die Variante (8..b) an Stelle 20.
        for a in 1...36 {
            let isHex = ((~a) % 5) | ((a * 3) & 4)
            if isHex != 0 {
                let digit: Int
                if (a ^ 15) != 0 {
                    let scale: Double = (a ^ 20) != 0 ? 16 : 4
                    digit = 8 ^ Int(JS.toInt32(frac() * scale))
                } else {
                    digit = 4
                }
                result += String(digit, radix: 16)
            } else {
                result += "-"
            }
        }
        return result
    }

    /// Zufaelliges Element; `nil` bei leerem Array (JS: `undefined`).
    public func pick<T>(_ array: [T]) -> T? {
        let index = integerInRange(0, array.count - 1)
        return array.indices.contains(index) ? array[index] : nil
    }

    /// -1 oder 1.
    public func sign() -> Double {
        pick(signs)!
    }

    /// Element mit Gewicht zum Anfang des Arrays hin.
    public func weightedPick<T>(_ array: [T]) -> T? {
        let f = frac()
        let index = Int(JS.toInt32(pow(f, 2) * (Double(array.count) - 0.5) + 0.5))
        return array.indices.contains(index) ? array[index] : nil
    }

    /// `min`/`max` von 0 bedeuten wie in JS (`min || default`) die Vorgabe.
    public func timestamp(_ min: Double = 0, _ max: Double = 0) -> Double {
        realInRange(
            min != 0 ? min : Self.timestampDefaultMin,
            max != 0 ? max : Self.timestampDefaultMax
        )
    }

    /// Ganze Gradzahl in [-180, 180].
    public func angle() -> Int {
        integerInRange(-Self.angleLimit, Self.angleLimit)
    }

    /// Bogenmass in [-3.1415926, 3.1415926).
    public func rotation() -> Double {
        realInRange(-Self.rotationLimit, Self.rotationLimit)
    }

    /// Fisher-Yates wie Phaser, mischt an Ort und Stelle.
    public func shuffle<T>(_ array: inout [T]) {
        var i = array.count - 1
        while i > 0 {
            let randomIndex = Int((frac() * Double(i + 1)).rounded(.down))
            array.swapAt(randomIndex, i)
            i -= 1
        }
    }

    // MARK: - Zustand

    /// Liest den Zustand als `!rnd,c,s0,s1,s2` - identisch zum JS-Text.
    public func state() -> String {
        [Self.statePrefix, JS.numberToString(c), JS.numberToString(s0),
         JS.numberToString(s1), JS.numberToString(s2)].joined(separator: ",")
    }

    /// Setzt den Zustand, wenn `text` mit `!rnd` beginnt, und liefert ihn zurueck.
    @discardableResult
    public func state(_ text: String) -> String {
        if text.hasPrefix(Self.statePrefix) {
            let parts = text.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
            c = Self.parseFloat(parts, 1)
            s0 = Self.parseFloat(parts, 2)
            s1 = Self.parseFloat(parts, 3)
            s2 = Self.parseFloat(parts, 4)
        }
        return state()
    }

    private static func parseFloat(_ parts: [String], _ index: Int) -> Double {
        // `parseFloat(undefined)` und Unlesbares ergeben in JS NaN.
        guard parts.indices.contains(index) else { return .nan }
        return Double(parts[index].trimmingCharacters(in: .whitespaces)) ?? .nan
    }
}

/// `Phaser.Math.Linear` und `Phaser.Math.Clamp` - die reine Rechnung, die
/// `SpawnSystem` aus Phaser nimmt (CLAUDE.md Regel 6).
public enum PhaserMath {
    public static func linear(_ p0: Double, _ p1: Double, _ t: Double) -> Double {
        (p1 - p0) * t + p0
    }

    /// `Math.max(min, Math.min(max, value))` - gleiche Reihenfolge, gleiche Grenzfaelle.
    public static func clamp(_ value: Double, _ min: Double, _ max: Double) -> Double {
        Swift.max(min, Swift.min(max, value))
    }
}
