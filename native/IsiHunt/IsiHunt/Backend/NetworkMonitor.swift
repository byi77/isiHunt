import Foundation
import Network

/// Meldet, ob das Geraet ein Netz hat - das Gegenstueck zu `navigator.onLine`.
///
/// Nur eine Vorpruefung: Anmelden, Registrieren und Abmelden werden ohne Netz
/// gar nicht erst versucht (wie `AccountScene.ensureAccountOnline`), und der
/// Start wartet offline kuerzer auf eine Sitzungserneuerung. Ob der Server
/// wirklich erreichbar ist, entscheidet erst der Aufruf selbst.
@MainActor
final class NetworkMonitor: ObservableObject {
    /// Bis zur ersten Meldung wird Netz angenommen: Ein falsches "offline"
    /// sperrte die Anmeldung, ein falsches "online" kostet nur einen
    /// vergeblichen Versuch mit klarer Fehlermeldung.
    @Published private(set) var online = true
    /// Rueckruf, sobald das Netz zurueckkehrt - der Abgleich holt dann nach.
    var onReconnect: (() -> Void)?

    private let monitor = NWPathMonitor()

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let reachable = path.status == .satisfied
            Task { @MainActor in
                guard let self, self.online != reachable else { return }
                self.online = reachable
                if reachable { self.onReconnect?() }
            }
        }
        monitor.start(queue: DispatchQueue(label: "isihunt.network"))
    }

    deinit {
        monitor.cancel()
    }
}
