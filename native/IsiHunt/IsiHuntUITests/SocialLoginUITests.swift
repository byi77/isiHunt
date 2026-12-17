import XCTest

/// Anmeldung mit Apple und Google gegen die Schein-Blaetter des Debug-Builds
/// (`DebugSocialSignIn`, `DebugAccountBackend`). Die echten Blaetter laufen
/// hier nie - die bleiben Handarbeit auf dem Geraet (SOCIAL_LOGIN_PLAN.md 8).
final class SocialLoginUITests: IsiHuntUITestCase {
    private static let nameTitle = "W\u{00C4}HLE DEINEN SPIELERNAMEN"
    private static let pinLink = "Mit Name und PIN"

    /// Apple-Knopf ueber seine Kennung - seine Aufschrift setzt iOS je nach
    /// Systemsprache.
    private var appleButton: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "appleSignIn").firstMatch
    }

    private func tapApple() {
        XCTAssertTrue(appleButton.waitForExistence(timeout: Self.screenTimeout), "Apple-Knopf fehlt")
        appleButton.tap()
    }

    /// Schiebt die Seite, bis das Element antippbar ist - die Optionen sind
    /// laenger als der Bildschirm.
    private func scrollTo(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: Self.screenTimeout), "Element fehlt", file: file, line: line)
        var attempts = 0
        while !element.isHittable, attempts < 8 {
            app.swipeUp()
            attempts += 1
        }
        XCTAssertTrue(element.isHittable, "Element nicht erreichbar", file: file, line: line)
    }

    private func typeName(_ name: String) {
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: Self.screenTimeout), "Namensfeld fehlt")
        field.tap()
        if let current = field.value as? String, !current.isEmpty, current != "Dein Spielername" {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
        }
        field.typeText(name)
    }

    func testAppleNewAccountChoosesName() {
        launch(account: "appleNew", autopilot: false)
        expect(Self.pinLink)
        attachScreenshot(named: "Anmeldeseite")
        tapApple()
        expect(Self.nameTitle)
        // Die Seite blendet ein (`pageFadeSec`); das Foto soll sie zeigen.
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: Self.screenTimeout))
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        attachScreenshot(named: "Namensschritt")
        typeName("Alex")
        tap("Los geht's")
        expect("bereits vergeben")
        typeName("Mira")
        tap("Los geht's")
        expectMenu()
    }

    func testNameStepCancelReturnsToSignIn() {
        launch(account: "appleNew", autopilot: false)
        tapApple()
        expect(Self.nameTitle)
        tap("Abbrechen")
        expect(Self.pinLink)
        XCTAssertTrue(appleButton.exists, "nicht zurueck auf der Anmeldeseite")
    }

    func testAppleExistingAccountGoesToMenu() {
        launch(account: "appleExisting", autopilot: false)
        tapApple()
        expectMenu()
    }

    func testGoogleCancelStaysOnSignIn() {
        launch(account: "googleCancel", autopilot: false)
        let google = app.descendants(matching: .any).matching(identifier: "googleSignIn").firstMatch
        XCTAssertTrue(google.waitForExistence(timeout: Self.screenTimeout), "Google-Knopf fehlt")
        google.tap()
        // Abbruch ist kein Fehler: Hinweis bleibt, kein Namensschritt.
        expect("musst du dir nichts merken")
        XCTAssertFalse(element(Self.nameTitle).exists)
        // Name und PIN bleiben erreichbar - und der Weg zurueck.
        tap(Self.pinLink)
        // Die Vorfuehrung startet das Formular in "Anmelden" (`AccountDemo`).
        waitForAny(["Einloggen", "Profil jetzt anlegen"], timeout: Self.screenTimeout)
        attachScreenshot(named: "Name und PIN")
        tap("Zur\u{00FC}ck zu Apple und Google")
        expect(Self.pinLink)
    }

    func testLinkAppleInSettings() {
        launch(account: "linkApple", autopilot: false)
        expectMenu()
        tap("Optionen")
        expect("OPTIONEN")
        let connect = button("Mit Apple verbinden")
        scrollTo(connect)
        expect("Name und PIN")
        attachScreenshot(named: "Optionen Konto vor dem Verbinden")
        connect.tap()
        expect("Mit Apple verbunden")
        let connections = app.descendants(matching: .any).matching(identifier: "accountConnections").firstMatch
        XCTAssertTrue(connections.label.contains("Apple"), "Apple fehlt unter Anmelden mit: \(connections.label)")
        XCTAssertFalse(button("Mit Apple verbinden").exists, "Verbinden-Knopf steht noch da")
        attachScreenshot(named: "Optionen Konto verbunden")
    }

    func testAppleAccountDeletionRevokes() {
        launch(account: "appleDelete", autopilot: false)
        expectMenu()
        tap("Optionen")
        expect("OPTIONEN")
        let delete = button("Konto l\u{00F6}schen")
        scrollTo(delete)
        delete.tap()
        expect("best\u{00E4}tigst du kurz mit Apple")
        typeName("Nina")
        tap("L\u{00F6}schen")
        expect("Dein Konto wurde gel\u{00F6}scht")
        XCTAssertTrue(appleButton.waitForExistence(timeout: Self.screenTimeout), "nicht auf der Anmeldeseite")
    }
}
