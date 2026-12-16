import Foundation
import Testing
@testable import IsiHuntCore

/// `modes.json` (erzeugt von `fixtures/modes.fixtures.ts` mit den echten
/// TS-Modulen), in die Swift-Typen dekodiert.
private struct ModesFixture: Decodable {
    struct Reward: Decodable, Equatable {
        let coins: Int
        let xp: Int
        let performanceTier: Int
    }

    struct DailyCase: Decodable {
        let name: String
        let initial: SaveData
        let worldId: String
        let run: RunStats
        let dailyKey: String
        let seed: String
        let startedCompleted: Bool
        let progression: ProgressionResult
        let reward: Reward?
        let dailyRewardCoins: Int?
        let save: SaveData
    }

    struct RoundValues: Decodable {
        let comboGraceMs: Double
        let lifetimeScale: Double
        let difficultyScale: Double
        let worldId: String
        let shieldMs: Double
    }

    struct EndlessStep: Decodable {
        let before: EndlessState
        let raw: RunStats
        let combo: Int
        let hold: Int
        let roundValues: RoundValues
        let passed: Bool
        let roundStats: RunStats
        let progression: ProgressionResult
        let afterRecord: EndlessState
        let talentPicks: Int
        let picked: [TalentId]
        let afterPicks: EndlessState
        let save: SaveData
    }

    struct EndlessCase: Decodable {
        let name: String
        let initial: SaveData
        let steps: [EndlessStep]
    }

    struct BotReward: Decodable, Equatable {
        let coins: Int
        let xp: Int
    }

    struct BotCase: Decodable {
        let name: String
        let initial: SaveData
        let difficulty: BotDifficulty
        let seed: String
        let run: RunStats
        let rounds: [ChallengeRound]
        let winner: Int?
        let reward: BotReward?
        let save: SaveData
    }

    let daily: [DailyCase]
    let endless: [EndlessCase]
    let bot: [BotCase]

    static let shared: ModesFixture = {
        do {
            return try JSONDecoder().decode(ModesFixture.self, from: Fixtures.data("modes"))
        } catch {
            fatalError("modes.json nicht in Swift-Typen lesbar: \(error)")
        }
    }()
}

private let fixtureNow = Date(timeIntervalSince1970: 1_765_368_000)

@Suite("Tageslauf gegen TypeScript")
struct DailyGoldenTests {
    @Test("Run plus Tagesbonus in einem Stand ergibt denselben Spielstand wie TS")
    func singleWriteMatchesTypeScript() throws {
        let cases = ModesFixture.shared.daily
        #expect(cases.count >= 5)
        for entry in cases {
            #expect(ChallengeSystem.dailySeed(worldId: entry.worldId, key: entry.dailyKey) == entry.seed, "\(entry.name)")
            #expect((entry.initial.lastDailyKey == entry.dailyKey) == entry.startedCompleted, "\(entry.name)")

            var save = entry.initial
            let progression = ProgressionSystem.applyRun(entry.run, to: &save, now: fixtureNow)
            // Sterne entfielen mit Schritt 3 des Arena-Umbaus (`ArenaRename`).
            #expect(progression == ArenaRename.withoutStars(entry.progression), "\(entry.name) progression")
            ArenaRename.grantRetiredStars(of: entry.progression, to: &save)
            let completion = ChallengeSystem.applyDailyCompletion(
                score: entry.run.score, key: entry.dailyKey, to: &save)

            let reward = completion.map {
                ModesFixture.Reward(coins: $0.reward.coins, xp: $0.reward.xp, performanceTier: $0.reward.performanceTier)
            }
            #expect(reward == entry.reward, "\(entry.name) reward")
            #expect(completion?.coinsGained == entry.dailyRewardCoins, "\(entry.name) dailyRewardCoins")
            #expect(save == entry.save, "\(entry.name) save")
        }
    }

    @Test("die Instanz-Variante und die reine Rechnung kommen zum selben Stand")
    func instanceMatchesStaticPath() throws {
        for entry in ModesFixture.shared.daily where entry.reward != nil {
            let (system, _) = makeTestSaveSystem()
            _ = system.save(entry.initial)
            let challenge = ChallengeSystem(save: system, bonuses: ProgressionChallengeBonuses(save: system))
            challenge.startDaily(entry.worldId)
            let key = try #require(challenge.getState()?.dailyKey)
            let viaInstance = challenge.completeDaily(entry.run)

            var direct = system.load()
            // Der Stand oben ist schon verbucht - die reine Rechnung muss jetzt sperren.
            #expect(ChallengeSystem.applyDailyCompletion(score: entry.run.score, key: key, to: &direct) == nil)

            var fresh = entry.initial
            let viaStatic = ChallengeSystem.applyDailyCompletion(score: entry.run.score, key: key, to: &fresh)
            #expect(viaStatic?.reward == viaInstance, "\(entry.name)")
            #expect(fresh == system.load(), "\(entry.name) save")
        }
    }
}

@Suite("Endlos-Ablauf gegen TypeScript")
struct EndlessGoldenTests {
    @Test("Rundenwerte, Ziel, Buchung, Talentwahl und Spielstand je Runde")
    func rounds() throws {
        var stepCount = 0
        for entry in ModesFixture.shared.endless {
            var save = entry.initial
            var state = EndlessSystem.newSession(id: "session-\(entry.name)")
            for step in entry.steps {
                let label = "\(entry.name) Runde \(state.round)"
                #expect(state == step.before, "\(label) vorher")

                let stats = Talents.resolveStats(state.talents)
                #expect(EndlessSystem.comboGraceMs(base: stats.comboGraceMs, round: state.round)
                    == step.roundValues.comboGraceMs, "\(label) Serienfenster")
                #expect(Endless.lifetimeScale(state.round) == step.roundValues.lifetimeScale, "\(label)")
                #expect(Endless.difficultyScale(state.round) == step.roundValues.difficultyScale, "\(label)")
                #expect(Endless.world(state.round).id == step.roundValues.worldId, "\(label) Welt")
                #expect(EndlessSystem.shieldMs(carriedCombo: state.carriedCombo ?? 0)
                    == step.roundValues.shieldMs, "\(label) Schutz")

                #expect(EndlessSystem.isPassed(state, roundScore: step.raw.score) == step.passed, "\(label) Ziel")
                let roundStats = EndlessSystem.roundStats(
                    step.raw, state: state, completedAt: try #require(step.roundStats.completedAt))
                #expect(roundStats == step.roundStats, "\(label) Statistik")

                let progression = ProgressionSystem.applyRun(roundStats, to: &save, now: fixtureNow)
                #expect(progression == step.progression, "\(label) Progression")
                #expect(save == step.save, "\(label) Spielstand")

                EndlessSystem.record(
                    &state, stats: roundStats, coinsGained: progression.coinsGained,
                    carriedCombo: step.combo, carriedHoldProgress: step.hold)
                #expect(state == step.afterRecord, "\(label) gebucht")
                #expect(EndlessSystem.talentPicks(afterRound: state.round) == step.talentPicks, "\(label) Wahlen")

                for id in step.picked {
                    #expect(EndlessSystem.pick(id, in: &state), "\(label) \(id)")
                }
                #expect(state == step.afterPicks, "\(label) nach der Wahl")
                if step.passed { state = EndlessSystem.nextRound(state) }
                stepCount += 1
            }
        }
        #expect(stepCount >= 8)
    }
}

@Suite("Bot-Duell gegen TypeScript")
struct BotGoldenTests {
    @Test("Bot-Ergebnis, Sieger, Praemie und Spielstand")
    func duels() throws {
        for entry in ModesFixture.shared.bot {
            let (system, _) = makeTestSaveSystem()
            _ = system.save(entry.initial)
            let seed = entry.seed
            let challenge = ChallengeSystem(
                save: system, bonuses: ProgressionChallengeBonuses(save: system), makeSeed: { seed })
            challenge.startBot("silberhain", difficulty: entry.difficulty)
            challenge.submitRound(entry.run)

            #expect(challenge.getState()?.rounds == entry.rounds, "\(entry.name) Runden")
            #expect(challenge.winnerIndex() == entry.winner, "\(entry.name) Sieger")
            let reward = challenge.awardBotVictory().map { ModesFixture.BotReward(coins: $0.coins, xp: $0.xp) }
            #expect(reward == entry.reward, "\(entry.name) Praemie")
            #expect(system.load() == entry.save, "\(entry.name) Spielstand")
        }
    }
}

@Suite("EndlessSystem")
struct EndlessSystemTests {
    @Test("eine frische Sitzung beginnt in Runde 1 ohne Talente")
    func fresh() {
        let state = EndlessSystem.newSession(id: "x")
        #expect(state.round == 1)
        #expect(state.totalScore == 0)
        #expect(state.rescueUsed == false)
        #expect(state.talents == TalentRanks())
    }

    @Test("die Auswahl bietet hoechstens drei steigerbare Endlos-Talente")
    func offer() {
        var state = EndlessSystem.newSession(id: "x")
        #expect(EndlessSystem.offer(state, shuffle: { $0 }) == Array(Endless.talents.prefix(Endless.talentChoices)))
        for talent in Endless.talents where talent != .luck {
            state.talents.raw[talent.rawValue] = Double(Talents.maxRank(talent))
        }
        #expect(EndlessSystem.offer(state, shuffle: { $0 }) == [.luck])
    }

    @Test("eine Wahl ueber das Maximum oder ausserhalb der Endlos-Talente wird abgelehnt")
    func pickRefused() {
        var state = EndlessSystem.newSession(id: "x")
        #expect(!EndlessSystem.pick(.endurance, in: &state))
        state.talents.raw[TalentId.reach.rawValue] = Double(Talents.maxRank(.reach))
        #expect(!EndlessSystem.pick(.reach, in: &state))
        #expect(state.talents.raw[TalentId.reach.rawValue] == Double(Talents.maxRank(.reach)))
    }

    @Test("nextRound zaehlt nur die Runde hoch")
    func next() {
        var state = EndlessSystem.newSession(id: "x")
        state.totalScore = 1_234
        state.carriedCombo = 5
        let next = EndlessSystem.nextRound(state)
        #expect(next.round == 2)
        #expect(next.totalScore == 1_234)
        #expect(next.carriedCombo == 5)
    }
}
