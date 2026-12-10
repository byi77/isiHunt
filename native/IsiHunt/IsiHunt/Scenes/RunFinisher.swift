import Foundation
import IsiHuntCore

/// Was der Ergebnisbildschirm von einem gewerteten Run zeigt.
struct RunSummary {
    let worldName: String
    let stats: RunStats
    let progression: ProgressionResult
    let bestScore: Int
    let levelProgress: LevelProgress
    /// Ob der Spielstand wirklich im Speicher steht (SaveSystem `save` meldet es).
    let saved: Bool
    let frameStats: String
}

/// Rundenende eines Solo-Runs - `GameScene.ts endRun()`, Solo-Zweig.
///
/// Die Praemien werden hier verrechnet, nicht erst im Ergebnisbildschirm:
/// Von hier gehen dieselben Zahlen in den Spielstand (und ab Phase 4 in die
/// Cloud). Ein spaeter aufgeschlagener Bonus waere reine Anzeige.
enum RunFinisher {
    static func finish(
        scoring: ScoreSystem, world: WorldDef, totalMs: Double, frameStats: String,
        saveSystem: SaveSystem = .shared, now: Date = Date()
    ) -> RunSummary {
        let raw = scoring.toRunStats(worldId: world.id)
        let bonus = RunBonusSystem.calculate(collected: raw.collected, bestCombo: raw.bestCombo)
        var stats = raw
        stats.score = raw.score + bonus.score
        stats.xpGained = raw.xpGained + bonus.xp
        stats.bonus = bonus
        stats.durationMs = totalMs
        stats.completedAt = JSDate.isoString(ms: now.timeIntervalSince1970 * 1000)

        // Genau ein Schreibvorgang je Run (CLAUDE.md "Der Spielstand wird
        // einmal pro Run geschrieben"): laden, verrechnen, speichern.
        var save = saveSystem.load()
        let progression = ProgressionSystem.applyRun(stats, to: &save, now: now)
        let saved = saveSystem.save(save)

        return RunSummary(
            worldName: world.name,
            stats: stats,
            progression: progression,
            bestScore: save.bestScore,
            levelProgress: ProgressionSystem.getLevelProgress(save),
            saved: saved,
            frameStats: frameStats
        )
    }
}
