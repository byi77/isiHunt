import Foundation
import IsiHuntCore

/// Haelt das laufende Online-Duell ueber alle Bildschirme hinweg - Lobby,
/// Runde, Ergebnis - und reicht `OnlineDuelSession.snapshot` an SwiftUI.
///
/// Ein eigenes `ObservableObject` statt eines Felds in `AppModel`: Der
/// Zustand aendert sich waehrend der Runde im 400-ms-Takt (Live-Stand der
/// Gegner). Hinge er an `AppModel`, zeichnete jede Meldung die ganze App neu.
/// Die Runde selbst liest den Stand direkt aus der Session.
@MainActor
final class OnlineDuelModel: ObservableObject {
    @Published private(set) var snapshot = DuelSessionSnapshot()
    /// Ohne eingerichteten Server gibt es keine Session - der Grund steht hier.
    @Published private(set) var unavailable: String?
    /// `leave()` laeuft: Knoepfe sperren, nichts Neues anstossen.
    @Published private(set) var leaving = false
    private(set) var session: OnlineDuelSession?

    /// Zugang und Ergebnis-Outbox leben laenger als eine Session: Ein
    /// Ergebnis, das beim Rundenende im Funkloch haengen blieb, soll auch
    /// nach dem Verlassen noch abgegeben werden (MenuScene.ts
    /// `flushPendingRoundResults`).
    private var backend: DuelBackend?
    private var service: DuelService?
    /// Duell-Liste und Push-Einladung (Phase 2.79) - ueber dieselbe
    /// Verbindung wie `service`; `nil`, wenn der Zugang keine Edge-Funktion
    /// kennt. Dann gibt es nur die Lobby wie bisher.
    private var push: DuelPushService?

    /// Phasenwechsel `alt -> neu` - `AppModel` startet daran die Runde.
    var onPhaseChange: ((DuelSessionPhase, DuelSessionPhase) -> Void)?

    /// Oeffnet die Bereitschaftslobby; eine laufende Session bleibt bestehen.
    func open(
        worldId: String, challenge: ChallengeSystem, makeBackend: () -> DuelBackend?,
        makePushBackend: (DuelBackend) -> DuelPushBackend?
    ) {
        guard !leaving else { return }
        if session == nil {
            guard let service = prepareService(makeBackend, makePushBackend), let backend else {
                unavailable = AccountText.notConfigured
                return
            }
            unavailable = nil
            let session = OnlineDuelSession(
                service: service, backend: backend, challenge: challenge,
                playerName: { SaveSystem.shared.load().playerName },
                // Dieselbe Quelle wie `ChallengeSystem.isSignedIn`: Die Outbox
                // hat ein Konto genau dann, wenn jemand angemeldet ist.
                isSignedIn: { ProgressOutbox.shared.activeAccountId != nil },
                log: { Self.log($0) }, push: push)
            session.onChange = { [weak self] next in self?.apply(next) }
            self.session = session
            snapshot = session.snapshot
        }
        session?.openLobby(worldId: worldId)
        flushPendingResults()
    }

    private func prepareService(
        _ makeBackend: () -> DuelBackend?, _ makePushBackend: (DuelBackend) -> DuelPushBackend?
    ) -> DuelService? {
        if let service { return service }
        guard let backend = makeBackend() else { return nil }
        let service = DuelService(
            backend: backend, storage: UserDefaultsSaveStorage(),
            accountId: { ProgressOutbox.shared.activeAccountId })
        self.backend = backend
        self.service = service
        push = makePushBackend(backend).map { DuelPushService(backend: $0) }
        return service
    }

    /// Fuer `DuelPushModel` (Karte, Schalter, Token) - auch ohne Session.
    func pushService(
        makeBackend: () -> DuelBackend?, makePushBackend: (DuelBackend) -> DuelPushBackend?
    ) -> DuelPushService? {
        _ = prepareService(makeBackend, makePushBackend)
        return push
    }

    /// "Ablehnen" aus der Mitteilung - ohne Lobby, oft mit der App im
    /// Hintergrund. Der Herausforderer erfaehrt es beim naechsten Abfragen.
    func declineInvitation(
        id: String, makeBackend: () -> DuelBackend?, makePushBackend: (DuelBackend) -> DuelPushBackend?
    ) async {
        guard let service = prepareService(makeBackend, makePushBackend) else { return }
        if case .failure(let failure) = await service.declineInvitation(id: id) {
            Self.log(DuelLogEntry(label: "duel:push-decline", detail: failure.text, isError: true))
        }
    }

    private func apply(_ next: DuelSessionSnapshot) {
        let old = snapshot.phase
        snapshot = next
        if old != next.phase { onPhaseChange?(old, next.phase) }
    }

    /// Raum und Lobby verlassen, offene Einladungen zurueckziehen - erst dann
    /// zurueck ins Menue (OnlineDuelScene.ts `leaveDuelAndReturn`: der Await
    /// steht absichtlich vor dem Szenenwechsel, damit ein gleich danach
    /// gestartetes Duell nicht gegen den alten Raum laeuft).
    func leave() async {
        guard !leaving else { return }
        guard let session else {
            unavailable = nil
            return
        }
        // Waehrend eine Push-Einladung laeuft, gibt es kein Zurueck (die
        // Session lehnt es ohnehin ab) - dann auch nicht die Seite abbauen.
        guard session.snapshot.canLeave else { return }
        leaving = true
        await session.leave()
        session.onChange = nil
        self.session = nil
        snapshot = DuelSessionSnapshot()
        leaving = false
        flushPendingResults()
    }

    /// Wartende Rundenergebnisse nachreichen - ohne Session moeglich.
    func flushPendingResults() {
        guard let service else { return }
        Task { await service.flushPendingRoundResults() }
    }

    /// Im Debug-Build ins Protokoll; der Release-Build schweigt wie das Web
    /// ohne Debug-Panel.
    nonisolated private static func log(_ entry: DuelLogEntry) {
        #if DEBUG
        print("[Duell] \(entry.label): \(entry.detail)")
        #endif
    }
}
