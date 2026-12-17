import Foundation
import IsiHuntCore
import UserNotifications

/// Lokale Tageslauf-Erinnerung (DUELL_PUSH_PLAN.md Abschnitt 6) - die duenne
/// Schicht um `UNUserNotificationCenter`. Was wann kommt, entscheidet allein
/// `DailyReminderPlanner` in `IsiHuntCore`; hier wird der Plan nur
/// uebergeben, die Erlaubnis erfragt und das Antippen ausgewertet.
///
/// Kein Server, keine Push-Capability: lokale Mitteilungen brauchen nur die
/// Erlaubnis des Nutzers.
@MainActor
final class DailyReminderModel: NSObject, ObservableObject {
    /// Eine Instanz fuer die ganze App: Der Delegate der Mitteilungszentrale
    /// muss stehen, bevor die App fertig gestartet ist - sonst geht das
    /// Antippen verloren, das die App erst gestartet hat. `AppModel` entsteht
    /// dafuer zu spaet (`IsiHuntApp.init`).
    static let shared = DailyReminderModel()

    /// Hinweis unter dem Schalter, wenn iOS die Mitteilungen verweigert.
    @Published private(set) var permissionHint: String?
    /// Erster Termin des aktuellen Plans - fuer die Zeile in den Optionen.
    @Published private(set) var nextReminder: Date?
    /// Erlaubnisanfrage laeuft; der Schalter wartet so lange.
    @Published private(set) var requesting = false

    /// Antippen einer Erinnerung: zum Tageslauf. Kommt das Antippen vor
    /// dieser Verbindung an (Kaltstart), wird es nachgereicht.
    var onOpenDaily: (() -> Void)? {
        didSet {
            guard openDailyPending, let onOpenDaily else { return }
            openDailyPending = false
            onOpenDaily()
        }
    }

    private var openDailyPending = false
    private let center = UNUserNotificationCenter.current()

    func installDelegate() {
        center.delegate = self
    }

    // MARK: Planen

    /// Ersetzt alles Geplante durch den Plan fuer diesen Spielstand.
    ///
    /// Aufgerufen beim Wechsel in den Vordergrund und in den Hintergrund,
    /// nach dem Tageslauf und am Schalter. Der Zeitpunkt des Aufrufs ist
    /// selbst ein Eingang des Planers: Wer nach dem ersten Termin in der App
    /// war, bekommt heute keine zweite mehr (`DailyReminderPlanner`).
    func reschedule(save: SaveData, now: Date = Date()) {
        let calendar = Calendar.current
        let plan = DailyReminderPlanner.plan(
            enabled: save.dailyReminderEnabled, now: now, calendar: calendar,
            lastDailyKey: save.lastDailyKey, ruleName: RuleText.name)
        nextReminder = plan.first?.fireDate

        // Nur entfernen, was der neue Plan nicht wieder vergibt: Gleiche
        // Kennungen ersetzt `add` ohnehin. So kann ein spaet ausgefuehrtes
        // Entfernen den neuen Plan nicht treffen.
        let planned = Set(plan.map(\.identifier))
        let stale = DailyReminderPlanner.identifiers().filter { !planned.contains($0) }
        center.removePendingNotificationRequests(withIdentifiers: stale)
        // Wer die App offen hat, braucht die Einladung in der Mitteilungs-
        // zentrale nicht mehr.
        center.removeDeliveredNotifications(withIdentifiers: DailyReminderPlanner.identifiers())

        for reminder in plan {
            let content = UNMutableNotificationContent()
            content.title = reminder.title
            content.body = reminder.body
            content.threadIdentifier = DailyReminderConfig.identifierPrefix
            // Nie `timeSensitive` (HIG); ohne Ton, damit eine Einladung nicht
            // lauter auftritt als noetig.
            content.interruptionLevel = .active
            let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.fireDate)
            let request = UNNotificationRequest(
                identifier: reminder.identifier, content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
            center.add(request) { error in
                if let error { print("[Erinnerung] \(reminder.identifier) nicht geplant: \(error.localizedDescription)") }
            }
        }
        #if DEBUG
        for reminder in plan {
            print("[Erinnerung] geplant \(reminder.identifier) \(reminder.fireDate) \"\(reminder.title)\" \(reminder.body)")
        }
        if plan.isEmpty { print("[Erinnerung] nichts geplant") }
        #endif
    }

    // MARK: Schalter

    /// Schalter in den Optionen. Einschalten fragt erst jetzt nach der
    /// Erlaubnis - im Zusammenhang, nicht beim ersten Start. Verweigert iOS
    /// sie, bleibt die Einstellung aus und ein Hinweis erklaert, wo man sie
    /// erlaubt.
    func setEnabled(_ enabled: Bool, model: AppModel) async {
        guard !requesting else { return }
        if enabled {
            requesting = true
            let allowed = await authorize()
            requesting = false
            guard allowed else {
                permissionHint = DailyReminderCopy.deniedHint
                return
            }
        }
        permissionHint = nil
        model.change { save in
            save.dailyReminderEnabled = enabled
            return true
        }
        reschedule(save: SaveSystem.shared.load())
    }

    private func authorize() async -> Bool {
        if let demo = DebugReminderDemo.answer { return demo }
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            // Nur Banner: Die Erinnerung kommt ohne Ton und ohne Zahl am Symbol.
            return (try? await center.requestAuthorization(options: [.alert])) ?? false
        case .denied:
            return false
        @unknown default:
            return false
        }
    }

    // MARK: Antippen

    fileprivate func openDaily() {
        if let onOpenDaily {
            onOpenDaily()
        } else {
            openDailyPending = true
        }
    }
}

extension DailyReminderModel: UNUserNotificationCenterDelegate {
    /// Kommt eine Erinnerung, waehrend die App vorn ist, spielt der Spieler
    /// gerade - dann wird sie nicht gezeigt.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let isReminder = notification.request.identifier.hasPrefix(DailyReminderConfig.identifierPrefix)
        completionHandler(isReminder ? [] : [.banner, .list])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let isReminder = response.notification.request.identifier.hasPrefix(DailyReminderConfig.identifierPrefix)
        let tapped = response.actionIdentifier == UNNotificationDefaultActionIdentifier
        completionHandler()
        guard isReminder, tapped else { return }
        Task { @MainActor in DailyReminderModel.shared.openDaily() }
    }
}

/// Texte des Schalters in den Optionen.
enum DailyReminderCopy {
    static let title = "Tageslauf-Erinnerung"
    static var detail: String {
        "H\u{00F6}chstens \(DailyReminderConfig.maxPerDay)-mal am Tag, nur solange dein Tageslauf offen ist."
    }
    static let deniedHint = "Mitteilungen sind f\u{00FC}r isiHunt aus. In den iOS-Einstellungen erlauben."
    static let openSettings = "iOS-Einstellungen \u{00F6}ffnen"

    static func next(_ date: Date) -> String {
        "N\u{00E4}chste: \(date.formatted(.dateTime.weekday(.abbreviated).hour().minute().locale(Locale(identifier: "de_DE"))))"
    }
}

/// Feste Antwort auf die Erlaubnisanfrage - nur fuer die UI-Tests.
///
/// Wofuer: Der Systemdialog "Mitteilungen erlauben?" gehoert nicht zur App;
/// ein UI-Test muesste ihn ueber Springboard wegtippen, und nach der ersten
/// Antwort fragt iOS nie wieder - der Test liefe beim zweiten Mal anders.
/// Mit `ISIHUNT_REMINDER_DEMO=granted` bzw. `denied` antwortet die App
/// selbst und fragt iOS nicht. Geplant wird trotzdem wirklich.
///
/// Der Release-Build kennt den Schalter nicht (CLAUDE.md "Debug-Tasten").
enum DebugReminderDemo {
    #if DEBUG
    static let answer: Bool? = {
        switch ProcessInfo.processInfo.environment["ISIHUNT_REMINDER_DEMO"] {
        case "granted": true
        case "denied": false
        default: nil
        }
    }()
    #else
    static let answer: Bool? = nil
    #endif
}
