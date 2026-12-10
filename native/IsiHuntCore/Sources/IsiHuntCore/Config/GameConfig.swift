import Foundation

/// Regelrelevante Konstanten aus `src/config/GameConfig.ts`.
///
/// Bewusst nur Spielzahlen: Layout-, Scroll- und Talent-Feedback-Werte
/// bleiben in der App, weil SpriteKit sie anders braucht als Phaser. Die
/// Serienspur steht hier, weil ihre Stufenwahl eine Regel ist
/// (`ScoreRules.trailTierForSeries`). Werte, die TS aus `balance.ts` weiterreicht, stehen in `Balance`.
public enum GameConfig {
    // MARK: Spielfeld

    /// Feste Breite der internen Hochformat-Aufloesung.
    public static let gameWidth: Double = 720
    /// Referenzhoehe; TS laesst die echte Hoehe mit dem Geraet wachsen.
    public static let designGameHeight: Double = 1280
    /// Sicherheitsrand, in dem keine Objekte spawnen (HUD oben, Daumen unten).
    public static let playfieldPaddingTop: Double = 170
    public static let playfieldPaddingBottom: Double = 120
    public static let playfieldPaddingX: Double = 60

    // MARK: Run

    /// Laenge eines Solo-Runs. Das Duell rechnet eigen (`ChallengeConfig`).
    public static let runDurationMs: Double = 90_000
    /// Countdown vor dem Start (3 - 2 - 1 - LOS).
    public static let countdownSteps = 3
    public static let countdownStepMs: Double = 700

    // MARK: Spielfigur

    /// Maximale Bewegungsgeschwindigkeit in Pixel/Sekunde.
    public static let playerBaseSpeed: Double = 620
    /// Wie schnell die Figur ihre Zielgeschwindigkeit erreicht (hoeher = direkter).
    public static let playerAccelResponse: Double = 14
    /// Radius, innerhalb dessen ein Objekt eingesammelt wird.
    public static let playerBaseCollectRadius: Double = 46
    /// Ab dieser Distanz zum Finger gilt "Ziel erreicht" - verhindert Zittern.
    public static let pointerDeadzone: Double = 6
    /// Distanz zum Finger, ab der volle Geschwindigkeit erreicht wird.
    public static let pointerThrottleDistance: Double = 90
    /// Mindesttempo nahe am Finger, damit die Figur nicht stehen bleibt.
    public static let pointerThrottleMin = 0.15
    /// Grundgeschwindigkeit des Magnet-Sogs in Pixel/Sekunde.
    public static let magnetPullSpeed: Double = 420

    // MARK: Spawning

    /// Grundintervall zwischen zwei Spawns.
    public static let spawnIntervalMs: Double = 620
    /// Am Ende des Runs ist das Intervall um diesen Faktor kuerzer (Endspurt).
    public static let spawnRampFactor = 0.55
    /// Obergrenze gleichzeitig aktiver Objekte.
    public static let maxActiveCollectibles = 14
    /// Mindestabstand eines neuen Spawns zur Figur - kein Gratis-Einsammeln.
    public static let spawnMinDistanceToPlayer: Double = 150
    /// Positionen je Spawn; es werden immer alle gezogen (Grund: SpawnSystem.ts).
    public static let spawnPositionCandidates = 12
    /// Streuung auf das Spawn-Intervall, damit der Takt nicht metronomisch wirkt.
    public static let spawnIntervalJitterMin = 0.8
    public static let spawnIntervalJitterMax = 1.2

    // MARK: Welten

    /// Hindernisse starten als seltene Warnung und bleiben bis zum Endspurt lesbar.
    public static let worldObstacleBaseChance = 0.03
    public static let worldObstacleEndChance = 0.08
    /// Bremsfelder: ein Fehler spuerbar, aber nicht runentscheidend.
    public static let worldBrakeDurationMs: Double = 700
    public static let worldBrakeFactor = 0.72
    /// Spaete Welten bestrafen einen Treffer mit kurzem Zeitverlust.
    public static let worldPenaltyMs: Double = 800
    /// Sperrzeit nach einem Hindernistreffer - kein Doppeltreffer im selben Anflug.
    public static let worldObstacleHitCooldownMs: Double = 950
    public static let worldInertiaFactor = 0.8
    public static let worldDriftMultiplier = 1.15
    public static let worldShortLifetimeScale = 0.85
    public static let worldRareLifetimeScale = 0.75
    public static let worldRarePromotionChance = 0.18
    /// Obergrenze der Hindernis-Wahrscheinlichkeit, auch bei hoher Schwierigkeit.
    public static let worldObstacleMaxChance = 0.24
    /// Wie stark hohe Schwierigkeit die Lebensdauer mindestens kuerzt.
    public static let worldLifetimeScaleFloor = 0.55
    /// Wie stark jeder Schwierigkeitsschritt ueber 1 die Lebensdauer kuerzt.
    public static let worldLifetimeScalePerDifficulty = 0.35

    // MARK: Serie

    /// Zeitfenster nach einem Fang, in dem der naechste die Serie haelt.
    /// 900 statt 1800 ms, damit im Schnitt nur ein Relikt pro Fenster kommt
    /// und eine Entscheidung noetig wird (Begruendung in GameConfig.ts).
    public static let comboGraceMs: Double = 900
    public static let seriesRescueMinCombo = 6
    /// Weisse/graue Faenge steigern die Serie in Fuenfteln.
    public static let seriesHoldCatchesPerStep = 5
    public static let seriesRescueGraceMultiplier: Double = 2
    /// Ueber diese Spanne blendet der Beweglichkeitsbonus - ein harter Wechsel
    /// der Reaktionsschaerfe liest sich als Ruckler.
    public static let seriesAgilityBlendMs: Double = 250

    // MARK: Serienspur

    /// Staerke der Schleifenlinie am Schiff in Punkten; nach hinten laeuft
    /// sie linear auf 0 aus.
    public static let seriesTrailLineWidth: Double = 18
    /// Breite der weichen Aussenkontur relativ zur Kernlinie. Sie ist eine
    /// eigene, transparentere Spur, damit die Kernlinie lesbar bleibt.
    public static let seriesTrailGlowWidthMultiplier = 2.4
    public static let seriesTrailGlowAlpha = 0.3
    public static let seriesTrailCoreMinAlpha = 0.5
    /// Abstand zweier Stuetzpunkte der Schleife. Bewusst eine Zeit statt einer
    /// Bildzahl, damit die Form bei 60 und 120 Hz dieselbe ist (Regel 5).
    public static let seriesTrailSampleMs: Double = 26
    public static let seriesTrailSmoothingDivisions = 8
    /// Abtastungen im Stillstand je abgebautem Stuetzpunkt - ohne diese
    /// Traegheit flackerte die Schleife bei kurzen Stopps.
    public static let seriesTrailIdleTicksPerDrop = 4
    /// Der ruhige Grundzustand ohne Serie; jede Stufe hebt sich davon ab.
    public static let seriesTrailBaseLifespanMs: Double = 500
    public static let seriesTrailBaseFrequencyMs: Double = 26
    public static let seriesTrailBaseScale = 0.58
    public static let seriesTrailBaseAlpha = 0.65

    // MARK: Persistenz

    public static let saveKey = "isihunt.save.v1"
    /// Muss zur Postgres-Funktion `save_version()` passen (`npm run save:version`).
    public static let saveVersion = 9
}

/// Eine Stufe der Serienspur. Die Farbe steigt mit der Serie, weil "gold statt
/// tuerkis" im Spiel sofort gelesen wird, "lang" gegen "sehr lang" nicht.
public struct SeriesTrailTier: Sendable, Equatable {
    public let minSeries: Int
    public let lifespanMs: Double
    public let color: UInt32
    /// Abstand zwischen zwei Partikeln in ms - kleiner heisst dichtere Spur.
    public let frequencyMs: Double
    public let scale: Double
    public let alpha: Double
    /// Stuetzpunkte der gezeichneten Linie - mehr Punkte, laengere Schleife.
    public let points: Int
}

extension GameConfig {
    /// Aufsteigend nach `minSeries`; die erste Stufe beginnt bei Serie 1, damit
    /// ein Spieler sofort sieht, dass seine Serie laeuft.
    public static let seriesTrailTiers: [SeriesTrailTier] = [
        SeriesTrailTier(minSeries: 1, lifespanMs: 520, color: 0x6fc2ff, frequencyMs: 22, scale: 0.9, alpha: 0.9, points: 12),
        SeriesTrailTier(minSeries: 5, lifespanMs: 700, color: 0x3ce0ff, frequencyMs: 18, scale: 1, alpha: 0.95, points: 16),
        SeriesTrailTier(minSeries: 10, lifespanMs: 900, color: 0x35d6c3, frequencyMs: 15, scale: 1.1, alpha: 1, points: 20),
        SeriesTrailTier(minSeries: 20, lifespanMs: 1100, color: 0x7cff5c, frequencyMs: 13, scale: 1.2, alpha: 1, points: 24),
        SeriesTrailTier(minSeries: 35, lifespanMs: 1300, color: 0xffc738, frequencyMs: 11, scale: 1.3, alpha: 1, points: 28),
        SeriesTrailTier(minSeries: 50, lifespanMs: 1300, color: 0xff8a2b, frequencyMs: 10, scale: 1.4, alpha: 1, points: 28),
    ]
}
