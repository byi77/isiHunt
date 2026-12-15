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
}
