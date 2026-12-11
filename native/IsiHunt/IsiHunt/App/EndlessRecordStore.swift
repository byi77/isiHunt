import Foundation
import IsiHuntCore

/// Bestes Endergebnis einer Endlos-Serie auf diesem Geraet.
///
/// Warum nicht im Spielstand: Das Web fuehrt diesen Rekord nur serverseitig
/// (Endlos-Bestenliste, `submit_endless_round`); `SaveData` hat kein Feld
/// dafuer. Ein neues Feld dort gehoerte erst in Web, Cloud und
/// `SAVE_VERSION` - bis Phase 4 haelt die App den Rekord deshalb getrennt.
/// Geschrieben wird nur am Ende einer Sitzung und nur bei einem neuen
/// Bestwert, nie im Frame-Takt.
@MainActor
final class EndlessRecordStore: ObservableObject {
    struct Record: Codable, Equatable {
        let round: Int
        let totalScore: Int
    }

    private static let key = "isiHunt.native.endlessRecord"
    private let defaults: UserDefaults
    @Published private(set) var best: Record?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        best = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Record.self, from: $0) }
    }

    /// Nach Abmelden oder Kontoloeschung: Der Rekord gehoert zum Profil, das
    /// gerade vom Geraet entfernt wurde.
    func clear() {
        defaults.removeObject(forKey: Self.key)
        best = nil
    }

    /// Wie die Web-Bestenliste: gewertet wird der Gesamtstand der Serie.
    /// `round` ist die zuletzt gespielte Runde.
    func offer(_ state: EndlessState) {
        guard state.totalScore > (best?.totalScore ?? 0) else { return }
        let record = Record(round: state.round, totalScore: state.totalScore)
        guard let data = try? JSONEncoder().encode(record) else { return }
        defaults.set(data, forKey: Self.key)
        best = record
    }
}
