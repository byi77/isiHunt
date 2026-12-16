import Foundation
import Testing
@testable import IsiHuntCore

@Suite("Konfiguration gegen TypeScript")
struct ConfigTests {
    static let config = Fixtures.config

    @Test("GameConfig: portierte Regelwerte und bewusst ausgelassene Darstellung")
    func gameConfig() {
        let b = Balance.shared
        let ported: [String: Double] = [
            "GAME_WIDTH": GameConfig.gameWidth,
            "GAME_HEIGHT": GameConfig.designGameHeight,
            "PLAYFIELD_PADDING_TOP": GameConfig.playfieldPaddingTop,
            "PLAYFIELD_PADDING_BOTTOM": GameConfig.playfieldPaddingBottom,
            "PLAYFIELD_PADDING_X": GameConfig.playfieldPaddingX,
            "RUN_DURATION_MS": GameConfig.runDurationMs,
            "COUNTDOWN_STEPS": Double(GameConfig.countdownSteps),
            "COUNTDOWN_STEP_MS": GameConfig.countdownStepMs,
            "PLAYER_BASE_SPEED": GameConfig.playerBaseSpeed,
            "PLAYER_ACCEL_RESPONSE": GameConfig.playerAccelResponse,
            "PLAYER_BASE_COLLECT_RADIUS": GameConfig.playerBaseCollectRadius,
            "POINTER_DEADZONE": GameConfig.pointerDeadzone,
            "POINTER_THROTTLE_DISTANCE": GameConfig.pointerThrottleDistance,
            "POINTER_THROTTLE_MIN": GameConfig.pointerThrottleMin,
            "MAGNET_PULL_SPEED": GameConfig.magnetPullSpeed,
            "SPAWN_INTERVAL_MS": GameConfig.spawnIntervalMs,
            "SPAWN_RAMP_FACTOR": GameConfig.spawnRampFactor,
            "MAX_ACTIVE_COLLECTIBLES": Double(GameConfig.maxActiveCollectibles),
            "SPAWN_MIN_DISTANCE_TO_PLAYER": GameConfig.spawnMinDistanceToPlayer,
            "SPAWN_POSITION_CANDIDATES": Double(GameConfig.spawnPositionCandidates),
            "SPAWN_INTERVAL_JITTER_MIN": GameConfig.spawnIntervalJitterMin,
            "SPAWN_INTERVAL_JITTER_MAX": GameConfig.spawnIntervalJitterMax,
            "WORLD_OBSTACLE_BASE_CHANCE": GameConfig.worldObstacleBaseChance,
            "WORLD_OBSTACLE_END_CHANCE": GameConfig.worldObstacleEndChance,
            "WORLD_BRAKE_DURATION_MS": GameConfig.worldBrakeDurationMs,
            "WORLD_BRAKE_FACTOR": GameConfig.worldBrakeFactor,
            "WORLD_PENALTY_MS": GameConfig.worldPenaltyMs,
            "WORLD_OBSTACLE_HIT_COOLDOWN_MS": GameConfig.worldObstacleHitCooldownMs,
            "WORLD_INERTIA_FACTOR": GameConfig.worldInertiaFactor,
            "WORLD_DRIFT_MULTIPLIER": GameConfig.worldDriftMultiplier,
            "WORLD_SHORT_LIFETIME_SCALE": GameConfig.worldShortLifetimeScale,
            "WORLD_RARE_LIFETIME_SCALE": GameConfig.worldRareLifetimeScale,
            "WORLD_RARE_PROMOTION_CHANCE": GameConfig.worldRarePromotionChance,
            "WORLD_OBSTACLE_MAX_CHANCE": GameConfig.worldObstacleMaxChance,
            "WORLD_LIFETIME_SCALE_FLOOR": GameConfig.worldLifetimeScaleFloor,
            "WORLD_LIFETIME_SCALE_PER_DIFFICULTY": GameConfig.worldLifetimeScalePerDifficulty,
            "COMBO_GRACE_MS": GameConfig.comboGraceMs,
            "SERIES_RESCUE_MIN_COMBO": Double(GameConfig.seriesRescueMinCombo),
            "SERIES_HOLD_CATCHES_PER_STEP": Double(GameConfig.seriesHoldCatchesPerStep),
            "SERIES_RESCUE_GRACE_MULTIPLIER": GameConfig.seriesRescueGraceMultiplier,
            "SERIES_AGILITY_BLEND_MS": GameConfig.seriesAgilityBlendMs,
            "SERIES_TRAIL_LINE_WIDTH": GameConfig.seriesTrailLineWidth,
            "SERIES_TRAIL_GLOW_WIDTH_MULTIPLIER": GameConfig.seriesTrailGlowWidthMultiplier,
            "SERIES_TRAIL_GLOW_ALPHA": GameConfig.seriesTrailGlowAlpha,
            "SERIES_TRAIL_CORE_MIN_ALPHA": GameConfig.seriesTrailCoreMinAlpha,
            "SERIES_TRAIL_SAMPLE_MS": GameConfig.seriesTrailSampleMs,
            "SERIES_TRAIL_SMOOTHING_DIVISIONS": Double(GameConfig.seriesTrailSmoothingDivisions),
            "SERIES_TRAIL_IDLE_TICKS_PER_DROP": Double(GameConfig.seriesTrailIdleTicksPerDrop),
            "SERIES_TRAIL_BASE_LIFESPAN_MS": GameConfig.seriesTrailBaseLifespanMs,
            "SERIES_TRAIL_BASE_FREQUENCY_MS": GameConfig.seriesTrailBaseFrequencyMs,
            "SERIES_TRAIL_BASE_SCALE": GameConfig.seriesTrailBaseScale,
            "SERIES_TRAIL_BASE_ALPHA": GameConfig.seriesTrailBaseAlpha,
            "SAVE_VERSION": Double(GameConfig.saveVersion),
            // Aus balance.ts weitergereicht - in Swift nur ueber `Balance`.
            "RARE_CATCHES_PER_BONUS_COIN": b.rareCatchesPerBonusCoin,
            "EPIC_CATCHES_PER_BONUS_STEP": b.epicCatchesPerBonusStep,
            "EPIC_BONUS_COINS_PER_STEP": Double(b.epicBonusCoinsPerStep),
            "LEGENDARY_BONUS_COINS": Double(b.legendaryBonusCoins),
            "SERIES_RAISING_MIN_RARITY_INDEX": Double(b.seriesRaisingMinRarityIndex),
            "COMBO_MULTIPLIER_PER_EXTRA_SERIES": b.comboMultiplierPerExtraSeries,
            "MAX_LEVEL": Double(b.maxLevel),
            "XP_PER_RUN_REFERENCE": Double(b.xpPerRunReference),
            "LEVELS_PER_TALENT_POINT": Double(b.levelsPerTalentPoint),
            "COINS_PER_EXTRA_TALENT_POINT": Double(Balance.coinsPerExtraTalentPoint),
            "COINS_PER_RUN": Double(b.coinsPerRun),
            "COINS_PER_COLLECTION_STEP": Double(b.coinsPerCollectionStep),
            "COLLECTION_STEP_SIZE": b.collectionStepSize,
            "MAX_COLLECTION_BONUS_COINS": Double(b.maxCollectionBonusCoins),
            "COINS_PER_ACHIEVEMENT": Double(b.coinsPerAchievement),
            "COINS_PER_LEVEL": Double(b.coinsPerLevel),
            "TALENT_RESET_COST": Double(b.talentResetCost),
            "DAILY_LOGIN_BONUS_COINS": Double(b.dailyLoginBonusCoins),
            "DAILY_COMPLETION_BONUS_COINS": Double(b.dailyCompletionBonusCoins),
            "DAILY_COMPLETION_BONUS_XP": Double(b.dailyCompletionBonusXp),
            "DAILY_SCORE_BONUS_STEP": Double(b.dailyScoreBonusStep),
            "DAILY_SCORE_BONUS_COINS": Double(b.dailyScoreBonusCoins),
            "DAILY_SCORE_BONUS_XP": Double(b.dailyScoreBonusXp),
            "DAILY_SCORE_BONUS_MAX_TIERS": Double(b.dailyScoreBonusMaxTiers),
            "BOT_VICTORY_BONUS_XP": Double(b.botVictoryBonusXp),
            "BOT_VICTORY_BONUS_COINS": Double(b.botVictoryBonusCoins),
        ]
        // Darstellung, die bewusst in der App bleibt. Ein neuer TS-Wert, der
        // in keiner der beiden Listen steht, laesst den Test scheitern - so
        // muss jemand entscheiden, ob er Regel oder Darstellung ist.
        let presentationPrefixes = ["TALENT_", "SCROLL_", "RARITY_", "PLAYER_TRAIL_"]
        let expected = Self.config["gameConfig"].object
        for (key, value) in expected {
            if let swift = ported[key] {
                #expect(swift == value.double, "\(key)")
            } else {
                #expect(presentationPrefixes.contains { key.hasPrefix($0) }, "nicht zugeordnet: \(key)")
            }
        }
        #expect(Set(ported.keys).isSubset(of: Set(expected.keys)))
    }

    @Test("Seltenheiten")
    func rarities() {
        let expected = Self.config["rarities"]["all"].array
        #expect(expected.count == Rarities.all.count)
        for (def, e) in zip(Rarities.all, expected) {
            #expect(def.id.rawValue == e["id"].string)
            #expect(def.label == e["label"].string)
            #expect(Double(def.color) == e["color"].double)
            #expect(def.points == e["points"].double)
            #expect(def.xp == e["xp"].double)
            #expect(def.weight == e["weight"].double)
            #expect(def.lifetimeMs == e["lifetimeMs"].double)
            #expect(def.driftSpeed == e["driftSpeed"].double)
            #expect(def.radius == e["radius"].double)
            #expect(Rarities.hasRareSpawnWarning(def.id) == e["warning"].bool)
        }
    }

    @Test("rollRarity mit Phaser-Seeds")
    func rarityRolls() {
        for entry in Self.config["rarities"]["rolls"].array {
            let rng = RandomDataGenerator(seeds: entry["seeds"].strings)
            let ids = entry["ids"].strings.map { _ in Rarities.rollRarity(rng).id.rawValue }
            #expect(ids == entry["ids"].strings, "\(entry["label"].string)")
        }
    }

    @Test("Welten")
    func worlds() {
        let f = Self.config["worlds"]
        let expected = f["all"].array
        #expect(expected.count == Worlds.all.count)
        for (w, e) in zip(Worlds.all, expected) {
            #expect(w.id == e["id"].string)
            #expect(w.name == e["name"].string)
            #expect(Double(w.unlockLevel) == e["unlockLevel"].double)
            #expect(w.modifier.rawValue == e["modifier"].string)
            #expect(w.obstacleMode.rawValue == e["obstacleMode"].string)
            #expect(w.difficultyScale == e["difficultyScale"].double)
            #expect(w.scoreMultiplier == e["scoreMultiplier"].double)
            #expect(w.xpMultiplier == e["xpMultiplier"].double)
            #expect(w.lootPromotion == e["lootPromotion"].double)
            // Die Referenzdaten stammen aus der Zeit, als die Eigenheit an der Welt hing -
            // daher die fruehere Welt-Eigenheit explizit als Regel.
            #expect(Worlds.lootPromotion(w, rule: w.modifier) == e["totalLootPromotion"].double)
        }
        #expect(Worlds.get("gibt-es-nicht").id == f["unknownFallback"].string)
        for (level, ids) in f["unlockedByLevel"].array.enumerated() {
            #expect(Worlds.unlocked(level: level).map(\.id) == ids.strings, "Level \(level)")
        }
    }

    static func ranks(_ value: JSONValue) -> TalentRanks {
        TalentRanks(raw: value.object.mapValues(\.double))
    }

    @Test("Talente und resolveStats")
    func talents() {
        let f = Self.config["talents"]
        let expected = f["all"].array
        #expect(expected.count == Talents.all.count)
        for (t, e) in zip(Talents.all, expected) {
            #expect(t.id.rawValue == e["id"].string)
            #expect(t.group.rawValue == e["group"].string)
            #expect(t.name == e["name"].string)
            #expect(t.description == e["description"].string)
            #expect(Double(t.maxRank) == e["maxRank"].double)
            #expect(t.perRank == e["perRank"].string)
        }
        for entry in f["stats"].array {
            let s = Talents.resolveStats(Self.ranks(entry["ranks"]))
            let e = entry["stats"]
            for (key, value) in e["talentRanks"].object {
                #expect(Double(s.talentRanks[TalentId(rawValue: key)!]!) == value.double, "\(key)")
            }
            #expect(s.moveSpeed == e["moveSpeed"].double)
            #expect(s.collectRadius == e["collectRadius"].double)
            #expect(s.magnetRadius == e["magnetRadius"].double)
            #expect(s.magnetPullSpeed == e["magnetPullSpeed"].double)
            #expect(s.runDurationMs == e["runDurationMs"].double)
            #expect(s.comboGraceMs == e["comboGraceMs"].double)
            #expect(s.rarityPromotionChance == e["rarityPromotionChance"].double)
            #expect(s.xpMultiplier == e["xpMultiplier"].double)
            #expect(s.scoreMultiplier == e["scoreMultiplier"].double)
            #expect(s.seriesMultiplierBonus == e["seriesMultiplierBonus"].double)
            #expect(s.obstacleResistance == e["obstacleResistance"].double)
            #expect(s.critChance == e["critChance"].double)
        }
    }

    @Test("Endlosmodus")
    func endless() {
        let f = Self.config["endless"]
        for e in f["rounds"].array {
            let round = e["round"].int
            #expect(Endless.difficultyScale(round) == e["difficultyScale"].double, "Runde \(round)")
            #expect(Endless.gate(round) == e["gate"].double, "Runde \(round)")
            #expect(Endless.totalGate(round) == e["totalGate"].double, "Runde \(round)")
            #expect(Endless.world(round).id == e["worldId"].string, "Runde \(round)")
            let r = Endless.rewards(round)
            #expect(r.scoreMultiplier == e["rewards"]["scoreMultiplier"].double)
            #expect(r.xpMultiplier == e["rewards"]["xpMultiplier"].double)
            #expect(r.bonusCoins == e["rewards"]["bonusCoins"].double)
            #expect(Endless.seriesGraceScale(round) == e["seriesGraceScale"].double)
            #expect(Endless.lifetimeScale(round) == e["lifetimeScale"].double)
        }
        for e in f["talentChoices"].array {
            #expect(Endless.talentChoices(Self.ranks(e["ranks"])).map(\.rawValue) == e["choices"].strings)
        }
    }

    @Test("Duell-Konstanten")
    func challenge() {
        let f = Self.config["challenge"]
        let ported: [String: Double] = [
            "CHALLENGE_DEFAULT_PLAYER_COUNT": Double(ChallengeConfig.defaultPlayerCount),
            "CHALLENGE_MIN_PLAYER_COUNT": Double(ChallengeConfig.minPlayerCount),
            "CHALLENGE_MAX_PLAYER_COUNT": Double(ChallengeConfig.maxPlayerCount),
            "CHALLENGE_PLAYER_COUNT": Double(ChallengeConfig.defaultPlayerCount),
            "CHALLENGE_DURATION_MS": ChallengeConfig.durationMs,
            "DUEL_TALENT_POINT_BUDGET": Double(ChallengeConfig.duelTalentPointBudget),
            "DUEL_TALENT_DRAFT_DURATION_MS": ChallengeConfig.duelTalentDraftDurationMs,
            "CHALLENGE_BOT_NOISE_MODULO": Double(ChallengeConfig.botNoiseModulo),
            "CHALLENGE_BOT_NOISE_OFFSET": Double(ChallengeConfig.botNoiseOffset),
            "CHALLENGE_BOT_NOISE_SCALE": ChallengeConfig.botNoiseScale,
        ]
        #expect(Set(f["numbers"].object.keys) == Set(ported.keys))
        for (key, value) in f["numbers"].object {
            #expect(ported[key] == value.double, "\(key)")
        }
        #expect([0, 1, 2, 3, 4, 7].map(ChallengeConfig.playerLabel) == f["labels"].strings)
        for d in BotDifficulty.allCases {
            #expect(ChallengeConfig.botDifficultyRatio(d) == f["botRatios"][d.rawValue].double)
        }
    }
}
