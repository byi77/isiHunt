import Foundation

/// Texte der Duell-Herausforderung per Push - Karte, Optionen, Duellseite,
/// Warten und die Mitteilung selbst. Im Core, weil die Edge-Funktion die
/// Mitteilung wortgleich baut und Tests die Zahlen im Text pruefen: Wer die
/// Frist aendert, soll nicht einen Satz mit "30 Sekunden" vergessen.
public enum DuelPushText {
    // MARK: Einmalige Karte nach der Namenswahl

    public static let promptTitle = "Duell-Herausforderungen"
    public static let promptQuestion = "M\u{00F6}chtest du zu Duellen herausgefordert werden?"
    public static var promptDetail: String {
        "Dann kommst du in die Duell-Liste. Andere k\u{00F6}nnen dich per Mitteilung einladen - du hast jeweils "
            + "\(DuelPushConfig.answerWindowSeconds) Sekunden zum Einsteigen. Nachts "
            + "(\(hour(DuelPushConfig.quietStart))-\(hour(DuelPushConfig.quietEnd)) Uhr) kommt nichts, h\u{00F6}chstens "
            + "\(DuelPushConfig.maxInvitesPerRecipientPerDay) am Tag. In den Optionen jederzeit abschaltbar."
    }
    public static let promptYes = "Ja"
    public static let promptNo = "Nein"

    // MARK: Optionen

    public static let toggleTitle = "Duell-Herausforderungen"
    public static var toggleDetail: String {
        "In der Duell-Liste: Andere k\u{00F6}nnen dich per Mitteilung zum Duell einladen."
    }
    public static let deniedHint =
        "Mitteilungen sind f\u{00FC}r isiHunt aus - Einladungen erreichen dich erst, wenn du sie in den iOS-Einstellungen erlaubst."
    public static let unavailableHint = "Duell-Liste gerade nicht erreichbar."

    // MARK: Duellseite

    public static let challengeHeading = "HERAUSFORDERN"
    public static let randomOpponent = "Zufallsgegner"
    public static let randomDetail = "Jemand aus der Duell-Liste bekommt eine Mitteilung."
    public static let nameField = "Spielername"
    public static let inviteByName = "Herausfordern"
    public static let waitingRoomHeading = "AUS DEM WARTERAUM"

    // MARK: Warten

    public static let waitingTitle = "HERAUSFORDERUNG"
    public static func waitingFor(_ name: String) -> String { "Warte auf \(name) ..." }
    public static let searching = "Suche den n\u{00E4}chsten Gegner ..."
    public static func countdown(seconds: Int) -> String { "Noch \(Swift.max(0, seconds)) s" }
    public static var noCancel: String {
        "Die Einladung l\u{00E4}uft \(DuelPushConfig.answerWindowSeconds) Sekunden und l\u{00E4}sst sich nicht abbrechen."
    }
    public static func attempt(_ number: Int) -> String { "Gegner \(number) dieser Suche" }

    // MARK: Mitteilung (wortgleich in supabase/functions/duel-push)

    public static let notificationTitle = "Duell-Einladung"
    public static func notificationBody(inviter: String) -> String {
        "\(inviter) l\u{00E4}dt dich zum Duell ein \u{2013} steig jetzt ein!"
    }
    public static var notificationSubtitle: String { "Noch \(DuelPushConfig.answerWindowSeconds) Sekunden" }
    public static let acceptAction = "Annehmen"
    public static let declineAction = "Ablehnen"

    private static func hour(_ time: ReminderTime) -> String { String(time.hour) }
}
