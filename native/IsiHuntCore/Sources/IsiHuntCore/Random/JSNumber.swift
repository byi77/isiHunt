import Foundation

/// JavaScript-Zahlsemantik, soweit die portierten Regeln sie brauchen.
///
/// Die TypeScript-Regeln rechnen mit IEEE-754-Doubles und den ECMAScript-
/// Konvertierungen (`| 0`, `>>> 0`, `Math.round`). Swift kennt dieselben
/// Doubles, aber andere Rundungs- und Ueberlaufregeln - ein `Int(x)` traps
/// statt zu wickeln, `x.rounded()` rundet -2.5 auf -3 statt -2. Wer bitgleiche
/// Ergebnisse will (ADR-0043), nimmt deshalb diese Helfer.
public enum JS {
    private static let two32: Double = 4_294_967_296
    private static let two31: Double = 2_147_483_648

    /// ECMAScript `ToUint32` (`x >>> 0`), als Double zurueckgegeben.
    public static func toUint32(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        var m = fmod(value.rounded(.towardZero), two32)
        if m < 0 { m += two32 }
        // `fmod` kann -0 liefern; JS kennt nach `>>> 0` nur +0.
        return m == 0 ? 0 : m
    }

    /// ECMAScript `ToInt32` (`x | 0`, `~~x`), als Double zurueckgegeben.
    public static func toInt32(_ value: Double) -> Double {
        let m = toUint32(value)
        return m >= two31 ? m - two32 : m
    }

    /// `Math.round`: halbe Werte runden Richtung +unendlich (-2.5 -> -2).
    ///
    /// Bewusst nicht `floor(x + 0.5)` - das kippt bei 0.49999999999999994
    /// auf 1, JS liefert 0. `x - floor(x)` ist fuer endliche Doubles exakt.
    public static func round(_ value: Double) -> Double {
        guard value.isFinite else { return value }
        let down = value.rounded(.down)
        return value - down >= 0.5 ? down + 1 : down
    }

    /// `Math.round` mit Ergebnis als Int - fuer Werte, die TS als ganze Zahl speichert.
    public static func roundToInt(_ value: Double) -> Int {
        Int(round(value))
    }

    /// ECMAScript `Number.prototype.toString()` (Basis 10).
    ///
    /// Gebraucht fuer `RandomDataGenerator.state()` und fuer Zahlen-Seeds, die
    /// JS vor dem Hashen per `toString()` in Text verwandelt. Swifts
    /// `description` liefert dieselben kuerzesten Ziffern, aber ein anderes
    /// Format ("1.0", "1e-05") - hier werden nur die Ziffern uebernommen.
    public static func numberToString(_ value: Double) -> String {
        if value.isNaN { return "NaN" }
        if value == 0 { return "0" }
        if value.isInfinite { return value < 0 ? "-Infinity" : "Infinity" }
        if value < 0 { return "-" + numberToString(-value) }

        let description = "\(value)"
        let parts = description.split(separator: "e", maxSplits: 1)
        let mantissa = String(parts[0])
        let exponent = parts.count > 1 ? Int(parts[1].replacingOccurrences(of: "+", with: ""))! : 0
        let pieces = mantissa.split(separator: ".", omittingEmptySubsequences: false)
        let intPart = String(pieces[0])
        let fracPart = pieces.count > 1 ? String(pieces[1]) : ""

        var digits = Array(intPart + fracPart)
        var pointPosition = intPart.count + exponent
        while digits.first == "0" {
            digits.removeFirst()
            pointPosition -= 1
        }
        while digits.last == "0" { digits.removeLast() }

        let k = digits.count
        let n = pointPosition
        let s = String(digits)
        if k <= n && n <= 21 {
            return s + String(repeating: "0", count: n - k)
        }
        if 0 < n && n <= 21 {
            return String(digits[0..<n]) + "." + String(digits[n...])
        }
        if -6 < n && n <= 0 {
            return "0." + String(repeating: "0", count: -n) + s
        }
        let e = n - 1
        let sign = e < 0 ? "-" : "+"
        let head = String(digits[0])
        let tail = k > 1 ? "." + String(digits[1...]) : ""
        return head + tail + "e" + sign + String(abs(e))
    }
}
