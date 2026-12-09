import Foundation

/// `Date.parse` und `Date.prototype.toISOString` fuer ISO-8601-Text.
///
/// Grenze, bewusst offen: V8 liest ueber ISO hinaus auch Altformate
/// ("Tue, 17 Aug 2026 ...", "2026-08-17 10:00"). Hier gelten nur die
/// ISO-Formen; alles andere ist `nil` (= NaN). Fuer die Spielstand-Felder
/// reicht das, denn sie entstehen ausschliesslich aus `toISOString()`.
/// Ein ISO-Datum mit Uhrzeit aber ohne Zeitzone liest JS als Ortszeit;
/// hier ebenfalls (`TimeZone.current`).
public enum JSDate {
    /// Grenze des darstellbaren Zeitraums (ECMAScript `TimeClip`).
    private static let maxTimeMs: Double = 8_640_000_000_000_000
    private static let msPerDay: Double = 86_400_000
    private static let msPerHour: Double = 3_600_000
    private static let msPerMinute: Double = 60_000
    private static let msPerSecond: Double = 1_000
    private static let daysPerYearPeriod = 146_097
    private static let hoursPerDay = 24
    private static let minutesPerHour = 60
    private static let maxDayOfMonth = 31
    private static let monthsPerYear = 12

    /// Millisekunden seit Epoche oder `nil` (NaN).
    public static func parse(_ text: String) -> Double? {
        guard let parsed = IsoParts(text) else { return nil }
        if parsed.hour == hoursPerDay {
            // "T24:00" ist nur als exakter Tagesende-Wert erlaubt.
            guard parsed.minute == 0, parsed.second == 0, parsed.millisecond == 0 else { return nil }
        }
        guard parsed.month >= 1, parsed.month <= monthsPerYear,
            parsed.day >= 1, parsed.day <= maxDayOfMonth,
            parsed.hour <= hoursPerDay, parsed.minute < minutesPerHour, parsed.second < minutesPerHour
        else { return nil }

        let days = daysFromCivil(year: parsed.year, month: parsed.month, day: parsed.day)
        var ms = Double(days) * msPerDay
            + Double(parsed.hour) * msPerHour
            + Double(parsed.minute) * msPerMinute
            + Double(parsed.second) * msPerSecond
            + Double(parsed.millisecond)
        switch parsed.zone {
        case .utc: break
        case .offsetMinutes(let minutes): ms -= Double(minutes) * msPerMinute
        case .local:
            let probe = Date(timeIntervalSince1970: ms / msPerSecond)
            ms -= Double(TimeZone.current.secondsFromGMT(for: probe)) * msPerSecond
        }
        guard abs(ms) <= maxTimeMs else { return nil }
        return ms
    }

    /// `new Date(ms).toISOString()`; `nil` bei NaN oder ausserhalb des Bereichs.
    public static func isoString(ms: Double) -> String? {
        guard ms.isFinite, abs(ms) <= maxTimeMs else { return nil }
        let wholeMs = ms.rounded(.towardZero)
        var days = (wholeMs / msPerDay).rounded(.down)
        var rest = wholeMs - days * msPerDay
        if rest < 0 { rest += msPerDay; days -= 1 }
        let civil = civilFromDays(Int(days))
        let hour = Int(rest / msPerHour)
        rest -= Double(hour) * msPerHour
        let minute = Int(rest / msPerMinute)
        rest -= Double(minute) * msPerMinute
        let second = Int(rest / msPerSecond)
        let millisecond = Int(rest - Double(second) * msPerSecond)

        let year: String
        if civil.year >= 0 && civil.year <= 9_999 {
            year = pad(civil.year, 4)
        } else {
            year = (civil.year < 0 ? "-" : "+") + pad(abs(civil.year), 6)
        }
        return "\(year)-\(pad(civil.month, 2))-\(pad(civil.day, 2))"
            + "T\(pad(hour, 2)):\(pad(minute, 2)):\(pad(second, 2)).\(pad(millisecond, 3))Z"
    }

    private static func pad(_ value: Int, _ width: Int) -> String {
        let text = String(value)
        return String(repeating: "0", count: max(0, width - text.count)) + text
    }

    // MARK: Kalenderrechnung (proleptisch gregorianisch, ohne Foundation)

    /// Tage seit 1970-01-01 fuer ein Datum; der Tag darf ueber das Monatsende
    /// hinauslaufen (V8 rollt "02-30" in den Maerz).
    static func daysFromCivil(year: Int, month: Int, day: Int) -> Int {
        let shiftedYear = month <= 2 ? year - 1 : year
        let era = (shiftedYear >= 0 ? shiftedYear : shiftedYear - 399) / 400
        let yearOfEra = shiftedYear - era * 400
        let monthIndex = (month + 9) % 12
        let dayOfYear = (153 * monthIndex + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * daysPerYearPeriod + dayOfEra - 719_468
    }

    static func civilFromDays(_ days: Int) -> (year: Int, month: Int, day: Int) {
        let shifted = days + 719_468
        let era = (shifted >= 0 ? shifted : shifted - (daysPerYearPeriod - 1)) / daysPerYearPeriod
        let dayOfEra = shifted - era * daysPerYearPeriod
        let yearOfEra = (dayOfEra - dayOfEra / 1_460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let monthIndex = (5 * dayOfYear + 2) / 153
        let day = dayOfYear - (153 * monthIndex + 2) / 5 + 1
        let month = monthIndex < 10 ? monthIndex + 3 : monthIndex - 9
        let year = yearOfEra + era * 400 + (month <= 2 ? 1 : 0)
        return (year, month, day)
    }

    // MARK: ISO-Zerlegung

    private enum Zone {
        case utc
        case offsetMinutes(Int)
        case local
    }

    private struct IsoParts {
        var year = 0
        var month = 1
        var day = 1
        var hour = 0
        var minute = 0
        var second = 0
        var millisecond = 0
        var zone = Zone.utc

        /// Formen: `YYYY`, `YYYY-MM`, `YYYY-MM-DD`, danach optional
        /// `THH:mm[:ss[.sss]]` und `Z` oder `+-HH:mm`. Auch `+-YYYYYY`.
        init?(_ text: String) {
            var scanner = Scanner(Array(text.unicodeScalars))
            guard let yearValue = scanner.year() else { return nil }
            year = yearValue
            var hasTime = false
            if scanner.take("-") {
                guard let value = scanner.digits(2) else { return nil }
                month = value
                if scanner.take("-") {
                    guard let value = scanner.digits(2) else { return nil }
                    day = value
                }
            }
            if scanner.take("T") || scanner.take("t") {
                hasTime = true
                guard let h = scanner.digits(2), scanner.take(":"), let m = scanner.digits(2) else { return nil }
                hour = h
                minute = m
                if scanner.take(":") {
                    guard let s = scanner.digits(2) else { return nil }
                    second = s
                    if scanner.take(".") {
                        guard let fraction = scanner.fraction() else { return nil }
                        millisecond = fraction
                    }
                }
            }
            if scanner.take("Z") || scanner.take("z") {
                zone = .utc
            } else if let sign = scanner.sign() {
                guard let h = scanner.digits(2), scanner.take(":"), let m = scanner.digits(2) else { return nil }
                zone = .offsetMinutes(sign * (h * 60 + m))
            } else {
                // Nur-Datum gilt als UTC, Datum mit Uhrzeit als Ortszeit.
                zone = hasTime ? .local : .utc
            }
            guard scanner.isAtEnd else { return nil }
        }
    }

    private struct Scanner {
        private let scalars: [Unicode.Scalar]
        private var index = 0

        init(_ scalars: [Unicode.Scalar]) { self.scalars = scalars }

        var isAtEnd: Bool { index >= scalars.count }

        mutating func take(_ scalar: Unicode.Scalar) -> Bool {
            guard index < scalars.count, scalars[index] == scalar else { return false }
            index += 1
            return true
        }

        mutating func sign() -> Int? {
            if take("+") { return 1 }
            if take("-") { return -1 }
            return nil
        }

        mutating func digits(_ count: Int) -> Int? {
            guard index + count <= scalars.count else { return nil }
            var value = 0
            for offset in 0..<count {
                let scalar = scalars[index + offset]
                guard scalar.value >= 48, scalar.value <= 57 else { return nil }
                value = value * 10 + Int(scalar.value - 48)
            }
            index += count
            return value
        }

        /// Vierstelliges Jahr oder erweitert mit Vorzeichen und sechs Ziffern.
        mutating func year() -> Int? {
            if let sign = sign() {
                guard let value = digits(6) else { return nil }
                // "-000000" ist laut ECMAScript ungueltig.
                if sign < 0 && value == 0 { return nil }
                return sign * value
            }
            return digits(4)
        }

        /// Ein bis beliebig viele Nachkommastellen, auf Millisekunden gekuerzt.
        mutating func fraction() -> Int? {
            var collected: [Int] = []
            while index < scalars.count, scalars[index].value >= 48, scalars[index].value <= 57 {
                collected.append(Int(scalars[index].value - 48))
                index += 1
            }
            if collected.isEmpty { return nil }
            let padded = (collected + [0, 0, 0]).prefix(3)
            return padded.reduce(0) { $0 * 10 + $1 }
        }
    }
}
