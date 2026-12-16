import Foundation

/// Texte des Wartungsbereichs. Saetze aus `AdminStatsScene.ts`,
/// `AdminUsersScene.ts`, `AdminRewardCodesScene.ts` und `CloudSystem.ts`;
/// Umlaute als Escapes (CLAUDE.md "Sprache").
public enum AdminText {
    public static let title = "WARTUNG"
    public static let checking = "Wartungsrechte werden gepr\u{00FC}ft \u{2026}"
    public static let serverOnlyHint = "Nur f\u{00FC}r serverseitig freigegebene Wartungsprofile"

    // MARK: Statistik
    public static let statsTitle = "ONLINE-STATISTIK"
    public static let statsLoading = "Statistik wird geladen \u{2026}"
    public static let statsIncomplete = "Die Statistikantwort ist unvollst\u{00E4}ndig."
    public static let noProfiles = "Keine Profile in der Datenbank."
    /// Wie `get_admin_dashboard` und `normalizeAdminDashboard` fuer leere Namen.
    public static let unnamed = "Ohne Namen"

    // MARK: Profil-Werkzeuge
    public static let usersTitle = "PROFIL \u{00DC}BER ALIAS BEARBEITEN"
    public static let usersHint = "Push: Level \(AdminConfig.boostLevel) + \(AdminConfig.boostCoins) Coins \u{00B7} Reset: Level 1 + alles leer"
    public static let aliasPlaceholder = "Alias des Profils, z. B. alex"
    public static let aliasMissing = "Bitte zuerst einen Alias eingeben."
    public static let boostButton = "Level \(AdminConfig.boostLevel) + \(AdminConfig.boostCoins) C"
    public static let resetButton = "User resetten"
    public static let resetConfirmButton = "Wirklich resetten?"
    public static let resetConfirm = "Noch einmal tippen: Highscore, Erfolge, Runs, Coins und Shop-K\u{00E4}ufe werden gel\u{00F6}scht."
    public static let boosting = "Profil wird gesetzt \u{2026}"
    public static let resetting = "Profil wird zur\u{00FC}ckgesetzt \u{2026}"

    public static func boosted(_ alias: String) -> String {
        "\(alias): Level \(AdminConfig.boostLevel) und \(AdminConfig.boostCoins) Coins gesetzt."
    }

    public static func resetDone(_ alias: String) -> String {
        "\(alias): Profil vollst\u{00E4}ndig zur\u{00FC}ckgesetzt."
    }

    // MARK: Belohnungscodes
    public static let codesTitle = "CODE-GENERATOR"
    public static let codesHint = "Vorlage w\u{00E4}hlen \u{00B7} Anzahl setzen \u{00B7} Codes einmalig sichern"
    public static let countPlaceholder = "Anzahl (\(AdminConfig.minCodeCount)\u{2013}\(AdminConfig.maxCodeCount))"
    public static let countInvalid = "Bitte eine Anzahl von \(AdminConfig.minCodeCount) bis \(AdminConfig.maxCodeCount) eingeben."
    public static let generating = "Kampagne wird angelegt und Codes werden erzeugt \u{2026}"
    public static let codesWarning = "Jetzt kopieren - die Codes werden nirgends gespeichert."
    public static let invalidPreset = "Ung\u{00FC}ltige Codevorlage"
    public static let campaignFailed = "Codekampagne konnte nicht angelegt werden."
    public static let activationFailed = "Codekampagne wurde angelegt, aber nicht aktiviert."
    public static let generationFailed = "Kampagne ist aktiv, aber Codes konnten nicht erzeugt werden."
    public static let invalidCodes = "Ung\u{00FC}ltige Codeantwort"
    public static let copied = "Codes kopiert."

    public static func generated(_ count: Int) -> String {
        "\(count) aktive Codes erzeugt."
    }

    // MARK: Fehler
    // Die drei Absagen stehen woertlich in `phase_2_6_auth.sql` und
    // `phase_2_23_talent_points.sql` (`raise exception`).
    public static let serverNotAdmin = "Wartungsrechte erforderlich"
    public static let serverProfileMissing = "Profil nicht gefunden"
    public static let serverProgressMissing = "Profilstand noch nicht angelegt"

    public static let notAdmin = "Kein Zugriff: Dieses Konto hat keine Wartungsrechte."
    public static let profileMissing = "Kein Profil mit diesem Alias gefunden."
    public static let progressMissing = "Dieses Profil hat noch keinen Spielstand auf dem Server."
    public static let offline = "Kein Internet. Bitte sp\u{00E4}ter erneut versuchen."
    public static let timeout = "Der Server antwortet gerade nicht. Bitte erneut versuchen."
}
