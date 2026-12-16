import Foundation
import IsiHuntCore

/// Was der Ergebnisbildschirm von einem gewerteten Run zeigt.
struct RunSummary {
    let worldName: String
    let stats: RunStats
    let progression: ProgressionResult
    let bestScore: Int
    let levelProgress: LevelProgress
    /// Ob der Spielstand wirklich im Speicher steht (SaveSystem `save` meldet es).
    let saved: Bool
    let frameStats: String
    /// Endlos: die Summen der Sitzung - ResultScene.ts zeigt sie statt der Runde.
    var endless: EndlessState?
    /// XP-Bonusrunde: was der Server gebucht hat.
    var boost: BoostedRunSettlementInfo?
}

/// Anzeige einer gebuchten Bonusrunde auf der Ergebnisseite.
struct BoostedRunSettlementInfo {
    let factor: Double
    let bonusXp: Int
}

/// Ende einer XP-Bonusrunde: gespielt, aber noch nicht gebucht. Den
/// Fortschritt bucht allein der Server (`finish_boosted_run_internal`); die
/// Ergebnisseite sendet den Auftrag und zeigt danach den Profilstand.
struct BoostedRunOutcome {
    let worldId: String
    let worldName: String
    let stats: RunStats
    let pending: PendingBoostedFinish
    /// Der Auftrag steht im Speicher und ueberlebt einen Neustart.
    let persisted: Bool
    let frameStats: String
}

/// Ende einer Endlos-Runde: verbucht ist sie schon, offen ist nur, ob die
/// Sitzung weitergeht.
struct EndlessRoundResult {
    /// Sitzung nach der Buchung, noch in der gespielten Runde.
    let state: EndlessState
    let summary: RunSummary
    let passed: Bool
}

/// Ergebnis eines Tageslaufs oder Bot-Duells - ChallengeScene.ts `buildResult`.
struct ChallengeSummary {
    enum Kind { case daily, bot }

    struct Entry {
        let label: String
        let round: ChallengeRound
    }

    let kind: Kind
    let worldId: String
    let worldName: String
    let entries: [Entry]
    let winnerIndex: Int?
    /// Tageslauf: Bonus (Coins samt Level-Coins, XP). `nil`, wenn der Tag
    /// schon verbucht war.
    let dailyReward: (coins: Int, xp: Int)?
    /// Bot: Siegpraemie, nur bei Sieg.
    let botReward: BotVictoryReward?
    /// Tageslauf: der Lauf zaehlt zusaetzlich als normaler Fortschritt.
    let progression: ProgressionResult?
    let runXp: Int
    let saved: Bool
}

/// Wie ein Run endet - je Modus ein Weg (GameScene.ts `endRun`).
enum RunOutcome {
    case solo(RunSummary)
    case endless(EndlessRoundResult)
    case challenge(ChallengeSummary)
    /// Online-Duell: nur das Rundenergebnis - der Spielstand bleibt unberuehrt.
    case online(DuelRoundResult)
    /// XP-Bonusrunde: Buchung erst auf der Ergebnisseite, durch den Server.
    case boosted(BoostedRunOutcome)

    /// Fuer den Schlussklang: Levelaufstiege und neue Erfolge.
    var levelsGained: Int {
        switch self {
        case let .solo(summary): summary.progression.levelsGained
        case let .endless(result): result.summary.progression.levelsGained
        case let .challenge(summary): summary.progression?.levelsGained ?? 0
        case .online, .boosted: 0
        }
    }

    var achievementCount: Int {
        switch self {
        case let .solo(summary): summary.progression.unlockedAchievementIds.count
        case let .endless(result): result.summary.progression.unlockedAchievementIds.count
        case let .challenge(summary): summary.progression?.unlockedAchievementIds.count ?? 0
        case .online, .boosted: 0
        }
    }
}

/// Rundenende - `GameScene.ts endRun()` und `endEndlessRound()`.
///
/// Die Praemien werden hier verrechnet, nicht erst im Ergebnisbildschirm:
/// Von hier gehen dieselben Zahlen in den Spielstand und in die Outbox
/// (`ProgressOutbox`, Phase 4b). Ein spaeter aufgeschlagener Bonus waere
/// reine Anzeige. Eingereiht wird nur, was das Web auch hochlaedt: Solo,
/// Endlos-Runde, Tageslauf samt Bonus und ein Bot-Sieg mit Match-ID. Das
/// Online-Duell gibt nur sein Ergebnis an die Session.
///
/// Jeder Weg schreibt den Spielstand hoechstens einmal (CLAUDE.md "Der
/// Spielstand wird einmal pro Run geschrieben").
enum RunFinisher {
    /// Mitnahme aus der Szene, die der Endlos-Weg braucht.
    struct EndlessCarry {
        let combo: Int
        let holdProgress: Int
        let rescueUsed: Bool
    }

    static func finish(
        setup: RunSetup, scoring: ScoreSystem, frameStats: String, carry: EndlessCarry,
        saveSystem: SaveSystem = .shared, outbox: ProgressOutbox = .shared, now: Date = Date()
    ) -> RunOutcome {
        let raw = scoring.toRunStats(worldId: setup.world.id)
        let completedAt = JSDate.isoString(ms: now.timeIntervalSince1970 * 1000)
        switch setup.mode {
        case .solo:
            if let boost = setup.boost, let run = boost.run {
                return .boosted(finishBoosted(
                    raw: raw, run: run, boost: boost, setup: setup, frameStats: frameStats,
                    completedAt: completedAt, saveSystem: saveSystem))
            }
            return .solo(finishSolo(
                raw: raw, setup: setup, frameStats: frameStats, completedAt: completedAt,
                saveSystem: saveSystem, outbox: outbox, now: now))
        case let .endless(state):
            return .endless(finishEndless(
                raw: raw, state: state, setup: setup, carry: carry, frameStats: frameStats,
                completedAt: completedAt, saveSystem: saveSystem, outbox: outbox, now: now))
        case let .daily(key):
            return .challenge(finishDaily(
                raw: raw, key: key, setup: setup, completedAt: completedAt, saveSystem: saveSystem,
                outbox: outbox, now: now))
        case let .bot(challenge):
            return .challenge(finishBot(
                raw: raw, challenge: challenge, setup: setup, completedAt: completedAt, outbox: outbox))
        case .online:
            // GameScene.ts `endRun`, Zweig `duel-online`: Ein Duell-Durchgang
            // laesst den Spielstand unberuehrt - kein Fortschritt, keine
            // Outbox, kein Bestwert. Gewertet wird nur im Duell selbst (Server:
            // `submit_duel_result`, Rangliste "Duelle"). Abgeben tut die
            // Szene sofort, nicht erst nach dem Ausklang.
            return .online(DuelRoundResult(
                stats: withBonus(raw, totalMs: setup.totalMs, completedAt: completedAt)))
        }
    }

    /// GameScene.ts: Abschlusspraemie auf Punkte und XP - Solo, Tageslauf und
    /// Duell. Endlos-Runden bekommen sie nicht.
    private static func withBonus(_ raw: RunStats, totalMs: Double, completedAt: String?) -> RunStats {
        let bonus = RunBonusSystem.calculate(collected: raw.collected, bestCombo: raw.bestCombo)
        var stats = raw
        stats.score = raw.score + bonus.score
        stats.xpGained = raw.xpGained + bonus.xp
        stats.bonus = bonus
        stats.durationMs = totalMs
        stats.completedAt = completedAt
        return stats
    }

    private static func finishSolo(
        raw: RunStats, setup: RunSetup, frameStats: String, completedAt: String?,
        saveSystem: SaveSystem, outbox: ProgressOutbox, now: Date
    ) -> RunSummary {
        let stats = withBonus(raw, totalMs: setup.totalMs, completedAt: completedAt)
        var save = saveSystem.load()
        let progression = ProgressionSystem.applyRun(stats, to: &save, now: now, missionDay: setup.missionDay)
        let saved = saveSystem.save(save)
        // ResultScene.ts: einreihen, bevor irgendein Netzversuch startet.
        outbox.enqueueRun(stats: stats, progression: progression)
        return RunSummary(
            worldName: ArenaStage.label(worldId: setup.world.id), stats: stats, progression: progression, bestScore: save.bestScore,
            levelProgress: ProgressionSystem.getLevelProgress(save), saved: saved, frameStats: frameStats
        )
    }

    /// GameScene.ts `endRun`, Zweig `boostedRun`: Der Auftrag wird vor dem
    /// Wechsel gesichert, und es gibt KEINE lokale Fortschrittsbuchung und
    /// keine Outbox - sonst kaeme derselbe Lauf zweimal beim Server an.
    private static func finishBoosted(
        raw: RunStats, run: BoostedRunStart, boost: RunBoost, setup: RunSetup, frameStats: String,
        completedAt: String?, saveSystem: SaveSystem
    ) -> BoostedRunOutcome {
        let stats = withBonus(raw, totalMs: setup.totalMs, completedAt: completedAt)
        let input = BoostedRunRules.finishInput(
            runId: run.runId, stats: stats, save: saveSystem.load(), missionDay: setup.missionDay)
        let pending = PendingBoostedFinish(run: run, input: input, worldId: setup.world.id)
        let persisted = boost.service.savePendingFinish(account: boost.accountId, pending)
        if !persisted { print("[BoostedRun] Abschlussauftrag konnte nicht lokal gesichert werden") }
        return BoostedRunOutcome(
            worldId: setup.world.id, worldName: ArenaStage.label(worldId: setup.world.id), stats: stats, pending: pending,
            persisted: persisted, frameStats: frameStats)
    }

    /// GameScene.ts `endEndlessRound`: jede Runde ist ein eigener Run in der
    /// Progression - die Sitzung kann jederzeit enden, ohne Fortschritt zu
    /// verlieren.
    private static func finishEndless(
        raw: RunStats, state: EndlessState, setup: RunSetup, carry: EndlessCarry, frameStats: String,
        completedAt: String?, saveSystem: SaveSystem, outbox: ProgressOutbox, now: Date
    ) -> EndlessRoundResult {
        var session = state
        if carry.rescueUsed { session.rescueUsed = true }
        let passed = EndlessSystem.isPassed(session, roundScore: raw.score)
        let stats = EndlessSystem.roundStats(raw, state: session, completedAt: completedAt)
        var save = saveSystem.load()
        let progression = ProgressionSystem.applyRun(stats, to: &save, now: now)
        let saved = saveSystem.save(save)
        // GameScene.ts `endEndlessRound`: jede Runde, bestanden oder nicht.
        outbox.enqueueRun(stats: stats, progression: progression)
        EndlessSystem.record(
            &session, stats: stats, coinsGained: progression.coinsGained,
            carriedCombo: carry.combo, carriedHoldProgress: carry.holdProgress)
        var summary = RunSummary(
            worldName: ArenaStage.label(worldId: setup.world.id), stats: stats, progression: progression, bestScore: save.bestScore,
            levelProgress: ProgressionSystem.getLevelProgress(save), saved: saved, frameStats: frameStats
        )
        summary.endless = session
        return EndlessRoundResult(state: session, summary: summary, passed: passed)
    }

    /// GameScene.ts `endRun`, Tageslauf-Zweig: der Lauf zaehlt als normaler
    /// Fortschritt, der Tagesbonus kommt einmal je Tag dazu. Anders als TS in
    /// EINEM Schreibvorgang (`ChallengeSystem.applyDailyCompletion`).
    private static func finishDaily(
        raw: RunStats, key: String, setup: RunSetup, completedAt: String?, saveSystem: SaveSystem,
        outbox: ProgressOutbox, now: Date
    ) -> ChallengeSummary {
        let stats = withBonus(raw, totalMs: setup.totalMs, completedAt: completedAt)
        var save = saveSystem.load()
        let progression = ProgressionSystem.applyRun(stats, to: &save, now: now, missionDay: setup.missionDay)
        // GameScene.ts: Der Tagesbonus traegt die Ereignis-ID seines Laufs -
        // der Server bucht ihn erst, wenn genau dieser Lauf angekommen ist.
        // Bei einem schon verbuchten Tag geht der Lauf trotzdem hoch, nur
        // ohne Bonus (die Ablehnung 'Ungueltiger Tageslauf' wiegt dann nichts).
        let eventId = outbox.enqueueRun(stats: stats, progression: progression, dailyKey: key)
        let completion = ChallengeSystem.applyDailyCompletion(
            score: stats.score, key: key, eventId: eventId, to: &save)
        let saved = saveSystem.save(save)
        let round = ChallengeRound(score: stats.score, bestCombo: stats.bestCombo, totalCollected: stats.totalCollected)
        return ChallengeSummary(
            kind: .daily, worldId: setup.world.id, worldName: ArenaStage.label(worldId: setup.world.id),
            entries: [.init(label: "Tageslauf", round: round)], winnerIndex: nil,
            dailyReward: completion.map { ($0.coinsGained, $0.reward.xp) }, botReward: nil,
            progression: progression, runXp: stats.xpGained, saved: saved
        )
    }

    /// GameScene.ts `endRun`, Duell-Zweig: Der Durchgang laesst den Spielstand
    /// unberuehrt - nur der Siegbonus wird gebucht (`awardBotVictory`).
    private static func finishBot(
        raw: RunStats, challenge: ChallengeSystem, setup: RunSetup, completedAt: String?, outbox: ProgressOutbox
    ) -> ChallengeSummary {
        let stats = withBonus(raw, totalMs: setup.totalMs, completedAt: completedAt)
        challenge.submitRound(stats)
        let reward = challenge.awardBotVictory()
        // GameScene.ts: Nur mit Match-ID gibt es etwas, das der Server buchen kann.
        if let matchId = reward?.matchId { outbox.enqueueBotVictory(matchId: matchId) }
        let rounds = challenge.getState()?.rounds ?? []
        let entries = rounds.enumerated().map { index, round in
            ChallengeSummary.Entry(label: challenge.playerLabel(index), round: round)
        }
        return ChallengeSummary(
            kind: .bot, worldId: setup.world.id, worldName: ArenaStage.label(worldId: setup.world.id), entries: entries,
            winnerIndex: challenge.winnerIndex(), dailyReward: nil, botReward: reward,
            progression: nil, runXp: 0, saved: !SaveSystem.shared.lastSaveFailed()
        )
    }
}
