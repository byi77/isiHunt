import Foundation
import Testing
@testable import IsiHuntCore

private let today = "2026-12-16"

private func run(
    worldId: String = Worlds.defaultWorldId, score: Int = 0, bestCombo: Int = 0,
    collected: RarityCounts = .empty, totalCollected: Int = 0, endlessRound: Int? = nil,
    bonus: RunBonusSummary? = nil
) -> RunStats {
    RunStats(
        worldId: worldId, endlessRound: endlessRound, score: score, bestCombo: bestCombo, bestMultiplier: 1,
        collected: collected, totalCollected: totalCollected, missed: 0, xpGained: 0, bonus: bonus)
}

/// Ein Run, der jeden Auftrag des Pools auf Stufe 1 erfuellt.
private let strongRun = run(
    score: 50_000, bestCombo: 50, collected: RarityCounts(rare: 20, epic: 10, legendary: 2), totalCollected: 200)

private func ids(_ day: String, _ slots: [Int], all: Bool = false) -> [String] {
    slots.map { DailyMissionSystem.missionId(dayKey: day, slot: $0) }
        + (all ? [DailyMissionSystem.allId(dayKey: day)] : [])
}

@Suite("Tagesauftraege: Auswahl")
struct DailyMissionSelectionTests {
    /// Dieselben Tage und Werte stehen als Selbstpruefung am Ende von
    /// `supabase/phase_2_75_daily_missions.sql`. Wer Pool, Vorsatz oder
    /// Rechnung aendert, gibt jedem Tag andere Auftraege - Client und Server
    /// muessen dann gemeinsam umgestellt werden.
    @Test("Referenztage: Hash und Auswahl festgeschrieben", arguments: [
        ("2026-12-15", UInt32(273_166_282), [DailyMissionMetric.rarePlus, .collected, .epicPlus]),
        ("2026-12-16", UInt32(256_388_663), [.epicPlus, .collected, .rarePlus]),
        ("2026-12-17", UInt32(239_611_044), [.score, .collected, .rarePlus]),
        ("2027-01-01", UInt32(529_538_516), [.combo, .score, .epicPlus]),
        ("2026-02-28", UInt32(2_240_138_149), [.score, .combo, .epicPlus]),
    ])
    func referenceDays(day: String, hash: UInt32, metrics: [DailyMissionMetric]) {
        #expect(ArenaRule.fnv1a32(DailyMissions.selectionKeyPrefix + day) == hash)
        #expect(DailyMissionSystem.selection(dayKey: day).map(\.metric) == metrics)
    }

    @Test("Pool in der Reihenfolge der JSON-Datei, erste Designwerte")
    func pool() {
        #expect(DailyMissions.pool.map(\.metric) == [.collected, .combo, .rarePlus, .epicPlus, .score])
        #expect(DailyMissions.pool.map(\.baseTarget) == [110, 16, 14, 5, 8_000])
        #expect(DailyMissions.perDay == 3)
    }

    @Test("jeder Tag eines Jahrzehnts: drei verschiedene Metriken, alle 60 Folgen kommen vor")
    func distinctMetrics() throws {
        var sequences = Set<[DailyMissionMetric]>()
        var day = "2026-01-01"
        for _ in 0..<3_650 {
            let metrics = DailyMissionSystem.selection(dayKey: day).map(\.metric)
            #expect(metrics.count == 3)
            #expect(Set(metrics).count == 3, "\(day)")
            sequences.insert(metrics)
            day = try #require(DailyMissionSystem.dayKey(day, minusDays: -1))
        }
        // 5 * 4 * 3 geordnete Auswahlen - die Rechnung ist kein Verschieben
        // einer festen Folge.
        #expect(sequences.count == 60)
    }
}

@Suite("Tagesauftraege: Ziele und Pruefung")
struct DailyMissionCheckTests {
    private let score = DailyMissions.pool.first { $0.metric == .score }!
    private let combo = DailyMissions.pool.first { $0.metric == .combo }!

    @Test("Punkteziel waechst mit dem Punktefaktor der Stufe, Zaehlziele nicht")
    func stageScaling() {
        #expect(DailyMissionSystem.target(score, worldId: "silberhain") == 8_000)
        // 8000 * 1,35 und 8000 * 2,4 (balance-data.json `worlds`).
        #expect(DailyMissionSystem.target(score, worldId: "glutmark") == 10_800)
        #expect(DailyMissionSystem.target(score, worldId: "horizonttor") == 19_200)
        #expect(DailyMissionSystem.target(combo, worldId: "horizonttor") == 16)
    }

    @Test("Grenzen: genau am Ziel zaehlt, eins darunter nicht")
    func boundaries() {
        #expect(DailyMissionSystem.earns(combo, run(bestCombo: 16)))
        #expect(!DailyMissionSystem.earns(combo, run(bestCombo: 15)))
        #expect(DailyMissionSystem.earns(score, run(worldId: "glutmark", score: 10_800)))
        #expect(!DailyMissionSystem.earns(score, run(worldId: "glutmark", score: 10_799)))
    }

    @Test("Punkte ohne Abschlusspraemie")
    func scoreWithoutBonus() {
        let bonus = RunBonusSummary(entries: [], score: 500, xp: 0, capped: false)
        #expect(!DailyMissionSystem.earns(score, run(score: 8_400, bonus: bonus)))
        #expect(DailyMissionSystem.earns(score, run(score: 8_500, bonus: bonus)))
    }

    @Test("Endlos-Runden erfuellen nichts")
    func endlessNeverEarns() {
        var endless = strongRun
        endless.endlessRound = 1
        for def in DailyMissions.pool { #expect(!DailyMissionSystem.earns(def, endless)) }
        #expect(DailyMissionSystem.newlyEarned(dayKey: today, run: endless, unlocked: []) == .none)
    }

    @Test("IDs: Form und Umkehrung")
    func identifiers() {
        #expect(DailyMissionSystem.missionId(dayKey: today, slot: 2) == "daily_2026-12-16_2")
        #expect(DailyMissionSystem.allId(dayKey: today) == "daily_2026-12-16_all")
        #expect(DailyMissionSystem.parse("daily_2026-12-16_3")?.dayKey == today)
        #expect(DailyMissionSystem.parse("daily_2026-12-16_3")?.slot == 3)
        #expect(DailyMissionSystem.parse("daily_2026-12-16_all")!.slot == nil)
        for bad in ["daily_2026-12-16_4", "daily_2026-12-16_0", "daily_2026-12-16_01", "daily_2026-02-30_1",
                    "daily_2026-12-16", "star_eisring_1", "daily_2026-12-16_1x"] {
            #expect(DailyMissionSystem.parse(bad) == nil, "\(bad)")
        }
    }
}

@Suite("Tagesauftraege: Vergabe, Serie, Coins")
struct DailyMissionRewardTests {
    @Test("Coins mittel: 0,6 Laeufe je Auftrag und fuer alle drei, +0,2 je Serientag")
    func coins() {
        #expect(DailyMissions.missionCoins == Balance.shared.coinsForRuns(0.6))
        #expect(DailyMissions.missionCoins == 30)
        #expect(DailyMissions.allCoins(streak: 0) == 30)
        #expect(DailyMissions.allCoins(streak: 1) == 40)
        #expect(DailyMissions.allCoins(streak: 7) == 100)
        // Gedeckelt bei sieben Tagen.
        #expect(DailyMissions.allCoins(streak: 30) == DailyMissions.allCoins(streak: 7))
    }

    @Test("ein starker Run erledigt alle drei und `_all` in einem")
    func allInOneRun() {
        let grant = DailyMissionSystem.newlyEarned(dayKey: today, run: strongRun, unlocked: [])
        #expect(grant.ids == ids(today, [1, 2, 3], all: true))
        #expect(grant.coins == 3 * 30 + 30)
    }

    @Test("`_all` erst, wenn 1 bis 3 vorliegen - auch aus frueheren Runs des Tages")
    func allOnlyWhenComplete() {
        // 2026-12-16: episch+ 5, Relikte 110, selten+ 14.
        let epicOnly = run(collected: RarityCounts(epic: 5), totalCollected: 5)
        let first = DailyMissionSystem.newlyEarned(dayKey: today, run: epicOnly, unlocked: [])
        #expect(first.ids == ids(today, [1]))
        #expect(first.coins == 30)

        let rest = run(collected: RarityCounts(rare: 14), totalCollected: 110)
        let second = DailyMissionSystem.newlyEarned(dayKey: today, run: rest, unlocked: first.ids)
        #expect(second.ids == ids(today, [2, 3], all: true))

        let partial = DailyMissionSystem.newlyEarned(dayKey: today, run: rest, unlocked: [])
        #expect(partial.ids == ids(today, [2, 3]))
        // Nichts doppelt.
        let again = DailyMissionSystem.newlyEarned(
            dayKey: today, run: strongRun, unlocked: first.ids + second.ids)
        #expect(again == .none)
    }

    @Test("Serie 0 bis 7: zaehlt Vortage am Stueck mit `_all`, Luecke bricht ab, Deckel bei 7")
    func streak() throws {
        var unlocked: [String] = ["star_eisring_1", "first_hunt"]
        #expect(DailyMissionSystem.streakBefore(dayKey: today, unlocked: unlocked) == 0)
        for days in 1...9 {
            let day = try #require(DailyMissionSystem.dayKey(today, minusDays: days))
            unlocked.append(DailyMissionSystem.allId(dayKey: day))
            #expect(DailyMissionSystem.streakBefore(dayKey: today, unlocked: unlocked) == min(days, 7))
        }
        #expect(DailyMissionSystem.currentStreak(dayKey: today, unlocked: unlocked) == 9)
        let grant = DailyMissionSystem.newlyEarned(dayKey: today, run: strongRun, unlocked: unlocked)
        #expect(grant.coins == 3 * 30 + 100)
        #expect(DailyMissionSystem.currentStreak(dayKey: today, unlocked: unlocked + grant.ids) == 10)

        // Luecke vorgestern: nur gestern zaehlt.
        let gap = [DailyMissionSystem.allId(dayKey: "2026-12-15"), DailyMissionSystem.allId(dayKey: "2026-12-13")]
        #expect(DailyMissionSystem.streakBefore(dayKey: today, unlocked: gap) == 1)
        // Ueber den Monatswechsel.
        let turn = [DailyMissionSystem.allId(dayKey: "2026-11-30")]
        #expect(DailyMissionSystem.streakBefore(dayKey: "2026-12-01", unlocked: turn) == 1)
    }

    @Test("applyRun: Auftraege nur mit Tagesschluessel, Coins im Ergebnis und im Spielstand")
    func applyRunIntegration() {
        var withDay = ProgressionFixture.freshSave
        let result = ProgressionSystem.applyRun(strongRun, to: &withDay, missionDay: today)
        var without = ProgressionFixture.freshSave
        let plain = ProgressionSystem.applyRun(strongRun, to: &without)

        #expect(Array(result.unlockedAchievementIds.suffix(4)) == ids(today, [1, 2, 3], all: true))
        #expect(!plain.unlockedAchievementIds.contains { DailyMissionSystem.isMissionId($0) })
        #expect(result.coinsGained == plain.coinsGained + 120)
        #expect(withDay.coins == without.coins + 120)
        #expect(withDay.totalCoinsEarned == without.totalCoinsEarned + 120)
        #expect(Set(ids(today, [1, 2, 3], all: true)).isSubset(of: withDay.unlockedAchievements))
    }

    @Test("alte Stern-IDs im Spielstand stoeren weder Erfolge noch Coins")
    func retiredStarsIgnored() {
        var save = ProgressionFixture.freshSave
        save.unlockedAchievements = ["star_sternenweide_1", "star_eisring_3"]
        var clean = ProgressionFixture.freshSave
        let withStars = ProgressionSystem.applyRun(strongRun, to: &save, missionDay: today)
        let reference = ProgressionSystem.applyRun(strongRun, to: &clean, missionDay: today)
        #expect(withStars == reference)
        #expect(Array(save.unlockedAchievements.prefix(2)) == ["star_sternenweide_1", "star_eisring_3"])
        #expect(Achievements.byId["star_eisring_3"] == nil)
    }

    @Test("Anzeige: Stand des Tages und Texte der Ergebnisseite")
    func display() {
        let done = ids(today, [2])
        let rows = DailyMissionSystem.status(dayKey: today, worldId: "horizonttor", unlocked: done)
        #expect(rows.map(\.done) == [false, true, false])
        #expect(rows.map(\.text) == [
            "Fange 5 epische oder bessere Relikte.", "Fange 110 Relikte in einer Jagd.",
            "Fange 14 seltene oder bessere Relikte.",
        ])
        let tomorrow = DailyMissionSystem.status(dayKey: "2026-12-17", worldId: "horizonttor", unlocked: [])
        #expect(tomorrow[0].text == "Erreiche 19.200 Punkte in einer Jagd.")
        #expect(DailyMissionSystem.coins(for: DailyMissionSystem.allId(dayKey: today), unlocked: []) == 30)
        #expect(DailyMissionSystem.coins(for: "first_hunt", unlocked: []) == 0)
        #expect(DailyMissionSystem.title(for: "daily_2026-12-16_2", worldId: "silberhain")
            == "Fange 110 Relikte in einer Jagd.")
    }

    @Test("Servernachbau: Reihenfolge egal, `_all` nur mit 1 bis 3, unplausible Tage abgelehnt")
    func serverMirror() {
        let plausible: (String) -> Bool = { $0 == today }
        let requested = ids(today, [], all: true) + ids(today, [3, 1, 2])
        let grant = DailyMissionSystem.accept(
            requested: requested, run: strongRun, unlocked: [], isPlausibleDay: plausible)
        #expect(grant.ids == ids(today, [3, 1, 2], all: true))
        #expect(grant.coins == 120)

        let weak = run(bestCombo: 1)
        let rejected = DailyMissionSystem.accept(
            requested: ids(today, [1, 2, 3], all: true), run: weak, unlocked: [], isPlausibleDay: plausible)
        #expect(rejected == .none)

        let old = DailyMissionSystem.accept(
            requested: ids("2026-12-10", [1, 2, 3], all: true), run: strongRun, unlocked: [],
            isPlausibleDay: plausible)
        #expect(old == .none)

        let forged = DailyMissionSystem.accept(
            requested: ["daily_2026-12-16_7", "star_eisring_1", "daily_2026-12-16_all"], run: strongRun,
            unlocked: [], isPlausibleDay: plausible)
        #expect(forged == .none)
    }
}
