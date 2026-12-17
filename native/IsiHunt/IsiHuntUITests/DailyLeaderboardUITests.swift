import XCTest

/// Tagesbestenliste (Arena-Umbau Schritt 4): Eine Jagd landet unter
/// Rangliste -> "Heute" als eigener, hervorgehobener Eintrag. Danach zeigt
/// "Alle Zeiten" eine Liste ohne Stufenfilter.
///
/// Die Demo-Liste fuer "Heute" enthaelt bewusst keinen Eintrag von Nina
/// (`DebugLeaderboardBackend.today`); ihr Eintrag kommt nur aus dem Lauf,
/// den `DebugAccountBackend` in diesem App-Start gebucht hat. Ohne
/// gespielte Jagd stuende dort also keine eigene Zeile.
final class DailyLeaderboardUITests: IsiHuntUITestCase {
    func testHuntAppearsInTodayList() {
        launch(leaderboard: "filled")
        expectMenu()

        tap("Jagd starten")
        expect("DEINE RUNDE", timeout: Self.runTimeout)
        attachScreenshot(named: "Jagd-Ergebnis")
        tap("Zur\u{00FC}ck")
        expectMenu()

        tap("Rangliste")
        expect("RANGLISTE")
        tap("Heute")
        expect("HEUTE \u{00B7}")
        expect("0:00 Uhr (Berlin)")
        let own = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "dein Eintrag")).firstMatch
        XCTAssertTrue(own.waitForExistence(timeout: Self.screenTimeout), "Eigener Eintrag fehlt unter Heute")
        XCTAssertTrue(own.label.contains("Nina"), "Eigene Zeile: \(own.label)")
        XCTAssertTrue(own.label.contains("Stufe "), "Eigene Zeile ohne Stufe: \(own.label)")
        attachScreenshot(named: "Rangliste HEUTE")

        // Allzeitliste: eine gemeinsame Liste ohne Stufenfilter.
        tap("Alle Zeiten")
        expect("Punkte roh")
        XCTAssertFalse(app.buttons["Alle Stufen"].exists, "Stern-Knopf des Filters ist noch da")
        attachScreenshot(named: "Rangliste ALLE ZEITEN")

        tap("Zur\u{00FC}ck")
        expectMenu()
    }
}
