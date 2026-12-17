import Foundation

/// Wo ein Online-Duell gerade steht.
public enum DuelSessionPhase: String, Sendable, Equatable {
    /// Nichts offen.
    case idle
    /// Globale Bereitschaftslobby: andere Spieler sehen, einladen, Einladungen
    /// annehmen.
    case browsing
    /// Push-Einladung verschickt: Der Herausforderer wartet hoechstens
    /// `DuelPushConfig.answerWindowSeconds` und kann nicht abbrechen.
    case awaitingOpponent
    /// Im Raum, vor der Talentphase. Der Host startet ab zwei Spielern.
    case roomLobby
    /// Talentphase (20 s), danach automatisch bestaetigt.
    case talentDraft
    /// Startzeit steht; `startAtLocalMs` sagt, wann die Runde losgeht.
    case running
    /// Eigene Runde abgegeben, warte auf die anderen.
    case awaitingResults
    /// Alle Ergebnisse da (oder Frist abgelaufen, dann `resultsTimedOut`).
    case finished
    /// Rematch angefragt, warte auf den Freund.
    case rematchWaiting
}

/// Was ein anderer Spieler waehrend der Runde zuletzt gemeldet hat.
public struct DuelOpponentStatus: Sendable, Equatable {
    public var score: Double
    public var activity: DuelActivity
    /// Ueber `liveStaleMs` nichts gehoert oder Presence weg - der Lauf geht
    /// trotzdem weiter ("Solo-Fortsetzung statt Abbruch").
    public var isGone: Bool
    /// Schon ein Live-Stand angekommen? Das HUD zeigt die Zeile erst dann -
    /// eine vorgezogene "0" waere nicht von einem Gegner zu unterscheiden,
    /// der tatsaechlich bei null steht (HudScene.ts `showOpponentLive`).
    public var hasReported: Bool

    public init(score: Double = 0, activity: DuelActivity = .playing, isGone: Bool = false, hasReported: Bool = false) {
        self.score = score
        self.activity = activity
        self.isGone = isGone
        self.hasReported = hasReported
    }
}

/// Meldung fuer die Statuszeile - die Texte des Web (`OnlineDuelScene`).
public enum DuelNotice: Sendable, Equatable {
    case none
    case signInRequired
    case playerNameMissing
    case lobbyUnreachable(String)
    case sendingInvitation(String)
    case invitationSent(String)
    case invitationDeclined
    case creatingRoom
    case joiningRoom
    case roomNotFound
    case acceptingInvitation
    case decliningInvitation
    case connecting
    case waitingForPlayers
    case waitingForHost
    case playersConnected(count: Int, max: Int, isHost: Bool)
    case openInvitations([String])
    case startingTalentDraft
    case talentDraftOpen
    case talentDraftSaved
    case talentReady(count: Int, total: Int)
    case startingDuel
    case playerLeftLobby
    case connectionError(String)
    case rematchQueued
    case resultsMissing
    case leaving
    // Push-Einladung (Phase 2.79)
    case searchingOpponent
    case nobodyAvailable
    case noFurtherOpponent
    case pushNotAnswered(String)
    case pushDeclined(String)
    case pushStateUnknown
    case pushInvitationGone
    case failure(DuelFailure)

    public var text: String {
        switch self {
        case .none: return ""
        case .signInRequired: return "Melde dich an, um andere Spieler einzuladen."
        case .playerNameMissing: return "Spielername fuer Einladungen fehlt."
        case .lobbyUnreachable(let reason): return "Duell-Lobby nicht erreichbar: \(reason)"
        case .sendingInvitation(let name): return "Einladung an \(name) wird gesendet ..."
        case .invitationSent(let name): return "Einladung an \(name) gesendet. Du kannst weitere Spieler einladen."
        case .invitationDeclined: return "Einladung abgelehnt."
        case .creatingRoom: return "Raum wird erstellt ..."
        case .joiningRoom: return "Raum wird gesucht ..."
        case .roomNotFound: return "Code unbekannt oder abgelaufen."
        case .acceptingInvitation: return "Einladung wird angenommen ..."
        case .decliningInvitation: return "Einladung wird abgelehnt ..."
        case .connecting: return "Lobby wird verbunden ..."
        case .waitingForPlayers: return "Warte auf mindestens einen weiteren Spieler ..."
        case .waitingForHost: return "Warte auf den Start durch den Host ..."
        case .playersConnected(let count, let max, let isHost):
            return isHost
                ? "\(count)/\(max) Spieler verbunden. Host kann starten."
                : "\(count)/\(max) Spieler verbunden. Warte auf den Host ..."
        case .openInvitations(let names): return "Offene Einladungen: \(names.joined(separator: ", "))"
        case .startingTalentDraft: return "Talentphase wird gestartet ..."
        case .talentDraftOpen: return "Talent-Build festlegen ..."
        case .talentDraftSaved: return "Talent-Build gespeichert. Warte auf die anderen Spieler ..."
        case .talentReady(let count, let total): return "\(count)/\(total) Spieler haben ihren Talent-Build bestaetigt."
        case .startingDuel: return "Duell wird gestartet ..."
        case .playerLeftLobby: return "Ein Spieler hat die Lobby verlassen."
        case .connectionError(let reason): return "Verbindungsfehler: \(reason)\nDie Lobby versucht es weiter ..."
        case .rematchQueued: return "Dein Rematch ist vorgemerkt. Warte auf den Freund ..."
        case .resultsMissing: return "Kein Ergebnis vom Freund erhalten."
        case .leaving: return "Duell wird verlassen ..."
        case .searchingOpponent: return "Suche einen Gegner aus der Duell-Liste ..."
        case .nobodyAvailable: return "Gerade ist niemand aus der Duell-Liste erreichbar."
        case .noFurtherOpponent: return "Niemand weiteres aus der Duell-Liste ist gerade erreichbar."
        case .pushNotAnswered(let name): return "\(name) hat nicht angenommen."
        case .pushDeclined(let name): return "\(name) hat abgelehnt."
        case .pushStateUnknown: return "Keine Antwort vom Server - ob die Einladung angenommen wurde, ist offen."
        case .pushInvitationGone: return "Die Einladung ist abgelaufen."
        case .failure(let failure): return failure.text
        }
    }

    /// Rot statt neutral.
    public var isError: Bool {
        switch self {
        case .lobbyUnreachable, .playerLeftLobby, .connectionError, .resultsMissing, .failure, .signInRequired, .roomNotFound,
            .playerNameMissing, .pushStateUnknown, .pushInvitationGone:
            return true
        default:
            return false
        }
    }
}

/// Alles, was die Oberflaeche zum Duell wissen muss - ein Wertetyp, damit
/// die App ihn ohne Sperren in ihren Zustand kopieren kann.
public struct DuelSessionSnapshot: Sendable, Equatable {
    public var phase: DuelSessionPhase = .idle
    public var notice: DuelNotice = .none
    /// Ein Aufruf laeuft - Knoepfe sperren (TS `busy`).
    public var isBusy = false

    // Globale Lobby
    /// Nur Spieler mit Status `available`.
    public var availablePlayers: [DuelLobbyPlayer] = []
    /// Eine eingegangene Einladung, die auf Annehmen/Ablehnen wartet.
    public var incomingInvitation: DuelInvitation?
    /// Laufende Push-Einladung des Herausforderers (`.awaitingOpponent`).
    public var pushWait: DuelPushWait?

    // Raum
    public var roomCode = ""
    public var worldId = ""
    public var isHost = false
    public var localPlayerIndex = 0
    public var playerCount = 1
    public var maxPlayers = OnlineDuelConfig.maxPlayerCount
    /// Name je Position (`nil` = frei oder unbekannt).
    public var playerNames: [String?] = Array(repeating: nil, count: OnlineDuelConfig.maxPlayerCount)
    /// Serverautoritative Plaetze, sofern der Server den Lobbyvertrag kennt.
    public var slots: [DuelLobbySlot] = []
    public var pendingInvitations: [PendingDuelInvitation] = []
    public var matchNumber = OnlineDuelConfig.firstMatchNumber

    // Talentphase
    public var talentDraft = TalentRanks()
    /// Lokale Uhr (ms), zu der die Auswahl automatisch uebernommen wird.
    public var talentDraftDeadlineMs: Double?
    public var talentDraftConfirmed = false
    public var talentReadyCount = 0

    // Runde
    /// Lokale Uhr (ms), zu der die Runde startet (Serverzeit minus Offset).
    public var startAtLocalMs: Double?
    public var clockOffsetMs: Double = 0
    public var opponents: [Int: DuelOpponentStatus] = [:]

    // Ergebnis
    /// Ergebnisse je Position, soweit bekannt.
    public var results: [DuelRoundResult?] = []
    public var isComplete = false
    /// Sieger oder `nil` bei Gleichstand / unfertig.
    public var winnerIndex: Int?
    public var resultsTimedOut = false
    /// Rematch gibt es nur zu zweit (Serverregel).
    public var canRematch = false
    /// Wer das Duell waehrend der Runde verlassen hat, ohne ein Ergebnis
    /// abzugeben: Live-Status `left` oder Presence-Abgang nach der Karenz.
    /// Auf diese Positionen wird nicht gewartet; sie stehen am Ende hinten.
    /// Blosses Schweigen (`isGone`) gehoert nicht dazu - ein Funkloch kann
    /// voruebergehen, ein Ausstieg nicht.
    public var departedPlayers: Set<Int> = []

    public init() {}

    /// Alle anderen haben das Duell verlassen - fuer den Verbliebenen ist die
    /// Runde damit entschieden, weiterzuspielen haette keinen Gegner mehr.
    public var opponentsAllDeparted: Bool {
        playerCount >= OnlineDuelConfig.minPlayersToStart
            && (0..<playerCount).allSatisfy { $0 == localPlayerIndex || departedPlayers.contains($0) }
    }

    /// Sieg durch Aufgabe: fertig, und kein Gegner hat bis zum Ende gespielt.
    public var wonByForfeit: Bool { isComplete && opponentsAllDeparted }

    /// Verlassen ist jederzeit moeglich - ausser waehrend eine Push-
    /// Einladung laeuft: Die darf der Herausforderer nicht zuruecknehmen.
    public var canLeave: Bool { phase != .awaitingOpponent }

    /// Host darf die Talentphase oeffnen.
    public var canStart: Bool {
        phase == .roomLobby && isHost && playerCount >= OnlineDuelConfig.minPlayersToStart && !isBusy
    }

    public func label(for index: Int) -> String {
        if playerNames.indices.contains(index), let name = playerNames[index], !name.isEmpty { return name }
        return "Spieler \(index + 1)"
    }
}
