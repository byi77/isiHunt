import Foundation
import Testing
@testable import IsiHuntCore

/// Die gemeinsame Referenzdatei der drei Run-Systeme (`run.fixtures.ts`).
enum RunFixture {
    static let json = Fixtures.load("run")
}

private let poor = Rarities.byId(.poor)
private let common = Rarities.byId(.common)
private let uncommon = Rarities.byId(.uncommon)
private let rare = Rarities.byId(.rare)
private let legendary = Rarities.byId(.legendary)

private let grace = GameConfig.comboGraceMs
private let holdPerStep = GameConfig.seriesHoldCatchesPerStep

/// Ein System ohne Talent-Boni: Multiplikatoren neutral bei 1.
///
/// Die Gluecktreffer-Chance steht ausdruecklich auf 0, obwohl jede Figur im
/// Spiel eine Grundchance traegt: Mit ihr wuerfelte jeder Test gegen den
/// Zufall, und eine Punktzahl-Erwartung waere nur noch meistens wahr.
private func createSystem(_ scoreMultiplier: Double = 1, _ xpMultiplier: Double = 1) -> ScoreSystem {
    ScoreSystem(comboGraceMs: grace, scoreMultiplier: scoreMultiplier, xpMultiplier: xpMultiplier,
                seriesMultiplierBonus: 0, critChance: 0)
}

private func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

@Suite("ScoreSystem - Multiplikator")
struct ScoreMultiplierTests {
    @Test("liefert fuer jede konfigurierte Stufe genau deren Multiplikator")
    func everyTier() {
        for tier in Balance.shared.comboTiers {
            #expect(ScoreRules.multiplierForCombo(Int(tier.minCombo)) == tier.multiplier)
        }
    }

    @Test("haelt den Multiplikator bis zur naechsten Stufe")
    func holdsUntilNextTier() {
        let tiers = Balance.shared.comboTiers
        #expect(ScoreRules.multiplierForCombo(Int(tiers[1].minCombo) - 1) == tiers[0].multiplier)
    }

    @Test("steigt nie wieder ab")
    func neverFalls() {
        var previous = 0.0
        for combo in 0...60 {
            let current = ScoreRules.multiplierForCombo(combo)
            #expect(current >= previous)
            previous = current
        }
    }

    @Test("waechst nach der letzten konfigurierten Stufe uncapped weiter")
    func uncapped() {
        let last = Balance.shared.comboTiers.last!
        let extra = 4
        #expect(close(
            ScoreRules.multiplierForCombo(Int(last.minCombo) + extra),
            last.multiplier + Double(extra) * Balance.shared.comboMultiplierPerExtraSeries
        ))
    }

    @Test("setzt Resonanz erst ab dem sichtbaren Serienbonus auf den Multiplikator")
    func resonance() {
        #expect(ScoreRules.multiplierForCombo(1, seriesMultiplierBonus: 0.15) == 1)
        #expect(close(ScoreRules.multiplierForCombo(2, seriesMultiplierBonus: 0.15), 1.65))
        #expect(close(ScoreRules.multiplierForCombo(16, seriesMultiplierBonus: 0.15), 6.15))
    }
}

@Suite("ScoreSystem - Fangen")
struct ScoreCollectTests {
    @Test("zaehlt Punkte mit dem Multiplikator der NEUEN Serie")
    func newSeriesMultiplier() {
        let system = createSystem()
        // Erster farbiger Fang: Serie 1, damit Multiplikator 1.
        let outcome = system.registerCollect(rare)
        #expect(outcome.combo == 1)
        #expect(outcome.multiplier == 1)
        #expect(Double(outcome.awardedPoints) == rare.points)
        #expect(Double(system.currentScore) == rare.points)
    }

    @Test("meldet einen Stufensprung nur in dem Fang, der ihn ausloest")
    func jumpOnce() {
        let system = createSystem()
        let tier = Balance.shared.comboTiers[1]
        let outcomes = (0..<Int(tier.minCombo)).map { _ in system.registerCollect(rare) }
        let jumpIndex = outcomes.firstIndex { $0.multiplierIncreased }
        #expect(jumpIndex != nil)
        #expect(outcomes[jumpIndex!].combo == Int(tier.minCombo))
        #expect(outcomes.filter(\.multiplierIncreased).count == 1)
    }

    @Test("wendet den Talent-Punktemultiplikator an und rundet kaufmaennisch")
    func scoreMultiplier() {
        let system = createSystem(1.5)
        #expect(system.registerCollect(poor).awardedPoints == JS.roundToInt(poor.points * 1.5))
    }

    @Test("steigert die Serie ueber unterschiedliche farbige Seltenheiten hinweg")
    func mixedColored() {
        let system = createSystem()
        system.registerCollect(rare)
        system.registerCollect(uncommon)
        let outcome = system.registerCollect(legendary)
        #expect(outcome.combo == 3)
        #expect(outcome.multiplier == ScoreRules.multiplierForCombo(3))
        #expect(Double(outcome.xpGained) == legendary.xp)
    }

    @Test("belohnt Resonanz bei einer hohen Serie, ohne den ersten Fang zu veraendern")
    func resonanceRun() {
        let system = ScoreSystem(comboGraceMs: grace, scoreMultiplier: 1, xpMultiplier: 1,
                                 seriesMultiplierBonus: 0.15, critChance: 0)
        #expect(Double(system.registerCollect(legendary).awardedPoints) == legendary.points)
        for _ in 1..<15 { system.registerCollect(legendary) }
        let outcome = system.registerCollect(legendary)
        #expect(outcome.combo == 16)
        #expect(outcome.multiplier == 6.15)
        #expect(outcome.awardedPoints == JS.roundToInt(legendary.points * 6.15))
    }
}

@Suite("ScoreSystem - Combo-Zerfall")
struct ScoreDecayTests {
    @Test("haelt die Combo, solange das Fenster laeuft")
    func holds() {
        let system = createSystem()
        system.registerCollect(rare)
        #expect(system.update(grace - 1).comboReset == false)
        #expect(system.currentCombo == 1)
    }

    @Test("setzt die Combo zurueck, wenn das Fenster ablaeuft")
    func resets() {
        let system = createSystem()
        system.registerCollect(rare)
        #expect(system.update(grace).comboReset == true)
        #expect(system.currentCombo == 0)
    }

    @Test("meldet den Zerfall nur einmal")
    func onlyOnce() {
        let system = createSystem()
        system.registerCollect(rare)
        system.update(grace)
        #expect(system.update(grace).comboReset == false)
    }

    @Test("startet das Fenster bei jedem Fang neu")
    func restarts() {
        let system = createSystem()
        system.registerCollect(rare)
        system.update(grace - 1)
        system.registerCollect(rare)
        #expect(system.comboTimerRatio == 1)
        #expect(system.update(grace - 1).comboReset == false)
        #expect(system.currentCombo == 2)
    }

    @Test("bricht die Combo NICHT bei einem verpassten Relikt")
    func missKeepsCombo() {
        let system = createSystem()
        system.registerCollect(rare)
        system.registerMiss()
        // Die dokumentierte Kernregel: belohnt wird Flow, nicht Perfektion.
        #expect(system.currentCombo == 1)
    }

    @Test("haelt den Timer-Anteil zwischen 0 und 1")
    func timerRatio() {
        let system = createSystem()
        #expect(system.comboTimerRatio == 0)
        system.registerCollect(rare)
        #expect(system.comboTimerRatio == 1)
        system.update(grace / 2)
        #expect(close(system.comboTimerRatio, 0.5))
    }
}

@Suite("ScoreSystem - Flow-Kette")
struct ScoreFlowTests {
    @Test("verdoppelt ab der zweiten Stufe die Punkte")
    func streakBonus() {
        let system = createSystem()
        let tier = Balance.shared.comboTiers[1]
        var outcome = system.registerCollect(rare)
        for index in 1..<Int(tier.minCombo) {
            outcome = system.registerCollect(index % 2 == 0 ? rare : legendary)
        }
        #expect(outcome.sameRarityStreak == Int(tier.minCombo))
        #expect(outcome.multiplier == tier.multiplier)
        #expect(outcome.streakBonus == true)
    }

    @Test("setzt die Serie nach dem Zerfall neu")
    func restartsAfterDecay() {
        let system = createSystem()
        system.registerCollect(rare)
        system.registerCollect(legendary)
        system.update(grace)
        let restarted = system.registerCollect(rare)
        #expect(restarted.sameRarityStreak == 1)
        #expect(restarted.multiplier == 1)
    }
}

@Suite("ScoreSystem - Serie: halten vs. steigern")
struct ScoreHoldTests {
    @Test("steigert die Serie bei einem farbigen Fang")
    func colored() {
        let system = createSystem()
        #expect(system.registerCollect(uncommon).combo == 1)
        #expect(system.registerCollect(rare).combo == 2)
    }

    @Test("steigert die Serie nach seriesHoldCatchesPerStep weissen Faengen um eine Stufe")
    func holdSteps() {
        let system = createSystem()
        system.registerCollect(rare)
        for i in 1..<holdPerStep {
            let teil = system.registerCollect(i % 2 == 0 ? poor : common)
            #expect(teil.combo == 1)
            #expect(teil.holdProgress == i)
            #expect(teil.holdStep == true)
        }
        let stufe = system.registerCollect(poor)
        #expect(stufe.combo == 2)
        #expect(stufe.comboIncreased == true)
        #expect(stufe.holdProgress == 0)
    }

    @Test("zeigt weisse Teilstufen als Nachkomma und verliert sie beim Reissen")
    func displayValue() {
        let system = createSystem()
        system.registerCollect(rare)
        system.registerCollect(poor)
        system.registerCollect(poor)
        #expect(close(
            ScoreRules.seriesDisplayValue(combo: system.currentCombo, holdProgress: system.currentHoldProgress),
            1 + 2 / Double(holdPerStep)
        ))
        #expect(system.update(grace + 1).comboReset == true)
        #expect(system.currentHoldProgress == 0)
    }

    @Test("steigert die Serie NICHT um eine ganze Stufe bei einem weissen Fang")
    func whiteDoesNotRaise() {
        let system = createSystem()
        system.registerCollect(rare)
        system.registerCollect(rare)
        let gerettet = system.registerCollect(poor)
        #expect(gerettet.combo == 2)
        #expect(gerettet.comboIncreased == false)
        #expect(gerettet.seriesHeldOnly == true)
    }

    @Test("haelt mit einem weissen Fang das Fenster offen")
    func whiteKeepsWindow() {
        let system = createSystem()
        system.registerCollect(rare)
        system.update(grace - 1)
        // Ohne diesen Rettungsfang waere die Serie im naechsten Frame weg.
        system.registerCollect(common)
        #expect(system.update(grace - 1).comboReset == false)
        // Der weisse Fang hat gerettet, aber nicht gesteigert: Serie bleibt 1.
        #expect(system.currentCombo == 1)
    }

    @Test("laesst die Serie trotz weisser Faenge ablaufen, wenn das Fenster endet")
    func expiresDespiteWhite() {
        let system = createSystem()
        system.registerCollect(rare)
        system.registerCollect(poor)
        #expect(system.update(grace).comboReset == true)
        #expect(system.currentCombo == 0)
    }

    @Test("zeigt ein laufendes Fenster auch bei Serie 0 - nur weisse Faenge")
    func windowAtSeriesZero() {
        let system = createSystem()
        system.registerCollect(poor)
        #expect(system.currentCombo == 0)
        #expect(system.comboTimerRatio == 1)
    }

    @Test("meldet keinen Zerfall, wenn nie eine Serie bestand")
    func noDecayWithoutSeries() {
        #expect(createSystem().update(grace).comboReset == false)
    }

    @Test("meldet den Zerfall auch einer reinen Weiss-Teilstufe, damit das HUD 0,2 abraeumt")
    func decayOfWhiteOnly() {
        let system = createSystem()
        system.registerCollect(poor)
        #expect(system.update(grace).comboReset == true)
    }

    @Test("zaehlt weisse Faenge weiterhin fuer Punkte und Statistik")
    func whiteCounts() {
        let system = createSystem()
        let outcome = system.registerCollect(poor)
        #expect(Double(outcome.awardedPoints) == poor.points)
        #expect(system.toRunStats(worldId: Worlds.all[0].id).collected.poor == 1)
    }
}

@Suite("ScoreSystem - Rettung")
struct ScoreRescueTests {
    // Die TS-Tests pruefen die Rettung nur mittelbar (rescueUsed-Parameter);
    // hier steht sie selbst, weil ihr Vorzeichen-Fehler sonst erst im Spiel auffiele.
    @Test("verlaengert das Fenster einmal, danach reisst die Serie")
    func rescueOnce() {
        let system = createSystem()
        for _ in 0..<GameConfig.seriesRescueMinCombo { system.registerCollect(rare) }
        #expect(system.rescueReady == true)

        let revived = system.update(grace)
        #expect(revived.comboRevived == true)
        #expect(revived.comboReset == false)
        #expect(system.rescueReady == false)
        #expect(system.currentCombo == GameConfig.seriesRescueMinCombo)

        // Das Rettungsfenster ist laenger als das normale.
        #expect(system.update(grace * GameConfig.seriesRescueGraceMultiplier - 1).comboReset == false)
        #expect(system.update(1).comboReset == true)
        #expect(system.currentCombo == 0)
    }

    @Test("greift unterhalb der Mindestserie nicht")
    func belowMinimum() {
        let system = createSystem()
        for _ in 0..<(GameConfig.seriesRescueMinCombo - 1) { system.registerCollect(rare) }
        #expect(system.rescueReady == false)
        #expect(system.update(grace).comboReset == true)
    }
}

@Suite("ScoreSystem - Run-Statistik")
struct ScoreStatsTests {
    @Test("haelt den hoechsten erreichten Wert fest, nicht den letzten")
    func peaks() {
        let system = createSystem()
        let tier = Balance.shared.comboTiers[1]
        for _ in 0..<Int(tier.minCombo) { system.registerCollect(poor) }
        let peakCombo = system.currentCombo
        let peakMultiplier = system.currentMultiplier

        system.update(grace)
        system.registerCollect(poor)

        let stats = system.toRunStats(worldId: "meadow")
        #expect(stats.bestCombo == peakCombo)
        #expect(stats.bestMultiplier == peakMultiplier)
    }

    @Test("zaehlt Faenge je Seltenheit und die Fehlversuche")
    func counts() {
        let system = createSystem()
        system.registerCollect(poor)
        system.registerCollect(poor)
        system.registerCollect(legendary)
        system.registerMiss()

        let stats = system.toRunStats(worldId: "meadow")
        #expect(stats.collected.poor == 2)
        #expect(stats.collected.legendary == 1)
        #expect(stats.totalCollected == 3)
        #expect(stats.missed == 1)
        #expect(stats.worldId == "meadow")
    }

    @Test("liefert eine Kopie der Zaehler, nicht den internen Zustand")
    func copy() {
        let system = createSystem()
        system.registerCollect(poor)
        var stats = system.toRunStats(worldId: "meadow")
        stats.collected.poor = 999
        #expect(system.toRunStats(worldId: "meadow").collected.poor == 1)
    }
}

@Suite("ScoreSystem - Talent x Welt Multiplikator-Produkt")
struct ScoreProductTests {
    @Test("rundet konsistent, wenn Talent- und Welt-Multiplikator zusammen ein krummes Produkt ergeben")
    func scoreProduct() {
        let stats = Talents.resolveStats([.fortune: 5])
        let highest = Worlds.all.last!
        let combined = stats.scoreMultiplier * highest.scoreMultiplier
        let system = ScoreSystem(comboGraceMs: grace, scoreMultiplier: combined, xpMultiplier: 1,
                                 seriesMultiplierBonus: 0, critChance: 0)
        #expect(system.registerCollect(rare).awardedPoints == JS.roundToInt(rare.points * combined))
    }

    @Test("haeuft ueber viele Faenge keinen sichtbaren Rundungsfehler gegenueber der Einzelrechnung an")
    func xpProduct() {
        let stats = Talents.resolveStats([.insight: 5])
        let highest = Worlds.all.last!
        let combined = stats.xpMultiplier * highest.xpMultiplier
        let system = ScoreSystem(comboGraceMs: grace, scoreMultiplier: 1, xpMultiplier: combined,
                                 seriesMultiplierBonus: 0, critChance: 0)
        var expected = 0
        for i in 0..<50 {
            let rarity = i % 2 == 0 ? rare : poor
            system.registerCollect(rarity)
            expected += JS.roundToInt(rarity.xp * combined)
        }
        #expect(system.toRunStats(worldId: "meadow").xpGained == expected)
    }
}

@Suite("agilityForSeries")
struct AgilityTests {
    @Test("gibt ohne Serie den Grundzustand")
    func base() {
        #expect(ScoreRules.agilityForSeries(0) == SeriesAgility(speedFactor: 1, accelResponse: GameConfig.playerAccelResponse))
    }

    @Test("bleibt unter der ersten Stufe im Grundzustand")
    func belowFirst() {
        let first = Balance.shared.seriesAgilityTiers[0]
        let a = ScoreRules.agilityForSeries(Int(first.minCombo) - 1)
        #expect(a.speedFactor == 1)
        #expect(a.accelResponse == GameConfig.playerAccelResponse)
    }

    @Test("trifft jede Stufe genau an ihrer Schwelle")
    func atThreshold() {
        for tier in Balance.shared.seriesAgilityTiers {
            let a = ScoreRules.agilityForSeries(Int(tier.minCombo))
            #expect(close(a.speedFactor, 1 + tier.speedBonus))
            #expect(a.accelResponse == tier.accelResponse)
        }
    }

    @Test("steigt ueber die Stufen hinweg monoton")
    func monotone() {
        var previous = ScoreRules.agilityForSeries(0)
        for series in 1...60 {
            let current = ScoreRules.agilityForSeries(series)
            #expect(current.speedFactor >= previous.speedFactor)
            #expect(current.accelResponse >= previous.accelResponse)
            previous = current
        }
    }

    @Test("deckelt auf der letzten Stufe - eine laengere Serie gibt nicht mehr")
    func capped() {
        let last = Balance.shared.seriesAgilityTiers.last!
        #expect(ScoreRules.agilityForSeries(Int(last.minCombo) + 200) == ScoreRules.agilityForSeries(Int(last.minCombo)))
    }

    /// Der Serienbonus darf das Talent "Flinkheit" nicht entwerten.
    @Test("bleibt schwaecher als das voll ausgebaute Flinkheits-Talent")
    func weakerThanTalent() {
        let last = Balance.shared.seriesAgilityTiers.last!
        let talentSpeed = Talents.resolveStats([.swiftness: Talents.maxRank(.swiftness)]).moveSpeed
        let seriesSpeed = GameConfig.playerBaseSpeed * ScoreRules.agilityForSeries(Int(last.minCombo)).speedFactor
        #expect(seriesSpeed < talentSpeed)
    }
}

@Suite("Gluecktreffer")
struct CritTests {
    private let crit = Balance.shared.critMultiplier

    @Test("verdreifacht den fertigen Wert, nicht nur den Grundwert")
    func afterEverything() {
        let system = ScoreSystem(comboGraceMs: grace, scoreMultiplier: 2, xpMultiplier: 1,
                                 seriesMultiplierBonus: 0, critChance: 1, roll: { 0 })
        let outcome = system.registerCollect(rare)
        #expect(outcome.crit == true)
        #expect(outcome.awardedPoints == JS.roundToInt(rare.points * 2 * crit))
    }

    @Test("bleibt bei ausdruecklicher Chance 0 vollstaendig aus")
    func chanceZero() {
        let system = ScoreSystem(comboGraceMs: grace, scoreMultiplier: 1, xpMultiplier: 1,
                                 seriesMultiplierBonus: 0, critChance: 0, roll: { 0 })
        let outcome = system.registerCollect(rare)
        #expect(outcome.crit == false)
        #expect(Double(outcome.awardedPoints) == rare.points)
    }

    @Test("faellt auch ohne Talent, weil jede Figur die Grundchance traegt")
    func baseChance() {
        let system = ScoreSystem(comboGraceMs: grace, scoreMultiplier: 1, xpMultiplier: 1,
                                 seriesMultiplierBonus: 0, critChance: Talents.resolveStats([:]).critChance, roll: { 0 })
        #expect(system.registerCollect(rare).crit == true)
    }

    @Test("haelt die Grundchance so hoch, dass sie im Run mehrfach faellt")
    func baseChanceHigh() {
        let expected = Balance.shared.data.run.expectedCatches * Talents.resolveStats([:]).critChance
        #expect(expected >= 3)
    }

    @Test("loest nicht aus, wenn der Wurf ueber der Chance liegt")
    func aboveChance() {
        let system = ScoreSystem(comboGraceMs: grace, scoreMultiplier: 1, xpMultiplier: 1,
                                 seriesMultiplierBonus: 0, critChance: 0.1, roll: { 0.5 })
        #expect(system.registerCollect(rare).crit == false)
    }

    @Test("steigert die Serie nicht und wird von ihr nicht verfaelscht")
    func seriesUntouched() {
        let ohne = ScoreSystem(comboGraceMs: grace, scoreMultiplier: 1, xpMultiplier: 1,
                               seriesMultiplierBonus: 0, critChance: 0, roll: { 0 })
        let mit = ScoreSystem(comboGraceMs: grace, scoreMultiplier: 1, xpMultiplier: 1,
                              seriesMultiplierBonus: 0, critChance: 1, roll: { 0 })
        for _ in 0..<5 {
            let a = ohne.registerCollect(rare)
            let b = mit.registerCollect(rare)
            #expect(b.combo == a.combo)
            #expect(b.multiplier == a.multiplier)
        }
    }
}

@Suite("ScoreSystem - Endlos-Serie ueber den Checkpoint")
struct ScoreEndlessTests {
    private let shield = 3_000.0

    private func make(combo: Int) -> ScoreSystem {
        ScoreSystem(comboGraceMs: grace, scoreMultiplier: 1, xpMultiplier: 1, seriesMultiplierBonus: 0,
                    critChance: 0, rescueUsed: true, initialCombo: combo, shieldMs: shield)
    }

    @Test("startet mit der mitgenommenen Serie")
    func startsWithSeries() {
        let score = make(combo: 8)
        #expect(score.currentCombo == 8)
        #expect(score.currentMultiplier == ScoreRules.multiplierForCombo(8))
    }

    @Test("laesst die Serie waehrend des Schutzes nicht reissen, danach schon")
    func shielded() {
        let score = make(combo: 8)
        #expect(score.shieldRatio == 1)
        #expect(score.update(shield - 1).comboReset == false)
        #expect(score.currentCombo == 8)
        #expect(score.update(1).comboReset == false)
        #expect(score.shieldRatio == 0)
        // Nach dem Schutz bleibt ein volles Fenster, dann zerfaellt die Serie.
        #expect(score.update(grace + 1).comboReset == true)
        #expect(score.currentCombo == 0)
    }

    @Test("zeigt ohne mitgenommene Serie keinen Schutz")
    func noShieldWithoutSeries() {
        #expect(make(combo: 0).shieldRatio == 0)
    }
}

// MARK: - Golden Master gegen den TypeScript-Code

@Suite("ScoreSystem gegen TypeScript")
struct ScoreGoldenTests {
    static let cases = RunFixture.json["score"]["cases"].array
    static var labels: [String] { cases.map { $0["label"].string } }

    @Test("Tabellen: Multiplikator, Beweglichkeit, Anzeige")
    func tables() {
        let t = RunFixture.json["score"]["tables"]
        let combos = t["combos"].array.map(\.int)
        #expect(combos.map { ScoreRules.multiplierForCombo($0) } == t["multiplierForCombo"].doubles)

        let bonuses = t["bonuses"].doubles
        for (i, bonus) in bonuses.enumerated() {
            let expected = t["multiplierWithTalent"].array[i].doubles
            #expect(combos.map { ScoreRules.multiplierForCombo($0, seriesMultiplierBonus: bonus) } == expected)
        }

        for (combo, expected) in zip(combos, t["agility"].array) {
            let actual = ScoreRules.agilityForSeries(combo)
            #expect(actual.speedFactor == expected["speedFactor"].double)
            #expect(actual.accelResponse == expected["accelResponse"].double)
        }

        // Die Stufenliste selbst: Swift darf keine Zahl anders fuehren als TS.
        let tiers = t["trailTiers"].array
        #expect(tiers.count == GameConfig.seriesTrailTiers.count)
        for (tier, e) in zip(GameConfig.seriesTrailTiers, tiers) {
            #expect(tier.minSeries == e["minSeries"].int)
            #expect(tier.lifespanMs == e["lifespanMs"].double)
            #expect(Double(tier.color) == e["color"].double)
            #expect(tier.frequencyMs == e["frequencyMs"].double)
            #expect(tier.scale == e["scale"].double)
            #expect(tier.alpha == e["alpha"].double)
            #expect(tier.points == e["points"].int)
        }
        for (series, e) in zip(combos, t["trailTierForSeries"].array) {
            let actual = ScoreRules.trailTierForSeries(series)
            if case .null = e {
                #expect(actual == nil, "Serie \(series)")
            } else {
                #expect(actual?.minSeries == e["minSeries"].int, "Serie \(series)")
                #expect(actual?.lifespanMs == e["lifespanMs"].double, "Serie \(series)")
                #expect(Double(actual?.color ?? 0) == e["color"].double, "Serie \(series)")
            }
        }

        for row in t["display"].array {
            #expect(ScoreRules.seriesDisplayValue(combo: row["combo"].int, holdProgress: row["hold"].int) == row["value"].double)
        }
    }

    @Test("Skripte liefern Schritt fuer Schritt dieselben Werte", arguments: labels)
    func replay(label: String) {
        let c = Self.cases.first { $0["label"].string == label }!
        let p = c["params"]
        let rolls = p["rolls"].doubles
        var rollIndex = 0
        let system = ScoreSystem(
            comboGraceMs: p["comboGraceMs"].double,
            scoreMultiplier: p["scoreMultiplier"].double,
            xpMultiplier: p["xpMultiplier"].double,
            seriesMultiplierBonus: p["seriesMultiplierBonus"].double,
            critChance: p["critChance"].double,
            roll: {
                defer { rollIndex += 1 }
                return rolls[rollIndex % rolls.count]
            },
            rescueUsed: p["rescueUsed"].bool,
            initialCombo: p["initialCombo"].int,
            shieldMs: p["shieldMs"].double,
            initialHoldProgress: p["initialHoldProgress"].int
        )

        var mismatches: [String] = []
        func check<T: Equatable>(_ step: Int, _ name: String, _ actual: T, _ expected: T) {
            if actual != expected { mismatches.append("Schritt \(step) \(name): \(actual) statt \(expected)") }
        }

        let script = c["script"].array
        let steps = c["steps"].array
        #expect(script.count == steps.count)
        for (i, (op, step)) in zip(script, steps).enumerated() {
            let result = step["result"]
            switch op["op"].string {
            case "collect":
                let o = system.registerCollect(Rarities.byId(RarityId(rawValue: op["rarity"].string)!))
                check(i, "awardedPoints", o.awardedPoints, result["awardedPoints"].int)
                check(i, "xpGained", o.xpGained, result["xpGained"].int)
                check(i, "combo", o.combo, result["combo"].int)
                check(i, "multiplier", o.multiplier, result["multiplier"].double)
                check(i, "comboIncreased", o.comboIncreased, result["comboIncreased"].bool)
                check(i, "multiplierIncreased", o.multiplierIncreased, result["multiplierIncreased"].bool)
                check(i, "holdProgress", o.holdProgress, result["holdProgress"].int)
                check(i, "holdStep", o.holdStep, result["holdStep"].bool)
                check(i, "sameRarityStreak", o.sameRarityStreak, result["sameRarityStreak"].int)
                check(i, "streakBonus", o.streakBonus, result["streakBonus"].bool)
                check(i, "crit", o.crit, result["crit"].bool)
                check(i, "seriesHeldOnly", o.seriesHeldOnly, result["seriesHeldOnly"].bool)
            case "update":
                let u = system.update(op["dt"].double)
                check(i, "comboReset", u.comboReset, result["comboReset"].bool)
                check(i, "comboRevived", u.comboRevived, result["comboRevived"].bool)
            default:
                system.registerMiss()
            }
            check(i, "score", system.currentScore, step["score"].int)
            check(i, "combo", system.currentCombo, step["combo"].int)
            check(i, "hold", system.currentHoldProgress, step["hold"].int)
            check(i, "multiplier", system.currentMultiplier, step["multiplier"].double)
            check(i, "timerRatio", system.comboTimerRatio, step["timerRatio"].double)
            check(i, "shieldRatio", system.shieldRatio, step["shieldRatio"].double)
            check(i, "rescueReady", system.rescueReady, step["rescueReady"].bool)
        }
        #expect(mismatches.isEmpty, "\(mismatches.prefix(5))")

        let stats = system.toRunStats(worldId: "meadow")
        let expected = c["stats"]
        #expect(stats.score == expected["score"].int)
        #expect(stats.bestCombo == expected["bestCombo"].int)
        #expect(stats.bestMultiplier == expected["bestMultiplier"].double)
        #expect(stats.totalCollected == expected["totalCollected"].int)
        #expect(stats.missed == expected["missed"].int)
        #expect(stats.xpGained == expected["xpGained"].int)
        for id in RarityId.allCases {
            #expect(stats.collected[id] == expected["collected"][id.rawValue].int)
        }
    }
}

@Suite("trailTierForSeries")
struct TrailTierTests {
    private let tiers = GameConfig.seriesTrailTiers

    @Test("gibt ohne laufende Serie keine Schleife")
    func none() {
        #expect(ScoreRules.trailTierForSeries(0) == nil)
    }

    @Test("liefert fuer jede konfigurierte Stufe genau deren Werte")
    func everyTier() {
        for tier in tiers {
            #expect(ScoreRules.trailTierForSeries(tier.minSeries) == tier)
        }
    }

    @Test("ist ab der ersten Serie sichtbar")
    func visibleFromFirst() {
        // Ein Spieler soll sofort sehen, dass seine Serie laeuft.
        #expect(tiers[0].minSeries == 1)
        #expect(ScoreRules.trailTierForSeries(1) != nil)
    }

    @Test("hebt sich in jeder Stufe deutlich vom Grundzustand ab")
    func distinctFromBase() {
        for tier in tiers {
            #expect(tier.lifespanMs > GameConfig.seriesTrailBaseLifespanMs)
            #expect(tier.frequencyMs < GameConfig.seriesTrailBaseFrequencyMs)
            #expect(tier.scale > GameConfig.seriesTrailBaseScale)
            #expect(tier.alpha > GameConfig.seriesTrailBaseAlpha)
        }
    }

    @Test("steigert jede Stufe gegenueber ihrer Vorgaengerin")
    func rising() {
        for (before, now) in zip(tiers, tiers.dropFirst()) {
            #expect(now.minSeries > before.minSeries)
            #expect(now.lifespanMs >= before.lifespanMs)
            #expect(now.frequencyMs <= before.frequencyMs)
            #expect(now.scale > before.scale)
        }
    }

    @Test("haelt eine Stufe bis zur naechsten")
    func holdsUntilNext() {
        #expect(ScoreRules.trailTierForSeries(tiers[1].minSeries - 1)?.color == tiers[0].color)
    }

    @Test("deckelt die Laenge, damit die Spur das Spielfeld nicht verdeckt")
    func capsLength() {
        let longest = tiers.map(\.lifespanMs).max()
        #expect(ScoreRules.trailTierForSeries(500)?.lifespanMs == longest)
    }

    @Test("haelt die Lesbarkeit der Kernspur vom weichen Glow getrennt")
    func coreVersusGlow() {
        #expect(GameConfig.seriesTrailGlowWidthMultiplier > 1)
        #expect(GameConfig.seriesTrailGlowAlpha > 0)
        #expect(GameConfig.seriesTrailGlowAlpha < 0.5)
        #expect(GameConfig.seriesTrailCoreMinAlpha > 0.25)
        #expect(GameConfig.seriesTrailCoreMinAlpha <= 1)
    }
}
