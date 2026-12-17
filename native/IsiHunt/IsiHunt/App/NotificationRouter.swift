import IsiHuntCore
import UIKit
import UserNotifications

/// Der eine Delegate der Mitteilungszentrale - fuer Tageslauf-Erinnerung und
/// Duell-Einladung.
///
/// Warum ein eigener Verteiler: `UNUserNotificationCenter` kennt genau einen
/// Delegate. Hinge er weiter an `DailyReminderModel`, muesste die Erinnerung
/// die Duell-Einladung kennen. Hier wird nur nach Herkunft verteilt; was
/// eine Mitteilung bedeutet, entscheiden `DailyReminderModel` und
/// `DuelPushRules.route`.
final class NotificationRouter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationRouter()

    /// Muss vor dem Ende des App-Starts stehen (`IsiHuntApp.init`) - sonst
    /// geht das Antippen verloren, das die App erst gestartet hat.
    func install() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.setNotificationCategories([Self.duelInviteCategory])
    }

    /// "Annehmen" oeffnet die App (Kampf), "Ablehnen" laeuft im Hintergrund,
    /// verlangt aber ein entsperrtes Geraet: Sonst koennte jeder, der das
    /// Telefon in die Hand bekommt, Einladungen wegdruecken - und die
    /// Sitzung liegt im Schluesselbund, der gesperrt nicht immer lesbar ist.
    private static var duelInviteCategory: UNNotificationCategory {
        UNNotificationCategory(
            identifier: DuelPushConfig.categoryIdentifier,
            actions: [
                UNNotificationAction(identifier: DuelPushConfig.acceptActionIdentifier,
                                     title: DuelPushText.acceptAction, options: [.foreground]),
                UNNotificationAction(identifier: DuelPushConfig.declineActionIdentifier,
                                     title: DuelPushText.declineAction, options: [.authenticationRequired]),
            ],
            intentIdentifiers: [], options: [])
    }

    private static func isReminder(_ request: UNNotificationRequest) -> Bool {
        request.identifier.hasPrefix(DailyReminderConfig.identifierPrefix)
    }

    private static func isDuelInvite(_ request: UNNotificationRequest) -> Bool {
        request.content.categoryIdentifier == DuelPushConfig.categoryIdentifier
    }

    /// Kommt eine Erinnerung, waehrend die App vorn ist, spielt der Spieler
    /// gerade - dann wird sie nicht gezeigt. Eine Duell-Einladung schon: Sie
    /// gilt nur Sekunden, und wer nicht in der Lobby steht, erfaehrt sonst
    /// nichts von ihr.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        if Self.isReminder(notification.request) { return [] }
        if Self.isDuelInvite(notification.request) { return [.banner, .list, .sound] }
        return [.banner, .list]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let request = response.notification.request
        let tapped = response.actionIdentifier == UNNotificationDefaultActionIdentifier
        if Self.isReminder(request) {
            guard tapped else { return }
            await MainActor.run { DailyReminderModel.shared.openDaily() }
            return
        }
        let info = request.content.userInfo
        guard let route = DuelPushRules.route(
            actionIdentifier: response.actionIdentifier, isDefaultAction: tapped,
            kind: info[DuelPushConfig.payloadKindKey] as? String,
            invitationId: info[DuelPushConfig.payloadInvitationKey] as? String)
        else { return }
        // Erst zurueckkehren, wenn die Absage beim Server ist: iOS haelt die
        // App im Hintergrund nur bis dahin wach.
        await DuelPushModel.shared.receive(route)
    }
}

/// Nur fuer das Geraete-Token: SwiftUI hat keinen eigenen Weg zu
/// `didRegisterForRemoteNotificationsWithDeviceToken`.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let hex = DuelPushRules.deviceTokenHex(deviceToken)
        Task { @MainActor in DuelPushModel.shared.deviceTokenArrived(hex) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        // Simulator ohne Push, fehlende Capability: Duelle in der Lobby
        // gehen weiter, nur per Mitteilung ist man nicht erreichbar.
        print("[Push] keine Registrierung: \(error.localizedDescription)")
    }
}
