import Foundation
import IsiHuntCore
import UIKit
import UserNotifications

/// Duell-Liste und Push-Einladung auf diesem Geraet: die einmalige Karte,
/// der Schalter in den Optionen, das Geraete-Token und die Antworten auf
/// eine Mitteilung.
///
/// Die Regeln (Frist, Limits, Nachtruhe, wer gezogen wird) stehen auf dem
/// Server und in `DuelPushRules`; hier bleibt, was iOS braucht: Erlaubnis,
/// Registrierung, Weiterleitung.
@MainActor
final class DuelPushModel: ObservableObject {
    /// Eine Instanz fuer die ganze App: `AppDelegate` und `NotificationRouter`
    /// melden sich, bevor `AppModel` steht.
    static let shared = DuelPushModel()

    /// Stand der Duell-Liste fuer dieses Konto; `nil`, solange unbekannt.
    @Published private(set) var membership: DuelListMembership?
    /// Die einmalige Frage nach der Namenswahl bzw. nach dem Update.
    @Published private(set) var showOptInCard = false
    /// Hinweis unter dem Schalter (Mitteilungen aus, Server nicht erreichbar).
    @Published private(set) var hint: String?
    /// Eine Anfrage laeuft; Karte und Schalter warten so lange.
    @Published private(set) var busy = false
    /// "Annehmen" bzw. Antippen: Diese Einladung soll das Menue oder die
    /// Duellseite oeffnen, sobald eine von beiden steht.
    @Published var pendingAccept: String?

    /// Zugang zu den RPCs - dieselbe Verbindung wie das Online-Duell
    /// (`OnlineDuelModel.pushService`), damit Demo-Server und echte Sitzung
    /// nur einmal existieren.
    var serviceProvider: (() -> DuelPushService?)?
    /// "Ablehnen" aus der Mitteilung.
    var onDecline: ((String) async -> Void)?

    private let center = UNUserNotificationCenter.current()
    /// Apple: Das Token nicht zwischenspeichern, es kann wechseln - also nur
    /// im Arbeitsspeicher und bei jedem Start neu.
    private var deviceToken: String?
    /// Fuer welches Konto die Liste zuletzt gelesen wurde.
    private var refreshedAccount: String?
    private var registeredToken: String?

    private var service: DuelPushService? { serviceProvider?() }

    // MARK: Start

    /// Beim Erscheinen des Menues: einmal je Konto die Liste lesen. Fragt
    /// iOS nie nach der Erlaubnis - das geschieht nur auf "Ja" bzw. am
    /// Schalter, im Zusammenhang.
    func refresh(accountId: String?) async {
        guard let accountId, refreshedAccount != accountId, !busy, let service else { return }
        guard case .success(let current) = await service.membership() else { return }
        refreshedAccount = accountId
        membership = current
        showOptInCard = !current.answered
        if current.optedIn { await registerIfAllowed() }
    }

    // MARK: Karte und Schalter

    /// Antwort auf die Karte. Erst nach "Ja" fragt iOS nach der Erlaubnis.
    func answerPrompt(_ yes: Bool) async {
        await setListed(yes)
        // Auch bei einem Funkloch verschwindet die Karte: Sie soll nicht bei
        // jedem Menue wiederkommen. Der Server kennt dann keine Antwort, und
        // die Karte erscheint beim naechsten Start erneut.
        showOptInCard = false
    }

    /// Schalter in den Optionen: in die Duell-Liste bzw. heraus.
    func setListed(_ listed: Bool) async {
        guard !busy, let service else {
            hint = DuelPushText.unavailableHint
            return
        }
        busy = true
        defer { busy = false }
        switch await service.setMembership(listed) {
        case .failure:
            hint = DuelPushText.unavailableHint
            return
        case .success(let next):
            membership = next
            hint = nil
        }
        if listed {
            guard await authorize() else {
                hint = DuelPushText.deniedHint
                return
            }
            UIApplication.shared.registerForRemoteNotifications()
            if let deviceToken { await register(deviceToken) }
        } else if let token = registeredToken {
            // Wer nicht mehr eingeladen werden will, dessen Token braucht der
            // Server nicht mehr.
            registeredToken = nil
            _ = await service.unregisterDevice(token: token)
        }
    }

    private func authorize() async -> Bool {
        if let demo = DebugReminderDemo.answer { return demo }
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            // Mit Ton: Die Einladung gilt nur Sekunden.
            return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        case .denied:
            return false
        @unknown default:
            return false
        }
    }

    /// Ohne Frage an den Nutzer: nur, was schon erlaubt ist.
    private func registerIfAllowed() async {
        let status: UNAuthorizationStatus
        if let demo = DebugReminderDemo.answer {
            status = demo ? .authorized : .denied
        } else {
            status = await center.notificationSettings().authorizationStatus
        }
        switch status {
        case .authorized, .provisional, .ephemeral:
            hint = nil
            UIApplication.shared.registerForRemoteNotifications()
        case .denied:
            hint = DuelPushText.deniedHint
        default:
            // Noch nie gefragt (etwa "Ja" auf einem anderen Geraet): hier
            // nicht ungefragt fragen. Der Schalter fragt beim naechsten
            // Einschalten.
            hint = nil
        }
    }

    // MARK: Geraete-Token

    func deviceTokenArrived(_ token: String) {
        deviceToken = token
        guard membership?.optedIn == true else { return }
        Task { await register(token) }
    }

    private func register(_ token: String) async {
        guard let service, registeredToken != token else { return }
        let result = await service.registerDevice(
            token: token, environment: Self.environment, appVersion: AppVersion.label,
            timeZone: TimeZone.current.identifier)
        if case .success = result { registeredToken = token }
    }

    /// Entwickler-Builds bekommen ihr Token vom Sandbox-Server, TestFlight
    /// und App Store vom Produktionsserver (`aps-environment`). Der Server
    /// waehlt danach den APNs-Host je Token.
    private static var environment: String {
        #if DEBUG
        DuelPushConfig.sandboxEnvironment
        #else
        DuelPushConfig.productionEnvironment
        #endif
    }

    // MARK: Abmelden

    /// Vor dem Abmelden des Kontos: Das Token soll nicht beim alten Konto
    /// bleiben, sonst kaemen dessen Einladungen auf ein Geraet, auf dem
    /// jemand anderes spielt. Hoechstens `signOutUnregisterBudgetMs` lang.
    func signOut() async {
        let token = registeredToken ?? deviceToken
        if let token, let service {
            _ = try? await withDeadline(ms: DuelPushConfig.signOutUnregisterBudgetMs) {
                await service.unregisterDevice(token: token)
            }
        }
        clearAccount()
    }

    /// Nach Abmelden oder Loeschen: Das naechste Konto liest neu.
    func clearAccount() {
        membership = nil
        showOptInCard = false
        hint = nil
        refreshedAccount = nil
        registeredToken = nil
        pendingAccept = nil
    }

    // MARK: Mitteilung

    func receive(_ route: DuelPushRoute) async {
        switch route {
        case .accept(let invitationId):
            pendingAccept = invitationId
        case .decline(let invitationId):
            await onDecline?(invitationId)
        }
    }

    /// Menue oder Duellseite holen die Einladung genau einmal ab.
    func takePendingAccept() -> String? {
        defer { pendingAccept = nil }
        return pendingAccept
    }
}
