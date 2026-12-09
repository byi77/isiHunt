import Foundation

/// Lokaler Duell-Modus - Port von `src/config/challenge.ts`.
///
/// Drei Fairness-Regeln: gleicher Seed fuer alle, temporaere Talente aus
/// demselben Budget, keine normale Progression (Bot-Sieg ist die Ausnahme).
public enum ChallengeConfig {
    public static let defaultPlayerCount = 2
    public static let minPlayerCount = 2
    public static let maxPlayerCount = 4

    /// Laenge eines Duell-Durchgangs. Mehr Zeit heisst weniger Streuung - das
    /// Ergebnis soll Koennen abbilden statt Glueck.
    public static let durationMs: Double = 90_000

    /// Punktebudget fuer den temporaeren Talent-Build vor einem Duell.
    public static let duelTalentPointBudget = 10
    /// Zeit fuer die Talentvergabe vor dem Start bzw. einem Rematch.
    public static let duelTalentDraftDurationMs: Double = 20_000

    /// Anzeigenamen der Spieler. Reihenfolge = Spielreihenfolge.
    public static let playerLabels = ["Spieler 1", "Spieler 2", "Spieler 3", "Spieler 4"]

    public static func playerLabel(_ index: Int) -> String {
        playerLabels.indices.contains(index) ? playerLabels[index] : "Spieler \(index + 1)"
    }

    public static let botDefaultDifficulty: BotDifficulty = .normal

    /// Bot-Leistung im Verhaeltnis zur echten Spielerleistung (1 = gleichauf).
    public static func botDifficultyRatio(_ difficulty: BotDifficulty) -> Double {
        switch difficulty {
        case .easy: 0.72
        case .normal: 0.96
        case .hard: 1.04
        }
    }

    /// Modulo-Basis fuer die deterministische Bot-Streuung aus dem Seed-Hash.
    public static let botNoiseModulo = 13
    /// Verschiebt den Modulo-Rest auf ein symmetrisches Intervall um 0.
    public static let botNoiseOffset = 6
    /// Teiler, der den Streuungsschritt auf einen Prozentanteil skaliert.
    public static let botNoiseScale: Double = 100
}
