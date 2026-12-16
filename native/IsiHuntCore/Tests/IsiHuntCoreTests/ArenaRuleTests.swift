import Foundation
import Testing
@testable import IsiHuntCore

@Suite("ArenaRule")
struct ArenaRuleTests {
    /// Fester Kalender, damit "Mitternacht" nicht von der Zeitzone des
    /// Testrechners abhaengt.
    static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        utc.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    @Test("Reihenfolge der Regeln ist festgeschrieben")
    func order() {
        // Eine umsortierte Liste gaebe jedem Tag eine andere Regel - alte und
        // neue Builds saehen am selben Tag Verschiedenes.
        #expect(ArenaRule.order == [.none, .inertia, .shortLived, .blink, .rareBonus])
    }

    @Test("FNV-1a 32 Bit trifft die Referenzwerte")
    func fnvReference() {
        // Veroeffentlichte Testvektoren von FNV-1a 32 Bit.
        #expect(ArenaRule.fnv1a32("") == 0x811C_9DC5)
        #expect(ArenaRule.fnv1a32("a") == 0xE40C_292C)
        // Ueber UTF-8-Bytes, nicht UTF-16: ein Umlaut zaehlt zwei Bytes.
        #expect(ArenaRule.fnv1a32("\u{00FC}") == 0x119D_D44A)
        #expect(ArenaRule.fnv1a32("\u{00FC}") != 0x790B_80BB) // waere das einzelne Latin-1-Byte
    }

    @Test("gleicher Schluessel ergibt dieselbe Regel")
    func stable() {
        for key in ["2026-12-16", "2027-02-28", "abc"] {
            #expect(ArenaRule.rule(forKey: key) == ArenaRule.rule(forKey: String(key)))
            #expect(ArenaRule.daily(dayKey: key) == ArenaRule.rule(forKey: key))
        }
    }

    /// Festgeschrieben, damit eine spaetere Aenderung der Rechnung oder der
    /// Liste auffaellt (ausgerechnet mit FNV-1a 32 Bit, mod 5).
    @Test("bekannte Tage haben ihre Regel", arguments: [
        ("2026-12-15", WorldModifier.rareBonus),
        ("2026-12-16", .none),
        ("2026-12-17", .inertia),
        ("2026-12-18", .inertia),
        ("2027-01-01", .blink),
    ])
    func knownDays(key: String, expected: WorldModifier) {
        #expect(ArenaRule.daily(dayKey: key) == expected)
    }

    @Test("Tagesschluessel kommt aus ChallengeSystem.dailyKey")
    func todayUsesDailyKey() {
        let day = Self.date(2026, 12, 17)
        #expect(ChallengeSystem.dailyKey(for: day, calendar: Self.utc) == "2026-12-17")
        #expect(ArenaRule.today(day, calendar: Self.utc) == .inertia)
    }

    @Test("365 Tage am Stueck treffen alle fuenf Regeln")
    func distribution() {
        var seen: [WorldModifier: Int] = [:]
        let start = Self.date(2026, 12, 16)
        for offset in 0..<365 {
            let day = Self.utc.date(byAdding: .day, value: offset, to: start)!
            seen[ArenaRule.today(day, calendar: Self.utc), default: 0] += 1
        }
        #expect(Set(seen.keys) == Set(ArenaRule.order))
        // Keine Regel darf praktisch verschwinden: mindestens die Haelfte des
        // Gleichverteilungsanteils (365 / 5 / 2).
        let minimumShare = 365 / ArenaRule.order.count / 2
        for rule in ArenaRule.order {
            #expect((seen[rule] ?? 0) >= minimumShare, "\(rule)")
        }
    }

    @Test("Duell-Regel haengt am Seed, nicht am Datum")
    func duelSeed() {
        // Seeds wie der Server sie anlegt (zwei UUIDs ohne Bindestriche).
        let seed = "c2f1a0b4e5d64a8f9b3c7e1d2f4a6b8c9d0e1f2a3b4c5d6e7f8091a2b3c4d5e6"
        #expect(ArenaRule.duel(seed: seed) == .rareBonus)
        #expect(ArenaRule.duel(seed: "duel-test-seed") == .shortLived)
        // Host und Gast mit demselben Seed - dieselbe Regel, egal welcher Tag.
        #expect(ArenaRule.duel(seed: seed) == ArenaRule.duel(seed: String(seed)))
    }

    @Test("Endlos behaelt die Regel des Starttags ueber Mitternacht")
    func endlessKeepsStartRule() throws {
        let beforeMidnight = Self.date(2026, 12, 16, 23, 59)
        let afterMidnight = Self.date(2026, 12, 17, 0, 1)
        let startRule = ArenaRule.today(beforeMidnight, calendar: Self.utc)
        // Nur aussagekraeftig, wenn die beiden Tage verschiedene Regeln haben.
        try #require(startRule != ArenaRule.today(afterMidnight, calendar: Self.utc))

        var state = EndlessSystem.newSession(id: "s", rule: startRule)
        state = EndlessSystem.nextRound(EndlessSystem.nextRound(state))
        #expect(ArenaRule.endless(state, now: afterMidnight, calendar: Self.utc) == startRule)
    }

    @Test("Endlos ohne festgehaltene Regel faellt auf den aktuellen Tag")
    func endlessFallback() {
        let state = EndlessSystem.newSession(id: "s")
        let day = Self.date(2026, 12, 17)
        #expect(ArenaRule.endless(state, now: day, calendar: Self.utc) == .inertia)
    }

    @Test("Seltene Funde haengt an der Regel, nicht an der Welt")
    func rareBonusFollowsRule() {
        let start = Worlds.get("silberhain")
        let sonnenhort = Worlds.get("sonnenhort")
        // Startstufe hatte nie rare_bonus - mit der Regel bekommt sie ihn.
        #expect(start.modifier == .none)
        #expect(Worlds.lootPromotion(start, rule: .rareBonus)
            == start.lootPromotion + GameConfig.worldRarePromotionChance)
        // Sonnenhort hatte rare_bonus als Welt - ohne Regel bleibt nur die Weltbeute.
        #expect(sonnenhort.modifier == .rareBonus)
        #expect(Worlds.lootPromotion(sonnenhort, rule: .none) == sonnenhort.lootPromotion)
        #expect(Worlds.lootPromotion(sonnenhort, rule: .blink) == sonnenhort.lootPromotion)
    }
}
