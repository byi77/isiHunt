import Foundation

/// Tagesauftraege (N-16, Schritt 3 des Arena-Umbaus) - Ersatz fuer die
/// Sterne je Welt.
///
/// Jeden Tag gelten drei Auftraege aus einem kleinen Pool, fuer alle Spieler
/// gleich. Erfuellt werden sie in einer einzigen Runde (wie frueher die
/// Sterne), nicht ueber mehrere Laeufe summiert: So bleibt die Pruefung
/// eine Frage an genau den Lauf, den der Server ohnehin nachrechnet.
///
/// Pool, Ziele und Coins stehen in `balance-data.json`, weil der Server
/// dieselben Zahlen liest (`balance_config()`, Phase 2.75) und mit derselben
/// Rechnung auswaehlt. Die Startziele sind aus den frueheren Sternzielen der
/// unteren Stufen abgeleitet: erste Designwerte, nicht gemessen.
public enum DailyMissionMetric: String, Codable, Sendable, CaseIterable {
    case collected, rarePlus, epicPlus, combo, score
}

public struct DailyMissionDef: Sendable, Equatable {
    public let metric: DailyMissionMetric
    /// Ziel auf Stufe 1. Nur das Punkteziel waechst mit der Stufe
    /// (`DailyMissionSystem.target`).
    public let baseTarget: Double
}

public enum DailyMissions {
    /// Vorsatz vor dem Tagesschluessel fuer die Auswahl. Ohne ihn fiele der
    /// Hash mit dem der Tagesregel (`ArenaRule`, ebenfalls FNV-1a ueber den
    /// Tagesschluessel) zusammen, und dieselbe Regel kaeme immer mit
    /// demselben ersten Auftrag. Der Server nutzt denselben Vorsatz.
    static let selectionKeyPrefix = "mission:"

    /// Erfolgs-IDs `daily_<JJJJ-MM-TT>_<1..3>` und `daily_<JJJJ-MM-TT>_all`.
    /// Tagesauftraege laufen als Erfolge: Pruefung, Coin-Buchung und
    /// Geraeteabgleich nehmen damit den Weg, den die Sterne schon hatten
    /// (`submit_progress_event` -> `unlockedAchievements`).
    static let idPrefix = "daily_"
    static let allSuffix = "all"
    static let idSeparator: Character = "_"
    /// `JJJJ-MM-TT`.
    static let dayKeyLength = 10

    private static var data: BalanceData.DailyMissions { Balance.shared.data.dailyMissions }
    private static var source: BalanceData.DailyMissionSource { Balance.shared.data.economy.sources.dailyMission }

    /// In der Reihenfolge der JSON-Datei - die Auswahl greift per Index zu,
    /// wer umsortiert, gibt jedem Tag andere Auftraege.
    public static let pool: [DailyMissionDef] = {
        let defs = data.pool.map { entry -> DailyMissionDef in
            guard let metric = DailyMissionMetric(rawValue: entry.metric) else {
                fatalError("dailyMissions.pool in balance-data.json nennt unbekannte Metrik \(entry.metric)")
            }
            return DailyMissionDef(metric: metric, baseTarget: entry.target)
        }
        // Drei verschiedene Auftraege je Tag setzen verschiedene Metriken im
        // Pool voraus - sonst koennte ein Tag zweimal dasselbe verlangen.
        guard Set(defs.map(\.metric)).count == defs.count, defs.count >= data.perDay else {
            fatalError("dailyMissions.pool in balance-data.json braucht \(data.perDay) verschiedene Metriken")
        }
        return defs
    }()

    public static var perDay: Int { data.perDay }
    public static var streakMaxDays: Int { source.streakMaxDays }

    /// Coins je erledigtem Auftrag.
    public static var missionCoins: Int { Balance.shared.coinsForRuns(source.missionRuns) }

    /// Coins fuer alle drei eines Tages. `streak` = Vortage am Stueck mit
    /// allen drei, gedeckelt auf `streakMaxDays`. Eine Rundung auf die
    /// Summe der Laeufe, wie `balance_coins_for_runs` auf dem Server.
    public static func allCoins(streak: Int) -> Int {
        let days = Swift.max(0, Swift.min(streakMaxDays, streak))
        return Balance.shared.coinsForRuns(source.allRuns + Double(days) * source.streakRunsPerDay)
    }

    /// Anzeigeeinheit fuer Fortschritt und Ziel.
    public static func unit(_ metric: DailyMissionMetric) -> String {
        switch metric {
        case .collected: "Relikte"
        case .rarePlus: "seltene Funde"
        case .epicPlus: "epische Funde"
        case .combo: "Serie"
        case .score: "Punkte"
        }
    }

    public static func describe(_ metric: DailyMissionMetric, _ target: String) -> String {
        switch metric {
        case .collected: "Fange \(target) Relikte in einer Jagd."
        case .rarePlus: "Fange \(target) seltene oder bessere Relikte."
        case .epicPlus: "Fange \(target) epische oder bessere Relikte."
        case .combo: "Erreiche eine Serie von \(target)."
        case .score: "Erreiche \(target) Punkte in einer Jagd."
        }
    }
}

/// Texte rund um die Tagesauftraege, im Paket, damit Tests sie sehen.
public enum DailyMissionText {
    public static let heading = "TAGESAUFTR\u{00C4}GE"

    /// "Serie 1 Tag" / "Serie 3 Tage"; ohne Serie leer.
    public static func streak(_ days: Int) -> String {
        guard days > 0 else { return "" }
        return days == 1 ? "Serie 1 Tag" : "Serie \(days) Tage"
    }

    /// Kopfzeile rechts: was alle drei noch bringen bzw. dass der Tag
    /// erledigt ist, dahinter die Serie.
    public static func footer(allDone: Bool, allCoins: Int, streak days: Int) -> String {
        let head = allDone ? "Alle erledigt" : "Alle drei +\(allCoins)"
        let tail = streak(days)
        return tail.isEmpty ? head : "\(head) \u{00B7} \(tail)"
    }
}
