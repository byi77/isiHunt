import Foundation

/// Die Kennzahlen der Profilseite - Port der Rechnungen aus
/// `ProfileScene.ts` (Block STATISTIKEN) und `src/ui/format.ts`.
///
/// Im Core statt in der App, damit Fixtures aus dem echten TS-Code sie
/// pruefen; das Zahlenformat (Tausenderpunkt) setzt erst die Oberflaeche.
public struct ProfileStatistics: Sendable, Equatable {
    public let totalRuns: Int
    public let playTime: String
    public let totalScore: Int
    /// `Math.round(totalScore / totalRuns)`, ohne Runs 0.
    public let averageScore: Int
    /// Summe aller gefangenen Relikte (`Object.values(save.collected)`).
    public let totalRelics: Int
    public let bestCombo: Int
    public let totalCoinsEarned: Int
    public let coinsSpent: Int

    public init(_ save: SaveData) {
        totalRuns = save.totalRuns
        playTime = ProfileRules.formatPlayTime(save.totalPlayTimeMs)
        totalScore = save.totalScore
        averageScore = save.totalRuns > 0
            ? ProfileRules.jsRound(Double(save.totalScore) / Double(save.totalRuns)) : 0
        totalRelics = RarityId.allCases.reduce(0) { $0 + save.collected[$1] }
        bestCombo = save.bestCombo
        totalCoinsEarned = save.totalCoinsEarned
        coinsSpent = save.coinsSpent
    }
}

public enum ProfileRules {
    /// JS `Math.round`: halbe Werte runden Richtung plus unendlich. Swifts
    /// `rounded()` rundet von null weg - fuer negative Haelften anders.
    static func jsRound(_ value: Double) -> Int {
        guard value.isFinite else { return 0 }
        let floor = value.rounded(.down)
        return Int(value - floor >= 0.5 ? floor + 1 : floor)
    }

    /// TS `formatPlayTime`. Nicht endliche Werte gelten als 0 - das Web
    /// zeigte "NaN Sek.", `Int(_:)` stuerzte ab; `reconcile` laesst ohnehin
    /// keine solchen Werte in den Spielstand.
    public static func formatPlayTime(_ milliseconds: Double) -> String {
        let safe = milliseconds.isFinite ? Swift.max(0, milliseconds) : 0
        let totalSeconds = Int((safe / ProfileConfig.msPerSecond).rounded(.down))
        let totalMinutes = totalSeconds / ProfileConfig.secondsPerMinute
        let hours = totalMinutes / ProfileConfig.minutesPerHour
        let minutes = totalMinutes % ProfileConfig.minutesPerHour
        let seconds = totalSeconds % ProfileConfig.secondsPerMinute
        if hours > 0 { return "\(hours) Std. \(minutes) Min." }
        if minutes > 0 { return "\(minutes) Min. \(seconds) Sek." }
        return "\(seconds) Sek."
    }

    /// Der Name, den `update_profile_identity` speichern wird - oder `nil`,
    /// wenn der Server ihn ablehnen muesste (3-16 Zeichen, nur ASCII-Buchstaben
    /// und -Ziffern, hoechstens vier Ziffern; Phase 2.34). Die Eingabe ist im
    /// Feld schon bereinigt; hier zaehlt nur noch die Mindestlaenge, die
    /// `PlayerName.sanitize` nicht kennt.
    public static func renameTarget(_ raw: String) -> String? {
        let name = PlayerName.sanitize(raw)
        return PlayerName.isValid(name, minimumLength: AccountConfig.aliasMinLength) ? name : nil
    }

    /// Die Sitzung, wie `update_profile_identity` sie auf dem Server
    /// hinterlaesst: `user_metadata.alias` und der Teil der Adresse vor dem
    /// `@` werden der kleingeschriebene Name, die Domain bleibt. Eine Adresse
    /// ohne `@` laesst der Server stehen - hier ebenso. Ab Phase 2.78 gilt das
    /// nur fuer Name+PIN-Konten: Eine Apple- oder Google-Adresse ist kein
    /// Login und bleibt.
    public static func renamedSession(_ session: AccountSession, name: String) -> AccountSession {
        guard session.isPinAccount else { return session }
        let alias = name.lowercased()
        var email = session.email
        if let current = session.email, let at = current.firstIndex(of: "@") {
            email = alias + current[at...]
        }
        return AccountSession(userId: session.userId, metadataAlias: alias, email: email, expiresAt: session.expiresAt,
                              providers: session.providers, appleUserId: session.appleUserId)
    }
}
