import Foundation

/// Zahlen des Kontos und des Profilabgleichs (Phase 4a).
///
/// Jeder Wert spiegelt eine Konstante des Web-Spiels. Weicht einer ab, haben
/// Web und App zwei Meinungen ueber dieselbe Regel - beim Namen etwa koennte
/// die App ein Konto anlegen, mit dem sich das Web nicht anmelden laesst.
/// `AccountFixtureTests` vergleicht deshalb jede Zahl mit dem TypeScript-Code.
public enum AccountConfig {
    // MARK: Name und PIN (`src/systems/AuthSystem.ts`)

    public static let aliasMinLength = 3
    public static let aliasMaxLength = 16
    public static let pinLength = 6

    /// Supabase weist reservierte Testdomains wie `.invalid` als E-Mail zurueck;
    /// ohne gueltige Backend-URL nimmt das Web deshalb diese Domain.
    public static let fallbackAuthDomain = "example.com"

    // MARK: Fehlversuchsbremse (`AUTH_MAX_ATTEMPTS` und Fenster)

    public static let authMaxAttempts = 5
    public static let authFailureWindowMs: Double = 15 * 60 * 1_000
    public static let authLockoutMs: Double = 5 * 60 * 1_000

    // MARK: Netz (`src/config/backend.ts`)

    /// `BACKEND_TIMEOUT_MS`: lang genug fuer Mobilfunk, kurz genug, dass sich
    /// das Spiel nicht kaputt anfuehlt.
    public static let backendTimeoutMs: Double = 5_000
    /// `SYNC_MIN_INTERVAL_MS`: Mindestabstand zweier Abgleiche bei Rueckkehr
    /// ins Menue - sonst erzeugt Herumtippen einen Aufrufsturm.
    public static let syncMinIntervalMs: Double = 30_000
    /// `SYNC_RETRY_DELAYS_MS`: Wartezeiten nach einem gescheiterten Profilabruf.
    public static let syncRetryDelaysMs: [Double] = [5_000, 15_000, 60_000]

    // MARK: Start (`src/scenes/BootScene.ts`)

    /// Wie lange der Start auf eine abgelaufene Sitzung wartet, die erst
    /// erneuert werden muss. Danach geht es ohne sie weiter - zur Anmeldung.
    public static let startupSessionTimeoutOnlineMs: Double = 1_500
    public static let startupSessionTimeoutOfflineMs: Double = 250

    // MARK: Konto loeschen (`delete_own_account`, Phase 2.73)

    /// Laenger als `backendTimeoutMs`: Die Loeschung raeumt rund zwanzig
    /// Tabellen in einer Transaktion. Eine abgebrochene Wartezeit laesst offen,
    /// ob geloescht wurde - die soll nicht schon an einem langsamen Netz
    /// entstehen.
    public static let deleteAccountTimeoutMs: Double = 15_000
}
