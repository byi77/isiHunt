import XCTest

/// Gemeinsame Grundlage der UI-Tests im Simulator.
///
/// Die Tests laufen gegen die Demo-Server des Debug-Builds
/// (`DebugAccountBackend`, `DebugDuelBackend`, `DebugLeaderboardBackend`) und
/// schreiben nichts auf den echten Server. Gesteuert wird die Figur vom
/// `DebugAutopilot`, und `DebugTimeScale` rafft die 90-Sekunden-Runde, damit
/// ein Ablauf vom Menue bis zum Ergebnis in Sekunden durchlaeuft.
///
/// Gestartet wird ueber `npm run ios:uitest` (siehe `scripts/ios-uitest.sh`).
class IsiHuntUITestCase: XCTestCase {
    /// Startargumente der Demo-Server - dieselben, die man von Hand an
    /// `xcrun simctl launch` haengt.
    enum Demo {
        static let account = "-IsiHuntAccountDemo"
        static let duel = "-IsiHuntDuelDemo"
        static let leaderboard = "-IsiHuntLeaderboardDemo"
    }

    /// Faktor fuer `ISIHUNT_TIMESCALE`; muss unter `DebugTuning.maxTimeScale` bleiben.
    static let timeScale = "20"

    /// Wie lange ein Bildschirmwechsel hoechstens dauern darf.
    static let screenTimeout: TimeInterval = 15
    /// Eine geraffte Runde inklusive Countdown, Ausklang und Auswertung.
    static let runTimeout: TimeInterval = 60

    var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    override func tearDown() {
        if let app, app.state == .runningForeground {
            attachScreenshot(named: "Endstand")
        }
        app = nil
        super.tearDown()
    }

    /// Startet die App angemeldet, mit Autopilot und Zeitraffer.
    @discardableResult
    func launch(account: String = "signedIn", duel: String? = nil, leaderboard: String? = nil,
                autopilot: Bool = true, timeScale: String = timeScale,
                environment: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [Demo.account, account]
        if let duel { app.launchArguments += [Demo.duel, duel] }
        if let leaderboard { app.launchArguments += [Demo.leaderboard, leaderboard] }
        app.launchEnvironment["ISIHUNT_TIMESCALE"] = timeScale
        // Ohne Ton: Der Audio-Dienst des Simulators bricht die App sonst beim
        // Rundenstart per abort() ab (SoundPlayer.mutedByEnvironment).
        app.launchEnvironment["ISIHUNT_MUTE"] = "1"
        if autopilot { app.launchEnvironment["ISIHUNT_AUTOPILOT"] = "1" }
        for (key, value) in environment { app.launchEnvironment[key] = value }
        app.launch()
        self.app = app
        return app
    }

    // MARK: Suchen und Tippen

    /// Ein Knopf mit genau dieser Beschriftung, sonst einer, der sie enthaelt.
    ///
    /// Genau zuerst: Ganze Listenzeilen sind selbst Knoepfe und tragen den
    /// Text ihres Knopfs mit ("Mira, DUELLBEREIT, Einladen") - ein Tipp auf
    /// die Zeilenmitte trifft den Knopf nicht.
    func button(_ text: String) -> XCUIElement {
        let exact = app.buttons.matching(NSPredicate(format: "label ==[c] %@", text)).firstMatch
        if exact.exists { return exact }
        return app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    /// Irgendein Element mit diesem Text (Ueberschriften, Hinweise).
    func element(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    func tap(_ text: String, timeout: TimeInterval = screenTimeout, file: StaticString = #filePath,
             line: UInt = #line) {
        let target = button(text)
        XCTAssertTrue(target.waitForExistence(timeout: timeout), "Knopf \"\(text)\" erscheint nicht",
                      file: file, line: line)
        waitUntilHittable(target, timeout: timeout)
        target.tap()
    }

    /// Wartet, bis einer der Texte erscheint, und liefert den gefundenen.
    @discardableResult
    func waitForAny(_ texts: [String], timeout: TimeInterval, file: StaticString = #filePath,
                    line: UInt = #line) -> String? {
        // Eine Abfrage fuer alle Texte: XCTest wartet ereignisgesteuert und
        // kehrt zurueck, sobald einer erscheint - statt jeden Text einzeln
        // im Takt abzufragen (jede Abfrage kostet eine Baumsuche in der App).
        let predicates = texts.map { NSPredicate(format: "label CONTAINS[c] %@", $0) }
        let any = app.descendants(matching: .any)
            .matching(NSCompoundPredicate(orPredicateWithSubpredicates: predicates)).firstMatch
        if any.waitForExistence(timeout: timeout) {
            let label = any.label.lowercased()
            if let found = texts.first(where: { label.contains($0.lowercased()) }) { return found }
        }
        attachScreenshot(named: "Zeitueberschreitung")
        XCTFail("Keiner der Texte \(texts) erschien in \(Int(timeout)) s", file: file, line: line)
        return nil
    }

    func expect(_ text: String, timeout: TimeInterval = screenTimeout, file: StaticString = #filePath,
                line: UInt = #line) {
        waitForAny([text], timeout: timeout, file: file, line: line)
    }

    func waitForDisappearance(_ text: String, timeout: TimeInterval = screenTimeout,
                              file: StaticString = #filePath, line: UInt = #line) {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element(text))
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: timeout), .completed,
                       "\"\(text)\" verschwindet nicht", file: file, line: line)
    }

    private func waitUntilHittable(_ target: XCUIElement, timeout: TimeInterval) {
        let deadline = Date().addingTimeInterval(timeout)
        while !target.isHittable, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
    }

    // MARK: Belege

    func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // MARK: Gemeinsame Wege

    /// Hauptmenue steht: der Jagd-Knopf ist da.
    func expectMenu(file: StaticString = #filePath, line: UInt = #line) {
        let hunt = button("Jagd starten")
        XCTAssertTrue(hunt.waitForExistence(timeout: Self.screenTimeout), "Hauptmenue erscheint nicht",
                      file: file, line: line)
    }
}
