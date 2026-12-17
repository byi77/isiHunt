import Foundation
import Testing
@testable import IsiHuntCore

/// Tageslauf-Erinnerung (DUELL_PUSH_PLAN.md 6.2): welche Termine fuer welche
/// Tage, Ruhezeit, gespielt ja/nein, Drei-Tage-Fenster, Texte.
@Suite("Tageslauf-Erinnerung planen")
struct DailyReminderPlannerTests {
    private static let berlin: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        Self.berlin.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func plan(now: Date, played: String? = nil, enabled: Bool = true,
                      schedule: DailyReminderSchedule = DailyReminderConfig.standard) -> [DailyReminder] {
        DailyReminderPlanner.plan(enabled: enabled, now: now, calendar: Self.berlin, lastDailyKey: played,
                                  schedule: schedule, ruleName: { "Regel-\($0.rawValue)" })
    }

    /// "JJJJ-MM-TT HH:MM" in Berliner Ortszeit - lesbar im Fehlerfall.
    private func local(_ reminder: DailyReminder) -> String {
        let parts = Self.berlin.dateComponents([.hour, .minute], from: reminder.fireDate)
        return "\(reminder.dayKey) \(String(format: "%02d:%02d", parts.hour!, parts.minute!))"
    }

    @Test("Vormittags geplant: zwei Termine je Tag, 16:30 und 19:30, drei Tage")
    func twoPerDay() {
        let reminders = plan(now: date(2026, 12, 17, 10))
        #expect(reminders.map(local) == [
            "2026-12-17 16:30", "2026-12-17 19:30",
            "2026-12-18 16:30", "2026-12-18 19:30",
            "2026-12-19 16:30", "2026-12-19 19:30",
        ])
        #expect(reminders.map(\.slot) == [0, 1, 0, 1, 0, 1])
        #expect(Dictionary(grouping: reminders, by: \.dayKey).values.allSatisfy { $0.count <= DailyReminderConfig.maxPerDay })
    }

    @Test("Ausgeschaltet: nichts")
    func disabled() {
        #expect(plan(now: date(2026, 12, 17, 10), enabled: false).isEmpty)
    }

    @Test("Heute gespielt: heute keine, die Folgetage bleiben")
    func playedToday() {
        let reminders = plan(now: date(2026, 12, 17, 10), played: "2026-12-17")
        #expect(!reminders.contains { $0.dayKey == "2026-12-17" })
        #expect(reminders.map(local) == [
            "2026-12-18 16:30", "2026-12-18 19:30", "2026-12-19 16:30", "2026-12-19 19:30",
        ])
    }

    @Test("Ein alter Tageslauf zaehlt nicht fuer heute")
    func playedYesterday() {
        #expect(plan(now: date(2026, 12, 17, 10), played: "2026-12-16").count == 6)
    }

    @Test("App nach dem ersten Termin geoeffnet: heute auch die zweite nicht mehr")
    func openedAfterFirst() {
        for now in [date(2026, 12, 17, 16, 30), date(2026, 12, 17, 16, 45), date(2026, 12, 17, 19, 0)] {
            let reminders = plan(now: now)
            #expect(!reminders.contains { $0.dayKey == "2026-12-17" }, "geplant um \(now)")
            #expect(reminders.first.map(local) == "2026-12-18 16:30")
            #expect(reminders.count == 4)
        }
    }

    @Test("Kurz vor dem ersten Termin geplant: beide bleiben")
    func justBeforeFirst() {
        let reminders = plan(now: date(2026, 12, 17, 16, 29))
        #expect(reminders.prefix(2).map(local) == ["2026-12-17 16:30", "2026-12-17 19:30"])
    }

    @Test("Nach 19:30 geplant: heute nichts")
    func afterSecond() {
        let reminders = plan(now: date(2026, 12, 17, 21))
        #expect(!reminders.contains { $0.dayKey == "2026-12-17" })
        #expect(reminders.count == 4)
    }

    @Test("Drei-Tage-Fenster: nichts ab dem vierten Kalendertag")
    func threeDayWindow() {
        let now = date(2026, 12, 17, 6)
        let reminders = plan(now: now)
        let fourthDay = Self.berlin.date(byAdding: .day, value: DailyReminderConfig.plannedDays,
                                          to: Self.berlin.startOfDay(for: now))!
        #expect(reminders.allSatisfy { $0.fireDate < fourthDay })
        #expect(Set(reminders.map(\.dayKey)) == ["2026-12-17", "2026-12-18", "2026-12-19"])
        // Abends geplant bleibt es beim Kalenderfenster - heute faellt weg,
        // es kommt kein vierter Tag hinzu.
        #expect(Set(plan(now: date(2026, 12, 17, 22)).map(\.dayKey)) == ["2026-12-18", "2026-12-19"])
    }

    @Test("Ruhezeit 20:30 bis 08:00, auch ueber Mitternacht")
    func quietHours() {
        let schedule = DailyReminderConfig.standard
        #expect(!schedule.isQuiet(ReminderTime(hour: 20, minute: 29)))
        #expect(schedule.isQuiet(ReminderTime(hour: 20, minute: 30)))
        #expect(schedule.isQuiet(ReminderTime(hour: 0, minute: 0)))
        #expect(schedule.isQuiet(ReminderTime(hour: 7, minute: 59)))
        #expect(!schedule.isQuiet(ReminderTime(hour: 8, minute: 0)))
        #expect(schedule.slots.allSatisfy { !schedule.isQuiet($0) })

        // Termine in der Ruhezeit fallen weg, auch wenn die Config sie nennt.
        var noisy = schedule
        noisy.slots = [ReminderTime(hour: 7, minute: 30), ReminderTime(hour: 21, minute: 0),
                       ReminderTime(hour: 16, minute: 30)]
        let reminders = plan(now: date(2026, 12, 17, 6), schedule: noisy)
        #expect(reminders.map(local) == ["2026-12-17 16:30", "2026-12-18 16:30", "2026-12-19 16:30"])
        #expect(reminders.allSatisfy { reminder in
            let parts = Self.berlin.dateComponents([.hour, .minute], from: reminder.fireDate)
            return !schedule.isQuiet(ReminderTime(hour: parts.hour!, minute: parts.minute!))
        })
    }

    @Test("Hoechstens zwei je Tag, auch wenn die Config mehr Termine nennt")
    func capPerDay() {
        var busy = DailyReminderConfig.standard
        busy.slots = [ReminderTime(hour: 9, minute: 0), ReminderTime(hour: 12, minute: 0),
                      ReminderTime(hour: 16, minute: 30)]
        let reminders = plan(now: date(2026, 12, 17, 6), schedule: busy)
        #expect(reminders.count == DailyReminderConfig.maxPerDay * DailyReminderConfig.plannedDays)
        #expect(reminders.prefix(2).map(local) == ["2026-12-17 09:00", "2026-12-17 12:00"])
    }

    @Test("Monats- und Jahreswechsel")
    func monthChange() {
        #expect(Set(plan(now: date(2027, 1, 30, 12)).map(\.dayKey)) == ["2027-01-30", "2027-01-31", "2027-02-01"])
        #expect(Set(plan(now: date(2026, 12, 31, 12)).map(\.dayKey)) == ["2026-12-31", "2027-01-01", "2027-01-02"])
        #expect(Set(plan(now: date(2028, 2, 28, 12)).map(\.dayKey)) == ["2028-02-28", "2028-02-29", "2028-03-01"])
    }

    @Test("Sommerzeitwechsel Europe/Berlin 2027-03-28: Ortszeit bleibt 16:30")
    func daylightSaving() {
        let reminders = plan(now: date(2027, 3, 27, 12))
        #expect(reminders.map(local) == [
            "2027-03-27 16:30", "2027-03-27 19:30",
            "2027-03-28 16:30", "2027-03-28 19:30",
            "2027-03-29 16:30", "2027-03-29 19:30",
        ])
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let utcHours = reminders.filter { $0.slot == 0 }.map { utc.component(.hour, from: $0.fireDate) }
        // Vor dem Wechsel UTC+1, danach UTC+2.
        #expect(utcHours == [15, 14, 14])
        // Zwischen den ersten Terminen von Samstag und Sonntag liegen 23 Stunden.
        #expect(reminders[2].fireDate.timeIntervalSince(reminders[0].fireDate) == 23 * 3_600)
    }

    @Test("Feste Kennungen: eindeutig und aus der bekannten Menge")
    func identifiers() {
        let all = DailyReminderPlanner.identifiers()
        #expect(all.count == DailyReminderConfig.plannedDays * DailyReminderConfig.maxPerDay)
        #expect(Set(all).count == all.count)
        #expect(all.allSatisfy { $0.hasPrefix(DailyReminderConfig.identifierPrefix) })
        let planned = plan(now: date(2026, 12, 17, 10)).map(\.identifier)
        #expect(Set(planned).count == planned.count)
        #expect(Set(planned).isSubset(of: Set(all)))
        // Gleicher Abstand zu heute -> gleiche Kennung an jedem Tag, so
        // ersetzt ein neuer Plan den alten.
        #expect(plan(now: date(2026, 12, 18, 10)).map(\.identifier) == planned)
    }

    @Test("Texte: Tagesregel oder Auftraege zuerst, dann die letzte Chance")
    func texts() {
        var sawRule = false
        var sawMissions = false
        var start = date(2027, 1, 1, 6)
        for _ in 0..<40 {
            for reminder in plan(now: start) where Self.berlin.isDate(reminder.fireDate, inSameDayAs: start) {
                let rule = ArenaRule.daily(dayKey: reminder.dayKey)
                if reminder.slot == 0 {
                    #expect(reminder.title == "Tageslauf")
                    if reminder.body == DailyReminderText.ruleInvite("Regel-\(rule.rawValue)") {
                        sawRule = true
                        #expect(rule != .none, "Keine Besonderheit ergibt keinen Satz")
                    } else {
                        #expect(reminder.body == DailyReminderText.missionsInvite)
                        sawMissions = true
                    }
                } else {
                    #expect(reminder.title == "Noch heute")
                    #expect(reminder.body == "Dein Tageslauf l\u{00E4}uft nur noch heute. Eine Runde, 90 Sekunden.")
                }
            }
            start = Self.berlin.date(byAdding: .day, value: 1, to: start)!
        }
        #expect(sawRule && sawMissions, "beide Texte kommen vor")
        #expect(DailyReminderText.ruleInvite("Tr\u{00E4}gheit") == "Heute: Tr\u{00E4}gheit \u{2013} dein Tageslauf wartet.")
        #expect(DailyReminderText.missionsInvite == "3 neue Tagesauftr\u{00E4}ge \u{2013} schaffst du alle?")
    }

    @Test("Tag ohne Besonderheit: immer der Auftragstext")
    func noneRuleUsesMissions() {
        var day = date(2027, 1, 1, 12)
        var checked = 0
        for _ in 0..<60 {
            let key = ChallengeSystem.dailyKey(for: day, calendar: Self.berlin)
            if ArenaRule.daily(dayKey: key) == .none {
                #expect(DailyReminderText.body(slot: 0, dayKey: key, ruleName: { _ in "X" })
                    == DailyReminderText.missionsInvite)
                checked += 1
            }
            day = Self.berlin.date(byAdding: .day, value: 1, to: day)!
        }
        #expect(checked > 0, "kein Tag ohne Besonderheit im Zeitraum")
    }
}

/// Die Einstellung steht im Spielstand und ueberlebt Abgleich und Abmelden.
@Suite("Tageslauf-Erinnerung im Spielstand")
struct DailyReminderSaveTests {
    @Test("Standard aus; alte Staende ohne Feld bekommen aus, ohne Migration")
    func defaultOff() {
        #expect(SaveData().dailyReminderEnabled == false)
        let old: RawJSON = ["version": .number(Double(GameConfig.saveVersion)), "level": 5]
        let reconciled = SaveData.reconcile(old)
        #expect(reconciled.dailyReminderEnabled == false)
        #expect(reconciled.level == 5)
        #expect(SaveData.reconcile(["dailyReminderEnabled": true]).dailyReminderEnabled == true)
        #expect(SaveData.reconcile(["dailyReminderEnabled": "ja"]).dailyReminderEnabled == false)
    }

    @Test("Kodieren und Dekodieren behalten den Schalter")
    func roundTrip() throws {
        var save = SaveData()
        save.dailyReminderEnabled = true
        let decoded = try JSONDecoder().decode(SaveData.self, from: JSONEncoder().encode(save))
        #expect(decoded.dailyReminderEnabled == true)
    }

    @Test("Cloud-Abgleich und Abmelden lassen die Geraeteeinstellung stehen")
    func survivesSync() {
        let (system, _) = makeTestSaveSystem()
        system.update { $0.dailyReminderEnabled = true }
        #expect(system.adoptProfileProgress(["level": 8]).dailyReminderEnabled == true)
        #expect(system.adoptRemote(["level": 9], cloudId: "cloud-1").dailyReminderEnabled == true)
        #expect(system.clearLocalProfile().dailyReminderEnabled == true)
        #expect(system.load().dailyReminderEnabled == true)
    }
}
