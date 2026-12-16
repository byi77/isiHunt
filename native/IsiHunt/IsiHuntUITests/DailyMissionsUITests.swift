import XCTest

/// Tagesauftraege (Arena-Umbau Schritt 3): Das Menue zeigt die drei
/// Auftraege des Tages, eine Jagd erledigt mindestens einen, die
/// Ergebnisseite nennt ihn samt Coins, und zurueck im Menue steht er als
/// erledigt.
///
/// Der Tag kommt ueber `ISIHUNT_MISSION_DAY` (`DebugMissionDay`): Der
/// Spielstand im Simulator ueberlebt jeden Testlauf, und die Jagden der
/// anderen Tests koennten die Auftraege des echten Tages schon erledigt
/// haben. Ein je Lauf neuer Tag ist garantiert unverbraucht. Welche drei
/// Auftraege gelten, haengt am Tag; der Test verlangt deshalb nur
/// "mindestens einer". Jede Auswahl enthaelt mindestens eine der drei
/// Fangmetriken (Relikte, selten+, episch+ - nur Serie und Punkte liegen
/// ausserhalb), und die schafft der Autopilot auf Stufe 1: Probelauf am
/// 2026-12-16 mit 174 Relikten, 110 Relikte und 5 epische erledigt. Die
/// Serie (16) verfehlte er mit 12 - deshalb nicht "alle drei".
final class DailyMissionsUITests: IsiHuntUITestCase {
    func testHuntCompletesDailyMission() {
        launch(environment: ["ISIHUNT_MISSION_DAY": Self.unusedDay()])
        expectMenu()

        let card = app.descendants(matching: .any)["dailyMissions"]
        XCTAssertTrue(card.waitForExistence(timeout: Self.screenTimeout), "Karte Tagesauftraege fehlt")
        for slot in 1...3 {
            let row = app.descendants(matching: .any)["dailyMission\(slot)"]
            XCTAssertTrue(row.exists, "Auftrag \(slot) fehlt")
            XCTAssertTrue(row.label.hasSuffix("Offen"), "Auftrag \(slot) schon erledigt: \(row.label)")
        }
        attachScreenshot(named: "Tagesauftraege vorher")

        tap("Jagd starten")
        expect("DEINE RUNDE", timeout: Self.runTimeout)
        let done = app.descendants(matching: .any)["missionDone"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: Self.screenTimeout), "Ergebnis nennt keinen erledigten Auftrag")
        attachScreenshot(named: "Ergebnis mit Tagesauftraegen")
        if done.isHittable == false { app.swipeUp() }
        attachScreenshot(named: "Ergebnis mit Tagesauftraegen, gescrollt")

        tap("Zur\u{00FC}ck")
        expectMenu()
        let doneRows = (1...3).filter {
            app.descendants(matching: .any)["dailyMission\($0)"].label.hasSuffix("Erledigt")
        }
        XCTAssertFalse(doneRows.isEmpty, "Im Menue ist kein Auftrag als erledigt markiert")
        attachScreenshot(named: "Tagesauftraege nachher")
    }

    /// Ein Tag ab 2100, je Minute ein anderer: In dieser Arbeitskopie hat
    /// ihn sicher noch kein Lauf verbraucht.
    private static func unusedDay() -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let start = calendar.date(from: DateComponents(year: 2100, month: 1, day: 1))!
        let minutes = Int(Date().timeIntervalSince1970 / 60)
        let day = calendar.date(byAdding: .day, value: minutes % 70_000, to: start)!
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }
}
