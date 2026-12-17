import Foundation

/// Uhrzeit ohne Datum - "16:30" an jedem Tag in der Ortszeit des Geraets.
public struct ReminderTime: Sendable, Equatable, Comparable {
    public let hour: Int
    public let minute: Int

    public init(hour: Int, minute: Int) {
        self.hour = hour
        self.minute = minute
    }

    static let minutesPerHour = 60

    /// Minuten seit Mitternacht - so laesst sich eine Ruhezeit ueber
    /// Mitternacht als zwei einfache Vergleiche schreiben.
    public var minuteOfDay: Int { hour * Self.minutesPerHour + minute }

    public static func < (lhs: ReminderTime, rhs: ReminderTime) -> Bool {
        lhs.minuteOfDay < rhs.minuteOfDay
    }
}

/// Wann die Tageslauf-Erinnerung kommen darf. Als Wert statt nur als
/// Konstanten, damit Tests Grenzfaelle (etwa einen Termin in der Ruhezeit)
/// durchspielen koennen, ohne die echten Zeiten zu verbiegen.
public struct DailyReminderSchedule: Sendable, Equatable {
    /// Termine je Tag in Ortszeit; der erste ist die eigentliche Einladung,
    /// jeder weitere die letzte Erinnerung des Tages.
    public var slots: [ReminderTime]
    /// Beginn der Ruhezeit (einschliesslich).
    public var quietStart: ReminderTime
    /// Ende der Ruhezeit (ausschliesslich) am folgenden Morgen.
    public var quietEnd: ReminderTime
    /// So viele Kalendertage ab heute werden geplant.
    public var plannedDays: Int
    /// Obergrenze je Kalendertag, auch wenn `slots` mehr nennt.
    public var maxPerDay: Int

    public init(slots: [ReminderTime], quietStart: ReminderTime, quietEnd: ReminderTime,
                plannedDays: Int, maxPerDay: Int) {
        self.slots = slots
        self.quietStart = quietStart
        self.quietEnd = quietEnd
        self.plannedDays = plannedDays
        self.maxPerDay = maxPerDay
    }

    /// Liegt die Uhrzeit in der Ruhezeit? Die Ruhezeit darf ueber
    /// Mitternacht reichen (20:30 bis 08:00) - dann ist alles ab dem Beginn
    /// oder vor dem Ende still.
    public func isQuiet(_ time: ReminderTime) -> Bool {
        if quietStart <= quietEnd {
            return time >= quietStart && time < quietEnd
        }
        return time >= quietStart || time < quietEnd
    }
}

/// Lokale Tageslauf-Erinnerung (DUELL_PUSH_PLAN.md Abschnitt 6).
///
/// Vorgabe des Nutzers: hoechstens zweimal am Tag, nicht nerven. Die Zeiten
/// liegen am spaeten Nachmittag und fruehen Abend, wenn Schule und Arbeit
/// meist vorbei sind, und enden vor der Ruhezeit - spaete Uhrzeiten sind
/// auch deshalb heikel, weil Kinder mitspielen (ROADMAP: "Kinderfeedback
/// entscheidet vor Annahmen im Code").
public enum DailyReminderConfig {
    public static let firstReminder = ReminderTime(hour: 16, minute: 30)
    public static let secondReminder = ReminderTime(hour: 19, minute: 30)
    public static let quietStart = ReminderTime(hour: 20, minute: 30)
    public static let quietEnd = ReminderTime(hour: 8, minute: 0)
    /// Drei Tage: Wer die App so lange nicht oeffnet, hoert danach von
    /// selbst nichts mehr - keine Dauerbeschallung von Abwanderern. Erst der
    /// naechste App-Start plant wieder.
    public static let plannedDays = 3
    public static let maxPerDay = 2

    /// Gemeinsamer Vorsatz der Mitteilungs-Kennungen. Feste Kennungen
    /// (`DailyReminderPlanner.identifiers`) erlauben, beim Neuplanen alles
    /// Alte zu entfernen, ohne den Stand der Mitteilungszentrale abzufragen.
    public static let identifierPrefix = "isihunt.dailyReminder."
    /// Vorsatz vor dem Tagesschluessel fuer die Wahl des Textes. Ohne ihn
    /// fiele der Hash mit dem der Tagesregel zusammen, und jede Regel kaeme
    /// immer mit demselben Text.
    static let textVariantKeyPrefix = "reminder:"

    public static let standard = DailyReminderSchedule(
        slots: [firstReminder, secondReminder], quietStart: quietStart, quietEnd: quietEnd,
        plannedDays: plannedDays, maxPerDay: maxPerDay)
}
