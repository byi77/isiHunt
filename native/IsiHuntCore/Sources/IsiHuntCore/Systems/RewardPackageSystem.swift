import Foundation

/// Sicherheitsvertrag fuer serverseitige Belohnungscodes - Werte aus
/// `src/config/rewardCodes.ts`.
///
/// Bewusst hier und nicht in `Config/`: Die Config-Dateien gehoeren zum
/// Fundament-Port, `rewardCodes.ts` ist dort noch nicht uebernommen. Sobald es
/// so weit ist, wandert dieser Block nach `Config/RewardCodes.swift`; die
/// Tests pruefen die Werte schon jetzt gegen TS.
public enum RewardCodes {
    public static let maxCoins = 100_000
    public static let maxLevel = 100
    public static let maxBoostApplications = 10
    public static let xpFactors: [Double] = [1.25, 1.3, 1.5, 2]
    /// Fester Faktor der Lauf-Effekt-Boosts (`factor: 1.3` in TS).
    public static let runEffectFactor = 1.3
    /// Mehr Belohnungen in einem Paket sind ungueltig.
    public static let maxGrantsPerPackage = 8
    public static let maxCosmeticIdLength = 64
}

/// Ein beliebiger JSON-Wert als Eingabe der Whitelist-Pruefung.
///
/// TS prueft ein `unknown`. Swift braucht dafuer einen Typ, der Zahlen,
/// Wahrheitswerte und Texte unterscheidet - `Any` aus `JSONSerialization`
/// tut das bei `NSNumber` nicht verlaesslich.
public indirect enum PackageJSON: Decodable, Equatable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([PackageJSON])
    case object([String: PackageJSON])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null; return }
        if let value = try? container.decode(Bool.self) { self = .bool(value); return }
        if let value = try? container.decode(Double.self) { self = .number(value); return }
        if let value = try? container.decode(String.self) { self = .string(value); return }
        if let value = try? container.decode([PackageJSON].self) { self = .array(value); return }
        self = .object(try container.decode([String: PackageJSON].self))
    }
}

public enum CosmeticGrantType: String, Codable, Sendable {
    case shipShape = "ship_shape"
    case shipColor = "ship_color"
    case shipAura = "ship_aura"
}

public enum RunEffectKind: String, Codable, Sendable {
    case speed
    case magnetism
    case comboGrace = "combo_grace"
}

public enum RewardGrant: Equatable, Sendable, Encodable {
    case coins(amount: Int)
    case cosmeticGrant(cosmeticType: CosmeticGrantType, cosmeticId: String)
    case minimumLevel(level: Int)
    case xpRunBoost(factor: Double, applications: Int)
    case runEffectBoost(effect: RunEffectKind, factor: Double, applications: Int)
    case shopGodMode

    private enum Keys: String, CodingKey {
        case type, amount, cosmeticType, cosmeticId, level, factor, applications, effect
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        switch self {
        case .coins(let amount):
            try c.encode("coins", forKey: .type)
            try c.encode(amount, forKey: .amount)
        case .cosmeticGrant(let cosmeticType, let cosmeticId):
            try c.encode("cosmetic_grant", forKey: .type)
            try c.encode(cosmeticType, forKey: .cosmeticType)
            try c.encode(cosmeticId, forKey: .cosmeticId)
        case .minimumLevel(let level):
            try c.encode("minimum_level", forKey: .type)
            try c.encode(level, forKey: .level)
        case .xpRunBoost(let factor, let applications):
            try c.encode("xp_run_boost", forKey: .type)
            try c.encode(factor, forKey: .factor)
            try c.encode(applications, forKey: .applications)
        case .runEffectBoost(let effect, let factor, let applications):
            try c.encode("run_effect_boost", forKey: .type)
            try c.encode(effect, forKey: .effect)
            try c.encode(factor, forKey: .factor)
            try c.encode(applications, forKey: .applications)
        case .shopGodMode:
            try c.encode("shop_god_mode", forKey: .type)
        }
    }
}

public struct RewardPackage: Equatable, Sendable, Encodable {
    public let version: Int
    public let grants: [RewardGrant]
}

public enum RewardPackageValidation: Equatable, Sendable {
    case valid(RewardPackage)
    /// Fehlercode wie in TS (`invalid_grants`, ...).
    case invalid(String)
}

/// Whitelist-Validator: Belohnungspakete duerfen keine freien Save-Patches
/// enthalten. Port von `src/systems/RewardPackageSystem.ts`.
public enum RewardPackageSystem {
    private static func integer(_ value: PackageJSON?) -> Int? {
        guard case .number(let number)? = value, number.isFinite, number == number.rounded(.towardZero) else {
            return nil
        }
        return Int(exactly: number)
    }

    /// Wie `/^[a-z0-9_-]{1,64}$/`.
    private static func isValidCosmeticId(_ id: String) -> Bool {
        let scalars = Array(id.unicodeScalars)
        guard (1...RewardCodes.maxCosmeticIdLength).contains(scalars.count) else { return false }
        return scalars.allSatisfy { scalar in
            ("a"..."z").contains(scalar) || ("0"..."9").contains(scalar) || scalar == "_" || scalar == "-"
        }
    }

    public static func validateRewardPackage(_ input: PackageJSON) -> RewardPackageValidation {
        guard case .object(let root) = input, let version = integer(root["version"]), version >= 1 else {
            return .invalid("invalid_package_version")
        }
        guard case .array(let rawGrants)? = root["grants"], !rawGrants.isEmpty,
            rawGrants.count <= RewardCodes.maxGrantsPerPackage
        else {
            return .invalid("invalid_grants")
        }

        var grants: [RewardGrant] = []
        for rawGrant in rawGrants {
            guard case .object(let grant) = rawGrant, case .string(let type)? = grant["type"] else {
                return .invalid("invalid_grant")
            }
            switch type {
            case "coins":
                guard let amount = integer(grant["amount"]), amount >= 1, amount <= RewardCodes.maxCoins else {
                    return .invalid("invalid_coin_grant")
                }
                grants.append(.coins(amount: amount))
            case "minimum_level":
                guard let level = integer(grant["level"]), level >= 1, level <= RewardCodes.maxLevel else {
                    return .invalid("invalid_level_grant")
                }
                grants.append(.minimumLevel(level: level))
            case "xp_run_boost":
                guard case .number(let factor)? = grant["factor"], RewardCodes.xpFactors.contains(factor),
                    let applications = integer(grant["applications"]), applications >= 1,
                    applications <= RewardCodes.maxBoostApplications
                else {
                    return .invalid("invalid_boost_grant")
                }
                grants.append(.xpRunBoost(factor: factor, applications: applications))
            case "run_effect_boost":
                guard case .string(let effectName)? = grant["effect"], let effect = RunEffectKind(rawValue: effectName),
                    case .number(let factor)? = grant["factor"], factor == RewardCodes.runEffectFactor,
                    let applications = integer(grant["applications"]), applications >= 1,
                    applications <= RewardCodes.maxBoostApplications
                else {
                    return .invalid("invalid_run_effect_boost")
                }
                grants.append(.runEffectBoost(effect: effect, factor: factor, applications: applications))
            case "shop_god_mode":
                grants.append(.shopGodMode)
            case "cosmetic_grant":
                guard case .string(let typeName)? = grant["cosmeticType"],
                    let cosmeticType = CosmeticGrantType(rawValue: typeName),
                    case .string(let cosmeticId)? = grant["cosmeticId"], isValidCosmeticId(cosmeticId)
                else {
                    return .invalid("invalid_cosmetic_grant")
                }
                grants.append(.cosmeticGrant(cosmeticType: cosmeticType, cosmeticId: cosmeticId))
            default:
                return .invalid("unknown_grant_type")
            }
        }
        return .valid(RewardPackage(version: version, grants: grants))
    }
}
