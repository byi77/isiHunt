import Foundation

/// Texte der XP-Bonusrunden und Laufeffekte. Saetze aus `WorldInfoScene.ts`,
/// `ResultScene.ts`, `GameScene.ts` und `CloudSystem.ts`; Umlaute als
/// Escapes (CLAUDE.md "Sprache").
public enum BoostedRunText {
    // MARK: Startknopf (WorldInfoScene.offerBoostedRun)

    public static let hint = "Verbraucht beim Start eine Bonusrunde - auch bei Abbruch."
    public static let resumeLabel = "BONUS-XP-RUN FORTSETZEN"

    public static func offerLabel(factor: Double, remaining: Int) -> String {
        "BONUS-XP-RUN \u{00B7} XP \u{00D7}\(formatFactor(factor)) \u{00B7} NOCH \(remaining)"
    }

    /// `formatFactor`: 2 -> "2", 1.5 -> "1,5".
    public static func formatFactor(_ factor: Double) -> String {
        let scale = BoostedRunConfig.factorDisplayScale
        let rounded = JS.round(factor * scale) / scale
        if rounded == rounded.rounded(.towardZero), let whole = Int(exactly: rounded) { return String(whole) }
        return String(rounded).replacingOccurrences(of: ".", with: ",")
    }

    // MARK: Start (WorldInfoScene.startBoostedMode)

    public static let reserving = "Bonusrecht wird serverseitig reserviert \u{2026}"
    public static let pendingUpload = "Ausstehende L\u{00E4}ufe zuerst synchronisieren."

    /// `BOOSTED_RUN_MESSAGES` - die Codes aus `start/finish/abandon_boosted_run_internal`.
    static let messages: [String: String] = [
        "unavailable": "Keine Bonusrunde verf\u{00FC}gbar - zuerst einen Belohnungscode einl\u{00F6}sen.",
        "conflict": "Es l\u{00E4}uft bereits eine Bonusrunde. Erst beenden, dann neu starten.",
        "unauthorized": "Bitte erneut anmelden.",
        "invalid_request": "Die Bonusrunde konnte nicht gestartet werden.",
    ]
    static let rejectedFallback = "Bonusrunde abgelehnt"

    /// `boostedRunError`.
    public static func rejection(code: String?) -> String {
        guard let code, !code.isEmpty else { return rejectedFallback }
        return messages[code] ?? "\(rejectedFallback) (\(code))"
    }

    // Nur in der App: Das Web zeigt hier den Text des Transports.
    public static let offline = "Kein Internet. Bonusrunden brauchen eine Verbindung zum Server."
    public static let timeout = "Der Server antwortet gerade nicht. Bitte gleich noch einmal versuchen."
    public static let storageFailed = "Bonusrunde konnte auf dem Ger\u{00E4}t nicht gesichert werden. Bitte erneut versuchen."
    /// Dieselbe Request-ID gehoert zu einer Runde, die schon vorbei ist
    /// (`start_boosted_run_internal` liefert dann ihren Endstand).
    public static let alreadyEnded = "Diese Bonusrunde ist bereits beendet."

    // MARK: Laufeffekte (CloudSystem.startRewardEffectRun)

    public static let effectNotConfirmed = "Effektbonus nicht best\u{00E4}tigt. Bitte erneut versuchen."
    public static let effectUnknown = "Unbekannter Effektbonus."
    /// Nur in der App: Pausenbildschirm einer Jagd mit Laufeffekten.
    public static func effectsLine(_ effects: RunEffects) -> String {
        let parts: [(String, Double?)] = [("TEMPO", effects.speed), ("MAGNET", effects.magnetism),
                                          ("SERIENFENSTER", effects.comboGrace)]
        let active = parts.compactMap { name, factor in factor.map { "\(name) \u{00D7}\(formatFactor($0))" } }
        return "LAUFEFFEKT: " + active.joined(separator: " \u{00B7} ")
    }

    /// GameScene.ts `startRun`, wenn `consume` scheitert.
    public static let startNotSecured = "Bonusstart nicht gesichert. Bitte erneut starten."

    // MARK: Abschluss (ResultScene.createBoostedResult)

    public static let eyebrow = "BONUSRUNDE"
    public static let settling = "Ergebnis wird serverseitig gebucht \u{2026}"
    public static let profileReloadFailed = "Profilstand konnte nach der Buchung nicht geladen werden."
    public static let retry = "Erneut versuchen"
    public static let toMenu = "Zum Men\u{00FC}"

    public static func pendingBooking(_ reason: String) -> String {
        "Buchung ausstehend:\n\(reason)"
    }

    /// Endgueltige Absage beim Buchen: Die Runde ist abgelaufen oder nie
    /// angekommen - ein weiterer Versuch braechte dieselbe Absage.
    public static func bookingLost(_ reason: String) -> String {
        "Nicht gebucht: \(reason)"
    }

    /// Beim Buchen heisst `unavailable` etwas anderes als beim Start: Die
    /// Runde ist abgelaufen, abgebrochen oder dem Server unbekannt.
    public static func finishRejection(code: String) -> String {
        code == "unavailable" ? "Die Bonusrunde ist abgelaufen." : rejection(code: code)
    }

    public static func hudCaption(factor: Double) -> String {
        "\(eyebrow) \u{00B7} XP \u{00D7}\(formatFactor(factor))"
    }

    public static let settledPill = "XP-BONUS GEBUCHT"

    public static func bonusLine(factor: Double, bonusXp: Int) -> String {
        "XP \u{00D7}\(formatFactor(factor)) \u{00B7} +\(bonusXp) Bonus-XP"
    }

    /// Ein liegengebliebener Abschluss wurde beim naechsten Start gebucht.
    public static let resentSettled = "Deine letzte Bonusrunde ist jetzt gebucht."
}
