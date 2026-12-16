import Foundation

/// Stand eines Tagesauftrags fuer Menue und Ergebnis.
public struct DailyMissionStatus: Sendable, Equatable {
    /// 1 bis `DailyMissions.perDay`, zugleich Endung der Erfolgs-ID.
    public let slot: Int
    public let def: DailyMissionDef
    /// Ziel auf der betrachteten Stufe.
    public let target: Int
    public let done: Bool
    public let id: String

    public var text: String { DailyMissions.describe(def.metric, Achievements.formatGerman(Double(target))) }
}

/// Was ein Run an Tagesauftraegen neu erledigt hat.
public struct DailyMissionGrant: Sendable, Equatable {
    /// In Vergabereihenfolge: erst die Auftraege, zuletzt `_all`. Der Server
    /// prueft `_all` gegen die bereits angenommenen Auftraege.
    public let ids: [String]
    public let coins: Int

    public static let none = DailyMissionGrant(ids: [], coins: 0)
}

/// Auswahl, Pruefung und Belohnung der Tagesauftraege. Dieselbe Rechnung
/// steht serverseitig in `supabase/phase_2_75_daily_missions.sql`; ein
/// Referenztest (`DailyMissionTests`) und die Selbstpruefung am Ende der
/// Migration schreiben dieselben Beispieltage fest.
public enum DailyMissionSystem {
    private static let msPerDay: Double = 86_400_000

    // MARK: Auswahl

    /// Drei verschiedene Auftraege des Tages, deterministisch aus dem
    /// Tagesschluessel: FNV-1a (`ArenaRule.fnv1a32`) ueber
    /// `"mission:" + Schluessel`, dann wie ein Ziehen ohne Zuruecklegen -
    /// Index = Hash mod Restgroesse, Hash /= Restgroesse. So kommen alle
    /// geordneten Dreierfolgen vor, nicht nur Verschiebungen einer festen.
    public static func selection(dayKey: String) -> [DailyMissionDef] {
        var remaining = DailyMissions.pool
        var hash = ArenaRule.fnv1a32(DailyMissions.selectionKeyPrefix + dayKey)
        var picked: [DailyMissionDef] = []
        for _ in 0..<Swift.min(DailyMissions.perDay, remaining.count) {
            let count = UInt32(remaining.count)
            picked.append(remaining.remove(at: Int(hash % count)))
            hash /= count
        }
        return picked
    }

    /// Das Punkteziel waechst mit dem Punktefaktor der Stufe, weil auch die
    /// Punkte selbst damit wachsen - sonst waere es auf hohen Stufen
    /// geschenkt. Zaehlziele bleiben fest; hoehere Stufen sind dort schon
    /// durch Hindernisse schwerer.
    public static func target(_ def: DailyMissionDef, worldId: String) -> Int {
        guard def.metric == .score else { return JS.roundToInt(def.baseTarget) }
        return JS.roundToInt(def.baseTarget * Worlds.get(worldId).scoreMultiplier)
    }

    /// Stand eines Auftrags in einem Run. Punkte zaehlen ohne
    /// Abschlusspraemie, damit der Auftrag an der Jagd haengt. Der Server
    /// kennt nur die Summe und ist damit hoechstens grosszuegiger.
    public static func goalValue(_ metric: DailyMissionMetric, _ run: RunStats) -> Double {
        switch metric {
        case .collected: Double(run.totalCollected)
        case .rarePlus: Double(run.collected.rare + run.collected.epic + run.collected.legendary)
        case .epicPlus: Double(run.collected.epic + run.collected.legendary)
        case .combo: Double(run.bestCombo)
        case .score: Double(run.score - (run.bonus?.score ?? 0))
        }
    }

    /// Endlos-Runden zaehlen nicht: 30 statt 90 Sekunden, und der Server
    /// bucht sie ueber `submit_endless_round`, das keine Erfolge annimmt.
    public static func earns(_ def: DailyMissionDef, _ run: RunStats) -> Bool {
        if run.endlessRound != nil { return false }
        return goalValue(def.metric, run) >= Double(target(def, worldId: run.worldId))
    }

    // MARK: IDs

    public static func missionId(dayKey: String, slot: Int) -> String {
        "\(DailyMissions.idPrefix)\(dayKey)\(DailyMissions.idSeparator)\(slot)"
    }

    public static func allId(dayKey: String) -> String {
        "\(DailyMissions.idPrefix)\(dayKey)\(DailyMissions.idSeparator)\(DailyMissions.allSuffix)"
    }

    /// Umkehrung der IDs; `slot == nil` steht fuer `_all`. Prueft nur die
    /// Form - ob der Tag plausibel ist, entscheidet der Server.
    public static func parse(_ id: String) -> (dayKey: String, slot: Int?)? {
        guard id.hasPrefix(DailyMissions.idPrefix) else { return nil }
        let rest = id.dropFirst(DailyMissions.idPrefix.count)
        guard rest.count > DailyMissions.dayKeyLength + 1 else { return nil }
        let dayKey = String(rest.prefix(DailyMissions.dayKeyLength))
        let separator = rest[rest.index(rest.startIndex, offsetBy: DailyMissions.dayKeyLength)]
        let suffix = String(rest.dropFirst(DailyMissions.dayKeyLength + 1))
        guard separator == DailyMissions.idSeparator, isDayKey(dayKey) else { return nil }
        if suffix == DailyMissions.allSuffix { return (dayKey, nil) }
        guard let slot = Int(suffix), (1...DailyMissions.perDay).contains(slot), String(slot) == suffix else {
            return nil
        }
        return (dayKey, slot)
    }

    public static func isMissionId(_ id: String) -> Bool { parse(id) != nil }

    /// Form `JJJJ-MM-TT` und ein echtes Kalenderdatum ("02-30" faellt durch).
    static func isDayKey(_ key: String) -> Bool {
        guard key.count == DailyMissions.dayKeyLength, let ms = JSDate.parse("\(key)T00:00:00Z"),
              let canonical = JSDate.isoString(ms: ms)
        else { return false }
        return canonical.hasPrefix(key)
    }

    /// Kalendertag `days` vor `dayKey`, in UTC gerechnet - der Schluessel ist
    /// schon ein Kalendertag, eine Zeitzone wuerde nur Sommerzeitluecken
    /// einschleppen.
    public static func dayKey(_ dayKey: String, minusDays days: Int) -> String? {
        guard let ms = JSDate.parse("\(dayKey)T00:00:00Z"),
              let iso = JSDate.isoString(ms: ms - Double(days) * msPerDay)
        else { return nil }
        return String(iso.prefix(DailyMissions.dayKeyLength))
    }

    // MARK: Serie und Belohnung

    /// Vortage am Stueck vor `dayKey`, an denen alle drei erledigt waren -
    /// gedeckelt wie der Bonus. Dieselbe Rechnung macht der Server aus
    /// seinem Stand von `unlockedAchievements`.
    public static func streakBefore(dayKey: String, unlocked: [String]) -> Int {
        let set = Set(unlocked)
        var days = 0
        while days < DailyMissions.streakMaxDays,
              let previous = Self.dayKey(dayKey, minusDays: days + 1), set.contains(allId(dayKey: previous)) {
            days += 1
        }
        return days
    }

    /// Serie zur Anzeige: Tage am Stueck mit allen drei, einschliesslich
    /// heute, falls heute schon alles erledigt ist. Nicht gedeckelt - der
    /// Bonus ist es, die Serie selbst soll weiterzaehlen. Die Schleife endet
    /// spaetestens nach so vielen Tagen, wie Erfolge gespeichert sind.
    public static func currentStreak(dayKey: String, unlocked: [String]) -> Int {
        let set = Set(unlocked)
        var days = 0
        var cursor = set.contains(allId(dayKey: dayKey)) ? dayKey : Self.dayKey(dayKey, minusDays: 1)
        while let key = cursor, set.contains(allId(dayKey: key)), days < set.count {
            days += 1
            cursor = Self.dayKey(key, minusDays: 1)
        }
        return days
    }

    /// Die Auftraege eines Tages auf einer Stufe, mit Haken aus dem Spielstand.
    public static func status(dayKey: String, worldId: String, unlocked: [String]) -> [DailyMissionStatus] {
        let set = Set(unlocked)
        return selection(dayKey: dayKey).enumerated().map { index, def in
            let id = missionId(dayKey: dayKey, slot: index + 1)
            return DailyMissionStatus(slot: index + 1, def: def, target: target(def, worldId: worldId),
                                      done: set.contains(id), id: id)
        }
    }

    /// Was ein Run an Auftraegen des Tages neu erledigt, samt `_all`, sobald
    /// alle drei vorliegen (auch aus frueheren Runs desselben Tages).
    public static func newlyEarned(dayKey: String, run: RunStats, unlocked: [String]) -> DailyMissionGrant {
        guard isDayKey(dayKey), run.endlessRound == nil else { return .none }
        var have = Set(unlocked)
        var ids: [String] = []
        var coins = 0
        for (index, def) in selection(dayKey: dayKey).enumerated() {
            let id = missionId(dayKey: dayKey, slot: index + 1)
            guard !have.contains(id), earns(def, run) else { continue }
            ids.append(id)
            have.insert(id)
            coins += DailyMissions.missionCoins
        }
        let all = allId(dayKey: dayKey)
        let complete = (1...DailyMissions.perDay).allSatisfy { have.contains(missionId(dayKey: dayKey, slot: $0)) }
        if complete, !have.contains(all) {
            ids.append(all)
            coins += DailyMissions.allCoins(streak: streakBefore(dayKey: dayKey, unlocked: unlocked))
        }
        return DailyMissionGrant(ids: ids, coins: coins)
    }

    /// Nachbau der Serverpruefung (`submit_progress_event`, Phase 2.75) fuer
    /// den Demo-Server der UI-Tests: nimmt aus den gemeldeten IDs, was der
    /// Server annaehme. Erst die Auftraege, dann `_all` - unabhaengig von der
    /// Reihenfolge der Meldung. Wie der Server zaehlt die Summe der Punkte
    /// (mit Abschlusspraemie), weil er nur sie kennt.
    public static func accept(
        requested: [String], run: RunStats, unlocked: [String], isPlausibleDay: (String) -> Bool
    ) -> DailyMissionGrant {
        var have = Set(unlocked)
        var ids: [String] = []
        var coins = 0
        var serverRun = run
        serverRun.bonus = nil
        for id in requested where !have.contains(id) {
            guard let parsed = parse(id), let slot = parsed.slot, isPlausibleDay(parsed.dayKey) else { continue }
            let picks = selection(dayKey: parsed.dayKey)
            guard picks.indices.contains(slot - 1), earns(picks[slot - 1], serverRun) else { continue }
            ids.append(id)
            have.insert(id)
            coins += DailyMissions.missionCoins
        }
        for id in requested where !have.contains(id) {
            guard let parsed = parse(id), parsed.slot == nil, isPlausibleDay(parsed.dayKey),
                  (1...DailyMissions.perDay).allSatisfy({ have.contains(missionId(dayKey: parsed.dayKey, slot: $0)) })
            else { continue }
            ids.append(id)
            have.insert(id)
            coins += DailyMissions.allCoins(streak: streakBefore(dayKey: parsed.dayKey, unlocked: Array(have)))
        }
        return DailyMissionGrant(ids: ids, coins: coins)
    }

    /// Coins einer schon vergebenen ID - fuer die Ergebnisseite. `unlocked`
    /// ist der Stand nach dem Run; die Serie haengt nur an Vortagen und
    /// aendert sich dadurch nicht.
    public static func coins(for id: String, unlocked: [String]) -> Int {
        guard let parsed = parse(id) else { return 0 }
        guard parsed.slot == nil else { return DailyMissions.missionCoins }
        return DailyMissions.allCoins(streak: streakBefore(dayKey: parsed.dayKey, unlocked: unlocked))
    }

    /// Anzeigetext einer ID fuer die Ergebnisseite. `worldId` bestimmt das
    /// Punkteziel - die Stufe, auf der der Auftrag erledigt wurde.
    public static func title(for id: String, worldId: String) -> String? {
        guard let parsed = parse(id) else { return nil }
        guard let slot = parsed.slot else { return "Alle Auftr\u{00E4}ge des Tages" }
        let picks = selection(dayKey: parsed.dayKey)
        guard picks.indices.contains(slot - 1) else { return nil }
        let def = picks[slot - 1]
        return DailyMissions.describe(def.metric, Achievements.formatGerman(Double(target(def, worldId: worldId))))
    }
}
