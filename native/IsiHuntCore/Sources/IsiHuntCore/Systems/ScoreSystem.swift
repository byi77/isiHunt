import Foundation

/// Punkte, Combo und Multiplikator eines laufenden Runs - Port von
/// `src/systems/ScoreSystem.ts`.
///
/// Serien-Regel, zwei Stufen:
///
/// 1. **Halten.** Jeder zeitnahe Fang setzt das Zeitfenster neu. Laeuft es ab,
///    faellt die Serie auf 0. Verpasste Relikte brechen sie NICHT, kosten aber
///    Zeit und machen den Zerfall dadurch zur echten Gefahr.
/// 2. **Steigern.** Ein farbiges Relikt (ungewoehnlich und seltener) steigert
///    die Serie um eine Stufe, ein weisses oder graues um ein Fuenftel
///    (`GameConfig.seriesHoldCatchesPerStep`).
///
/// Aus der Trennung entsteht die Taktik: Ist kein farbiges Relikt in
/// Reichweite, bevor das Fenster ablaeuft, rettet ein weisses die Kette - man
/// bezahlt mit einer Stufe, die stehen bleibt.
///
/// Die Werte der Serienspur stehen in `GameConfig`; hier nur die Regel, welche
/// Stufe bei welcher Serie gilt (`ScoreRules.trailTierForSeries`).

/// Was ein einzelner Fang ergeben hat.
public struct CollectOutcome: Sendable, Equatable {
    public let awardedPoints: Int
    public let xpGained: Int
    public let combo: Int
    public let multiplier: Double
    public let comboIncreased: Bool
    public let multiplierIncreased: Bool
    /// Weisse Faenge auf dem Weg zur naechsten Stufe, 0 bis `seriesHoldCatchesPerStep - 1`.
    public let holdProgress: Int
    /// Der Fang war weiss und hat die Serie um einen Bruchteil gesteigert.
    public let holdStep: Bool
    /// Anzahl zeitnah gefangener Relikte in Folge.
    public let sameRarityStreak: Int
    /// Wahr, sobald die Kette erstmals einen sichtbaren Punktebonus gibt.
    public let streakBonus: Bool
    /// Der Fang war ein Gluecktreffer und hat ein Mehrfaches gebracht.
    public let crit: Bool
    /// Der Fang hat die Serie gehalten, aber nicht gesteigert - ein weisses
    /// Relikt als Rettung. Das HUD kann darauf eine eigene Rueckmeldung geben.
    public let seriesHeldOnly: Bool
}

/// Ergebnis eines `update`-Schritts.
public struct ScoreUpdate: Sendable, Equatable {
    public let comboReset: Bool
    public let comboRevived: Bool
}

/// Tempo- und Reaktionsbonus, den eine laufende Serie gerade traegt.
public struct SeriesAgility: Sendable, Equatable {
    /// Faktor auf `moveSpeed` - 1 heisst unveraendert.
    public let speedFactor: Double
    /// Reaktionsschaerfe der Bewegung, Grundwert `GameConfig.playerAccelResponse`.
    public let accelResponse: Double
}

public enum ScoreRules {
    /// Die Spurstufe zu einer Serie, `nil` unter der ersten Stufe - dann bleibt
    /// die Spur im ruhigen Grundzustand. Liefert die ganze Stufe, nicht nur
    /// Laenge und Farbe: Dichte, Groesse und Deckkraft gehoeren dazu, sonst ist
    /// die Schleife auf hellem Hintergrund kaum zu sehen.
    public static func trailTierForSeries(_ series: Int) -> SeriesTrailTier? {
        var hit: SeriesTrailTier?
        for tier in GameConfig.seriesTrailTiers where series >= tier.minSeries {
            hit = tier
        }
        return hit
    }

    public static func multiplierForCombo(_ combo: Int) -> Double {
        let balance = Balance.shared
        let c = Double(combo)
        var result = 1.0
        for tier in balance.comboTiers where c >= tier.minCombo {
            result = tier.multiplier
        }

        // Die letzte sichtbare Stufe ist kein Cap: Wer die Serie weiter haelt,
        // bekommt pro weiterem farbigen Fang einen kleinen zusaetzlichen Schub.
        // So bleibt Serie 16 der grosse Jackpot-Moment, ohne dass eine lange
        // perfekte Kette danach mathematisch stehen bleibt.
        if let lastTier = balance.comboTiers.last, c > lastTier.minCombo {
            result += (c - lastTier.minCombo) * balance.comboMultiplierPerExtraSeries
        }
        return result
    }

    /// Serienbonus aus der Balance plus Resonanz-Talent.
    public static func multiplierForCombo(_ combo: Int, seriesMultiplierBonus: Double) -> Double {
        let base = multiplierForCombo(combo)
        return base + (base > 1 ? Swift.max(0, seriesMultiplierBonus) : 0)
    }

    /// Steigert ein Fang dieser Seltenheit die Serie, oder haelt er sie nur?
    ///
    /// Bewusst hier und nicht in `Rarities`: Die Seltenheitstabelle beschreibt,
    /// was ein Relikt *ist* (Farbe, Punkte, Tempo). Ob es eine Serie steigert,
    /// ist eine Regel des Punktesystems.
    public static func raritySteigertSerie(_ id: RarityId) -> Bool {
        id.index >= Balance.shared.seriesRaisingMinRarityIndex
    }

    /// Die Serie so, wie das HUD sie zeigt: jede weisse Teilstufe als Nachkomma.
    public static func seriesDisplayValue(combo: Int, holdProgress: Int) -> Double {
        Double(combo) + Double(holdProgress) / Double(GameConfig.seriesHoldCatchesPerStep)
    }

    /// Welchen Beweglichkeitsbonus traegt diese Serie? Reine Funktion, damit die
    /// Stufung testbar bleibt - die Bewegung selbst ist es mangels Szene nicht.
    public static func agilityForSeries(_ series: Int) -> SeriesAgility {
        var treffer = SeriesAgility(speedFactor: 1, accelResponse: GameConfig.playerAccelResponse)
        for tier in Balance.shared.seriesAgilityTiers where Double(series) >= tier.minCombo {
            treffer = SeriesAgility(speedFactor: 1 + tier.speedBonus, accelResponse: tier.accelResponse)
        }
        return treffer
    }
}

public final class ScoreSystem {
    private var score = 0
    private var combo = 0
    /// Weisse Faenge seit der letzten Stufe - siehe `GameConfig.seriesHoldCatchesPerStep`.
    private var holdProgress = 0
    private var bestCombo = 0
    private var bestMultiplier = 1.0
    private var comboTimerMs = 0.0
    private var comboWindowDurationMs = 0.0
    private var missed = 0
    private var xpGained = 0
    private var crits = 0
    private var collected = RarityCounts.empty
    private let shieldTotalMs: Double
    private var shieldMs: Double
    private var rescueUsed: Bool

    private let comboGraceMs: Double
    private let scoreMultiplier: Double
    private let xpMultiplier: Double
    private let seriesMultiplierBonus: Double
    /// Wahrscheinlichkeit eines Gluecktreffers, 0 bis 1. Kommt fertig aus
    /// `Talents.resolveStats` - Grundchance und Talent sind dort schon summiert.
    private let critChance: Double
    /// Der Wuerfel. Injizierbar, damit Tests den Zufall festlegen koennen -
    /// ohne das waere ein Gluecktreffer nur statistisch pruefbar.
    private let roll: () -> Double

    public init(
        comboGraceMs: Double,
        scoreMultiplier: Double,
        xpMultiplier: Double,
        seriesMultiplierBonus: Double = 0,
        critChance: Double = Balance.shared.baseCritChance,
        roll: @escaping () -> Double = { Double.random(in: 0..<1) },
        rescueUsed: Bool = false,
        // Serie aus der Endlos-Vorrunde; sie startet mit offenem Fenster.
        initialCombo: Int = 0,
        // Solange er laeuft, steht das Fenster still und die Serie kann nicht reissen.
        shieldMs: Double = 0,
        initialHoldProgress: Int = 0
    ) {
        self.comboGraceMs = comboGraceMs
        self.scoreMultiplier = scoreMultiplier
        self.xpMultiplier = xpMultiplier
        self.seriesMultiplierBonus = seriesMultiplierBonus
        self.critChance = critChance
        self.roll = roll
        self.rescueUsed = rescueUsed

        if initialCombo > 0 {
            combo = initialCombo
            holdProgress = Swift.max(0, Swift.min(GameConfig.seriesHoldCatchesPerStep - 1, initialHoldProgress))
            bestCombo = initialCombo
            comboTimerMs = comboGraceMs
            comboWindowDurationMs = comboGraceMs
            bestMultiplier = ScoreRules.multiplierForCombo(initialCombo, seriesMultiplierBonus: seriesMultiplierBonus)
            self.shieldMs = shieldMs
        } else {
            // Ohne Serie gibt es nichts zu schuetzen - sonst zeigte das HUD einen
            // Schutz, der nichts bewirkt.
            self.shieldMs = 0
        }
        shieldTotalMs = self.shieldMs
    }

    /// Muss jeden Frame aufgerufen werden, damit die Serie zerfallen kann.
    @discardableResult
    public func update(_ deltaMs: Double) -> ScoreUpdate {
        let idle = ScoreUpdate(comboReset: false, comboRevived: false)
        // Der Schutz friert das Fenster ein, statt es nur aufzufuellen: So bleibt
        // nach seinem Ende genau das Fenster, das ein frischer Fang auch gaebe.
        if shieldMs > 0 {
            shieldMs = Swift.max(0, shieldMs - deltaMs)
            return idle
        }
        // Am Timer entlang pruefen, nicht an der Serie: Ein weisser Fang haelt das
        // Fenster offen, auch wenn die Serie dabei auf 0 stehen bleibt.
        if comboTimerMs <= 0 { return idle }

        comboTimerMs -= deltaMs
        if comboTimerMs > 0 { return idle }

        if rescueReady {
            rescueUsed = true
            comboTimerMs = comboGraceMs * GameConfig.seriesRescueGraceMultiplier
            comboWindowDurationMs = comboTimerMs
            return ScoreUpdate(comboReset: false, comboRevived: true)
        }

        let hatteSerie = combo > 0 || holdProgress > 0
        combo = 0
        holdProgress = 0
        comboTimerMs = 0
        comboWindowDurationMs = 0
        // Nur melden, wenn tatsaechlich eine Serie zerfiel - sonst feuerte jedes
        // auslaufende Weiss-Fenster ein ComboChanged auf 0, das nichts aendert.
        return ScoreUpdate(comboReset: hatteSerie, comboRevived: false)
    }

    @discardableResult
    public func registerCollect(_ rarity: RarityDef) -> CollectOutcome {
        let previousMultiplier = ScoreRules.multiplierForCombo(combo, seriesMultiplierBonus: seriesMultiplierBonus)

        // Jeder Fang haelt die Serie am Leben - aber nur ein farbiger steigert
        // sie. Genau daraus entsteht die taktische Wahl: Wer nichts Farbiges in
        // Reichweite hat, nimmt ein weisses und rettet die Kette.
        let raisesSeries = ScoreRules.raritySteigertSerie(rarity.id)
        var holdCompletedStep = false
        if raisesSeries {
            combo += 1
        } else {
            holdProgress += 1
            if holdProgress >= GameConfig.seriesHoldCatchesPerStep {
                holdProgress = 0
                combo += 1
                holdCompletedStep = true
            }
        }

        comboTimerMs = comboGraceMs
        comboWindowDurationMs = comboGraceMs
        bestCombo = Swift.max(bestCombo, combo)
        collected[rarity.id] += 1

        let multiplier = ScoreRules.multiplierForCombo(combo, seriesMultiplierBonus: seriesMultiplierBonus)
        bestMultiplier = Swift.max(bestMultiplier, multiplier)

        let streakBonus = multiplier > 1

        // Der Gluecktreffer wird ZULETZT angewandt, auf den bereits fertigen
        // Wert: Er vervielfacht alles, was der Fang wert war - Seltenheit,
        // Serie, Weltbonus. Er steigert die Serie nicht und wird von ihr nicht
        // beeinflusst; die Serie misst Koennen, nicht Glueck (ADR-0027).
        // Der Guard bleibt trotz Grundchance stehen: Tests setzen sie bewusst
        // auf 0, um einen Lauf ohne jeden Ausreisser rechnen zu koennen.
        // Der Wuerfel faellt nur bei Chance > 0 - wie in TS (Kurzschluss).
        let crit = critChance > 0 && roll() < critChance
        let awardedPoints = JS.roundToInt(
            rarity.points * multiplier * scoreMultiplier * (crit ? Balance.shared.critMultiplier : 1)
        )
        let xp = JS.roundToInt(rarity.xp * xpMultiplier)

        score += awardedPoints
        xpGained += xp
        if crit { crits += 1 }

        return CollectOutcome(
            awardedPoints: awardedPoints,
            xpGained: xp,
            combo: combo,
            multiplier: multiplier,
            comboIncreased: raisesSeries || holdCompletedStep,
            multiplierIncreased: multiplier > previousMultiplier,
            holdProgress: holdProgress,
            holdStep: !raisesSeries,
            sameRarityStreak: combo,
            streakBonus: streakBonus,
            crit: crit,
            seriesHeldOnly: !raisesSeries
        )
    }

    public func registerMiss() {
        missed += 1
    }

    /// Anteil des verbleibenden Combo-Fensters (1 = gerade gefangen, 0 = gleich weg).
    public var comboTimerRatio: Double {
        // Nicht `combo == 0` pruefen, sondern den Timer: Wer nur weisse Relikte
        // faengt, haelt ein laufendes Fenster bei Serie 0. Ohne diese
        // Unterscheidung zeigte die Anzeige dort 0, obwohl die Kette noch lebte.
        if comboTimerMs <= 0 { return 0 }
        return PhaserMath.clamp(comboTimerMs / comboWindowDurationMs, 0, 1)
    }

    /// Restanteil des Serienschutzes, 1 = gerade begonnen, 0 = keiner.
    public var shieldRatio: Double {
        shieldTotalMs > 0 ? shieldMs / shieldTotalMs : 0
    }

    public var currentScore: Int { score }
    public var currentCombo: Int { combo }
    /// Weisse Faenge auf dem Weg zur naechsten Stufe.
    public var currentHoldProgress: Int { holdProgress }
    /// Zahl der Gluecktreffer dieses Runs (TS: privat, hier fuer Tests lesbar).
    public var currentCrits: Int { crits }

    public var rescueReady: Bool {
        combo >= GameConfig.seriesRescueMinCombo && !rescueUsed
    }

    public var currentMultiplier: Double {
        ScoreRules.multiplierForCombo(combo, seriesMultiplierBonus: seriesMultiplierBonus)
    }

    public func toRunStats(worldId: String) -> RunStats {
        RunStats(
            worldId: worldId,
            score: score,
            bestCombo: bestCombo,
            bestMultiplier: bestMultiplier,
            collected: collected,
            totalCollected: collected.total,
            missed: missed,
            xpGained: xpGained
        )
    }
}
