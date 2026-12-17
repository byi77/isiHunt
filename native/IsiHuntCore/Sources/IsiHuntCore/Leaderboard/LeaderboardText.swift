import Foundation

/// Texte der Ranglisten-Seite - Wortlaut aus `LeaderboardScene.ts`.
///
/// Abweichung nur in der Schreibung: Die App setzt Umlaute ("best\u{00E4}tigte",
/// "Jagdl\u{00E4}ufe"), wo das Web ASCII schreibt und dabei "Jagdlaufe" bildet.
public enum LeaderboardText {
    public static let title = "RANGLISTE"

    public static func tab(_ mode: LeaderboardMode) -> String {
        switch mode {
        case .today: "Heute"
        case .hunt: "Alle Zeiten"
        case .endless: "Endlos"
        case .duel: "Duelle"
        }
    }

    // MARK: Kopf je Wertung

    /// Ohne Stufenfilter: eine Liste ueber alle Stufen, die Stufe des
    /// Bestlaufs steht als Marke in der Zeile.
    public static let allTimeTitle = "ALLE ZEITEN"
    public static let allTimeSubtitle = "Bester Lauf je Spieler \u{00B7} alle Stufen, Punkte roh"
    /// Kopf der Tagesbestenliste: welcher Tag gezeigt wird und wann er
    /// endet - die Grenze ist Berlin-Zeit, nicht die Uhr des Geraets.
    public static func todayTitle(day: String) -> String {
        "HEUTE \u{00B7} \(DailyLeaderboardDay.display(day))"
    }

    public static let todaySubtitle =
        "Bester Lauf je Spieler aus Jagd und Bonusrunde\nNeuer Tag um 0:00 Uhr (Berlin)"
    public static let endlessTitle = "ENDLOS-WERTUNG"
    public static let endlessSubtitle = "Bestes Endergebnis einer Endlos-Serie"
    public static let duelTitle = "DUELL-WERTUNG"
    public static let duelSubtitle = "2 bis 4 Spieler \u{00B7} Rating aus abgeschlossenen Online-Matches"

    // MARK: Zustaende

    public static let loading = "Wird geladen ..."
    public static let syncing = "Offene Punkte werden synchronisiert ..."
    public static let unreachableTitle = "Bestenliste nicht erreichbar."
    public static let retry = "Wiederholen"
    public static let unknownDate = "DATUM UNBEKANNT"

    public static let emptyDuel = "Noch kein gewertetes Duell.\nSpielt ein Online-Match mit 2 bis 4 Spielern."
    public static let emptyToday =
        "Heute noch keine L\u{00E4}ufe.\nJagd und Bonusrunden z\u{00E4}hlen, der beste je Spieler."
    public static let emptyEndless = "Noch keine Endlos-Serie gewertet.\nStarte Endlos und sammle Punkte."

    public static let emptyHunt = "Noch kein Eintrag.\nSpiel einen Run mit Namen und sei dabei."

    public static func pendingHunt(_ count: Int) -> String {
        "\(count) \(count == 1 ? "Jagdlauf" : "Jagdl\u{00E4}ufe") warten auf den Upload.\nDie Rangliste zeigt nur best\u{00E4}tigte Punkte."
    }

    public static func pendingEndless(_ count: Int) -> String {
        "\(count) Endlos-Runde\(count == 1 ? "" : "n") warten auf den Upload.\nDie Rangliste zeigt nur best\u{00E4}tigte Punkte."
    }

    /// Roter Hinweis ueber einer Liste, solange Laeufe nicht hochgeladen sind.
    public static func pendingStatus(_ count: Int) -> String {
        "\(count) Laufbeleg\(count == 1 ? "" : "e") offen \u{00B7} nur best\u{00E4}tigte Punkte"
    }

    // MARK: Zeilen

    public static func huntDetail(level: String, date: String) -> String {
        "LEVEL \(level) \u{00B7} REKORD \(date)"
    }

    /// Ohne lesbare Uhrzeit nur das Level - ein erfundenes "00:00" waere
    /// schlimmer als keine Angabe.
    public static func todayDetail(level: String, time: String?) -> String {
        guard let time else { return "LEVEL \(level)" }
        return "LEVEL \(level) \u{00B7} \(time) UHR"
    }

    public static func endlessDetail(rounds: String, date: String) -> String {
        "\(rounds) RUNDEN \u{00B7} \(date)"
    }

    public static func duelDetail(_ entry: DuelLeaderboardEntry) -> String {
        let plain = LeaderboardFormat.plain
        return "RATING \(plain(entry.rating)) \u{00B7} \(plain(entry.matches)) MATCHES \u{00B7} S \(plain(entry.wins)) / N \(plain(entry.losses)) / U \(plain(entry.draws))"
    }
}
