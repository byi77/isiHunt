import XCTest

/// Einzelspieler-Ablaeufe: Solo, Nochmal, Tageslauf, Endlos und Bot-Duell,
/// jeweils vom Menue durch eine geraffte Runde bis zum Ergebnis und zurueck.
///
/// Bewusst ein Rundgang mit einem einzigen App-Start: Jeder Start kostet im
/// UI-Test rund 11 Sekunden (alte App beenden, Testsitzung einrichten, auf
/// Ruhe warten) - mehr als eine geraffte Runde. Jeder Abschnitt steht als
/// eigene Aktivitaet im Ergebnis, damit ein Fehler trotzdem seinen Ort hat.
final class RunFlowUITests: IsiHuntUITestCase {
    func testSinglePlayerTour() {
        launch()
        expectMenu()
        step("Solo bis Ergebnis") {
            tap("Jagd starten")
            expect("DEINE RUNDE", timeout: Self.runTimeout)
            attachScreenshot(named: "Solo-Ergebnis")
        }
        step("Nochmal startet eine neue Runde") {
            tap("NOCHMAL")
            expect("DEINE RUNDE", timeout: Self.runTimeout)
            tap("Zur\u{00FC}ck")
            expectMenu()
        }
        step("Tageslauf") { dailyRun() }
        step("Endlos, Runde 1 und 2") { endlessRounds() }
        step("Bot-Duell") { botDuel() }
    }

    private func step(_ name: String, _ body: () -> Void) {
        XCTContext.runActivity(named: name) { _ in body() }
    }

    private func dailyRun() {
        tap("Tageslauf")
        expect("TAGESLAUF")
        let start = button("Tageslauf starten")
        // Schon verbucht heisst: kein Start mehr - dann zeigt die Seite das.
        if start.waitForExistence(timeout: Self.screenTimeout), start.isEnabled {
            // Die Regel des Tageslaufs steht vor dem Start auf der Seite.
            let rule = app.descendants(matching: .any)["dailyRule"]
            XCTAssertTrue(rule.waitForExistence(timeout: Self.screenTimeout), "Regel des Tageslaufs fehlt")
            XCTAssertTrue(rule.label.contains("REGEL:"), "Regel des Tageslaufs: \(rule.label)")
            attachScreenshot(named: "Tageslauf-Seite")
            tap("Tageslauf starten")
            expect("TAGESLAUF BEENDET", timeout: Self.runTimeout)
            attachScreenshot(named: "Tageslauf-Ergebnis")
            tap("Zum Men\u{00FC}")
        } else {
            attachScreenshot(named: "Tageslauf schon gespielt")
            tap("Zur\u{00FC}ck")
        }
        expectMenu()
    }

    private func endlessRounds() {
        tap("Endlos")
        tap("Endlos starten")
        // Nach Runde 1: Checkpoint (geschafft) oder Endergebnis (verfehlt).
        var reached = waitForAny(["CHECKPOINT 1", "PUNKTE GESAMT"], timeout: Self.runTimeout)
        attachScreenshot(named: "Endlos nach Runde 1")
        if reached == "CHECKPOINT 1" {
            // Am Checkpoint gibt es erst nach der Talentwahl ein WEITER.
            let talent = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "RANG")).firstMatch
            if talent.exists { talent.tap() }
            tap("WEITER")
            // Sonst faende die Suche noch den alten Checkpoint.
            waitForDisappearance("CHECKPOINT 1")
            reached = waitForAny(["CHECKPOINT 2", "PUNKTE GESAMT"], timeout: Self.runTimeout)
            attachScreenshot(named: "Endlos nach Runde 2")
        }
        // Am Checkpoint aussteigen - mit Rueckfrage, damit kein Daumen die
        // Serie aus Versehen beendet.
        if reached?.hasPrefix("CHECKPOINT") == true {
            tap("Serie beenden")
            tap("Ja, beenden")
        }
        expect("PUNKTE GESAMT", timeout: Self.screenTimeout)
        tap("Zur\u{00FC}ck")
        expectMenu()
    }

    private func botDuel() {
        tap("Duell")
        tap("Gegen Bot")
        // Talentphase: Vorschlag uebernehmen oder eigene Verteilung bestaetigen.
        if let confirm = waitForAny(["Vorschlag \u{00FC}bernehmen", "Talente best\u{00E4}tigen"],
                                    timeout: Self.screenTimeout) { tap(confirm) }
        expect("PUNKTEABSTAND", timeout: Self.runTimeout)
        attachScreenshot(named: "Bot-Duell-Ergebnis")
        tap("Zum Men\u{00FC}")
        expectMenu()
    }
}
