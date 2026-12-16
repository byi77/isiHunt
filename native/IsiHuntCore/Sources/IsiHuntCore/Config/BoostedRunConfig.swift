import Foundation

/// Zahlen und Namen der XP-Bonusrunden und Laufeffekte (Phase 2.60/2.64) -
/// aus `src/systems/CloudSystem.ts` und `src/systems/BoostedRunSession.ts`.
/// Die verbindlichen Regeln (Abbuchung, Faktor, Frist, genau einmal buchen)
/// setzt der Server; hier stehen nur Aufruf und Ablage auf dem Geraet.
public enum BoostedRunConfig {
    /// Edge-Funktion fuer Start, Abschluss, Abbruch und Laufeffekte.
    public static let function = "boosted-run"
    /// Der Server nimmt nur Solo an (`boost_run_attempts.mode`, Phase 2.60).
    public static let mode = "solo"

    /// Gleicher Name wie `START_KEY`/`FINISH_KEY` im Web, dazu je Konto: Ein
    /// offener Auftrag gehoert dem Konto, das ihn ausgeloest hat.
    public static let pendingStartKeyPrefix = "isihunt.boosted-run-start.v1."
    public static let pendingFinishKeyPrefix = "isihunt.boosted-run-finish.v1."

    // MARK: Bonusrechte lesen (`fetchBoostBalance`)

    public static let boostsTable = "profile_boosts"
    public static let boostsColumns = "factor, remaining_applications, created_at"
    public static let activeStatus = "active"

    /// `Math.max(1, factor)`: ein Faktor unter 1 waere eine Strafe, keine
    /// Bonusrunde - der Server erlaubt ohnehin nur 1.25 bis 2.
    public static let minimumFactor = 1.0
    /// `formatFactor`: zwei Nachkommastellen, deutsche Schreibweise.
    public static let factorDisplayScale = 100.0
}
