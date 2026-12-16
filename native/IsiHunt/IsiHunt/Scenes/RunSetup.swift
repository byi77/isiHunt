import Foundation
import IsiHuntCore

/// Welcher Modus laeuft - und was er ueber die Runde hinaus mitbringt.
enum RunMode {
    case solo
    /// Eine Runde einer Endlos-Sitzung; der Zustand reist von Runde zu Runde.
    case endless(EndlessState)
    /// Tageslauf: fester Seed des Tages, verbucht genau einmal je Schluessel.
    case daily(key: String)
    /// Bot-Duell: Seed und temporaerer Build liegen im Duellzustand.
    case bot(ChallengeSystem)
    /// Online-Duell: Seed, Welt und Build kommen aus dem Raum, Live-Stand und
    /// Ergebnis gehen an die Session.
    case online(OnlineDuelSession)
}

/// Alles, was ein Run vor dem ersten Frame aus dem Spielstand ableitet -
/// der Regelteil von `GameScene.ts create()`.
///
/// Getrennt von der Szene, damit die Szene nur noch Darstellung und Takt
/// enthaelt und diese Ableitung ohne SpriteKit lesbar bleibt.
struct RunSetup {
    let mode: RunMode
    let world: WorldDef
    /// Eigenheit der Runde (`ArenaRule`) - fuer alle Spieler gleich, nicht
    /// mehr an die Stufe gebunden.
    let rule: WorldModifier
    let style: WorldStyle
    /// `resolveStats(...)` - Solo und Tageslauf nutzen den dauerhaften
    /// Talentbaum, Endlos die Talente der Sitzung, das Bot-Duell den
    /// temporaeren Build (GameScene.ts `usesTalents`).
    let stats: PlayerStats
    /// Solo, Tageslauf und Duell dauern `stats.runDurationMs` (Ausdauer
    /// verlaengert), eine Endlos-Runde `Endless.roundMs`.
    let totalMs: Double
    /// GameScene.ts `firstHuntHint`: nur beim allerersten Solo-Run.
    let isFirstRun: Bool
    let hapticsEnabled: Bool
    /// `SaveData.soundEnabled` - der Tonschalter aus den Einstellungen.
    let soundEnabled: Bool
    /// Getragene Schiffsform und -farbe aus dem Shop.
    let ship: ShipLook
    /// Gemeinsamer Seed (Tageslauf, Duell) - Solo und Endlos bleiben ungeseedet.
    let seed: String?
    /// Weltschwierigkeit, im Endlosmodus mal Rundenfaktor.
    let difficultyScale: Double
    /// Endlos: spaete Runden zeigen Relikte kuerzer. Sonst 1.
    let lifetimeFactor: Double
    /// GameScene.ts `togglePause`: Im Duell und Tageslauf laeuft die Simulation
    /// unter dem Pausenbildschirm weiter - wer anhalten koennte, waehrend ein
    /// legendaeres Relikt erscheint, duerfte in Ruhe zielen.
    let pausesSimulation: Bool
    /// GameScene.ts `updateObstacles`: Im Endlosmodus bremst jedes Hindernis
    /// nur; Zeitstrafen gibt es dort nicht.
    let obstaclesOnlyBrake: Bool
    /// Zeile unter der Serie: Runde und Ziel, Tageslauf oder Duell. Solo leer.
    let hudCaption: String?
    /// Endlos zeigt den Gesamtstand der Sitzung, nicht nur die Runde.
    let scoreOffset: Int
    /// Online-Duell: lokale Uhrzeit (ms), zu der alle Geraete loslegen. Der
    /// Countdown zaehlt dann an der Wanduhr bis hierhin statt drei feste
    /// Schritte (GameScene.ts `runOnlineCountdown`).
    var onlineStartAtLocalMs: Double?
    /// Nur Solo-Jagd: Laufeffekte und/oder XP-Bonusrunde vom Server.
    var boost: RunBoost?
    /// Tagesschluessel vom Start, wenn die Runde Tagesauftraege erfuellen
    /// kann: Jagd, Bonusrunde und Tageslauf. Vom Start, damit eine Runde
    /// ueber Mitternacht den Auftrag des Tages bekommt, an dem sie begann.
    /// Endlos und Duelle lassen ihn leer (`DailyMissionSystem`).
    var missionDay: String?

    /// GameScene.ts `applyRewardEffects`: Effekte wirken auf die Werte aus
    /// dem Talentbaum.
    /// `dayKey`: Tagesschluessel des Starts - Jagd und Bonusrunde spielen
    /// die Regel des Tages.
    static func solo(worldId: String, dayKey: String, save: SaveData, boost: RunBoost? = nil) -> RunSetup {
        let world = Worlds.get(worldId)
        let stats = Talents.resolveStats(save.talents).applying(boost?.effects)
        let style = WorldStyle.of(world.id)
        var setup = RunSetup(
            mode: .solo,
            world: world,
            rule: ArenaRule.daily(dayKey: dayKey),
            style: style,
            stats: stats,
            totalMs: stats.runDurationMs,
            isFirstRun: save.totalRuns == 0,
            hapticsEnabled: save.hapticsEnabled,
            soundEnabled: save.soundEnabled,
            ship: ShipLook.of(save: save, worldStyle: style),
            seed: nil,
            difficultyScale: world.difficultyScale,
            lifetimeFactor: 1,
            pausesSimulation: true,
            obstaclesOnlyBrake: false,
            // Wer eine Bonusrunde spielt, soll es waehrend der Runde sehen.
            hudCaption: boost?.run.map { BoostedRunText.hudCaption(factor: $0.factor) },
            scoreOffset: 0
        )
        setup.boost = boost
        setup.missionDay = DebugMissionDay.key(today: dayKey)
        return setup
    }

    /// GameScene.ts `create`, Endlos-Pfad: Welt, Dauer und Talente kommen aus
    /// der Sitzung, nicht aus dem Spielstand.
    static func endless(_ state: EndlessState, save: SaveData) -> RunSetup {
        let world = Endless.world(state.round)
        let stats = Talents.resolveStats(state.talents)
        let style = WorldStyle.of(world.id)
        let gate = GermanNumber.int(Int(Endless.totalGate(state.round)))
        return RunSetup(
            mode: .endless(state),
            world: world,
            rule: ArenaRule.endless(state),
            style: style,
            stats: stats,
            totalMs: Endless.roundMs,
            isFirstRun: false,
            hapticsEnabled: save.hapticsEnabled,
            soundEnabled: save.soundEnabled,
            ship: ShipLook.of(save: save, worldStyle: style),
            seed: nil,
            difficultyScale: world.difficultyScale * Endless.difficultyScale(state.round),
            lifetimeFactor: Endless.lifetimeScale(state.round),
            pausesSimulation: true,
            obstaclesOnlyBrake: true,
            hudCaption: "RUNDE \(state.round) \u{00B7} \(ArenaStage.label(worldId: world.id)) \u{00B7} ZIEL \(gate)",
            scoreOffset: state.totalScore
        )
    }

    /// Tageslauf: dauerhafte Talente und eigenes Schiff (Einzelspiel - der
    /// Vergleich laeuft ueber den Seed, nicht ueber das Aussehen).
    static func daily(worldId: String, key: String, save: SaveData) -> RunSetup {
        let world = Worlds.get(worldId)
        let stats = Talents.resolveStats(save.talents)
        let style = WorldStyle.of(world.id)
        var setup = RunSetup(
            mode: .daily(key: key),
            world: world,
            rule: ArenaRule.daily(dayKey: key),
            style: style,
            stats: stats,
            totalMs: stats.runDurationMs,
            isFirstRun: false,
            hapticsEnabled: save.hapticsEnabled,
            soundEnabled: save.soundEnabled,
            ship: ShipLook.of(save: save, worldStyle: style),
            seed: ChallengeSystem.dailySeed(worldId: world.id, key: key),
            difficultyScale: world.difficultyScale,
            lifetimeFactor: 1,
            pausesSimulation: false,
            obstaclesOnlyBrake: false,
            hudCaption: "TAGESLAUF",
            scoreOffset: 0
        )
        setup.missionDay = DebugMissionDay.key(today: key)
        return setup
    }

    /// Bot-Duell: temporaerer Build, Weltfarbe statt gekaufter Optik
    /// (GameScene.ts `versteckeKosmetik` - der Vergleich haengt am Spiel,
    /// nicht am Guthaben).
    static func bot(_ challenge: ChallengeSystem, save: SaveData) -> RunSetup? {
        guard let state = challenge.getState(), state.kind == .bot else { return nil }
        let world = Worlds.get(state.worldId)
        let playerIndex = challenge.currentPlayerIndex()
        let stats = Talents.resolveStats(challenge.duelTalentDraft(for: playerIndex))
        let style = WorldStyle.of(world.id)
        return RunSetup(
            mode: .bot(challenge),
            world: world,
            rule: ArenaRule.duel(seed: state.seed),
            style: style,
            stats: stats,
            totalMs: stats.runDurationMs,
            isFirstRun: false,
            hapticsEnabled: save.hapticsEnabled,
            soundEnabled: save.soundEnabled,
            ship: ShipLook.neutral(worldStyle: style),
            seed: state.seed,
            difficultyScale: world.difficultyScale,
            lifetimeFactor: 1,
            pausesSimulation: false,
            obstaclesOnlyBrake: false,
            hudCaption: "\(challenge.playerLabel(playerIndex).uppercased()) \u{00B7} GEGEN BOT",
            scoreOffset: 0
        )
    }

    /// Online-Duell: wie das Bot-Duell temporaerer Build und neutrale Optik,
    /// dazu Seed und Welt des Raums. Ohne Startzeit gibt es keine Runde.
    @MainActor
    static func online(_ challenge: ChallengeSystem, session: OnlineDuelSession, save: SaveData) -> RunSetup? {
        guard let state = challenge.getState(), state.kind == .duelOnline, state.online != nil,
            let startAt = session.snapshot.startAtLocalMs
        else { return nil }
        let world = Worlds.get(state.worldId)
        let playerIndex = challenge.currentPlayerIndex()
        let stats = Talents.resolveStats(challenge.duelTalentDraft(for: playerIndex))
        let style = WorldStyle.of(world.id)
        var setup = RunSetup(
            mode: .online(session),
            world: world,
            rule: ArenaRule.duel(seed: state.seed),
            style: style,
            stats: stats,
            totalMs: stats.runDurationMs,
            isFirstRun: false,
            hapticsEnabled: save.hapticsEnabled,
            soundEnabled: save.soundEnabled,
            ship: ShipLook.neutral(worldStyle: style),
            seed: state.seed,
            difficultyScale: world.difficultyScale,
            lifetimeFactor: 1,
            pausesSimulation: false,
            obstaclesOnlyBrake: false,
            hudCaption: OnlineDuelText.hudCaption(localLabel: challenge.playerLabel(playerIndex)),
            scoreOffset: 0
        )
        setup.onlineStartAtLocalMs = startAt
        return setup
    }

    var onlineSession: OnlineDuelSession? {
        if case let .online(session) = mode { return session }
        return nil
    }

    var endlessState: EndlessState? {
        if case let .endless(state) = mode { return state }
        return nil
    }

    /// GameScene.ts: Punkte tragen Talent- und Weltbonus, XP zusaetzlich den
    /// globalen XP-Faktor. `Math.round` auf das Serienfenster wie in TS.
    func makeScoring() -> ScoreSystem {
        guard let state = endlessState else {
            return ScoreSystem(
                comboGraceMs: Double(JS.roundToInt(stats.comboGraceMs)),
                scoreMultiplier: stats.scoreMultiplier * world.scoreMultiplier,
                xpMultiplier: stats.xpMultiplier * world.xpMultiplier * Balance.shared.xpGlobalMultiplier,
                seriesMultiplierBonus: stats.seriesMultiplierBonus,
                critChance: stats.critChance
            )
        }
        // Endlos: Rundenfaktor auf Punkte und XP, schrumpfendes Fenster, und
        // die Serie der Vorrunde startet geschuetzt mit offenem Fenster.
        let rewards = Endless.rewards(state.round)
        let carried = state.carriedCombo ?? 0
        return ScoreSystem(
            comboGraceMs: EndlessSystem.comboGraceMs(base: stats.comboGraceMs, round: state.round),
            scoreMultiplier: stats.scoreMultiplier * world.scoreMultiplier * rewards.scoreMultiplier,
            xpMultiplier: stats.xpMultiplier * world.xpMultiplier * Balance.shared.xpGlobalMultiplier
                * rewards.xpMultiplier,
            seriesMultiplierBonus: stats.seriesMultiplierBonus,
            critChance: stats.critChance,
            rescueUsed: state.rescueUsed ?? false,
            initialCombo: carried,
            shieldMs: EndlessSystem.shieldMs(carriedCombo: carried),
            initialHoldProgress: Int(state.carriedHoldProgress ?? 0)
        )
    }

    /// Nur Duell und Tageslauf werden geseedet - beide Seiten bekommen
    /// dieselbe Abfolge; Solo bleibt jeder Run eine neue Jagd (GameScene.ts).
    /// Der ungeseedete Generator zieht seinen Seed wie Phaser aus Uhrzeit und
    /// Zufall (`RandomDataGenerator.init()`).
    func makeSpawner(playfield: PlayfieldRect) -> SpawnSystem {
        SpawnSystem(
            rng: seed.map { RandomDataGenerator(seeds: [$0]) } ?? RandomDataGenerator(),
            bounds: playfield,
            modifier: rule,
            obstacleMode: world.obstacleMode,
            difficultyScale: difficultyScale,
            synchronizedPositions: seed != nil,
            // Die Weltbeute der Stufe kommt zum Spuersinn dazu; `rare_bonus`
            // der Regel addiert SpawnSystem selbst.
            rarityPromotionChance: stats.rarityPromotionChance + world.lootPromotion
        )
    }

    /// GameScene.ts `setWorldInertia`-Aufruf: nur die Regel Traegheit bremst die Lenkung.
    var inertiaFactor: Double {
        rule == .inertia ? GameConfig.worldInertiaFactor : 1
    }

    /// Port von `activeTalentLines` (GameScene.ts) fuer die Pausenliste.
    var activeTalentLines: [ActiveTalentLine] {
        var lines: [ActiveTalentLine] = []
        func rank(_ id: TalentId) -> Int { stats.talentRanks[id] ?? 0 }
        let percent = 100.0
        let msPerSecond = 1000.0
        let reach = stats.collectRadius - GameConfig.playerBaseCollectRadius
        let speed = JS.roundToInt((stats.moveSpeed / GameConfig.playerBaseSpeed - 1) * percent)
        let run = JS.roundToInt((stats.runDurationMs - GameConfig.runDurationMs) / msPerSecond)
        let comboMs = JS.roundToInt(stats.comboGraceMs - GameConfig.comboGraceMs)
        let promotion = JS.roundToInt(stats.rarityPromotionChance * percent)
        let xp = JS.roundToInt((stats.xpMultiplier - 1) * percent)
        let score = JS.roundToInt((stats.scoreMultiplier - 1) * percent)
        let shield = JS.roundToInt(stats.obstacleResistance * percent)
        let resonance = String(format: "%.2f", stats.seriesMultiplierBonus).replacingOccurrences(of: ".", with: ",")

        if reach > 0 { lines.append(.init(name: "REICHWEITE", rank: rank(.reach), effect: "+\(JS.roundToInt(reach))")) }
        if speed > 0 { lines.append(.init(name: "TEMPO", rank: rank(.swiftness), effect: "+\(speed)%")) }
        if stats.magnetRadius > 0 {
            lines.append(.init(name: "MAGNET", rank: rank(.magnetism), effect: "+\(JS.roundToInt(stats.magnetRadius))"))
        }
        if run > 0 { lines.append(.init(name: "AUSDAUER", rank: rank(.endurance), effect: "+\(run)s")) }
        if comboMs > 0 { lines.append(.init(name: "FOKUS", rank: rank(.focus), effect: "+\(comboMs)ms")) }
        if promotion > 0 {
            lines.append(.init(name: "SP\u{00DC}RSINN", rank: rank(.prospector), effect: "+\(promotion)%"))
        }
        if xp > 0 { lines.append(.init(name: "XP", rank: rank(.insight), effect: "+\(xp)%")) }
        if score > 0 { lines.append(.init(name: "PUNKTE", rank: rank(.fortune), effect: "+\(score)%")) }
        if stats.seriesMultiplierBonus > 0 {
            lines.append(.init(name: "RESONANZ", rank: rank(.resonance), effect: "+\(resonance)x"))
        }
        if shield > 0 { lines.append(.init(name: "SCHUTZFELD", rank: rank(.shield), effect: "-\(shield)%")) }
        // Ohne Rang wirkt hier nur ein Laufeffekt (Tempo, Magnet, Fenster) -
        // der steht im Pausenbildschirm eigens, nicht als Talent.
        return lines.filter { $0.rank > 0 }
    }
}
