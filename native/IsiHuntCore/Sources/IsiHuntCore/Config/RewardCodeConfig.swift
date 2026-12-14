import Foundation

/// Zahlen der Belohnungscodes (Phase 4c) - aus `src/systems/RewardCodeSystem.ts`
/// und `src/scenes/RewardCodeScene.ts`. Die verbindlichen Grenzen (HMAC,
/// Ratenbremse, Paketinhalt) setzt der Server; das hier ist nur Eingabe und
/// Ablage auf dem Geraet.
public enum RewardCodeConfig {
    /// `REWARD_CODE_LENGTH` - zwoelf Ziffern, fuehrende Nullen zaehlen mit.
    public static let codeLength = 12
    /// Anzeige in Vierergruppen (`1234-5678-9012`).
    public static let groupSize = 4
    public static let groupSeparator: Character = "-"
    /// `maxLength` des Eingabefelds: zwoelf Ziffern und zwei Striche.
    public static var displayLength: Int { codeLength + (codeLength - 1) / groupSize }
    /// Sichtbare Endziffern in Protokollen (`redactRewardCode`).
    public static let redactedSuffixLength = 4

    /// `PENDING_REDEMPTION_PREFIX` - derselbe Name wie im Web, je Konto.
    public static let pendingKeyPrefix = "isihunt.pending-reward-redemption.v1."

    /// Form der Request-ID wie `isRewardRequestId`: UUID Version 4,
    /// Variante 1 - dieselbe Pruefung macht die Edge-Funktion.
    public static let requestIdGroupLengths = [8, 4, 4, 4, 12]
    public static let requestIdVersion: Character = "4"
    public static let requestIdVariants: Set<String> = ["8", "9", "a", "b"]

    /// Name der Edge-Funktion (`CloudSystem.redeemRewardCode`).
    public static let redeemFunction = "redeem-reward-code"
}
