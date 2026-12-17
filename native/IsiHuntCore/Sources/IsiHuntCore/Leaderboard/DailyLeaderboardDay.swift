import Foundation

/// Der Tag der Tagesbestenliste (Arena-Umbau Schritt 4, Phase 2.76).
///
/// Der Server ordnet jeden Lauf dem Berlin-Tag seiner Buchung zu. Die App
/// fragt "heute" mit demselben Kalender an, damit Kopfzeile und Liste vom
/// selben Tag sprechen - egal, in welcher Zeitzone das Geraet steht.
///
/// Bewusst anders als Tagesregel und Tagesauftraege: Die laufen weiter nach
/// dem Geraetekalender (`ChallengeSystem.dailyKey`), so entschieden fuer
/// Schritt 4. Eine gemeinsame Rangliste braucht dagegen eine Grenze fuer
/// alle - steht das Geraet nicht in Berlin-Zeit, wechseln Liste und
/// Auftraege zu verschiedenen Stunden.
public enum DailyLeaderboardDay {
    // Fehlt die Zone in der Zeitzonendatenbank (praktisch nie), waere jede
    // Ersatzzone eine falsche Grenze; GMT faellt wenigstens sichtbar auf.
    public static let timeZone = TimeZone(identifier: LeaderboardConfig.dailyTimeZoneId) ?? TimeZone(secondsFromGMT: 0)!

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// "JJJJ-MM-TT" des Berlin-Tags - so erwartet `get_daily_leaderboard`
    /// den Parameter `p_day`.
    public static func key(at date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// "17.12.2026" fuer die Kopfzeile; ein unlesbarer Schluessel bleibt,
    /// wie er ist, statt ein erfundenes Datum zu zeigen.
    public static func display(_ key: String) -> String {
        let parts = key.split(separator: "-")
        guard parts.count == 3 else { return key }
        return "\(parts[2]).\(parts[1]).\(parts[0])"
    }

    /// Uhrzeit eines Laufs in Berlin ("14:32") - dieselbe Uhr wie die
    /// Tagesgrenze, sonst stuende kurz nach Mitternacht "23:58" in der Liste
    /// von heute. `nil`, wenn der Server keinen lesbaren Zeitpunkt liefert.
    public static func time(_ createdAt: String) -> String? {
        guard let ms = JSDate.parse(createdAt) else { return nil }
        let parts = calendar.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: ms / 1_000))
        guard let hour = parts.hour, let minute = parts.minute else { return nil }
        return String(format: "%02d:%02d", hour, minute)
    }
}
