import Foundation

/// Regeln fuer sichtbare Spielernamen - Port von `src/config/playerName.ts`.
public enum PlayerName {
    /// `PLAYER_NAME_MAX_LENGTH` aus `src/config/backend.ts`.
    public static let maxLength = 16
    /// Maximale Anzahl von Ziffern in einem sichtbaren Namen.
    public static let maxDigits = 4

    private static func isAsciiLetter(_ scalar: Unicode.Scalar) -> Bool {
        (scalar.value >= 65 && scalar.value <= 90) || (scalar.value >= 97 && scalar.value <= 122)
    }

    private static func isAsciiDigit(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value >= 48 && scalar.value <= 57
    }

    /// Prueft einen bereits getrimmten Namen, ohne ihn zu veraendern.
    public static func isValid(_ value: String, minimumLength: Int = 1) -> Bool {
        let scalars = value.unicodeScalars
        // JS `length` zaehlt UTF-16-Einheiten; erlaubt sind nur ASCII-Zeichen,
        // fuer die beide Zaehlweisen gleich sind.
        let length = value.utf16.count
        return length >= minimumLength && length <= maxLength
            && scalars.allSatisfy { isAsciiLetter($0) || isAsciiDigit($0) }
            && scalars.filter(isAsciiDigit).count <= maxDigits
    }

    /// Bereinigt einen Namen auf die gemeinsame Spielregel: nur ASCII-Buchstaben
    /// und -Ziffern, hoechstens vier Ziffern, ein fuehrender Buchstabe gross.
    public static func sanitize(_ raw: String) -> String {
        var digits = 0
        var kept = String.UnicodeScalarView()
        for scalar in raw.unicodeScalars {
            if isAsciiDigit(scalar) {
                if digits >= maxDigits { continue }
                digits += 1
            } else if !isAsciiLetter(scalar) {
                continue
            }
            kept.append(scalar)
        }
        let filtered = String(String(kept).prefix(maxLength))
        guard let first = filtered.unicodeScalars.first else { return "" }
        guard isAsciiLetter(first) else { return filtered }
        return String(first).uppercased() + filtered.dropFirst()
    }
}
