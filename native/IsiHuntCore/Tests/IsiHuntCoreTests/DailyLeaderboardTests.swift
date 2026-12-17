import Foundation
import Testing
@testable import IsiHuntCore

/// Tagesbestenliste (Arena-Umbau Schritt 4, Phase 2.76): Tagesgrenze in
/// Berlin-Zeit, Aufruf, Auswertung und Texte.
///
/// Die Grenzfaelle stehen gleich in der Selbstpruefung von
/// `phase_2_76_daily_leaderboard.sql` - weichen App und Server ab, zeigte die
/// App unter "HEUTE" die Liste eines anderen Tages.
@Suite("Tagesbestenliste: Berlin-Tag")
struct DailyLeaderboardDayTests {
    private static func at(_ iso: String) -> Date {
        Date(timeIntervalSince1970: JSDate.parse(iso)! / 1_000)
    }

    @Test("Winterzeit: Tageswechsel um 23:00 UTC", arguments: [
        ("2026-12-16T22:59:59Z", "2026-12-16"),
        ("2026-12-16T23:00:00Z", "2026-12-17"),
        ("2026-12-17T22:59:59Z", "2026-12-17"),
        ("2026-12-17T23:00:00Z", "2026-12-18"),
    ])
    func winter(_ iso: String, _ day: String) {
        #expect(DailyLeaderboardDay.key(at: Self.at(iso)) == day)
    }

    @Test("Sommerzeit: Tageswechsel um 22:00 UTC", arguments: [
        ("2026-06-30T21:59:59Z", "2026-06-30"),
        ("2026-06-30T22:00:00Z", "2026-07-01"),
        ("2026-07-01T21:59:59Z", "2026-07-01"),
        ("2026-07-01T22:00:00Z", "2026-07-02"),
    ])
    func summer(_ iso: String, _ day: String) {
        #expect(DailyLeaderboardDay.key(at: Self.at(iso)) == day)
    }

    /// Am 29.03.2026 springt Berlin um 2:00 auf 3:00 (23-Stunden-Tag), am
    /// 25.10.2026 um 3:00 zurueck auf 2:00 (25-Stunden-Tag).
    @Test("Umstellungstage", arguments: [
        ("2026-03-28T22:59:59Z", "2026-03-28"),
        ("2026-03-28T23:00:00Z", "2026-03-29"),
        ("2026-03-29T01:30:00Z", "2026-03-29"),
        ("2026-03-29T21:59:59Z", "2026-03-29"),
        ("2026-03-29T22:00:00Z", "2026-03-30"),
        ("2026-10-24T21:59:59Z", "2026-10-24"),
        ("2026-10-24T22:00:00Z", "2026-10-25"),
        ("2026-10-25T00:30:00Z", "2026-10-25"),
        ("2026-10-25T22:59:59Z", "2026-10-25"),
        ("2026-10-25T23:00:00Z", "2026-10-26"),
    ])
    func transitions(_ iso: String, _ day: String) {
        #expect(DailyLeaderboardDay.key(at: Self.at(iso)) == day)
    }

    @Test("Jahreswechsel")
    func newYear() {
        #expect(DailyLeaderboardDay.key(at: Self.at("2026-12-31T22:59:59Z")) == "2026-12-31")
        #expect(DailyLeaderboardDay.key(at: Self.at("2026-12-31T23:00:00Z")) == "2027-01-01")
    }

    @Test("Uhrzeit des Laufs in Berlin, nicht in der Zeitzone des Geraets")
    func runTime() {
        #expect(DailyLeaderboardDay.time("2026-12-17T13:32:10.123456+00:00") == "14:32")
        #expect(DailyLeaderboardDay.time("2026-07-01T22:05:00Z") == "00:05")
        #expect(DailyLeaderboardDay.time("kaputt") == nil)
    }

    @Test("Anzeige des Tages")
    func display() {
        #expect(DailyLeaderboardDay.display("2026-12-17") == "17.12.2026")
        #expect(DailyLeaderboardDay.display("unsinn") == "unsinn")
    }
}

@Suite("Tagesbestenliste: Regeln")
struct DailyLeaderboardRulesTests {
    private func entry(_ name: String, rank: Double, own: Bool = false, world: String = "frostzinne",
                       createdAt: String = "2026-12-17T13:32:00Z") -> DailyLeaderboardEntry {
        DailyLeaderboardEntry(rank: rank, playerName: name, level: 12, worldId: world, score: 18_400,
                              bestCombo: 31, createdAt: createdAt, isOwn: own)
    }

    @Test("Aufruf: Tag und Limit, kein Weltfilter, kein Token")
    func call() {
        let query = LeaderboardQuery(mode: .today, worldId: "glutmark", day: "2026-12-17")
        #expect(query.worldId == nil)
        let call = LeaderboardRules.call(query, accessToken: "geheim")
        #expect(call.function == "get_daily_leaderboard")
        #expect(call.params == ["p_day": .string("2026-12-17"), "p_limit": .number(Double(LeaderboardConfig.limit))])
        // Ohne Tag waehlt der Server "heute".
        #expect(LeaderboardRules.call(LeaderboardQuery(mode: .today), accessToken: nil).params["p_day"] == .null)
        // Andere Wertungen tragen keinen Tag.
        #expect(LeaderboardQuery(mode: .hunt, day: "2026-12-17").day == nil)
    }

    @Test("Auswertung der Serverzeilen")
    func parse() {
        let raw: RawJSON = [
            ["rank": 1, "player_name": "Ole", "player_level": 31, "world_id": "glutmark", "score": 48_250,
             "best_combo": 64, "created_at": "2026-12-17T08:00:00+00:00", "is_own": false],
            ["rank": 2, "player_name": "Nina", "player_level": 0, "world_id": "silberhain", "score": -5,
             "best_combo": 3, "created_at": "2026-12-17T09:00:00+00:00", "is_own": true],
        ]
        guard case .today(let entries) = LeaderboardRules.parse(raw, mode: .today) else {
            Issue.record("keine Tagesliste"); return
        }
        #expect(entries.count == 2)
        #expect(entries[0] == DailyLeaderboardEntry(rank: 1, playerName: "Ole", level: 31, worldId: "glutmark",
                                                    score: 48_250, bestCombo: 64,
                                                    createdAt: "2026-12-17T08:00:00+00:00", isOwn: false))
        // Level beginnt bei 1, Punkte nie negativ - wie bei den anderen Listen.
        #expect(entries[1].level == 1)
        #expect(entries[1].score == 0)
        #expect(entries[1].isOwn)
    }

    @Test("Zeilen: Rang des Servers, Stufe, Level und Uhrzeit")
    func rows() {
        let rows = LeaderboardRules.rows(.today([
            entry("Ole", rank: 1), entry("Mira", rank: 2), entry("Kaspar", rank: 3),
            entry("Nina", rank: 4, own: true, world: "silberhain", createdAt: "kaputt"),
        ]))
        #expect(rows.map(\.rank) == ["1", "2", "3", "4"])
        #expect(rows.map(\.isPodium) == [true, true, true, false])
        #expect(rows[0].detail == "LEVEL 12 \u{00B7} 14:32 UHR")
        #expect(rows[0].value == "18.400")
        #expect(rows[0].worldId == "frostzinne")
        #expect(ArenaStage.shortName(ArenaStage.stage(of: rows[0].worldId!)) == "S2")
        #expect(rows[3].isOwn)
        #expect(rows[3].detail == "LEVEL 12")
    }

    @Test("Leerzustand und wartende Laeufe")
    func empty() {
        #expect(LeaderboardRules.content(.success(.today([])), pending: 0)
            == .empty("Heute noch keine L\u{00E4}ufe.\nJagd und Bonusrunden z\u{00E4}hlen, der beste je Spieler."))
        #expect(LeaderboardRules.content(.success(.today([])), pending: 1)
            == .empty(LeaderboardText.pendingHunt(1)))
    }

    @Test("Wartend zaehlen nur Jagdlaeufe, kein Tageslauf und kein Endlos")
    func pending() {
        func event(endless: Int? = nil, daily: String? = nil) -> ProgressEvent {
            ProgressEvent(
                eventId: UUID().uuidString, worldId: "silberhain", endlessRound: endless, endlessSessionId: nil,
                endlessTalents: nil, score: 1, bestCombo: 1, xpGained: 1, durationMs: 1, coinsGained: 0,
                talentPointsGained: 0, collected: RarityCounts(), unlockedAchievementIds: [], dailyKey: daily,
                createdAt: "2026-12-17T10:00:00.000Z")
        }
        let events = [event(), event(), event(daily: "2026-12-17"), event(endless: 1)]
        #expect(LeaderboardRules.pendingCount(events, mode: .today) == 2)
    }

    @Test("Reiter und Kopf")
    func texts() {
        #expect(LeaderboardMode.allCases == [.today, .hunt, .endless, .duel])
        #expect(LeaderboardText.tab(.today) == "Heute")
        #expect(LeaderboardText.todayTitle(day: "2026-12-17") == "HEUTE \u{00B7} 17.12.2026")
        #expect(LeaderboardText.todaySubtitle.contains("0:00 Uhr (Berlin)"))
    }
}
