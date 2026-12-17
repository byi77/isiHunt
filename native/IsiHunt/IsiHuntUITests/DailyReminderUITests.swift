import XCTest

/// Schalter "Tageslauf-Erinnerung" in den Optionen (DUELL_PUSH_PLAN.md 6.2).
///
/// Der Systemdialog fuer Mitteilungen erscheint hier nie:
/// `ISIHUNT_REMINDER_DEMO` beantwortet die Erlaubnisanfrage in der App
/// (`DebugReminderDemo`). Ob iOS die Mitteilung wirklich zustellt, prueft
/// das nicht - das bleibt Handarbeit auf dem iPhone.
final class DailyReminderUITests: IsiHuntUITestCase {
    private static let demoKey = "ISIHUNT_REMINDER_DEMO"

    private var toggle: XCUIElement { app.switches["dailyReminderToggle"] }

    /// Der Spielstand im Simulator ueberlebt jeden Lauf - der Schalter kann
    /// vom letzten Mal noch an sein. Ausschalten fragt nie nach Erlaubnis.
    private func openSettingsWithReminderOff() {
        expectMenu()
        tap("Optionen")
        expect("OPTIONEN")
        XCTAssertTrue(toggle.waitForExistence(timeout: Self.screenTimeout), "Schalter fehlt")
        if isOn { flip(expect: false) }
        XCTAssertFalse(isOn, "Schalter laesst sich nicht ausschalten")
    }

    private var isOn: Bool { (toggle.value as? String) == "1" }

    /// Tippt auf den Schalter selbst (rechter Rand) statt auf die
    /// Beschriftung und wartet auf den erwarteten Stand.
    private func flip(expect on: Bool, file: StaticString = #filePath, line: UInt = #line) {
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        let state = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", on ? "1" : "0"),
                                              object: toggle)
        XCTAssertEqual(XCTWaiter().wait(for: [state], timeout: Self.screenTimeout), .completed,
                       "Schalter steht nicht auf \(on ? "an" : "aus")", file: file, line: line)
    }

    func testReminderSwitchWithPermission() {
        launch(autopilot: false, environment: [Self.demoKey: "granted"])
        openSettingsWithReminderOff()
        attachScreenshot(named: "Optionen Erinnerung aus")

        flip(expect: true)
        // Die Zeile nennt den ersten Termin des Plans.
        expect("N\u{00E4}chste:")
        XCTAssertFalse(app.descendants(matching: .any)["dailyReminderHint"].exists, "Hinweis trotz Erlaubnis")
        attachScreenshot(named: "Optionen Erinnerung an")

        // Bleibt nach dem Verlassen der Seite gespeichert.
        tap("Zur\u{00FC}ck")
        expectMenu()
        tap("Optionen")
        XCTAssertTrue(toggle.waitForExistence(timeout: Self.screenTimeout))
        XCTAssertTrue(isOn, "Einstellung nicht gespeichert")

        flip(expect: false)
    }

    func testReminderSwitchDenied() {
        launch(autopilot: false, environment: [Self.demoKey: "denied"])
        openSettingsWithReminderOff()

        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        let hint = app.descendants(matching: .any)["dailyReminderHint"]
        XCTAssertTrue(hint.waitForExistence(timeout: Self.screenTimeout), "Hinweis bei verweigerter Erlaubnis fehlt")
        XCTAssertTrue(hint.label.contains("iOS-Einstellungen"), "Hinweis: \(hint.label)")
        XCTAssertFalse(isOn, "Schalter steht trotz verweigerter Erlaubnis auf an")
        attachScreenshot(named: "Optionen Erinnerung verweigert")
    }
}
