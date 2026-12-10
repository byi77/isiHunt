import Foundation

/// Liefert das Delta je Frame so, wie Phaser es den Szenen gibt
/// (`TimeStep.smoothDelta`, Vorgabewerte - `src/main.ts` setzt keinen
/// `fps`-Block).
///
/// Warum nachgebaut statt das rohe Delta: Die Regeln in IsiHuntCore wurden
/// gegen Phasers Delta abgestimmt. Ein einzelner langer Frame (Kontextwechsel,
/// Systemdialog) springt dort nicht durch die Simulation, sondern wird durch
/// den letzten vernuenftigen Wert ersetzt; der Rest wird ueber zehn Frames
/// gemittelt. Ohne das liefe ein Relikt nach einem Ruckler durch die Wand.
struct FrameClock {
    private var history = Array(repeating: FrameClockConfig.targetDeltaMs, count: FrameClockConfig.historyLength)
    private var index = 0
    private var lastTime: TimeInterval?

    /// Nach Pause oder Hintergrund: Die Wartezeit ist kein Frame.
    mutating func reset() {
        lastTime = nil
    }

    /// - Returns: (geglaettetes Delta, rohes Delta) in ms, oder nil im ersten Frame.
    mutating func tick(_ currentTime: TimeInterval) -> (smoothed: Double, raw: Double)? {
        defer { lastTime = currentTime }
        guard let last = lastTime else { return nil }
        let raw = Swift.max(0, (currentTime - last) * 1000)

        var delta = raw
        if delta > FrameClockConfig.maxSaneDeltaMs {
            // Wahrscheinlich Kontextverlust - der letzte vernuenftige Wert gilt.
            delta = Swift.min(history[index], FrameClockConfig.maxSaneDeltaMs)
        }
        history[index] = delta
        index = (index + 1) % history.count
        let average = history.reduce(0, +) / Double(history.count)
        return (average, raw)
    }
}

/// Bildraten-Kennzahlen eines Runs - dieselben wie `PerformanceSystem.ts`
/// und der SpriteKit-Prototyp, damit die Engines vergleichbar bleiben.
struct FrameStats {
    private var durationsMs: [Double] = []

    mutating func record(rawMs: Double) {
        durationsMs.append(rawMs)
    }

    var summary: String {
        guard !durationsMs.isEmpty else { return "keine Frames gemessen" }
        let sorted = durationsMs.sorted()
        let p95 = sorted[Swift.min(sorted.count - 1, Int(Double(sorted.count) * RunVisuals.p95Quantile))]
        let median = sorted[sorted.count / 2]
        let hitches = durationsMs.filter { $0 > median * RunVisuals.hitchFactor }.count
        let averageMs = durationsMs.reduce(0, +) / Double(durationsMs.count)
        let fps = averageMs > 0 ? 1000 / averageMs : 0
        return String(
            format: "%.0f fps \u{00B7} P95 %.1f ms \u{00B7} Ruckler %.1f %%",
            fps, p95, Double(hitches) / Double(durationsMs.count) * 100
        )
    }
}
