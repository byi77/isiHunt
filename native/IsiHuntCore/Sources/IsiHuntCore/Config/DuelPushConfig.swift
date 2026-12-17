import Foundation

/// Duell-Einladung per Push (Phase 2.79, DUELL_PUSH_PLAN.md mit den
/// Nutzerentscheidungen vom 17.12.2026).
///
/// Alle Zahlen, die auch der Server kennt, stehen in Phase 2.79 ein zweites
/// Mal - in `duel_push_settings()`. Die Fristen und Limits entscheidet der
/// Server (Serverzeit, nicht Geraetezeit); die App braucht sie fuer Texte,
/// Countdown und den Demo-Server. `npm run sql:check` vergleicht beide
/// Seiten, damit eine Aenderung nicht nur auf einer landet.
public enum DuelPushConfig {
    // MARK: Fristen und Limits (Gleichlauf mit `duel_push_settings()`)

    /// So lange hat ein Eingeladener, um anzunehmen und den Kampf zu
    /// betreten. Vorgabe des Nutzers; waehrend dieser Zeit kann der
    /// Herausforderer die Einladung nicht zuruecknehmen.
    public static let answerWindowSeconds = 30
    /// Hoechstens so viele Push-Einladungen bekommt ein Spieler am Tag ...
    public static let maxInvitesPerRecipientPerDay = 6
    /// ... und davon hoechstens so viele vom selben Herausforderer.
    public static let maxInvitesPerChallengerPerDay = 2
    /// Nachtruhe in der Ortszeit des Empfaengers: ab 22 Uhr bis 8 Uhr keine
    /// Push-Einladung. Dieselbe Form wie die Ruhezeit der Tageslauf-
    /// Erinnerung, damit die Mitternachtsregel nur einmal existiert.
    public static let quietStart = ReminderTime(hour: 22, minute: 0)
    public static let quietEnd = ReminderTime(hour: 8, minute: 0)
    /// Ohne bekannte Zeitzone des Empfaengers: Berlin. Die Tagesbestenliste
    /// rechnet schon in Berlin (Phase 2.76), und die App spricht Deutsch -
    /// die meisten Spieler leben in dieser Zone. UTC laege fuer sie eine
    /// bis zwei Stunden daneben und liesse die Nachtruhe um 6 Uhr enden.
    public static let fallbackTimeZone = "Europe/Berlin"
    /// Geraete je Konto. Apple rechnet mit mehreren Geraeten (iPhone und
    /// iPad); eine Obergrenze verhindert, dass ein Konto beliebig viele
    /// Tokens sammelt. Das aelteste faellt heraus.
    public static let maxDevicesPerAccount = 5

    // MARK: Takte der App

    /// So oft fragt der wartende Herausforderer den Stand ab. Der Server
    /// entscheidet bei jeder Abfrage, ob die Frist um ist.
    public static let statusPollIntervalMs: Double = 1_000
    /// Antwortet der Server nach Fristende so lange nicht (Funkloch), gibt
    /// die App das Warten auf. Ein Ergebnis zeigt sie dann nicht - nur, dass
    /// der Stand unbekannt ist.
    public static let offlineGiveUpMs: Double = 15_000
    /// Wiederholungen nach einem Funkloch: Abmelden des Geraete-Tokens vor
    /// dem Abmelden des Kontos, Anstossen des Versands.
    public static let unregisterRetryDelaysMs: [Double] = [1_000, 3_000]
    /// So lange darf das Abmelden des Tokens das Abmelden des Kontos
    /// hoechstens aufhalten. Danach geht es ohne weiter: Das Konto muss sich
    /// abmelden lassen, auch im Funkloch - der Server schaltet ein totes
    /// Token spaetestens beim naechsten Versand ab (410 von APNs), und ein
    /// neues Konto auf dem Geraet uebernimmt das Token beim Registrieren.
    public static let signOutUnregisterBudgetMs: Double = 6_000
    public static let deliveryRetryDelaysMs: [Double] = [1_000, 2_000]

    // MARK: Namen

    /// Edge-Funktion, die die Mitteilung an APNs schickt.
    public static let deliveryFunction = "duel-push"
    /// Kategorie und Aktionen der Mitteilung - dieselben Kennungen in der
    /// Edge-Funktion (`category`) und in der App (`UNNotificationCategory`).
    public static let categoryIdentifier = "DUEL_INVITE"
    public static let acceptActionIdentifier = "DUEL_INVITE_ACCEPT"
    public static let declineActionIdentifier = "DUEL_INVITE_DECLINE"
    /// Eigene Schluessel neben `aps` in der Nutzlast.
    public static let payloadKindKey = "kind"
    public static let payloadKind = "duel_invite"
    public static let payloadInvitationKey = "invitationId"
    /// Umgebung eines Geraete-Tokens; der Server waehlt danach den
    /// APNs-Server (`api.sandbox.push.apple.com` bzw. `api.push.apple.com`).
    public static let sandboxEnvironment = "sandbox"
    public static let productionEnvironment = "production"
    /// Geraete-Token als Hex: Apple nennt keine feste Laenge, heute sind es
    /// 32 Byte. Die Grenzen sind die der Tabelle (`duel_push_devices`).
    public static let deviceTokenMinLength = 64
    public static let deviceTokenMaxLength = 200

    /// Die Werte als ein Schema - so laesst sich die Nachtruhe in Tests
    /// verschieben, ohne die echten Zeiten anzufassen.
    public static let standardLimits = DuelPushLimits(
        maxPerRecipientPerDay: maxInvitesPerRecipientPerDay,
        maxPerChallengerPerDay: maxInvitesPerChallengerPerDay,
        quietStart: quietStart, quietEnd: quietEnd, fallbackTimeZone: fallbackTimeZone)
}

/// Limits einer Push-Einladung als Wert (siehe `DuelPushConfig`).
public struct DuelPushLimits: Sendable, Equatable {
    public var maxPerRecipientPerDay: Int
    public var maxPerChallengerPerDay: Int
    public var quietStart: ReminderTime
    public var quietEnd: ReminderTime
    public var fallbackTimeZone: String

    public init(maxPerRecipientPerDay: Int, maxPerChallengerPerDay: Int, quietStart: ReminderTime,
                quietEnd: ReminderTime, fallbackTimeZone: String) {
        self.maxPerRecipientPerDay = maxPerRecipientPerDay
        self.maxPerChallengerPerDay = maxPerChallengerPerDay
        self.quietStart = quietStart
        self.quietEnd = quietEnd
        self.fallbackTimeZone = fallbackTimeZone
    }
}
