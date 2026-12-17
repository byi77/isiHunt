import XCTest

/// Duell-Liste und Herausforderung per Mitteilung (Phase 2.79) gegen die
/// Schein-Spieler von `DebugDuelBackend` (Jonas, Lena in der Liste; Kai
/// nicht).
///
/// Gesteuert ueber `DuelPushDemo`: `ISIHUNT_PUSH_DEMO` sagt, wie die
/// Eingeladenen reagieren, `ISIHUNT_PUSH_WINDOW_SEC` kuerzt die Frist der
/// Vorfuehrung (die echte bleibt 30 s), `ISIHUNT_DUEL_LIST_DEMO=unanswered`
/// laesst die einmalige Karte erscheinen. Die Erlaubnis fuer Mitteilungen
/// beantwortet `ISIHUNT_REMINDER_DEMO` - der Systemdialog erscheint nie.
///
/// Was das nicht prueft: dass APNs die Mitteilung zustellt und "Annehmen"
/// bzw. "Ablehnen" darin ankommen - das bleibt Handarbeit auf dem iPhone.
///
/// Texte wie in `IsiHuntCore/Duel/DuelPushText.swift` und `DuelNotice`.
final class DuelPushUITests: IsiHuntUITestCase {
    private enum Text {
        static let question = "M\u{00F6}chtest du zu Duellen herausgefordert werden?"
        static let yes = "Ja"
        static let no = "Nein"
        static let onlineCard = "Online-Duell"
        static let challenge = "HERAUSFORDERN"
        static let waitingRoom = "AUS DEM WARTERAUM"
        static let random = "Zufallsgegner"
        static let inviteByName = "Herausfordern"
        static let noCancel = "l\u{00E4}sst sich nicht abbrechen"
        static let start = "Duell starten"
        static let cancel = "Abbrechen"
    }

    private enum Key {
        static let reactions = "ISIHUNT_PUSH_DEMO"
        static let window = "ISIHUNT_PUSH_WINDOW_SEC"
        static let list = "ISIHUNT_DUEL_LIST_DEMO"
        static let permission = "ISIHUNT_REMINDER_DEMO"
    }

    /// Kurze Frist der Vorfuehrung - lang genug fuer ein Bildschirmfoto mit
    /// laufendem Countdown, kurz genug, dass der Ablauf nicht 30 s dauert.
    private static let shortWindow = "5"
    /// Frist plus Abfragetakt plus Bildschirmwechsel.
    private static let expiryTimeout: TimeInterval = 20

    private var toggle: XCUIElement { app.switches["duelListToggle"] }
    private var isOn: Bool { (toggle.value as? String) == "1" }

    private func launchDuel(_ environment: [String: String]) {
        launch(duel: "host", autopilot: false, environment: [Key.permission: "granted"].merging(environment) { $1 })
    }

    private func openLobby() {
        expectMenu()
        tap("Duell")
        tap(Text.onlineCard)
        expect(Text.challenge)
    }

    private func flipToggle(expect on: Bool, file: StaticString = #filePath, line: UInt = #line) {
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        let state = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", on ? "1" : "0"),
                                              object: toggle)
        XCTAssertEqual(XCTWaiter().wait(for: [state], timeout: Self.screenTimeout), .completed,
                       "Schalter steht nicht auf \(on ? "an" : "aus")", file: file, line: line)
    }

    private func openSettings() {
        tap("Optionen")
        expect("OPTIONEN")
        XCTAssertTrue(toggle.waitForExistence(timeout: Self.screenTimeout), "Schalter Duell-Liste fehlt")
    }

    /// Waehrend des Wartens gibt es weder "Abbrechen" noch "Zurueck".
    private func assertNoWayBack(file: StaticString = #filePath, line: UInt = #line) {
        expect(Text.noCancel, file: file, line: line)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label ==[c] %@", Text.cancel)).firstMatch.exists,
                       "Abbrechen waehrend der Frist", file: file, line: line)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Zur\u{00FC}ck")).firstMatch.exists,
                       "Zurueck waehrend der Frist", file: file, line: line)
    }

    private func challengeByName(_ name: String) {
        let field = app.textFields["duelTargetName"]
        XCTAssertTrue(field.waitForExistence(timeout: Self.screenTimeout), "Namensfeld fehlt")
        field.tap()
        field.typeText(name)
        tap(Text.inviteByName)
    }

    // MARK: Karte und Schalter

    func testOptInCardYesThenToggle() {
        launchDuel([Key.list: "unanswered"])
        expectMenu()
        expect(Text.question)
        attachScreenshot(named: "Opt-in-Karte")
        tap(Text.yes)
        waitForDisappearance(Text.question)

        openSettings()
        XCTAssertTrue(isOn, "Nach Ja nicht in der Duell-Liste")
        XCTAssertFalse(app.descendants(matching: .any)["duelListHint"].exists, "Hinweis trotz Erlaubnis")
        attachScreenshot(named: "Optionsschalter Duell-Liste an")
        flipToggle(expect: false)
        attachScreenshot(named: "Optionsschalter Duell-Liste aus")
        flipToggle(expect: true)

        // Die Karte kommt nur einmal.
        tap("Zur\u{00FC}ck")
        expectMenu()
        XCTAssertFalse(element(Text.question).exists, "Karte erscheint erneut")
    }

    func testOptInCardNoKeepsOutOfList() {
        launchDuel([Key.list: "unanswered"])
        expectMenu()
        expect(Text.question)
        tap(Text.no)
        waitForDisappearance(Text.question)
        openSettings()
        XCTAssertFalse(isOn, "Nach Nein trotzdem in der Duell-Liste")
    }

    func testToggleWithoutPermissionShowsHint() {
        launchDuel([Key.list: "out", Key.permission: "denied"])
        expectMenu()
        openSettings()
        XCTAssertFalse(isOn)
        flipToggle(expect: true)
        XCTAssertTrue(app.descendants(matching: .any)["duelListHint"].waitForExistence(timeout: Self.screenTimeout),
                      "Kein Hinweis ohne Erlaubnis")
    }

    // MARK: Herausfordern

    /// Zufallssuche: Jonas laesst die Frist ablaufen, die Suche laedt ohne
    /// Zutun Lena ein, die annimmt - dann steht der Raum.
    func testRandomSearchMovesOnAfterExpiry() {
        launchDuel([Key.reactions: "expire,accept", Key.window: Self.shortWindow])
        openLobby()
        expect(Text.waitingRoom)
        attachScreenshot(named: "Duell-Auswahl Zufall und gezielt")

        tap(Text.random)
        expect("Warte auf Jonas")
        expect("Noch ")
        assertNoWayBack()
        attachScreenshot(named: "Warten mit Countdown")

        expect("Warte auf Lena", timeout: Self.expiryTimeout)
        expect("Gegner 2 dieser Suche")
        expect(Text.start, timeout: Self.expiryTimeout)
        expect("2/4 SPIELER VERBUNDEN")
        tap(Text.cancel)
        expectMenu()
    }

    func testRandomSearchRunsOut() {
        launchDuel([Key.reactions: "expire,expire", Key.window: Self.shortWindow])
        openLobby()
        tap(Text.random)
        expect("Warte auf Jonas")
        expect("Warte auf Lena", timeout: Self.expiryTimeout)
        expect("Niemand weiteres aus der Duell-Liste", timeout: Self.expiryTimeout)
        expect(Text.challenge)
    }

    func testTargetedInviteNotAnswered() {
        launchDuel([Key.reactions: "expire", Key.window: Self.shortWindow])
        openLobby()
        challengeByName("Lena")
        expect("Warte auf Lena")
        assertNoWayBack()
        expect("Lena hat nicht angenommen", timeout: Self.expiryTimeout)
        expect(Text.challenge)
        attachScreenshot(named: "Hinweis hat nicht angenommen")
    }

    /// "Ablehnen" in der Mitteilung beendet das Warten sofort, nicht erst
    /// nach der Frist.
    func testTargetedInviteDeclined() {
        launchDuel([Key.reactions: "decline"])
        openLobby()
        challengeByName("Jonas")
        expect("Warte auf Jonas")
        expect("Jonas hat abgelehnt", timeout: Self.screenTimeout)
        expect(Text.challenge)
    }

    /// Wer nicht in der Duell-Liste steht, bekommt keine Mitteilung.
    func testTargetedInviteOutsideList() {
        launchDuel([:])
        openLobby()
        challengeByName("Kai")
        expect("Spieler ist gerade nicht erreichbar")
        XCTAssertFalse(element("Warte auf Kai").exists, "Einladung an jemanden ausserhalb der Liste")
    }
}
