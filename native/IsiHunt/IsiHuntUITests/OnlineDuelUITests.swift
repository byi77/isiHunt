import XCTest

/// Online-Duell gegen die Demo-Bots von `DebugDuelBackend`: Lobby,
/// Einladung, Talentphase, geraffte Runde mit Live-Stand, Ergebnis.
///
/// Texte wie in `IsiHuntCore/Duel/OnlineDuelText.swift`. Das Testziel
/// bindet das Paket bewusst nicht ein: Es prueft, was auf dem Bildschirm
/// steht, nicht was der Code meint.
final class OnlineDuelUITests: IsiHuntUITestCase {
    private enum Text {
        static let onlineCard = "Online-Duell"
        static let invite = "Einladen"
        static let fullRoom = "4/4 SPIELER VERBUNDEN"
        static let accept = "ANNEHMEN"
        static let start = "Duell starten"
        static let draftChoices = ["Vorschlag \u{00FC}bernehmen", "Talent-Build best\u{00E4}tigen"]
        static let verdicts = ["SIEG", "NIEDERLAGE", "UNENTSCHIEDEN"]
        static let standings = "PLATZIERUNG"
        static let forfeit = "Sieg durch Aufgabe"
        static let toMenu = "Zum Men\u{00FC}"
    }

    /// Bis zum Ergebnis: Countdown, geraffte Runde, Warten auf die Bots.
    private static let duelTimeout: TimeInterval = 90

    private func openOnlineLobby() {
        expectMenu()
        tap("Duell")
        tap(Text.onlineCard)
    }

    private func confirmDraftAndFinish() -> String? {
        if let choice = waitForAny(Text.draftChoices, timeout: Self.screenTimeout) { tap(choice) }
        let verdict = waitForAny(Text.verdicts, timeout: Self.duelTimeout)
        attachScreenshot(named: "Duell-Ergebnis")
        return verdict
    }

    private func leaveToMenu() {
        tap(Text.toMenu)
        expectMenu()
    }

    func testHostInvitesOneBot() {
        launch(duel: "host")
        openOnlineLobby()
        tap(Text.invite)
        tap(Text.start)
        XCTAssertNotNil(confirmDraftAndFinish())
        expect(Text.standings)
        leaveToMenu()
    }

    func testGuestAcceptsInvitation() {
        launch(duel: "guest")
        openOnlineLobby()
        tap(Text.accept)
        XCTAssertNotNil(confirmDraftAndFinish())
        leaveToMenu()
    }

    func testFourPlayerDuel() {
        launch(duel: "full")
        openOnlineLobby()
        // Einladen, bis der Raum voll ist. Im Zeitraffer nehmen die Bots so
        // schnell an, dass oft schon die erste Einladung alle hereinholt.
        tap(Text.invite)
        for _ in 0..<2 where !element(Text.fullRoom).exists {
            if button(Text.invite).waitForExistence(timeout: 2) { button(Text.invite).tap() }
        }
        expect(Text.fullRoom)
        tap(Text.start)
        XCTAssertNotNil(confirmDraftAndFinish())
        expect(Text.standings)
        leaveToMenu()
    }

    func testOpponentLeavesMidRun() {
        launch(duel: "leave")
        openOnlineLobby()
        tap(Text.invite)
        tap(Text.start)
        _ = confirmDraftAndFinish()
        expect(Text.forfeit)
        leaveToMenu()
    }

    func testOfflineShowsError() {
        launch(duel: "offline")
        openOnlineLobby()
        // Kein Netz: Die Lobby meldet einen Fehler statt Spieler.
        sleep(3)
        attachScreenshot(named: "Duell offline")
        XCTAssertFalse(button(Text.start).exists, "Ohne Netz darf kein Duell startbar sein")
    }
}
