import Foundation

/// Zahlen der Outbox und des Fortschritts-Uploads (Phase 4b, ADR-0046).
///
/// Jede Zahl spiegelt eine Konstante aus `ProgressSyncSystem.ts`,
/// `CloudSystem.ts` oder `src/config/backend.ts`. Weichen sie ab, haetten Web
/// und App zwei Meinungen darueber, wann ein Lauf aufgegeben wird -
/// `SyncFixtureTests` vergleicht sie deshalb mit dem TypeScript-Code.
public enum SyncConfig {
    // MARK: Laufereignisse (`ProgressSyncSystem.ts`)

    /// `OUTBOX_MAX_EVENTS`: So viele dauerhaft abgelehnte Laeufe hebt die
    /// Quarantaene auf. Sie ist Diagnose, kein Speicher - aeltere fallen raus.
    public static let quarantineMaxEvents = 64
    /// `OUTBOX_MAX_BYTES`: Ein Ereignis, das groesser ist, ist kaputt und wird
    /// gar nicht erst abgelegt.
    public static let maxStoredEventBytes = 256 * 1_024

    // MARK: Bot-Siege (`ProgressSyncSystem.ts`, `config/backend.ts`)

    /// `BOT_VICTORY_MAX_PENDING`: Mehr unbestaetigte Siege deuten auf einen
    /// Defekt hin. Bewusst kleiner als die 24 offenen Matches, die der Server
    /// je Konto aufhebt (ADR-0024) - die Grenze ist eine Anzahl, kein Alter.
    public static let botVictoryMaxPending = 16
    /// `BOT_VICTORY_MAX_FAILED_ATTEMPTS`: erfolglose Durchlaeufe in Folge, bis
    /// die Warteschlange aufgibt und in die Quarantaene wandert.
    public static let botVictoryMaxFailedAttempts = 240
    /// `BOT_MATCH_START_RETRY_DELAYS_MS`: Ohne Match-ID gibt es keine
    /// nachlieferbare Siegpraemie; der Start wird deshalb kurz wiederholt.
    public static let botMatchStartRetryDelaysMs: [Double] = [400, 1_200]

    // MARK: Bestwert (`CloudSystem.ts`)

    /// `MAX_BELEG_VERSUCHE`: So oft darf ein Bestwert am fehlenden Laufbeleg
    /// scheitern, bevor er das Feld raeumt - ein Bestwert ist ersetzbar.
    public static let bestScoreMaxEvidenceAttempts = 5

    // MARK: Plausibilitaet eines abgelegten Ereignisses (`isProgressEvent`)

    /// Grenzen, ab denen ein gespeichertes Ereignis als beschaedigt gilt. Sie
    /// liegen weit ueber jedem spielbaren Wert und sind nur ein Schutz gegen
    /// kaputte Speicherinhalte, keine Spielregel.
    public enum EventLimits {
        public static let idMinLength = 16
        public static let idMaxLength = 64
        public static let worldIdMaxLength = 32
        public static let maxScore = 10_000_000
        public static let maxCombo = 10_000
        public static let maxXp = 10_000_000
        public static let maxDurationMs: Double = 120_000
        public static let maxEndlessRound = 10_000
        public static let maxEndlessTalentRank: Double = 5
        public static let maxCoins = 10_000_000
        public static let maxTalentPoints = 10_000
        public static let maxPerRarity = 632
        public static let maxAchievements = 64
        public static let maxAchievementIdLength = 64
        public static let sessionIdLength = 36
    }
}
