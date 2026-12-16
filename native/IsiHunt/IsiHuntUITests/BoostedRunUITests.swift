import XCTest

/// Laufeffekte und XP-Bonusrunden gegen die Vorfuehrung `boost` des
/// Demo-Servers: zwei Bonusrunden mit Faktor 1,5, drei Laufeffekte "Tempo".
final class BoostedRunUITests: IsiHuntUITestCase {
    /// Langsamer Zeitraffer fuer den Effekttest: Die Runde muss lange genug
    /// laufen, um den Pausenbildschirm zu oeffnen.
    private static let slowTimeScale = "2"

    /// Bonusrunde starten, zu Ende spielen, gebuchtes Ergebnis sehen - und
    /// danach steht eine Bonusrunde weniger im Menue.
    func testBoostedRunIsSettled() {
        launch(account: "boost")
        expectMenu()
        let offer = app.buttons["boostedRunButton"]
        XCTAssertTrue(offer.waitForExistence(timeout: Self.screenTimeout), "Bonusknopf erscheint nicht")
        expect("NOCH 2")
        expect("Verbraucht beim Start eine Bonusrunde")
        attachScreenshot(named: "Bonusknopf")
        offer.tap()
        // Die Ergebnisseite bucht und zeigt dann den Aufschlag des Servers.
        // Nicht auf "Bonus-XP" warten: Die Suche ignoriert Gross- und
        // Kleinschreibung und traefe sofort den Menueknopf "BONUS-XP-RUN".
        expect("XP-BONUS GEBUCHT", timeout: Self.runTimeout)
        expect("DEINE RUNDE")
        attachScreenshot(named: "Bonusrunde gebucht")
        tap("Zur\u{00FC}ck")
        expectMenu()
        expect("NOCH 1")
    }

    /// Normale Jagd mit Laufeffekt: Der Pausenbildschirm nennt ihn, der
    /// Abbruch fuehrt zurueck ins Menue.
    func testSoloRunAppliesEffect() {
        launch(account: "boost", timeScale: Self.slowTimeScale)
        expectMenu()
        tap("Jagd starten")
        let pause = app.buttons["Pause"]
        XCTAssertTrue(pause.waitForExistence(timeout: Self.screenTimeout), "Runde startet nicht")
        // Im Countdown laesst sich nicht pausieren - so lange erneut tippen.
        let effect = element("LAUFEFFEKT: TEMPO")
        let deadline = Date().addingTimeInterval(Self.screenTimeout)
        while !effect.exists, Date() < deadline {
            if pause.isHittable { pause.tap() }
            _ = effect.waitForExistence(timeout: 1)
        }
        XCTAssertTrue(effect.exists, "Laufeffekt erscheint nicht im Pausenbildschirm")
        attachScreenshot(named: "Laufeffekt in der Pause")
        tap("Run verlassen")
        expectMenu()
    }
}
