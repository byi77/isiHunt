import Foundation

/// Serien- und Punkteregeln der Web-Version (ScoreSystem.ts), ohne Darstellung.
struct ScoreModel {
    private(set) var score = 0
    private(set) var series = 0
    private(set) var holdProgress = 0
    private(set) var bestSeries = 0
    private(set) var missed = 0
    private(set) var collected = [Int](repeating: 0, count: Rarities.all.count)
    private var graceLeftMs: Double = 0
    private var rescueUsed = false

    var multiplier: Double { Config.multiplier(series: series) }

    mutating func tick(dtMs: Double) {
        guard series > 0 || holdProgress > 0 else { return }
        graceLeftMs -= dtMs
        guard graceLeftMs <= 0 else { return }
        // Wiedergeburt: einmal pro Run rettet eine lange Serie ein verpasstes Fenster.
        if series >= Config.seriesRescueMinCombo && !rescueUsed {
            rescueUsed = true
            graceLeftMs = Config.comboGraceMs * Config.seriesRescueGraceMultiplier
        } else {
            series = 0
            holdProgress = 0
        }
    }

    /// Gibt die vergebenen Punkte zurueck. Der Multiplikator zaehlt den aktuellen Fang schon mit.
    mutating func registerCatch(rarityIndex: Int, crit: Bool) -> Int {
        if rarityIndex >= Config.seriesRaisingMinRarity {
            series += 1
        } else {
            holdProgress += 1
            if holdProgress >= Config.seriesHoldCatchesPerStep {
                holdProgress = 0
                series += 1
            }
        }
        graceLeftMs = Config.comboGraceMs
        bestSeries = max(bestSeries, series)
        collected[rarityIndex] += 1
        let base = Double(Rarities.all[rarityIndex].points) * multiplier
        let points = Int((base * (crit ? Config.critMultiplier : 1)).rounded())
        score += points
        return points
    }

    mutating func registerMiss() { missed += 1 }
}
