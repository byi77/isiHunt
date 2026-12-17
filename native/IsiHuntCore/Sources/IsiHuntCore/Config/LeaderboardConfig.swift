import Foundation

/// Zahlen der Bestenlisten (Phase 4c).
///
/// Jede Zahl spiegelt eine Stelle in `src/config/backend.ts`,
/// `CloudSystem.ts` (`fetchLeaderboard`, `fetchEndlessLeaderboard`,
/// `fetchDuelLeaderboard`) oder `LeaderboardScene.ts`. Weichen sie ab, zeigen
/// Web und App fuer dieselbe Serverantwort verschiedene Listen -
/// `LeaderboardFixtureTests` vergleicht sie deshalb mit dem TypeScript-Code.
public enum LeaderboardConfig {
    /// `LEADERBOARD_LIMIT`: So viele Eintraege fragt jede Liste an. Der Server
    /// deckelt selbst bei 100; mehr als zehn passen im Web nicht auf den Schirm.
    public static let limit = 10

    // MARK: Untergrenzen beim Lesen (`finiteNonNegative` und `Math.max`)

    /// Rang und Level beginnen bei 1 - eine 0 hiesse "kein Platz".
    public static let minRank: Double = 1
    public static let minLevel: Double = 1
    /// Eine Endlos-Serie hat mindestens eine Runde.
    public static let minRounds: Double = 1
    /// Untergrenze des Duell-Ratings - wie der Server sie beim Buchen haelt.
    public static let minDuelRating: Double = 100
    /// Startwert eines Duell-Ratings, falls das Feld ganz fehlt.
    public static let fallbackDuelRating: Double = 1_000

    /// Zeitzone der Tagesbestenliste (Phase 2.76): Der Tag endet fuer alle
    /// um Mitternacht in Berlin, nicht nach dem Kalender des Geraets - sonst
    /// saehen Spieler in verschiedenen Zeitzonen verschiedene "Heute"-Listen.
    /// Muss zu `'Europe/Berlin'` in `get_daily_leaderboard` passen.
    public static let dailyTimeZoneId = "Europe/Berlin"

    /// Gold fuer die ersten drei (`isPodium` bzw. `rank <= 3` im Web).
    public static let podiumSize = 3

    /// Serverantworten, bei denen ein erneuter Versuch nichts aendert.
    ///
    /// Eine Allowlist, keine Heuristik (CLAUDE.md "Ein error ... heisst nicht
    /// fachlich abgelehnt"): Alles, was hier nicht steht, gilt als
    /// voruebergehend und bekommt "Wiederholen". Die Listen-Funktionen selbst
    /// werfen keine fachlichen Fehler; dauerhaft ist nur, wenn die Funktion
    /// fehlt (PostgREST `PGRST202`, Schema aelter als die App) oder die
    /// Freigabe fuer `anon`/`authenticated` entzogen wurde.
    public static let permanentRejections = [
        "Could not find the function",
        "permission denied for function",
    ]
}
