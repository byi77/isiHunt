import CoreGraphics

/// Alle Werte der Kernrunde, 1:1 aus der Web-Version uebernommen
/// (src/config/GameConfig.ts, rarities.ts, balance-data.json).
///
/// Warum 1:1: Der Prototyp soll Engine gegen Engine vergleichen. Wer hier
/// Balancing aendert, misst danach ein anderes Spiel und nicht mehr die Engine.
enum Config {
    // Spielfeld in logischen Pixeln, wie in der Web-Version.
    static let gameWidth: CGFloat = 720
    static let minGameHeight: CGFloat = 1280
    static let paddingTop: CGFloat = 170
    static let paddingBottom: CGFloat = 120
    static let paddingSide: CGFloat = 60

    static let runDurationMs: Double = 90_000
    static let countdownSteps = 3
    static let countdownStepMs: Double = 700
    static let countdownPopMs: Double = 260
    static let countdownPopScale: CGFloat = 1.6

    // Figur
    static let playerBaseSpeed: CGFloat = 620
    static let playerAccelResponse: CGFloat = 14
    static let playerCollectRadius: CGFloat = 46
    static let playerBodyRadius: CGFloat = 22
    static let pointerDeadzone: CGFloat = 6
    static let pointerThrottleDistance: CGFloat = 90
    static let pointerThrottleMin: CGFloat = 0.15
    static let agilityBlendMs: Double = 250
    static let agilityBlendRate: Double = 5
    /// Serien-Agilitaet: ab Serie, Tempofaktor, Beschleunigung. Absteigend sortiert.
    static let agility: [(minSeries: Int, speed: CGFloat, accel: CGFloat)] = [
        (35, 1.15, 21), (20, 1.12, 19), (10, 1.08, 17), (5, 1.04, 15.5),
    ]

    // Spawns
    static let spawnIntervalMs: Double = 620
    static let spawnRampFactor: Double = 0.55
    static let spawnJitter: ClosedRange<Double> = 0.8...1.2
    static let maxActive = 14
    static let spawnCandidates = 12
    static let spawnMinDistance: CGFloat = 150
    static let telegraphMs: Double = 420
    static let telegraphTailMs: Double = 120
    /// Ab dieser Seltenheit (rare) kuendigt eine Vorwarnung das Relikt an.
    static let telegraphMinRarity = 3

    // Relikte
    static let fadeOutMs: Double = 700
    static let fadeMinScale: CGFloat = 0.75
    static let spawnPopMs: Double = 220
    static let collectAnimMs: Double = 160
    static let collectAnimScale: CGFloat = 1.6
    static let arcGap: CGFloat = 15
    static let arcUrgentRatio: Double = 0.25

    // Serie und Punkte
    static let comboGraceMs: Double = 900
    static let seriesRaisingMinRarity = 2
    static let seriesHoldCatchesPerStep = 5
    static let seriesRescueMinCombo = 6
    static let seriesRescueGraceMultiplier: Double = 2
    static let critChance = 0.02
    static let critMultiplier: Double = 3
    /// Ab dieser Seltenheit (epic) faellt die Haptik kraeftiger aus.
    static let strongHapticMinRarity = 4

    // Darstellung und Messung
    static let preferredFps = 120
    /// Ein einzelner Frame ueber dieser Dauer wuerde die Simulation springen lassen.
    static let maxFrameDtSeconds: Double = 0.1
    /// Ruckler = Frame laenger als das 1,5-Fache des Medians, wie FrameRateMeter.ts.
    static let hitchFactor: Double = 1.5
    static let backgroundStarCount = 90
    static let resultTapLockMs: Double = 800

    /// Multiplikator nach ganzzahliger Serie (ScoreSystem.ts multiplierForCombo).
    static func multiplier(series: Int) -> Double {
        switch series {
        case ..<2: return 1
        case 2...3: return 1.5
        case 4...6: return 2.2
        case 7...10: return 3.2
        case 11...15: return 4.5
        default: return 6 + Double(series - 16) * 0.25
        }
    }

    /// Spielfeldhoehe wie GameConfig.ts: hohe Handys bekommen mehr Feld statt Raender.
    static func gameHeight(forAspect aspect: CGFloat) -> CGFloat {
        max(minGameHeight, (aspect * gameWidth).rounded())
    }
}
