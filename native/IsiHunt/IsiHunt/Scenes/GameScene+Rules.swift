import IsiHuntCore
import SpriteKit

/// Die Update-Schritte eines Frames - je Methode ein Gegenstueck in
/// `GameScene.ts` unter "Update-Schritte" und "Spielhandlungen".
extension GameScene {
    // MARK: Figur

    func updatePlayer(dtSec: Double) {
        var direction = input.direction(fromX: player.x, fromY: player.y)
        #if DEBUG
        if DebugAutopilot.enabled, direction.x == 0, direction.y == 0 {
            direction = DebugAutopilot.direction(from: GamePoint(x: player.x, y: player.y), orbs: collectibles)
        }
        #endif
        player.move(dtSec: dtSec, direction: direction, bounds: playfield)
        player.syncNode(in: space)
    }

    // MARK: Serie

    /// GameScene.ts `updateCombo`: Zerfall, Wiedergeburt und das Serienfenster.
    func updateCombo(deltaMs: Double) {
        let result = scoring.update(deltaMs)
        if result.comboRevived {
            rescueUsedThisRound = true
            let at = space.scenePoint(player.x, player.y)
            effects.floatingText(at: at, text: "WIEDERGEBURT", color: PaletteHex.gold, size: HudLayout.floatingFontSize)
            effects.rescueFlash(at: at)
            hud.setCombo(
                combo: scoring.currentCombo, multiplier: scoring.currentMultiplier,
                holdProgress: scoring.currentHoldProgress, rescueReady: false
            )
        }
        if result.comboReset {
            hud.setCombo(combo: 0, multiplier: 1, holdProgress: 0, rescueReady: false)
            // Mit der Serie faellt ihr Beweglichkeitsbonus - die Blende in der
            // Figur laesst ihn auslaufen, statt ihn abzuschneiden.
            player.setSeriesAgility(ScoreRules.agilityForSeries(0))
        }

        // Nur bei sichtbarer Aenderung melden; ein Hundertstel ist feiner, als
        // der Balken zeigen kann.
        let ratio = scoring.comboTimerRatio
        if abs(ratio - lastComboWindowRatio) >= RunVisuals.lifetimeArcRedrawStep
            || (ratio == 0 && lastComboWindowRatio != 0) {
            lastComboWindowRatio = ratio
            hud.setComboWindow(ratio: ratio)
        }
    }

    // MARK: Relikte

    /// `tickCollectibles` (RunUpdateSystem.ts): rueckwaerts, Ablauf vor
    /// Kollision - ein Relikt, das in diesem Frame verfaellt, ist verpasst,
    /// auch wenn die Figur es gerade beruehrt.
    func updateCollectibles(dtSec: Double, deltaMs: Double) {
        let magnetSource = setup.stats.magnetRadius > 0 ? GamePoint(x: player.x, y: player.y) : nil
        var index = collectibles.count - 1
        while index >= 0 {
            let orb = collectibles[index]
            orb.tick(
                dtSec: dtSec, deltaMs: deltaMs, bounds: playfield, magnetSource: magnetSource,
                magnetRadius: setup.stats.magnetRadius, magnetPullSpeed: setup.stats.magnetPullSpeed
            )
            orb.syncNode(in: space)
            if orb.isExpired {
                miss(orb, at: index)
            } else if isTouching(orb.x, orb.y, radius: orb.radius) {
                collect(orb, at: index)
            }
            index -= 1
        }
    }

    /// Distanztest statt Physik - exakt, billig, nachvollziehbar (ARCHITECTURE.md 5).
    func isTouching(_ x: Double, _ y: Double, radius: Double) -> Bool {
        let reach = player.collectRadius + radius
        let dx = player.x - x
        let dy = player.y - y
        return dx * dx + dy * dy <= reach * reach
    }

    func collect(_ orb: CollectibleNode, at index: Int) {
        let outcome = scoring.registerCollect(orb.rarity)
        collectibles.remove(at: index)
        let position = space.scenePoint(orb.x, orb.y)
        orb.playCollectAndRemove()
        effects.catchBurst(at: position, rarity: orb.rarity)
        sound.collected(orb.rarity.id)
        if outcome.comboIncreased { sound.comboChanged(outcome.combo) }
        if outcome.multiplierIncreased { hud.pulseMultiplier() }

        effects.floatingText(
            at: position,
            text: outcome.crit ? "+\(GermanNumber.int(outcome.awardedPoints))!" : "+\(GermanNumber.int(outcome.awardedPoints))",
            color: RarityDisplay.color(orb.rarity.id), size: HudLayout.floatingFontSize, crit: outcome.crit
        )
        if outcome.holdStep {
            // Weisse Faenge steigern die Serie in Bruchteilen - das soll man
            // sehen, sonst wirkt der weisse Fang wertlos.
            let step = 1 / Double(GameConfig.seriesHoldCatchesPerStep)
            effects.floatingText(
                at: space.scenePoint(orb.x, orb.y + RunVisuals.seriesHoldLabelOffsetY),
                text: outcome.comboIncreased ? "+1 SERIE" : "+\(GermanNumber.upToOne(step)) SERIE",
                color: PaletteHex.seriesHold, size: HudLayout.floatingSmallFontSize
            )
        }
        haptics.caught(orb.rarity.id)

        hud.setScore(setup.scoreOffset + scoring.currentScore)
        player.setSeriesAgility(ScoreRules.agilityForSeries(outcome.combo))
        hud.setCombo(
            combo: outcome.combo, multiplier: outcome.multiplier,
            holdProgress: outcome.holdProgress, rescueReady: scoring.rescueReady
        )
    }

    func miss(_ orb: CollectibleNode, at index: Int) {
        scoring.registerMiss()
        sound.missed(orb.rarity.id)
        collectibles.remove(at: index)
        orb.node.removeFromParent()
    }

    // MARK: Vorwarnung

    func updatePendingCollectibles(deltaMs: Double) {
        var index = pendingCollectibles.count - 1
        while index >= 0 {
            let pending = pendingCollectibles[index]
            pending.remainingMs -= deltaMs
            if pending.remainingMs <= 0 {
                pending.marker.removeFromParent()
                spawnCollectible(pending.request)
                pendingCollectibles.remove(at: index)
            }
            index -= 1
        }
    }

    func clearPendingCollectibles() {
        for pending in pendingCollectibles { pending.marker.removeFromParent() }
        pendingCollectibles.removeAll()
    }

    // MARK: Spawns

    func updateSpawning(deltaMs: Double) {
        let progress = 1 - remainingMs / totalMs
        guard let request = spawner.update(
            deltaMs: deltaMs, runProgress: progress,
            activeCount: collectibles.count + pendingCollectibles.count + obstacles.count,
            playerX: player.x, playerY: player.y
        ) else { return }

        if request.kind == .obstacle, let mode = request.obstacleMode {
            spawnObstacle(request.x, request.y, mode: mode)
            return
        }
        if Rarities.hasRareSpawnWarning(request.rarity.id) {
            // Nahe am Rundenende bleibt wenigstens ein kurzer Fangmoment.
            let leadMs = Swift.min(
                RunVisuals.rareWarningLeadMs,
                Swift.max(0, remainingMs - deltaMs - RunVisuals.rareWarningMinimumVisibleMs)
            )
            if leadMs > deltaMs {
                let pending = PendingSpawn(
                    request: request, leadMs: leadMs, at: space.scenePoint(request.x, request.y)
                )
                pending.marker.zPosition = ZLayer.warning
                world.addChild(pending.marker)
                pendingCollectibles.append(pending)
                return
            }
        }
        spawnCollectible(request)
    }

    func spawnCollectible(_ request: SpawnRequest) {
        let orb = CollectibleNode(
            x: request.x, y: request.y, rarity: request.rarity, request: request, lifetimeFactor: lifetimeFactor
        )
        orb.node.zPosition = ZLayer.collectible
        orb.syncNode(in: space)
        world.addChild(orb.node)
        collectibles.append(orb)
    }

    func spawnObstacle(_ x: Double, _ y: Double, mode: ObstacleMode) {
        let obstacle = ObstacleNode(x: x, y: y, mode: mode)
        obstacle.node.zPosition = ZLayer.obstacle
        obstacle.syncNode(in: space)
        world.addChild(obstacle.node)
        obstacles.append(obstacle)
    }

    // MARK: Hindernisse

    /// GameScene.ts `updateObstacles`: Bremsfeld verlangsamt, Strafe kostet
    /// Zeit und zaehlt als verpasst. Das Schutzfeld-Talent schwaecht beides.
    func updateObstacles(deltaMs: Double) {
        var index = obstacles.count - 1
        while index >= 0 {
            let obstacle = obstacles[index]
            obstacle.tick(deltaMs: deltaMs, bounds: playfield)
            obstacle.syncNode(in: space)
            defer { index -= 1 }
            guard isTouching(obstacle.x, obstacle.y, radius: obstacle.radius), obstacle.canHit else { continue }

            obstacle.markHit()
            let effectScale = 1 - setup.stats.obstacleResistance
            let at = space.scenePoint(obstacle.x, obstacle.y)
            if obstacle.mode == .brake || setup.obstaclesOnlyBrake {
                player.applySlow(
                    durationMs: GameConfig.worldBrakeDurationMs * effectScale,
                    factor: 1 - (1 - GameConfig.worldBrakeFactor) * effectScale
                )
                effects.floatingText(
                    at: at, text: "VERLANGSAMT", color: ObstacleNode.color(.brake), size: HudLayout.floatingFontSize
                )
            } else {
                let penaltyMs = Double(JS.roundToInt(GameConfig.worldPenaltyMs * effectScale))
                remainingMs = Swift.max(0, remainingMs - penaltyMs)
                scoring.registerMiss()
                effects.floatingText(
                    at: at, text: "-\(GermanNumber.fixedOne(penaltyMs / 1000)) s",
                    color: ObstacleNode.color(.penalty), size: HudLayout.floatingFontSize
                )
            }
            effects.obstacleHit(at: at, color: ObstacleNode.color(obstacle.mode))
            sound.obstacleHit(obstacle.mode)
            haptics.obstacleHit()
            obstacle.node.removeFromParent()
            obstacles.remove(at: index)
        }
    }

    // MARK: Zeit und Ende

    func updateTimer(deltaMs: Double) {
        remainingMs = Swift.max(0, remainingMs - deltaMs)
        hud.setTimer(remainingMs: remainingMs, totalMs: totalMs)
        if remainingMs <= 0 { endRun() }
    }

    /// GameScene.ts `endRun`. Gerechnet und gespeichert wird sofort; das
    /// Ergebnis erscheint erst nach `runEndLingerMs`, damit der letzte Fang
    /// ausklingt.
    func endRun() {
        guard phase != .ended else { return }
        phase = .ended
        clearPendingCollectibles()
        removeShieldRing()
        let outcome = RunFinisher.finish(
            setup: setup, scoring: scoring, frameStats: frameStats.summary,
            carry: .init(
                combo: scoring.currentCombo, holdProgress: scoring.currentHoldProgress,
                rescueUsed: rescueUsedThisRound)
        )
        finishedOutcome = outcome
        // GameScene.ts: Live-Stand "fertig" und Ergebnis gehen sofort raus -
        // die anderen spielen womoeglich noch und sollen es nicht erst nach
        // dem Ausklang sehen.
        if case let .online(result) = outcome { setup.onlineSession?.finishRound(result) }
        lingerRemainingMs = RunVisuals.runEndLingerMs
        sound.runEnded(levelsGained: outcome.levelsGained, achievements: outcome.achievementCount)
    }

    func updateLinger(deltaMs: Double) {
        guard let outcome = finishedOutcome else { return }
        lingerRemainingMs -= deltaMs
        if lingerRemainingMs > 0 { return }
        finishedOutcome = nil
        runDelegate?.runFinished(outcome)
    }

    // MARK: Mitgenommene Serie (Endlos)

    /// GameScene.ts `create` (`carriedSeries`): HUD und Figur zeigen die
    /// Serie der Vorrunde schon im Countdown, samt Schutzring.
    func showCarriedSeries() {
        let combo = scoring.currentCombo
        guard combo > 0 else { return }
        hud.setCombo(
            combo: combo, multiplier: scoring.currentMultiplier,
            holdProgress: scoring.currentHoldProgress, rescueReady: scoring.rescueReady
        )
        hud.setComboWindow(ratio: 1)
        player.setSeriesAgility(ScoreRules.agilityForSeries(combo))
        guard scoring.shieldRatio > 0 else { return }
        let ring = SKShapeNode()
        ring.strokeColor = UIColor(hex: PaletteHex.daily)
        ring.fillColor = UIColor(hex: PaletteHex.daily, alpha: SeriesShieldStyle.fillAlpha)
        ring.lineWidth = SeriesShieldStyle.lineWidth
        ring.zPosition = ZLayer.player - 1
        world.addChild(ring)
        shieldRing = ring
    }

    /// GameScene.ts `announceCarriedSeries`: Der Schutz beginnt jetzt.
    func announceCarriedSeries() {
        guard scoring.currentCombo > 0 else { return }
        effects.floatingText(
            at: space.scenePoint(player.x, player.y), text: "SERIE GESCH\u{00DC}TZT",
            color: PaletteHex.daily, size: HudLayout.floatingFontSize
        )
    }

    /// GameScene.ts `updateShieldRing`: schrumpft und verblasst mit dem
    /// Schutz, flackert in der letzten Sekunde, damit sein Ende nicht
    /// ueberrascht.
    func updateShieldRing(deltaMs: Double) {
        guard let ring = shieldRing else { return }
        let ratio = scoring.shieldRatio
        if ratio <= 0 {
            removeShieldRing()
            return
        }
        shieldElapsedMs += deltaMs
        let style = SeriesShieldStyle.self
        let blinkOff = ratio < style.blinkBelowRatio && !UIAccessibility.isReduceMotionEnabled
            && Int((shieldElapsedMs / style.blinkPeriodMs).rounded(.down)) % 2 == 1
        let radius = player.collectRadius * (style.radiusEnd + (style.radiusStart - style.radiusEnd) * ratio)
        // Pfad neu statt skalieren: Ein skalierter SKShapeNode zeichnet Linie
        // und Fuellung unsauber. Ein Kreis je Frame ist billig.
        ring.path = CGPath(
            ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2), transform: nil)
        ring.alpha = blinkOff ? style.alphaMin : style.alphaMin + (style.alphaMax - style.alphaMin) * ratio
        ring.position = space.scenePoint(player.x, player.y)
    }

    func removeShieldRing() {
        shieldRing?.removeFromParent()
        shieldRing = nil
    }
}
