import Foundation

/// Abbildung Spielername + PIN auf Supabase-Auth - Port der reinen Teile von
/// `src/systems/AuthSystem.ts`.
///
/// Supabase kennt beim Passwortlogin E-Mail oder Telefonnummer, aber keinen
/// freien Benutzernamen. Das Web bildet den Namen deshalb auf eine nicht
/// zustellbare Adresse `<name klein>@<Host der Backend-URL>` ab und nimmt die
/// PIN als Passwort. Die App muss **genau** diese Adresse treffen: Eine andere
/// Schreibweise waere fuer Supabase ein anderes Konto, und jedes Web-Konto
/// stuende nativ vor "falscher Name oder PIN".
public enum AccountRules {
    /// JS `String.prototype.trim`: WhiteSpace und LineTerminator nach
    /// ECMAScript. Bewusst nicht `CharacterSet.whitespacesAndNewlines` - das
    /// enthaelt U+0085, das JS stehen laesst.
    private static let jsWhitespace: Set<UInt32> = [
        0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20, 0xA0, 0x1680,
        0x2000, 0x2001, 0x2002, 0x2003, 0x2004, 0x2005, 0x2006, 0x2007, 0x2008, 0x2009, 0x200A,
        0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF,
    ]

    static func jsTrim(_ value: String) -> String {
        let scalars = Array(value.unicodeScalars)
        guard let first = scalars.firstIndex(where: { !jsWhitespace.contains($0.value) }),
            let last = scalars.lastIndex(where: { !jsWhitespace.contains($0.value) })
        else { return "" }
        var view = String.UnicodeScalarView()
        view.append(contentsOf: scalars[first...last])
        return String(view)
    }

    /// TS `normalizeAlias`: `trim().toLowerCase()`.
    public static func normalizeAlias(_ value: String) -> String {
        jsTrim(value).lowercased()
    }

    /// Anmelden: die alte, weitere Regel (`a-z`, Ziffern, `-`, `_`). Aeltere
    /// Konten tragen solche Namen; die strengere Regel fuer neue Profile darf
    /// sie nicht aussperren.
    public static func isValidAlias(_ value: String) -> Bool {
        let length = value.utf16.count
        return length >= AccountConfig.aliasMinLength && length <= AccountConfig.aliasMaxLength
            && value.unicodeScalars.allSatisfy { scalar in
                switch scalar.value {
                case 0x61...0x7A, 0x30...0x39, 0x2D, 0x5F: true
                default: false
                }
            }
    }

    /// Registrieren: die Spielernamenregel (`isValidPlayerName(value, 3)`).
    public static func isValidNewAlias(_ value: String) -> Bool {
        PlayerName.isValid(value, minimumLength: AccountConfig.aliasMinLength)
    }

    /// Genau sechs ASCII-Ziffern - JS `\d` kennt keine anderen Ziffern.
    public static func isValidPin(_ value: String) -> Bool {
        value.unicodeScalars.count == AccountConfig.pinLength
            && value.unicodeScalars.allSatisfy { (0x30...0x39).contains($0.value) }
    }

    /// TS `aliasToAuthEmail`: Domain ist der Host der Backend-URL
    /// (`new URL(...).hostname`, also klein und ohne Port), sonst die
    /// Ersatzdomain.
    public static func authEmail(alias: String, backendURL: String) -> String {
        let host = URL(string: backendURL)?.host(percentEncoded: false)?.lowercased() ?? ""
        let domain = host.isEmpty ? AccountConfig.fallbackAuthDomain : host
        return "\(normalizeAlias(alias))@\(domain)"
    }

    /// Konto loeschen: Der eingetippte Name muss zum Konto passen - gross,
    /// klein und Leerraum am Rand zaehlen nicht, wie beim Anmelden. Ein Konto
    /// ohne bekannten Namen kann nichts vergleichen; dort genuegt die
    /// Rueckfrage.
    public static func deletionConfirmed(_ input: String, alias: String?) -> Bool {
        guard let alias, !normalizeAlias(alias).isEmpty else { return true }
        return normalizeAlias(input) == normalizeAlias(alias)
    }

    /// Der Name, unter dem das Konto erscheint und den "Konto loeschen"
    /// verlangt: der Spielername aus dem Profil, sonst (Profil noch nicht
    /// geladen) der Login-Alias eines Name+PIN-Kontos. Bei Apple/Google gibt
    /// es keinen sinnvollen Ersatz - die Adresse ist ggf. eine
    /// Weiterleitungsadresse.
    public static func displayName(profileName: String, session: AccountSession) -> String? {
        let name = PlayerName.sanitize(profileName)
        if !name.isEmpty { return name }
        return session.isPinAccount ? session.alias : nil
    }

    /// TS `currentAlias`: der in den Metadaten hinterlegte Alias, sonst der
    /// Teil der internen Adresse vor dem `@`.
    public static func displayAlias(metadataAlias: String?, email: String?) -> String? {
        if let metadataAlias, !metadataAlias.isEmpty { return metadataAlias }
        guard let email else { return nil }
        return email.split(separator: "@", omittingEmptySubsequences: false).first.map(String.init)
    }
}
