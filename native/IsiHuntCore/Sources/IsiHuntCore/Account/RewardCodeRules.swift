import Foundation

/// Bestaetigte Einloesung - `RewardRedemptionResult` aus `CloudSystem.ts`.
public struct RewardRedemptionReceipt: Sendable, Equatable {
    public let redemptionId: String
    public let requestId: String
    public let packageVersion: Int
    public let grants: [RewardGrant]
    public let profileRevision: String

    public init(redemptionId: String, requestId: String, packageVersion: Int,
                grants: [RewardGrant], profileRevision: String)
    {
        self.redemptionId = redemptionId
        self.requestId = requestId
        self.packageVersion = packageVersion
        self.grants = grants
        self.profileRevision = profileRevision
    }

    /// Bonusrunden und Laufeffekte wendet erst ein Rundenstart an - in der
    /// App noch nicht (siehe `RewardCodeText.boostsNotNative`).
    public var containsRunBoosts: Bool {
        grants.contains { grant in
            switch grant {
            case .xpRunBoost, .runEffectBoost: true
            default: false
            }
        }
    }
}

/// Ein vor dem Netzaufruf abgelegter Versuch - `PendingRewardRedemption`.
public struct PendingRewardRedemption: Codable, Sendable, Equatable {
    public let code: String
    public let requestId: String

    public init(code: String, requestId: String) {
        self.code = code
        self.requestId = requestId
    }
}

/// Wie die Antwort der Edge-Funktion zu lesen ist.
public enum RewardRedemptionAnswer: Sendable, Equatable {
    case redeemed(RewardRedemptionReceipt)
    /// Bekannte, endgueltige Absage des Servers. Derselbe Code bringt mit
    /// diesem Konto nie etwas anderes.
    case finalRejection(code: String)
    /// Ratenbremse (`rate_limited`) - spaeter erneut, mit derselben Anfrage.
    case rateLimited
    /// Sitzung fehlt oder ist abgelaufen (`unauthorized`).
    case unauthorized
    /// Alles andere: unbekannter Code, `retryable: true`, kaputte Antwort.
    /// Der Versuch bleibt vorgemerkt.
    case retryable(code: String?)
}

/// Regeln der Belohnungscodes - Port von `RewardCodeSystem.ts`,
/// `RewardRedemptionContract.ts`, `normalizeRewardRedemption` und der
/// Eingabeformatierung aus `RewardCodeScene.ts`.
public enum RewardCodeRules {
    /// JavaScript `\d` ist nur 0-9. `Character.isNumber` naehme auch
    /// arabisch-indische oder Vollbreiten-Ziffern an, die der Server ablehnt.
    static func isAsciiDigit(_ scalar: Unicode.Scalar) -> Bool {
        ("0"..."9").contains(scalar)
    }

    /// TS `normalizeRewardCode`: Leerzeichen und Bindestriche fallen weg,
    /// danach muessen genau zwoelf Ziffern stehen.
    public static func normalize(_ value: String) -> String? {
        let scalars = value.unicodeScalars.filter { $0 != " " && $0 != "-" }
        guard scalars.count == RewardCodeConfig.codeLength, scalars.allSatisfy(isAsciiDigit) else { return nil }
        return String(String.UnicodeScalarView(scalars))
    }

    /// TS `formatRewardCode`: `1234-5678-9012`.
    public static func format(_ value: String) -> String? {
        normalize(value).map(grouped)
    }

    /// Ziffern in Vierergruppen - ohne Strich am Ende.
    static func grouped(_ digits: String) -> String {
        var result = ""
        for (index, character) in digits.enumerated() {
            if index > 0, index % RewardCodeConfig.groupSize == 0 { result.append(RewardCodeConfig.groupSeparator) }
            result.append(character)
        }
        return result
    }

    /// Eingabefeld wie `RewardCodeScene.ts` bei jedem `input`: nur Ziffern,
    /// hoechstens zwoelf, Striche nach jeder vollen Vierergruppe, auf die
    /// noch eine Ziffer folgt.
    public static func displayInput(_ value: String) -> String {
        let digits = String(String.UnicodeScalarView(value.unicodeScalars.filter(isAsciiDigit)))
        return grouped(String(digits.prefix(RewardCodeConfig.codeLength)))
    }

    /// TS `redactRewardCode` - der volle Code gehoert in kein Protokoll.
    public static func redact(_ value: String) -> String {
        let normalized = String(String.UnicodeScalarView(value.unicodeScalars.filter { $0 != " " && $0 != "-" }))
        let hidden = "\u{2022}\u{2022}\u{2022}\u{2022}"
        guard normalized.count >= RewardCodeConfig.redactedSuffixLength else { return hidden }
        return "\(hidden)-\(hidden)-\(normalized.suffix(RewardCodeConfig.redactedSuffixLength))"
    }

    /// TS `isRewardRequestId`: UUID Version 4, Variante 1.
    public static func isRequestId(_ value: String) -> Bool {
        let parts = value.split(separator: "-", omittingEmptySubsequences: false)
        let lengths = RewardCodeConfig.requestIdGroupLengths
        guard parts.count == lengths.count,
            zip(parts, lengths).allSatisfy({ $0.count == $1 && $0.unicodeScalars.allSatisfy(\.properties.isASCIIHexDigit) })
        else { return false }
        guard parts[2].first == RewardCodeConfig.requestIdVersion, let variant = parts[3].first?.lowercased(),
            RewardCodeConfig.requestIdVariants.contains(variant)
        else { return false }
        return true
    }

    // MARK: Antwort lesen

    /// `RawJSON` als Eingabe der Whitelist-Pruefung aus `RewardPackageSystem`.
    static func packageJSON(_ raw: RawJSON) -> PackageJSON {
        switch raw {
        case .null: .null
        case .bool(let value): .bool(value)
        case .number(let value): .number(value)
        case .string(let value): .string(value)
        case .array(let items): .array(items.map(packageJSON))
        case .object(let fields): .object(fields.mapValues(packageJSON))
        }
    }

    /// TS `normalizeRewardRedemption`: nur eine vollstaendige Antwort mit
    /// gueltigem Paket zaehlt als Beleg.
    public static func receipt(_ raw: RawJSON?) -> RewardRedemptionReceipt? {
        guard case .object(let value)? = raw,
            case .string(let redemptionId)? = value["redemptionId"],
            case .string(let requestId)? = value["requestId"],
            case .number(let version)? = value["packageVersion"], version.isFinite,
            version == version.rounded(.towardZero), let packageVersion = Int(exactly: version),
            case .string(let profileRevision)? = value["profileRevision"]
        else { return nil }
        let package = PackageJSON.object([
            "version": .number(version),
            "grants": value["grants"].map(packageJSON) ?? .null,
        ])
        guard case .valid(let validated) = RewardPackageSystem.validateRewardPackage(package) else { return nil }
        return RewardRedemptionReceipt(redemptionId: redemptionId, requestId: requestId,
                                       packageVersion: packageVersion, grants: validated.grants,
                                       profileRevision: profileRevision)
    }

    /// Endgueltige Absagen aus `redeem_reward_code_internal` (Phase 2.58)
    /// und der Edge-Funktion. Sie gelten nur, wenn der Server sie selbst mit
    /// `retryable: false` meldet: `unavailable` kommt auch mit `true` (kein
    /// Profilstand, fehlendes Geheimnis) - das ist ein Serverproblem, kein
    /// verbrauchter Code (CLAUDE.md "Wiederkehrende Fallen", ARCHITECTURE 8.3).
    public static let finalRejectionCodes: Set<String> = ["unavailable", "already_redeemed", "invalid_request"]

    /// Liest eine Antwort der Edge-Funktion. Alles, was nicht ausdruecklich
    /// erkannt ist, bleibt wiederholbar: Ein faelschlich behaltener Versuch
    /// kostet einen Tipp, ein faelschlich verworfener die Belohnung.
    public static func classify(_ response: FunctionResponse) -> RewardRedemptionAnswer {
        let body = response.body
        if response.isSuccess {
            if let receipt = receipt(body) { return .redeemed(receipt) }
            return .retryable(code: nil)
        }
        let code: String?
        if case .string(let text)? = body?["code"] { code = text } else { code = nil }
        switch code {
        case "rate_limited"?:
            return .rateLimited
        case "unauthorized"?:
            return .unauthorized
        case let known? where finalRejectionCodes.contains(known) && body?["retryable"] == .bool(false):
            return .finalRejection(code: known)
        default:
            return .retryable(code: code)
        }
    }
}
