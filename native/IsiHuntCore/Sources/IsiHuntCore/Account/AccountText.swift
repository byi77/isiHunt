import Foundation

/// Texte des Kontos. Die Saetze stammen aus `AuthSystem.ts` und
/// `AccountScene.ts` (Erststart-Fassung - die App kennt keinen Weg ins Menue
/// ohne Konto, also ist jeder Besuch des Konto-Bildschirms ein Erststart).
///
/// Im Core statt in der App, weil `AccountFlow` sie erzeugt und die Tests sie
/// gegen das Web pruefen. Umlaute als Escapes (CLAUDE.md "Sprache").
public enum AccountText {
    // MARK: AuthSystem.ts

    public static let invalidSignInAlias = "Alias: \(AccountConfig.aliasMinLength)-\(AccountConfig.aliasMaxLength) Zeichen, nur a-z, 0-9, - und _"
    public static let invalidSignUp = "Name: \(AccountConfig.aliasMinLength)-\(AccountConfig.aliasMaxLength) Zeichen, nur Buchstaben/Zahlen und h\u{00F6}chstens \(PlayerName.maxDigits) Zahlen; dazu ein \(AccountConfig.pinLength)-stelliger PIN erforderlich."
    public static let signInFallback = "Alias oder Zugang ung\u{00FC}ltig"
    public static let signUpFallback = "Profil konnte nicht angelegt werden"
    public static let notConfigured = "Kein Online-Dienst eingerichtet"

    public static func throttled(seconds: Int) -> String {
        "Zu viele Fehlversuche. Bitte in \(seconds) Sekunden erneut versuchen."
    }

    /// TS `readableAuthError`.
    public static func readableAuthError(_ message: String, fallback: String) -> String {
        let normalized = message.lowercased()
        if normalized.contains("email not confirmed") {
            return "Profil noch nicht freigeschaltet: In Supabase \u{201E}Confirm email\u{201C} ausschalten und das Profil danach neu anlegen."
        }
        if normalized.contains("invalid login credentials") {
            return "Alias oder Zugang ist nicht korrekt."
        }
        if normalized.contains("email address") && normalized.contains("invalid") {
            return "Alias-Login im Backend ist noch nicht korrekt konfiguriert."
        }
        return message.isEmpty ? fallback : message
    }

    // MARK: AccountScene.ts (Erststart)

    public static let signUpWelcome = "Erstelle dein Profil mit Name und PIN. Danach startet deine erste Jagd."
    public static let signInWelcome = "Melde dich mit deinem Namen und deiner PIN an. Danach geht es zur Jagd."
    public static let signUpHint = "Hier legst du dein erstes Profil an. Daf\u{00FC}r brauchst du Internet."
    public static let signInHint = "Gib deinen Namen und deine PIN ein. Dann tippe auf EINLOGGEN.\nNoch kein Profil? Tippe unten auf NEUES ANLEGEN."
    public static let signInMissing = "Bitte gib deinen Namen und deine PIN ein. Dann tippe auf EINLOGGEN."
    public static let signInChecking = "Anmeldung wird gepr\u{00FC}ft ..."
    public static let signInFailed = "Einloggen hat nicht geklappt. Pr\u{00FC}fe deinen Namen und deine PIN und versuche es noch einmal.\nNoch kein Profil? Tippe auf NEUES ANLEGEN."
    public static let signInOffline = "Zum Einloggen brauchst du Internet. Bitte verbinde dein Ger\u{00E4}t und versuche es dann noch einmal."
    public static let firstProfileOffline = "F\u{00FC}r das erste Profil brauchst du Internet. Verbinde dein Ger\u{00E4}t und versuche es dann noch einmal."
    public static let signUpInvalid = "Bitte einen Namen mit Buchstaben/Zahlen (h\u{00F6}chstens \(PlayerName.maxDigits) Zahlen), einen \(AccountConfig.pinLength)-stelligen PIN und die Wiederholung korrekt eingeben."
    public static let signUpCreating = "Profil wird angelegt ..."
    public static let signUpWithoutSession = "Profil angelegt, aber noch nicht freigeschaltet. Bitte \u{201E}Confirm email\u{201C} in Supabase ausschalten und das Profil danach neu anlegen."
    public static let profileLoading = "Gemeinsames Profil wird geladen ..."

    // MARK: ProfileScene.ts

    public static let signOutOffline = "Offline-Abmeldung nicht m\u{00F6}glich. Bitte stelle eine Internetverbindung her."

    // Namensaenderung (`ProfileScene.saveProfile`). Das Web schreibt hier
    // "naechsten"/"geprueft" ohne Umlaute; die App zeigt sie wie ueberall.
    public static let nameRule = "Buchstaben und Zahlen \u{00B7} max. \(PlayerName.maxDigits) Zahlen"
    public static let nameMissing = "Bitte gib einen Namen ein."
    public static let renameTaken = "Dieser Spielername ist bereits vergeben."
    public static let renameSavedOffline = "Offline gespeichert. Beim n\u{00E4}chsten Online-Abgleich wird der Name gepr\u{00FC}ft."
    public static let renamePending = "Offline-Name wartet auf den n\u{00E4}chsten Online-Abgleich."
    /// Wortlaut der Serverpruefung in `update_profile_identity` (Phase 2.34),
    /// hier vor dem Senden geprueft.
    public static let renameInvalid = "Name: \(AccountConfig.aliasMinLength)-\(AccountConfig.aliasMaxLength) Zeichen, nur Buchstaben/Zahlen und h\u{00F6}chstens \(PlayerName.maxDigits) Zahlen"

    // MARK: Nur nativ - Namensaenderung

    public static let renameWorking = "Name wird gepr\u{00FC}ft ..."
    public static let renameConfirmTitle = "Namen \u{00E4}ndern?"
    /// Der Name ist zugleich der Login (Phase 2.8/2.9): Wer das nicht weiss,
    /// steht auf dem naechsten Geraet mit dem alten Namen vor "falscher Name
    /// oder PIN".
    public static func renameConfirmDetail(name: String) -> String {
        "Du hei\u{00DF}t dann \u{201E}\(name)\u{201C} - auch in der Bestenliste. Auf anderen Ger\u{00E4}ten meldest du dich ab jetzt mit diesem Namen an; deine PIN bleibt gleich."
    }
    public static let renameUnreachable = "Keine Verbindung zum Server. Dein Name wurde nicht ge\u{00E4}ndert - versuche es noch einmal."
    /// Nach abgebrochener Wartezeit kann der Server schon umbenannt haben. Ein
    /// zweiter Versuch ist gefahrlos: Der eigene Name gilt als frei.
    public static let renameTimeout = "Der Server hat nicht rechtzeitig geantwortet. Ob dein Name schon ge\u{00E4}ndert ist, ist unklar - bitte versuche es noch einmal."
    public static func pendingNameRejected(name: String) -> String {
        "Dein offline gew\u{00E4}hlter Name \u{201E}\(name)\u{201C} wurde vom Server abgelehnt. Es bleibt bei deinem bisherigen Namen."
    }

    // MARK: Nur nativ - Konto loeschen (Apple 5.1.1(v), Phase 2.73)

    public static let deleteTitle = "Konto endg\u{00FC}ltig l\u{00F6}schen?"
    public static let deleteDetail = "Dein Profil, dein Fortschritt, deine M\u{00FC}nzen, K\u{00E4}ufe und Bestenlisten-Eintr\u{00E4}ge werden auf dem Server gel\u{00F6}scht. Das l\u{00E4}sst sich nicht r\u{00FC}ckg\u{00E4}ngig machen. Dein Name wird danach f\u{00FC}r andere frei."
    public static func deletePrompt(alias: String) -> String {
        "Tippe zur Best\u{00E4}tigung deinen Namen \u{201E}\(alias)\u{201C} ein."
    }
    public static let deleteWorking = "Konto wird gel\u{00F6}scht ..."
    public static let deleteDone = "Dein Konto wurde gel\u{00F6}scht. Du kannst jederzeit ein neues Profil anlegen."
    public static let deleteNameMismatch = "Der eingegebene Name passt nicht zu deinem Konto. Es wurde nichts gel\u{00F6}scht."
    public static let deleteOffline = "Zum L\u{00F6}schen brauchst du Internet. Dein Konto wurde nicht gel\u{00F6}scht."
    public static let deleteUnreachable = "Keine Verbindung zum Server. Dein Konto wurde nicht gel\u{00F6}scht - versuche es noch einmal."
    /// Ehrlich statt beruhigend: Nach einer abgebrochenen Wartezeit kann der
    /// Server schon geloescht haben. Ein zweiter Versuch ist gefahrlos, weil
    /// die Loeschung auf dem Server wiederholbar ist.
    public static let deleteTimeout = "Der Server hat nicht rechtzeitig geantwortet. Ob dein Konto schon gel\u{00F6}scht ist, ist unklar - bitte versuche es noch einmal."
    public static let deleteAdminBlocked = "Admin-Konten lassen sich nicht in der App l\u{00F6}schen."

    // MARK: Nur nativ - verstaendliche Fassungen roher Server-Meldungen

    /// Das Web zeigt bei der Registrierung und beim Profilabruf die rohe
    /// Antwort an ("User already registered", "Profilstand laden:
    /// Zeitueberschreitung"). Die App uebersetzt die bekannten Faelle; alles
    /// Unbekannte geht unveraendert durch, damit ein Fehlerbericht die echte
    /// Meldung traegt.
    public static let nameTaken = "Dieser Name ist schon vergeben. Melde dich an oder w\u{00E4}hle einen anderen Namen."
    public static let rateLimited = "Zu viele Versuche. Bitte kurz warten und dann noch einmal versuchen."
    public static let serverTimeout = "Der Server antwortet gerade nicht. Bitte versuche es gleich noch einmal."
    public static let unreachable = "Keine Verbindung zum Server. Pr\u{00FC}fe dein Internet und versuche es noch einmal."
    public static let invalidResponse = "Der Server hat unerwartet geantwortet. Bitte versuche es sp\u{00E4}ter noch einmal."
    public static let sessionLost = "Deine Anmeldung ist abgelaufen. Bitte melde dich neu an."

    public static func friendly(_ message: String) -> String {
        let normalized = message.lowercased()
        if normalized.contains("user already registered")
            || normalized.contains("spielername bereits vergeben")
            || normalized.contains("name ist bereits vergeben")
        {
            return nameTaken
        }
        if normalized.contains("for security purposes") || normalized.contains("rate limit") {
            return rateLimited
        }
        return message
    }
}
