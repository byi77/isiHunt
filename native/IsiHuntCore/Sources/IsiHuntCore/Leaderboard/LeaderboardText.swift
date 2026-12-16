import Foundation

/// Texte der Ranglisten-Seite - Wortlaut aus `LeaderboardScene.ts`.
///
/// Abweichung nur in der Schreibung: Die App setzt Umlaute ("best\u{00E4}tigte",
/// "Jagdl\u{00E4}ufe"), wo das Web ASCII schreibt und dabei "Jagdlaufe" bildet.
public enum LeaderboardText {
    public static let title = "RANGLISTE"

    public static func tab(_ mode: LeaderboardMode) -> String {
        switch mode {
        case .hunt: "Jagd"
        case .endless: "Endlos"
        case .duel: "Duelle"
        }
    }

    // MARK: Kopf je Wertung

    public static let allWorlds = "ALLE STUFEN"
    public static let filterHintAll = "Stufe antippen zum Filtern"
    public static let filterHintFiltered = "Stern links antippen f\u{00FC}r alle Stufen"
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
    public static let emptyEndless = "Noch keine Endlos-Serie gewertet.\nStarte Endlos und sammle Punkte."

    public static func emptyHunt(filtered: Bool) -> String {
        "Noch kein Eintrag in \(filtered ? "dieser Stufe" : "den Stufen").\nSpiel einen Run mit Namen und sei dabei."
    }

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

    public static func endlessDetail(rounds: String, date: String) -> String {
        "\(rounds) RUNDEN \u{00B7} \(date)"
    }

    public static func duelDetail(_ entry: DuelLeaderboardEntry) -> String {
        let plain = LeaderboardFormat.plain
        return "RATING \(plain(entry.rating)) \u{00B7} \(plain(entry.matches)) MATCHES \u{00B7} S \(plain(entry.wins)) / N \(plain(entry.losses)) / U \(plain(entry.draws))"
    }
}
