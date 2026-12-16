import Foundation
import IsiHuntCore
import SwiftUI

/// Zeile unter einem Werkzeug: laufend, gelungen oder gescheitert - die
/// drei Farben, die das Web dort setzt (`inkDim`, `success`, `danger`).
struct AdminStatus: Equatable {
    enum Tone: Equatable {
        case working, success, warning
    }

    let text: String
    let tone: Tone
}

/// Zustand des Wartungsbereichs fuer die Oberflaeche (Entscheidung E4: die
/// Admin-Werkzeuge des Webs in der App).
///
/// Die Regeln und Aufrufe stehen in `AdminService` (Core, getestet). Hier
/// bleibt, was die Seite braucht: ob der Server das Konto als Admin kennt,
/// die geladene Statistik und die Statuszeilen der Werkzeuge.
///
/// ## Warum die Statistik zugleich die Zugangspruefung ist
///
/// Die App kann `profiles.is_admin` nicht lesen (Phase 2.27). Ohne neue
/// Serverfunktion erfaehrt sie es nur aus einer Admin-Funktion selbst:
/// `get_admin_dashboard` wirft fuer alle anderen "Wartungsrechte
/// erforderlich". Erst wenn sie antwortet, erscheinen die Werkzeuge - fuer
/// ein normales Konto bleibt es bei "kein Zugriff". Schuetzen tut der Server;
/// die Seite zeigt nur nichts an, was ohnehin abgelehnt wuerde.
@MainActor
final class AdminModel: ObservableObject {
    enum Access: Equatable {
        case checking
        case granted
        /// Der Server kennt das Konto nicht als Admin.
        case denied
        /// Die Pruefung kam nicht durch (Funkloch, Zeitueberschreitung) - offen,
        /// ob das Konto Admin ist.
        case failed(String)
    }

    @Published private(set) var access = Access.checking
    @Published private(set) var dashboard: AdminDashboard?
    @Published private(set) var statsStatus: AdminStatus?
    @Published private(set) var busy = false

    @Published private(set) var userStatus: AdminStatus?
    /// Erster Tipp auf "User resetten" bewaffnet, der zweite fuehrt aus - wie
    /// im Web. Ein versehentlicher Tipp loescht damit nichts.
    @Published private(set) var resetArmed = false

    @Published var selectedPresetId = AdminConfig.presets.first?.id ?? ""
    @Published private(set) var codes: [String] = []
    @Published private(set) var codesStatus: AdminStatus?

    private var service: AdminService?

    var selectedPreset: AdminRewardPreset? {
        AdminConfig.presets.first { $0.id == selectedPresetId }
    }

    /// Einmal je Seitenaufruf; `nil` heisst: kein Server eingerichtet.
    func attach(_ service: AdminService?) {
        guard self.service == nil else { return }
        guard let service else {
            access = .failed(AccountText.notConfigured)
            return
        }
        self.service = service
        Task { await loadDashboard() }
    }

    // MARK: Statistik

    func loadDashboard() async {
        guard let service, !busy else { return }
        busy = true
        if access != .granted { access = .checking }
        statsStatus = AdminStatus(text: AdminText.statsLoading, tone: .working)
        let result = await service.dashboard()
        busy = false
        switch result {
        case .success(let value):
            access = .granted
            dashboard = value
            statsStatus = value == nil ? AdminStatus(text: AdminText.statsIncomplete, tone: .warning) : nil
        case .failure(let failure):
            apply(failure)
            statsStatus = AdminStatus(text: failure.message, tone: .warning)
        }
    }

    // MARK: Profil-Werkzeuge

    func boost(alias: String) async {
        guard let service, !busy else { return }
        resetArmed = false
        guard AdminRules.normalizeAlias(alias) != nil else {
            userStatus = AdminStatus(text: AdminText.aliasMissing, tone: .warning)
            return
        }
        busy = true
        userStatus = AdminStatus(text: AdminText.boosting, tone: .working)
        let result = await service.boost(alias: alias)
        busy = false
        switch result {
        case .success(let safeAlias): userStatus = AdminStatus(text: AdminText.boosted(safeAlias), tone: .success)
        case .failure(let failure): show(failure, in: \.userStatus)
        }
    }

    func reset(alias: String) async {
        guard let service, !busy else { return }
        guard AdminRules.normalizeAlias(alias) != nil else {
            userStatus = AdminStatus(text: AdminText.aliasMissing, tone: .warning)
            return
        }
        guard resetArmed else {
            resetArmed = true
            userStatus = AdminStatus(text: AdminText.resetConfirm, tone: .warning)
            return
        }
        busy = true
        resetArmed = false
        userStatus = AdminStatus(text: AdminText.resetting, tone: .working)
        let result = await service.reset(alias: alias)
        busy = false
        switch result {
        case .success(let safeAlias): userStatus = AdminStatus(text: AdminText.resetDone(safeAlias), tone: .success)
        case .failure(let failure): show(failure, in: \.userStatus)
        }
    }

    /// Ein anderer Alias braucht eine neue Bestaetigung.
    func aliasChanged() {
        guard resetArmed else { return }
        resetArmed = false
        userStatus = nil
    }

    // MARK: Belohnungscodes

    func generate(countText: String) async {
        guard let service, !busy, let preset = selectedPreset else { return }
        guard let count = AdminRules.codeCount(countText) else {
            codesStatus = AdminStatus(text: AdminText.countInvalid, tone: .warning)
            return
        }
        busy = true
        codes = []
        codesStatus = AdminStatus(text: AdminText.generating, tone: .working)
        let result = await service.createRewardCodes(preset: preset, count: count)
        busy = false
        switch result {
        case .success(let generated):
            codes = generated
            codesStatus = AdminStatus(text: AdminText.generated(generated.count), tone: .success)
        case .failure(let failure):
            show(failure, in: \.codesStatus)
        }
    }

    func copyCodes() {
        UIPasteboard.general.string = codes.map { RewardCodeRules.format($0) ?? $0 }.joined(separator: "\n")
        codesStatus = AdminStatus(text: AdminText.copied, tone: .success)
    }

    // MARK: Fehler

    private func show(_ failure: AdminFailure, in keyPath: ReferenceWritableKeyPath<AdminModel, AdminStatus?>) {
        apply(failure)
        self[keyPath: keyPath] = AdminStatus(text: failure.message, tone: .warning)
    }

    /// Entzogene Rechte mitten in der Sitzung: Die Werkzeuge verschwinden.
    private func apply(_ failure: AdminFailure) {
        if failure.kind == .notAdmin {
            access = .denied
            dashboard = nil
            codes = []
        } else if access != .granted {
            // Solange die Pruefung offen ist, bleibt sie offen - ein Funkloch
            // sagt nichts darueber, ob das Konto Admin ist.
            access = .failed(failure.message)
        }
    }
}
