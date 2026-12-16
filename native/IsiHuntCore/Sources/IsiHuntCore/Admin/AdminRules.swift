import Foundation

/// Eine Zeile der serverseitig autorisierten Wartungsansicht -
/// `AdminUserStats` aus `CloudSystem.ts`.
public struct AdminUserStats: Sendable, Equatable {
    public let playerName: String
    public let level: Int
    public let totalRuns: Int
    public let totalPlayTimeMs: Double
    public let totalCoinsEarned: Int
    public let currentCoins: Int
    public let totalDailyRuns: Int
    public let totalXp: Int
    public let bestScore: Int
    public let bestCombo: Int
    public let achievementCount: Int
    public let updatedAt: String
}

/// Aggregierte Nutzung ohne private Spielstand-Rohdaten - `AdminDashboard`.
public struct AdminDashboard: Sendable, Equatable {
    public let profileCount: Int
    public let playedProfileCount: Int
    public let totalRuns: Int
    public let totalPlayTimeMs: Double
    public let totalCoinsEarned: Int
    public let totalCoinsHeld: Int
    public let totalDailyRuns: Int
    public let totalXp: Int
    public let totalAchievements: Int
    public let highestScore: Int
    public let users: [AdminUserStats]
}

/// Warum eine Wartungshandlung nicht durchging - mit dem Satz fuer die Anzeige.
public struct AdminFailure: Error, Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        /// Eingabe passt nicht; es wurde nichts gesendet.
        case validation
        /// Kein Netz.
        case offline
        /// Server zu langsam, Antwort unbrauchbar oder unbekannte Absage.
        case server
        /// Sitzung fehlt oder ist abgelaufen.
        case session
        /// Der Server kennt dieses Konto nicht als Wartungsadmin.
        case notAdmin
        /// Der Server hat die Handlung fachlich abgelehnt.
        case rejected
    }

    public let kind: Kind
    public let message: String

    public init(_ kind: Kind, _ message: String) {
        self.kind = kind
        self.message = message
    }
}

/// Regeln des Wartungsbereichs - Port von `normalizeAdminDashboard` und der
/// Eingabepruefungen aus `AdminUsersScene.ts`/`AdminRewardCodesScene.ts`.
public enum AdminRules {
    // MARK: Statistik lesen

    /// TS `finiteNonNegative`: Zahlen aus RPC-Antworten sind nicht
    /// vertrauenswuerdig. Wie `Number(value)` gelten `null` und `""` als 0,
    /// Zahltexte als ihre Zahl, alles andere faellt auf `fallback`.
    static func finiteNonNegative(_ value: RawJSON?, fallback: Double = 0) -> Double {
        let number: Double
        switch value {
        case .number(let raw)?: number = raw
        case .null?: number = 0
        case .bool(let flag)?: number = flag ? 1 : 0
        case .string(let text)?:
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            number = trimmed.isEmpty ? 0 : Double(trimmed) ?? .nan
        case .array?, .object?, nil: number = .nan
        }
        return number.isFinite ? Swift.max(0, number) : fallback
    }

    /// Ganzzahl fuer die Anzeige. Kein `Int(_:)` auf einen beliebigen Double:
    /// Das stuerzt ueber `Int.max` ab, ein kaputter Server-Wert darf das nicht.
    static func count(_ value: RawJSON?, fallback: Double = 0) -> Int {
        let number = finiteNonNegative(value, fallback: fallback).rounded(.towardZero)
        return number >= Double(Int.max) ? Int.max : Int(number)
    }

    /// TS `normalizeAdminDashboard`: Kaputte Userzeilen fallen weg, fehlende
    /// Zahlen werden 0, das Level mindestens 1. `nil`, wenn die Antwort kein
    /// Objekt ist.
    public static func normalizeDashboard(_ raw: RawJSON) -> AdminDashboard? {
        let value: RawJSON?
        if case .array(let rows) = raw { value = rows.first } else { value = raw }
        guard case .object(let dashboard)? = value else { return nil }

        var users: [AdminUserStats] = []
        if case .array(let entries)? = dashboard["users"] {
            for entry in entries {
                guard case .object(let user) = entry else { continue }
                let name: String
                if case .string(let text)? = user["playerName"] { name = text } else { name = AdminText.unnamed }
                let updatedAt: String
                if case .string(let text)? = user["updatedAt"] { updatedAt = text } else { updatedAt = "" }
                users.append(AdminUserStats(
                    playerName: name,
                    level: Swift.max(1, count(user["level"], fallback: 1)),
                    totalRuns: count(user["totalRuns"]),
                    totalPlayTimeMs: finiteNonNegative(user["totalPlayTimeMs"]),
                    totalCoinsEarned: count(user["totalCoinsEarned"]),
                    currentCoins: count(user["currentCoins"]),
                    totalDailyRuns: count(user["totalDailyRuns"]),
                    totalXp: count(user["totalXp"]),
                    bestScore: count(user["bestScore"]),
                    bestCombo: count(user["bestCombo"]),
                    achievementCount: count(user["achievementCount"]),
                    updatedAt: updatedAt))
            }
        }

        return AdminDashboard(
            profileCount: count(dashboard["profileCount"]),
            playedProfileCount: count(dashboard["playedProfileCount"]),
            totalRuns: count(dashboard["totalRuns"]),
            totalPlayTimeMs: finiteNonNegative(dashboard["totalPlayTimeMs"]),
            totalCoinsEarned: count(dashboard["totalCoinsEarned"]),
            totalCoinsHeld: count(dashboard["totalCoinsHeld"]),
            totalDailyRuns: count(dashboard["totalDailyRuns"]),
            totalXp: count(dashboard["totalXp"]),
            totalAchievements: count(dashboard["totalAchievements"]),
            highestScore: count(dashboard["highestScore"]),
            users: users)
    }

    // MARK: Eingaben

    /// Wie `alias.trim().toLowerCase()` vor `admin_boost_user`/`admin_reset_user`;
    /// `nil`, wenn nichts uebrig bleibt.
    public static func normalizeAlias(_ value: String) -> String? {
        let alias = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return alias.isEmpty ? nil : alias
    }

    /// Anzahl der Codes: nur ASCII-Ziffern, `minCodeCount...maxCodeCount`.
    ///
    /// Strenger als `Number(rawCount)` im Web, das auch `1e2` oder `5.0`
    /// annahm - das Feld bietet ohnehin nur den Ziffernblock an.
    public static func codeCount(_ value: String) -> Int? {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed.count <= AdminConfig.codeCountMaxDigits,
            trimmed.unicodeScalars.allSatisfy(RewardCodeRules.isAsciiDigit),
            let count = Int(trimmed),
            (AdminConfig.minCodeCount...AdminConfig.maxCodeCount).contains(count)
        else { return nil }
        return count
    }

    /// Eingabefeld der Anzahl: nur Ziffern, hoechstens vier.
    public static func displayCount(_ value: String) -> String {
        String(String(String.UnicodeScalarView(value.unicodeScalars.filter(RewardCodeRules.isAsciiDigit)))
            .prefix(AdminConfig.codeCountMaxDigits))
    }

    // MARK: Fehler einordnen

    /// Ein Funkloch ist kein "abgelehnt" (CLAUDE.md "Wiederkehrende Fallen").
    /// Absagen des Servers werden nach einer Allowlist der bekannten
    /// SQL-Meldungen gelesen; eine unbekannte Absage zeigt wie im Web den
    /// Text des Servers, gilt aber nicht als "kein Admin" - sonst verschwaende
    /// der Bereich schon bei einem Serverfehler.
    public static func failure(for error: Error) -> AdminFailure {
        switch error as? BackendFailure {
        case .unreachable?: AdminFailure(.offline, AdminText.offline)
        case .timeout?: AdminFailure(.server, AdminText.timeout)
        case .missingSession?: AdminFailure(.session, AccountText.sessionLost)
        case .notConfigured?: AdminFailure(.server, AccountText.notConfigured)
        case .invalidResponse?, nil: AdminFailure(.server, AccountText.invalidResponse)
        case .rejected(let message)?: rejection(message)
        }
    }

    static func rejection(_ message: String) -> AdminFailure {
        if message.contains(AdminText.serverNotAdmin) { return AdminFailure(.notAdmin, AdminText.notAdmin) }
        if message.contains(AdminText.serverProfileMissing) { return AdminFailure(.rejected, AdminText.profileMissing) }
        if message.contains(AdminText.serverProgressMissing) { return AdminFailure(.rejected, AdminText.progressMissing) }
        return AdminFailure(.server, message.isEmpty ? AccountText.invalidResponse : message)
    }

    // MARK: Codekampagne

    /// Das Paket als JSON fuer die Edge-Funktion - vorher durch dieselbe
    /// Whitelist wie im Web (`validateRewardPackage`). `nil` bei einer
    /// ungueltigen Vorlage.
    static func packageJSON(_ package: RewardPackage) -> RawJSON? {
        guard let data = try? JSONEncoder().encode(package),
            let raw = try? JSONDecoder().decode(RawJSON.self, from: data),
            case .valid = RewardPackageSystem.validateRewardPackage(RewardCodeRules.packageJSON(raw))
        else { return nil }
        return raw
    }

    /// `campaignId` aus der Antwort von `createCampaign`.
    static func campaignId(_ response: FunctionResponse) -> String? {
        guard response.isSuccess, case .string(let id)? = response.body?["campaignId"], !id.isEmpty else { return nil }
        return id
    }

    /// `codes` aus der Antwort von `generateCodes` - nur, wenn alle Eintraege
    /// Texte sind (wie `every((code) => typeof code === 'string')`).
    static func codes(_ response: FunctionResponse) -> [String]? {
        guard response.isSuccess, case .array(let items)? = response.body?["codes"] else { return nil }
        var codes: [String] = []
        for item in items {
            guard case .string(let code) = item else { return nil }
            codes.append(code)
        }
        return codes
    }
}
