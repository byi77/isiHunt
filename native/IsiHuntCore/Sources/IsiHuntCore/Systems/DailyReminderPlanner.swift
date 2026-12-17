import Foundation

/// Eine geplante Tageslauf-Erinnerung, fertig fuer die Mitteilungszentrale.
public struct DailyReminder: Sendable, Equatable {
    /// Feste Kennung je (Tag ab heute, Termin) - siehe `DailyReminderPlanner.identifiers`.
    public let identifier: String
    public let fireDate: Date
    /// Tageslauf-Schluessel des Tages, fuer den erinnert wird.
    public let dayKey: String
    /// 0 = erste Einladung des Tages, ab 1 die letzte Erinnerung.
    public let slot: Int
    public let title: String
    public let body: String
}

/// Welche Tageslauf-Erinnerungen das Geraet gerade geplant haben soll
/// (DUELL_PUSH_PLAN.md 6.2). Rein: bekommt Uhrzeit, Kalender und
/// Spielstandwerte und liefert die vollstaendige Liste - die App ersetzt
/// damit alles bisher Geplante.
///
/// Die Regeln:
/// - aus -> nichts;
/// - hoechstens `maxPerDay` Termine je Kalendertag, keiner in der Ruhezeit;
/// - nichts fuer einen Tag, dessen Tageslauf schon gespielt ist
///   (`lastDailyKey`, derselbe Geraetekalender wie `ChallengeSystem.dailyKey`);
/// - nur `plannedDays` Kalendertage ab heute;
/// - **heute nichts mehr, sobald der erste Termin vorbei ist.** Geplant wird
///   nur, waehrend die App laeuft (Vordergrund, Hintergrundwechsel,
///   Tageslauf-Ende). Liegt `now` hinter dem ersten Termin, war der Spieler
///   also nach der ersten Einladung in der App - spielt er dann nicht, war
///   das seine Entscheidung, und die zweite wuerde nur nerven. Oeffnet er die
///   App gar nicht, bleibt die frueher geplante zweite stehen. So entsteht
///   "die zweite nur ohne Reaktion" ohne Server und ohne Zustellprotokoll.
public enum DailyReminderPlanner {
    public static func plan(
        enabled: Bool, now: Date, calendar: Calendar, lastDailyKey: String?,
        schedule: DailyReminderSchedule = DailyReminderConfig.standard,
        ruleName: (WorldModifier) -> String
    ) -> [DailyReminder] {
        guard enabled else { return [] }
        let slots = Array(schedule.slots.filter { !schedule.isQuiet($0) }.sorted().prefix(schedule.maxPerDay))
        guard !slots.isEmpty else { return [] }
        let today = calendar.startOfDay(for: now)

        var reminders: [DailyReminder] = []
        for offset in 0..<Swift.max(0, schedule.plannedDays) {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            let dayKey = ChallengeSystem.dailyKey(for: day, calendar: calendar)
            if dayKey == lastDailyKey { continue }
            let dates = slots.map { calendar.date(bySettingHour: $0.hour, minute: $0.minute, second: 0, of: day) }
            if offset == 0, let first = dates.first, let firstDate = first, firstDate <= now { continue }
            for (slot, date) in dates.enumerated() {
                guard let date, date > now else { continue }
                reminders.append(DailyReminder(
                    identifier: identifier(dayOffset: offset, slot: slot), fireDate: date, dayKey: dayKey, slot: slot,
                    title: DailyReminderText.title(slot: slot),
                    body: DailyReminderText.body(slot: slot, dayKey: dayKey, ruleName: ruleName)))
            }
        }
        return reminders
    }

    /// Kennung nach Abstand zu heute statt nach Datum: Die Menge bleibt fest
    /// und endlich, also kann die App beim Neuplanen jede davon entfernen,
    /// auch die eines Plans von gestern.
    public static func identifier(dayOffset: Int, slot: Int) -> String {
        "\(DailyReminderConfig.identifierPrefix)day\(dayOffset).slot\(slot)"
    }

    /// Alle Kennungen, die `plan` mit diesem Zeitplan je vergeben kann.
    public static func identifiers(schedule: DailyReminderSchedule = DailyReminderConfig.standard) -> [String] {
        (0..<Swift.max(0, schedule.plannedDays)).flatMap { offset in
            (0..<Swift.max(0, schedule.maxPerDay)).map { identifier(dayOffset: offset, slot: $0) }
        }
    }
}

/// Wortlaut der Erinnerungen (DUELL_PUSH_PLAN.md 6.3). Kurz, ohne
/// Coin-Versprechen: eine Einladung, keine Werbung (App Store 4.5.4).
public enum DailyReminderText {
    public static let firstTitle = "Tageslauf"
    public static let lastTitle = "Noch heute"

    public static func title(slot: Int) -> String {
        slot == 0 ? firstTitle : lastTitle
    }

    /// Erste Meldung: abwechselnd Tagesregel oder Tagesauftraege, je nach
    /// Tag fest. "Keine Besonderheit" ergibt keinen guten Satz - an solchen
    /// Tagen immer die Auftraege. Spaetere Meldungen: die letzte Chance.
    public static func body(slot: Int, dayKey: String, ruleName: (WorldModifier) -> String) -> String {
        guard slot == 0 else { return lastChance }
        let rule = ArenaRule.daily(dayKey: dayKey)
        let options = rule == .none ? [missionsInvite] : [ruleInvite(ruleName(rule)), missionsInvite]
        let hash = ArenaRule.fnv1a32(DailyReminderConfig.textVariantKeyPrefix + dayKey)
        return options[Int(hash % UInt32(options.count))]
    }

    public static func ruleInvite(_ ruleName: String) -> String {
        "Heute: \(ruleName) \u{2013} dein Tageslauf wartet."
    }

    public static var missionsInvite: String {
        "\(DailyMissions.perDay) neue Tagesauftr\u{00E4}ge \u{2013} schaffst du alle?"
    }

    public static var lastChance: String {
        let seconds = Int(GameConfig.runDurationMs / msPerSecond)
        return "Dein Tageslauf l\u{00E4}uft nur noch heute. Eine Runde, \(seconds) Sekunden."
    }

    static let msPerSecond: Double = 1_000
}
