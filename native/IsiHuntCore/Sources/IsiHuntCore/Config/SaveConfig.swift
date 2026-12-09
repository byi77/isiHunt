import Foundation

/// Zahlen und Schluessel der Spielstand-Persistenz.
///
/// Die Kurven-Konstanten sind eingefroren: Sie gehoeren zu alten Versionen und
/// duerfen nie an die heutige Balance angepasst werden, sonst rechnet eine
/// Migration anders als damals (siehe `SaveSystem.migrate`).
public enum SaveConfig {
    /// Stand der Effekt-Voreinstellung (`EFFECTS_DEFAULT_REVISION`, ADR-0041).
    public static let effectsDefaultRevision = 1

    /// Fenster, in dem der Client einen Tagesschluessel noch fuer plausibel
    /// haelt (`DAILY_KEY_TOLERANCE_MS` in `src/config/backend.ts`).
    public static let dailyKeyToleranceMs: Double = 24 * 60 * 60 * 1_000

    // MARK: Speicherschluessel (neben `GameConfig.saveKey`)

    public static let testProfileKey = "isihunt.admin-test-profile.v1"
    public static let testProfileBackupKey = "isihunt.admin-test-profile-backup.v1"
    public static let cloudAccessTokenKey = "isihunt.cloud-access-token.v1"
    public static let legacySaveBackupKey = "isihunt.pre-v9-save-backup.v1"

    // MARK: Testprofil

    /// Muenzen des lokalen Wartungs-Testprofils.
    public static let testProfileCoins = 99_999

    // MARK: Capability-Token

    /// Laenge des lokalen Save-Tokens in Bytes (64 Hexzeichen).
    public static let cloudAccessTokenBytes = 32
    public static let cloudAccessTokenHexLength = 64

    // MARK: Eingefrorene XP-Kurven alter Versionen

    /// Version 1: `floor(80 * level^1.45)`.
    public static let legacyV1XpBase: Double = 80
    public static let legacyV1XpExponent: Double = 1.45
    /// Version 6: `floor(750 * sqrt(level) + 8 * level^1.25)`.
    public static let legacyV6XpSqrtFactor: Double = 750
    public static let legacyV6XpPowFactor: Double = 8
    public static let legacyV6XpExponent: Double = 1.25

    // MARK: Migrationsstufen (SAVE_VERSION, in der die Aenderung eintrat)

    public static let versionNewXpCurveV6: Int = 2
    public static let versionCoinsMerge: Int = 4
    public static let versionLevelCoins: Int = 5
    public static let versionXpCurveV7: Int = 7
    public static let versionShopShapes: Int = 8
}
