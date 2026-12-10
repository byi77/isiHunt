import Foundation
import IsiHuntCore

/// Alles, was ein Solo-Run vor dem ersten Frame aus dem Spielstand ableitet -
/// der Regelteil von `GameScene.ts create()`.
///
/// Getrennt von der Szene, damit die Szene nur noch Darstellung und Takt
/// enthaelt und diese Ableitung ohne SpriteKit lesbar bleibt.
struct RunSetup {
    let world: WorldDef
    let style: WorldStyle
    /// `resolveStats(save.talents)` - Solo nutzt den dauerhaften Talentbaum.
    let stats: PlayerStats
    /// Solo-Runs dauern `stats.runDurationMs` (Ausdauer verlaengert).
    let totalMs: Double
    /// GameScene.ts `firstHuntHint`: nur beim allerersten Run.
    let isFirstRun: Bool
    let hapticsEnabled: Bool
    /// `SaveData.soundEnabled` - der Tonschalter aus den Einstellungen.
    let soundEnabled: Bool
    /// Getragene Schiffsform und -farbe aus dem Shop.
    let ship: ShipLook

    static func solo(worldId: String, save: SaveData) -> RunSetup {
        let world = Worlds.get(worldId)
        let stats = Talents.resolveStats(save.talents)
        let style = WorldStyle.of(world.id)
        return RunSetup(
            world: world,
            style: style,
            stats: stats,
            totalMs: stats.runDurationMs,
            isFirstRun: save.totalRuns == 0,
            hapticsEnabled: save.hapticsEnabled,
            soundEnabled: save.soundEnabled,
            ship: ShipLook.of(save: save, worldStyle: style)
        )
    }

    /// GameScene.ts: Punkte tragen Talent- und Weltbonus, XP zusaetzlich den
    /// globalen XP-Faktor. `Math.round` auf das Serienfenster wie in TS.
    func makeScoring() -> ScoreSystem {
        ScoreSystem(
            comboGraceMs: Double(JS.roundToInt(stats.comboGraceMs)),
            scoreMultiplier: stats.scoreMultiplier * world.scoreMultiplier,
            xpMultiplier: stats.xpMultiplier * world.xpMultiplier * Balance.shared.xpGlobalMultiplier,
            seriesMultiplierBonus: stats.seriesMultiplierBonus,
            critChance: stats.critChance
        )
    }

    /// Nur im Duell wird geseedet - Solo bleibt jeder Run eine neue Jagd
    /// (GameScene.ts). Der ungeseedete Generator zieht seinen Seed wie
    /// Phaser aus Uhrzeit und Zufall (`RandomDataGenerator.init()`).
    func makeSpawner(playfield: PlayfieldRect) -> SpawnSystem {
        SpawnSystem(
            rng: RandomDataGenerator(),
            bounds: playfield,
            modifier: world.modifier,
            obstacleMode: world.obstacleMode,
            difficultyScale: world.difficultyScale,
            synchronizedPositions: false,
            // Die Weltbeute kommt zum Spuersinn dazu; `rare_bonus` addiert
            // SpawnSystem selbst.
            rarityPromotionChance: stats.rarityPromotionChance + world.lootPromotion
        )
    }

    /// GameScene.ts `setWorldInertia`-Aufruf: nur Traegheitswelten bremsen die Lenkung.
    var inertiaFactor: Double {
        world.modifier == .inertia ? GameConfig.worldInertiaFactor : 1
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
        return lines
    }
}
