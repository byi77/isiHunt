import XCTest

/// Jede Menueseite oeffnet und fuehrt zurueck ins Hauptmenue - die native
/// Entsprechung zu den Playtest-Suiten `screens` und `nav`.
final class MenuPagesUITests: IsiHuntUITestCase {
    /// Knopf im Menue und ein Text, der auf der geoeffneten Seite stehen muss.
    private static let pages: [(button: String, marker: String)] = [
        ("Talente", "TALENTE"),
        ("Shop", "SHOP"),
        ("Sammlung", "SAMMLUNG"),
        ("Erfolge", "ERFOLGE"),
        ("Rangliste", "RANGLISTE"),
        ("Optionen", "OPTIONEN"),
    ]

    func testEveryPageOpensAndReturns() {
        launch(leaderboard: "filled", autopilot: false)
        for page in Self.pages {
            expectMenu()
            tap(page.button)
            expect(page.marker)
            attachScreenshot(named: page.button)
            tap("Zur\u{00FC}ck")
        }
        expectMenu()
    }

    /// Arena mit Stufenwahl (N-16, Schritt 1): Minus und Plus wechseln die
    /// Stufe, Plus endet an der hoechsten freigeschalteten, darueber steht der
    /// Hinweis "Stufe n ab Level m". Das Demo-Profil traegt Level 12
    /// (`DebugAccountBackend`), also sind Stufe 1 bis 4 offen.
    func testArenaStageSelection() {
        launch(autopilot: false)
        expectMenu()
        expect("ARENA")
        let down = app.buttons["stageDown"]
        let up = app.buttons["stageUp"]
        let label = app.descendants(matching: .any)["stageLabel"]
        let subtitle = app.descendants(matching: .any)["stageSubtitle"]
        XCTAssertTrue(label.waitForExistence(timeout: Self.screenTimeout), "Stufenanzeige fehlt")

        // Das Profil kommt vom Demo-Server; bis dahin gilt der lokale Stand.
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: up)
        while down.isEnabled { down.tap() }
        XCTAssertEqual(XCTWaiter().wait(for: [enabled], timeout: Self.screenTimeout), .completed,
                       "Plus bleibt gesperrt - Demo-Profil ohne Level 3?")
        XCTAssertTrue(label.label.hasPrefix("Stufe 1,"), "Erwartet Stufe 1, steht: \(label.label)")
        XCTAssertTrue(subtitle.label.contains("Basisbeute"), "Untertitel Stufe 1: \(subtitle.label)")
        // Die Eigenheit ist seit Schritt 2 die Tagesregel - sie steht unter
        // der Stufe, nicht mehr im Untertitel.
        let rule = app.descendants(matching: .any)["todayRule"]
        XCTAssertTrue(rule.waitForExistence(timeout: Self.screenTimeout), "Tagesregel fehlt")
        XCTAssertTrue(rule.label.contains("HEUTE:"), "Tagesregel: \(rule.label)")

        var stage = 1
        while up.isEnabled {
            up.tap()
            stage += 1
            XCTAssertTrue(label.label.hasPrefix("Stufe \(stage),"), "Erwartet Stufe \(stage), steht: \(label.label)")
            XCTAssertTrue(subtitle.label.contains("Punkte +"), "Untertitel Stufe \(stage): \(subtitle.label)")
            XCTAssertLessThanOrEqual(stage, 10)
        }
        XCTAssertEqual(stage, 4, "Level 12 schaltet Stufe 1 bis 4 frei")
        let hint = app.descendants(matching: .any)["stageLockHint"]
        XCTAssertTrue(hint.waitForExistence(timeout: Self.screenTimeout), "Sperrhinweis fehlt")
        XCTAssertTrue(hint.label.contains("Stufe 5 ab Level 15"), "Sperrhinweis: \(hint.label)")
        attachScreenshot(named: "Arena")

        down.tap()
        XCTAssertTrue(label.label.hasPrefix("Stufe 3,"), "Nach Minus: \(label.label)")
        XCTAssertFalse(hint.exists, "Sperrhinweis nur an der hoechsten Stufe")
    }
}
