import CryptoKit
import Foundation

/// Anmeldung mit Apple oder Google (SOCIAL_LOGIN_PLAN.md).
///
/// Apple und Google liefern nur die Identitaet; Spielername, Fortschritt und
/// `is_admin` haengen weiter allein an `auth.users.id`. Hier stehen die
/// Teile ohne Darstellung: welcher Anbieter, welches Token, welcher Nonce und
/// was aus einer Absage wird. Die Blaetter von Apple und Google oeffnet die
/// App (`SocialCredentialProvider`).
public enum SocialProvider: String, Sendable, CaseIterable, Equatable {
    case apple
    case google

    /// So nennt Supabase den Anbieter (`app_metadata.providers`,
    /// `auth.identities.provider`).
    public var supabaseName: String { rawValue }

    public var displayName: String {
        switch self {
        case .apple: "Apple"
        case .google: "Google"
        }
    }
}

/// Was ein Anbieterblatt zurueckgibt - genug fuer `signInWithIdToken`.
public struct SocialCredential: Sendable, Equatable {
    public let provider: SocialProvider
    public let idToken: String
    /// Der **Rohwert** des Nonce. Der Anbieter hat dessen SHA-256 bekommen;
    /// Supabase hasht den Rohwert selbst und vergleicht (GoTrue
    /// `token_oidc.go`, `IdTokenGrant`).
    public let rawNonce: String?
    /// Google: Supabase prueft damit `at_hash`, falls das Token es traegt.
    public let accessToken: String?
    /// Apple: einmaliger Code, den die Edge-Funktion `delete-account` gegen
    /// ein Token zum Widerruf tauscht. Nur beim Loeschen gebraucht.
    public let authorizationCode: String?

    public init(provider: SocialProvider, idToken: String, rawNonce: String?, accessToken: String? = nil,
                authorizationCode: String? = nil)
    {
        self.provider = provider
        self.idToken = idToken
        self.rawNonce = rawNonce
        self.accessToken = accessToken
        self.authorizationCode = authorizationCode
    }
}

/// Der Nonce gegen Wiederverwendung abgefangener Tokens.
///
/// Warum dieselbe Form fuer Apple und Google: GoTrue vergleicht
/// `sha256_hex(uebergebener Wert)` mit dem `nonce`-Claim des Tokens - fuer
/// beide Anbieter im selben Code. Bekommt der Anbieter also den Hash und
/// Supabase den Rohwert, passt es ohne "Skip nonce check" im Dashboard.
/// GoogleSignIn kann seit 9.0.0 einen eigenen Nonce uebergeben.
public enum SocialNonce {
    private static let alphabet = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._")

    /// Zufaelliger Rohwert aus dem System-Zufall (`SystemRandomNumberGenerator`
    /// ist kryptografisch sicher).
    public static func random(length: Int = SocialLoginConfig.nonceLength) -> String {
        var generator = SystemRandomNumberGenerator()
        return String((0..<Swift.max(1, length)).map { _ in alphabet.randomElement(using: &generator)! })
    }

    /// SHA-256 als kleingeschriebenes Hex - wie Go `fmt.Sprintf("%x", ...)`.
    public static func sha256Hex(_ raw: String) -> String {
        SHA256.hash(data: Data(raw.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

/// Warum ein Anbieterblatt kein Token lieferte.
public enum SocialAuthFailure: Error, Sendable, Equatable {
    /// Der Spieler hat das Blatt geschlossen - kein Fehler, keine Meldung.
    case canceled
    /// Der Build kennt den Anbieter nicht (Google ohne Client-ID).
    case notConfigured
    /// Das Blatt meldet etwas anderes; der Text geht in den Fehlerbericht.
    case failed(String)
}

/// Ergebnis einer Anmeldung mit Apple oder Google.
public enum SocialSignInOutcome: Sendable, Equatable {
    /// Das Konto hat ein Profil - es geht ins Menue.
    case signedIn(SignedIn)
    /// Erste Anmeldung: Die Sitzung steht, aber ohne Profil. Erst der
    /// Namensschritt legt es an (ADR-0026: ohne Profil kein Spiel).
    case needsPlayerName(AccountSession)
}

/// Wie der Start ausgeht.
public enum StartupResolution: Sendable, Equatable {
    /// Zur Anmeldung - mit Grund, falls einer zu sagen ist.
    case signedOut(AccountFailure?)
    case signedIn(AccountSession)
    /// Sitzung ohne Profil: Der Namensschritt wurde abgebrochen oder die App
    /// beendet, bevor er fertig war.
    case needsPlayerName(AccountSession)
}

/// Ergebnis einer erfolgreichen Kontoloeschung.
public struct AccountDeletion: Sendable, Equatable {
    /// `nil`: Das Konto war nicht mit Apple verbunden. `false`: geloescht,
    /// aber der Widerruf bei Apple ging nicht durch - der Spieler muss die
    /// Verbindung selbst in den Einstellungen entfernen (TN3194).
    public let appleRevoked: Bool?

    public init(appleRevoked: Bool?) {
        self.appleRevoked = appleRevoked
    }
}

/// Zahlen der Anmeldung mit Apple und Google.
public enum SocialLoginConfig {
    /// Laenge des Nonce-Rohwerts. 32 Zeichen aus 65 ergeben gut 190 Bit -
    /// erraten ist ausgeschlossen, und der Wert passt in jede Anfrage.
    public static let nonceLength = 32
    /// Edge-Funktion fuer Loeschen samt Apple-Widerruf (Phase 2.78).
    public static let deleteFunction = "delete-account"
    /// Loescht beim Abbruch des Namensschritts den Nutzer ohne Profil
    /// (Phase 2.80).
    public static let abandonFunction = "abandon_social_signup"
    /// So heisst die Name+PIN-Anmeldung bei Supabase.
    public static let pinProviderName = "email"
}

/// Texte der Anmeldung mit Apple und Google. Umlaute als Escapes.
public enum SocialLoginText {
    public static let welcome = "Melde dich mit Apple oder Google an. Danach w\u{00E4}hlst du deinen Spielernamen."
    public static let hint = "Mit Apple oder Google musst du dir nichts merken. F\u{00FC}r die Anmeldung brauchst du Internet."
    public static let pinLink = "Mit Name und PIN"
    public static let backToSocial = "Zur\u{00FC}ck zu Apple und Google"
    public static let offline = "Zum Anmelden brauchst du Internet. Bitte verbinde dein Ger\u{00E4}t und versuche es dann noch einmal."
    public static let googleMissing = "Anmeldung mit Google ist in dieser Version noch nicht eingerichtet."

    public static func checking(_ provider: SocialProvider) -> String {
        "Anmeldung mit \(provider.displayName) wird gepr\u{00FC}ft ..."
    }

    public static func notConfigured(_ provider: SocialProvider) -> String {
        "Anmeldung mit \(provider.displayName) ist in dieser Version noch nicht eingerichtet."
    }

    /// Mit der Meldung des Servers bzw. Blatts: Ein Fehlerbericht soll den
    /// echten Grund tragen.
    public static func failed(_ provider: SocialProvider, detail: String) -> String {
        let base = "Anmeldung mit \(provider.displayName) hat nicht geklappt. Bitte versuche es noch einmal."
        return detail.isEmpty ? base : "\(base)\n(\(detail))"
    }

    // MARK: Namensschritt

    public static let nameTitle = "W\u{00C4}HLE DEINEN SPIELERNAMEN"
    public static let nameDetail = "So hei\u{00DF}t du in der Bestenliste und in Duellen. \u{00C4}ndern kannst du ihn sp\u{00E4}ter im Profil."
    public static let nameConfirm = "Los geht's"
    public static let nameCancel = "Abbrechen"
    public static let nameChecking = "Name wird gepr\u{00FC}ft ..."
    public static let nameOffline = "F\u{00FC}r dein Profil brauchst du Internet. Verbinde dein Ger\u{00E4}t und versuche es dann noch einmal."

    // MARK: Optionen -> Konto

    public static let connectedTitle = "Anmelden mit"
    public static let pinName = "Name und PIN"

    public static func connect(_ provider: SocialProvider) -> String {
        "Mit \(provider.displayName) verbinden"
    }

    public static func linking(_ provider: SocialProvider) -> String {
        "Verbindung mit \(provider.displayName) wird hergestellt ..."
    }

    public static func linked(_ provider: SocialProvider) -> String {
        "Mit \(provider.displayName) verbunden. Du kannst dich ab jetzt auch damit anmelden."
    }

    public static func linkTaken(_ provider: SocialProvider) -> String {
        "Dieses \(provider.displayName)-Konto geh\u{00F6}rt schon zu einem anderen isiHunt-Profil."
    }

    public static let linkDisabled = "Verbinden ist auf dem Server noch nicht freigeschaltet."
    public static let linkOffline = "Zum Verbinden brauchst du Internet."

    // MARK: Loeschen und Widerruf (TN3194)

    public static let deleteAppleHint = "Nach dem Tippen auf \u{201E}L\u{00F6}schen\u{201C} best\u{00E4}tigst du kurz mit Apple - so wird auch die Anmeldung mit Apple getrennt."
    public static let deleteAppleCanceled = "Ohne Best\u{00E4}tigung mit Apple wurde nichts gel\u{00F6}scht."
    public static let deleteRevokeFailed = "Dein Konto wurde gel\u{00F6}scht. Die Verbindung zu Apple lie\u{00DF} sich nicht trennen - entferne isiHunt bitte selbst unter Einstellungen > Apple-Account > Anmelden mit Apple."
    public static let appleRevoked = "Die Anmeldung mit Apple wurde in den Einstellungen entfernt. Bitte melde dich neu an."
}
