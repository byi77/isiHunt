import Foundation

/// Zahlen und Vorlagen des Wartungsbereichs - aus `src/systems/CloudSystem.ts`
/// (`fetchAdminDashboard`, `adminBoostUser`, `createAdminRewardCodes`),
/// `src/scenes/AdminUsersScene.ts`, `AdminStatsScene.ts` und
/// `src/systems/RewardCampaignPresets.ts`.
///
/// Die verbindlichen Grenzen setzt der Server: `get_admin_dashboard` kappt
/// selbst bei 200 Zeilen, die Edge-Funktion `admin-reward-campaign` nimmt
/// hoechstens 1000 Codes, und jede Funktion prueft `profiles.is_admin`. Die
/// Werte hier sorgen nur dafuer, dass die App nichts schickt, was der Server
/// ohnehin abweisen muesste.
public enum AdminConfig {
    // MARK: Serverfunktionen

    public static let dashboardFunction = "get_admin_dashboard"
    public static let boostFunction = "admin_boost_user"
    public static let resetFunction = "admin_reset_user"
    public static let campaignFunction = "admin-reward-campaign"

    // MARK: Statistik

    /// `p_limit` wie im Web - zugleich die Obergrenze in `get_admin_dashboard`.
    public static let dashboardLimit = 200

    // MARK: Profil-Werkzeuge (`adminBoostUser`-Standardwerte)

    public static let boostLevel = 50
    public static let boostCoins = 50_000

    // MARK: Codekampagnen (`createAdminRewardCodes`)

    /// Wie `count < 1 || count > 1000` im Web und in der Edge-Funktion.
    public static let minCodeCount = 1
    public static let maxCodeCount = 1_000
    /// Hoechstens vier Ziffern im Feld - mehr waere immer ueber dem Maximum.
    public static let codeCountMaxDigits = 4
    /// Laufzeit einer neuen Kampagne ab jetzt: ein Jahr wie im Web.
    public static let campaignDurationMs: Double = 365 * 24 * 60 * 60 * 1_000
    /// Jedes Konto darf je Kampagne einen Code einloesen.
    public static let campaignAccountLimit = 1
    public static let campaignActiveStatus = "active"
    /// Status der Edge-Funktion ohne gueltige Sitzung (`unauthorized`).
    static let unauthorizedStatus = 401

    /// Version des Paketvertrags (`package.version` in den Vorlagen).
    static let packageVersion = 1
    /// Fuenf Solo-Runden je Bonusvorlage (`fiveRuns`).
    static let presetApplications = 5
    static let presetXpFactor = 1.3
    static let presetMinimumLevel = 50
    static let presetLevelCoins = 20_000
    static let presetCoins = 10_000

    /// Feste Vorlagen statt freier Paketbearbeitung, damit jeder erzeugte
    /// Code denselben Serververtrag durchlaeuft wie im Web.
    ///
    /// Abweichung: Das Web fuehrt die Magnet-Vorlage zweimal mit derselben
    /// Kennung (`magnetism_30_five_runs`) und demselben Paket. Hier steht sie
    /// einmal - zwei gleiche Knoepfe erzeugen nichts, was einer nicht kann.
    public static let presets: [AdminRewardPreset] = [
        AdminRewardPreset(
            id: "xp_30_five_runs", label: "+30% XP \u{00B7} 5 RUNS",
            description: "30% mehr XP fuer die naechsten fuenf Solo-Runden.",
            grants: [.xpRunBoost(factor: presetXpFactor, applications: presetApplications)]),
        AdminRewardPreset(
            id: "level_50_coins_20000", label: "LEVEL 50 + 20.000 C",
            description: "Hebt mindestens auf Level 50 und schreibt 20.000 Coins gut.",
            grants: [.minimumLevel(level: presetMinimumLevel), .coins(amount: presetLevelCoins)]),
        AdminRewardPreset(
            id: "speed_30_five_runs", label: "+30% TEMPO \u{00B7} 5 RUNS",
            description: "30% mehr Bewegungstempo fuer fuenf Solo-Runden.",
            grants: [.runEffectBoost(effect: .speed, factor: RewardCodes.runEffectFactor,
                                     applications: presetApplications)]),
        AdminRewardPreset(
            id: "magnetism_30_five_runs", label: "+30% MAGNET \u{00B7} 5 RUNS",
            description: "30% mehr Magnetismus fuer fuenf Solo-Runden.",
            grants: [.runEffectBoost(effect: .magnetism, factor: RewardCodes.runEffectFactor,
                                     applications: presetApplications)]),
        AdminRewardPreset(
            id: "combo_grace_30_five_runs", label: "+30% SERIENZEIT \u{00B7} 5 RUNS",
            description: "30% mehr Zeit bis zum Serienabbruch fuer fuenf Solo-Runden.",
            grants: [.runEffectBoost(effect: .comboGrace, factor: RewardCodes.runEffectFactor,
                                     applications: presetApplications)]),
        AdminRewardPreset(
            id: "coins_10000", label: "10.000 COINS",
            description: "Schreibt direkt 10.000 Coins gut.",
            grants: [.coins(amount: presetCoins)]),
        AdminRewardPreset(
            id: "shop_god_mode", label: "SHOP-GOD-MODUS",
            description: "Schaltet alle aktuell im serverseitigen Shop-Katalog gefuehrten Items frei.",
            grants: [.shopGodMode]),
    ]
}

/// Eine feste Codevorlage - `RewardCampaignPreset` aus dem Web.
public struct AdminRewardPreset: Sendable, Equatable, Identifiable {
    public let id: String
    public let label: String
    public let description: String
    public let package: RewardPackage

    init(id: String, label: String, description: String, grants: [RewardGrant]) {
        self.id = id
        self.label = label
        self.description = description
        package = RewardPackage(version: AdminConfig.packageVersion, grants: grants)
    }
}
