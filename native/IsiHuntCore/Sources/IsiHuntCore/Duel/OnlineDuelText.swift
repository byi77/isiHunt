import Foundation

/// Texte der Online-Duell-Oberflaeche - wortgleich mit `OnlineDuelScene.ts`,
/// `DuelSelectScene.ts`, `HudScene.ts` (Live-Zeile) und `resultContent.ts`.
///
/// Im Core statt in der App, weil Live-Zeile und Platzierung kleine Regeln
/// sind (Kuerzen, Vorsprung, geteilte Plaetze), die getestet gehoeren. Die
/// Statusmeldungen selbst stehen in `DuelNotice`.
public enum OnlineDuelText {
    // MARK: Einstieg (DuelSelectScene.ts)

    public static let onlineCardTitle = "ONLINE"
    public static let onlineCardDetail = "Zwei bis vier Spieler, jeder auf seinem Ger\u{00E4}t."
    public static let onlineCardAction = "Online-Duell"

    // MARK: Bereitschaftslobby (`buildDuelLobbyStart`)

    public static let lobbyTitle = "DUELL"
    public static let lobbySubtitle = "Lade einen duellbereiten Spieler direkt ein."
    public static let readyPlayersHeading = "DUELLBEREITE SPIELER"
    public static let readyBadge = "DUELLBEREIT"
    public static let invite = "Einladen"
    public static let nobodyReady = "Gerade ist niemand duellbereit."
    public static let cancel = "Abbrechen"

    // MARK: Einladung (`showInvitationPrompt`)

    public static let invitationTitle = "DUELL-EINLADUNG"
    public static let accept = "ANNEHMEN"
    public static let decline = "ABLEHNEN"

    /// Nennt die Stufe statt des Weltnamens (Arena, N-16); die Einladung
    /// traegt intern weiter die Welt-ID.
    public static func invitationBody(inviter: String, worldId: String) -> String {
        "\(inviter) fordert dich heraus.\n\(ArenaStage.name(worldId: worldId))"
    }

    public static var invitationValidity: String {
        "Die Einladung ist \(OnlineDuelConfig.invitationTtlSeconds) Sekunden g\u{00FC}ltig."
    }

    // MARK: Raumlobby (`enterLobby`, `renderRoomLobby`, `renderRoomInvitePlayers`)

    public static let roomTitle = "DUELL-LOBBY"
    public static let hostSubtitle = "Du bist Host. Lade weitere Spieler ein oder starte ab zwei Spielern."
    public static let guestSubtitle = "Du bist beigetreten. Warte auf den Start durch den Host ..."
    public static let waitingSlot = "Wartet auf Spieler ..."
    public static let invitedSlot = "Eingeladen ..."
    public static let inviteMoreHeading = "WEITERE SPIELER EINLADEN"
    public static let nobodyElseReady = "Gerade ist niemand weiteres duellbereit."
    public static let startDuel = "Duell starten"

    public static func roomInfo(code: String) -> String {
        "Raum \(code) \u{00B7} Einladungen sind direkt an Spieler gebunden"
    }

    public static func connectedHeading(count: Int, max: Int) -> String {
        "\(Swift.max(0, count))/\(max) SPIELER VERBUNDEN"
    }

    /// `1. Mira (Du)` - Position ab 1 wie im Web.
    public static func slotLine(index: Int, name: String, isLocal: Bool) -> String {
        "\(index + 1). \(playerName(name, isLocal: isLocal))"
    }

    /// Der eigene Name traegt ein "(Du)" - im Raum wie im Ergebnis.
    public static func playerName(_ name: String, isLocal: Bool) -> String {
        isLocal ? "\(name) (Du)" : name
    }

    // MARK: Talentphase (`buildOnlineTalentDraft`)

    public static let draftSuggestion =
        "Dein Build aus dem Vormatch ist vorgeschlagen. \u{00C4}ndere ihn mit + und \u{2212}."
    public static let confirmDraft = "Talent-Build best\u{00E4}tigen"
    public static let acceptSuggestion = "Vorschlag \u{00FC}bernehmen"
    public static let draftConfirmed = "Best\u{00E4}tigt"

    public static var draftIntro: String {
        "Verteile \(ChallengeConfig.duelTalentPointBudget) Punkte mit + und \u{2212}."
    }

    /// Restzeit wie der 250-ms-Timer im Web: ganze Sekunden aufgerundet.
    public static func draftCountdown(remainingMs: Double) -> String {
        guard remainingMs > 0 else { return "Talentvergabe beendet - Auswahl wird \u{00FC}bernommen ..." }
        let msPerSecond = 1_000.0
        return "\(Int((remainingMs / msPerSecond).rounded(.up))) Sekunden zur Talentvergabe"
    }

    public static func draftBudget(spent: Int) -> String {
        let budget = ChallengeConfig.duelTalentPointBudget
        return "DUELL-TALENTE \u{00B7} \(spent)/\(budget) PUNKTE \u{00B7} \(budget - spent) VERBLEIBEND"
    }

    // MARK: Runde

    /// Zeile unter der Serie: wer hier spielt - wie der Spielername ueber dem
    /// Countdown im Web (`runCountdown`).
    public static func hudCaption(localLabel: String) -> String {
        "\(localLabel.uppercased()) \u{00B7} ONLINE-DUELL"
    }

    // MARK: Warten und Ergebnis (`buildResult`, `enterRematchDraft`)

    public static let waitingTitle = "WARTE AUF ERGEBNIS"
    public static let waitingSubtitle = "Die anderen Spieler spielen noch ihre Runde."
    public static let finishedMark = "fertig"
    public static let playingMark = "spielt noch"
    public static let toMenu = "Zum Men\u{00FC}"
    public static let resultEyebrow = "DUELL BEENDET"
    public static let resultSubtitle = "Bereit f\u{00FC}r die n\u{00E4}chste Runde?"
    public static let draw = "UNENTSCHIEDEN"
    public static let won = "SIEG"
    public static let lost = "NIEDERLAGE"
    public static let standingsHeading = "PLATZIERUNG"
    public static let scoreGapHeading = "PUNKTEABSTAND"
    public static let nextDuelHeading = "N\u{00C4}CHSTES DUELL"
    public static let nextDuelLine = "F\u{00FC}r ein neues Mehrspieler-Duell eine neue Lobby erstellen."
    public static let rematch = "REMATCH"
    public static let rematchTitle = "REMATCH"

    public static func winnerBadge(_ label: String) -> String { "\(label) gewinnt" }

    /// Markierung eines Aussteigers - in der Warteliste wie in der Platzierung.
    public static let leftMark = "verlassen"
    public static let leftDetail = "Hat das Duell verlassen"
    public static let forfeitBadge = "Sieg durch Aufgabe"

    /// Untertitel, wenn alle Gegner ausgestiegen sind: `Mira hat das Duell
    /// verlassen - du gewinnst`.
    public static func forfeitLine(names: [String]) -> String {
        let joined = names.count > 1
            ? names.dropLast().joined(separator: ", ") + " und " + (names.last ?? "") : names.first ?? ""
        let verb = names.count > 1 ? "haben" : "hat"
        return "\(joined) \(verb) das Duell verlassen - du gewinnst"
    }

    public static func rematchSubtitle(code: String) -> String { "Der Raum bleibt offen: \(code)" }

    public static func points(_ value: Double) -> String { "\(LeaderboardFormat.number(value)) Punkte" }

    /// `12 Relikte - beste Kette 4` (resultContent.ts).
    public static func roundDetail(_ result: DuelRoundResult) -> String {
        let collected = JS.numberToString(result.totalCollected)
        let word = result.totalCollected == 1 ? "Relikt" : "Relikte"
        return "\(collected) \(word) - beste Kette \(JS.numberToString(result.bestCombo))"
    }

    // MARK: Live-Zeile im HUD (`HudScene.renderOpponentLive`)

    /// Die Zeile eines Gegners - `nil`, solange von ihm nichts kam.
    ///
    /// `abwesend` heisst bewusst nicht "pausiert": Im Duell laeuft die
    /// Simulation weiter, seine Punktzahl steigt sichtbar - "pausiert"
    /// wirkte wie ein Anzeigefehler.
    public static func opponentLine(name: String?, status: DuelOpponentStatus, ownScore: Double, index: Int)
        -> DuelHudLine?
    {
        guard status.hasReported || status.isGone else { return nil }
        let full = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let label = full.isEmpty ? "Spieler \(index + 1)" : full
        let characters = Array(label)
        let display = characters.count > OnlineDuelConfig.hudNameMaxLength
            ? String(characters.prefix(OnlineDuelConfig.hudNameMaxLength - 1)) + "\u{2026}" : label
        let points = LeaderboardFormat.number(status.score)
        if status.isGone { return DuelHudLine(text: "\(display) \(points) \u{00B7} offline", isWarning: true) }
        switch status.activity {
        case .left:
            return DuelHudLine(text: "\(display) ausgestiegen", isWarning: true)
        case .finished:
            return DuelHudLine(text: "\(display) \(points) \u{00B7} fertig", isWarning: false)
        case .away:
            return DuelHudLine(text: "\(display) \(points) \u{00B7} abwesend", isWarning: false)
        case .playing:
            let diff = status.score - ownScore
            let lead = diff == 0 ? "" : diff > 0
                ? " \u{00B7} \(JS.numberToString(diff)) vorn" : " \u{00B7} \(JS.numberToString(-diff)) hinten"
            return DuelHudLine(text: "\(display) \(points)\(lead)", isWarning: false)
        }
    }
}

/// Eine Zeile der Live-Anzeige; Aussteiger und Verbindungsverlust in
/// Warnfarbe, alles andere gedaempft.
public struct DuelHudLine: Sendable, Equatable {
    public let text: String
    public let isWarning: Bool
}

/// Wie das Duell fuer dieses Geraet ausging.
public enum DuelVerdict: Sendable, Equatable {
    case won, lost, draw
}

/// Ein Platz in der Ergebnisliste.
public struct DuelStanding: Sendable, Equatable {
    public let index: Int
    /// 1-basiert; gleiche Punkte teilen sich den Platz (1, 1, 3).
    public let place: Int
    /// `nil` bei einem Aussteiger - er hat nichts abgegeben.
    public let result: DuelRoundResult?
    public let isLocal: Bool
    public let isWinner: Bool

    /// Hat das Duell waehrend der Runde verlassen.
    public var hasLeft: Bool { result == nil }
}

/// Platzierung und Urteil aus einem fertigen Duell.
///
/// Das Web listet die Spieler in Slot-Reihenfolge und markiert nur den
/// Sieger (`challengeResultContent`). Bei bis zu vier Spielern liest sich
/// eine Rangfolge leichter; Sieger und Gleichstand bleiben dieselben, weil
/// beides aus `ChallengeSystem.winnerIndex()` kommt (`snapshot.winnerIndex`).
public enum DuelStandings {
    public static func standings(_ snapshot: DuelSessionSnapshot) -> [DuelStanding] {
        let entries = snapshot.results.enumerated().compactMap { index, result in result.map { (index, $0) } }
        // Stabil nach Punkten absteigend; bei Gleichstand bleibt die Slot-Folge.
        let sorted = entries.enumerated().sorted { lhs, rhs in
            lhs.element.1.score != rhs.element.1.score
                ? lhs.element.1.score > rhs.element.1.score : lhs.offset < rhs.offset
        }.map(\.element)
        var standings: [DuelStanding] = []
        for (position, entry) in sorted.enumerated() {
            let place = position > 0 && sorted[position - 1].1.score == entry.1.score
                ? standings[position - 1].place : position + 1
            standings.append(DuelStanding(
                index: entry.0, place: place, result: entry.1, isLocal: entry.0 == snapshot.localPlayerIndex,
                isWinner: entry.0 == snapshot.winnerIndex))
        }
        // Aussteiger teilen sich den letzten Platz hinter allen, die zu Ende
        // gespielt haben - ohne Ergebnis gibt es nichts, wonach sie zu ordnen waeren.
        let departed = snapshot.departedPlayers
            .filter { snapshot.results.indices.contains($0) && snapshot.results[$0] == nil }.sorted()
        for index in departed {
            standings.append(DuelStanding(
                index: index, place: sorted.count + 1, result: nil, isLocal: index == snapshot.localPlayerIndex,
                isWinner: false))
        }
        return standings
    }

    /// Namen der Aussteiger in Slot-Reihenfolge - fuer `forfeitLine`.
    public static func departedNames(_ snapshot: DuelSessionSnapshot) -> [String] {
        snapshot.departedPlayers.sorted().map { snapshot.label(for: $0) }
    }

    /// Sieg nur mit eindeutigem Sieger; wer sich den ersten Platz teilt,
    /// spielt unentschieden - alle anderen haben verloren.
    public static func verdict(_ snapshot: DuelSessionSnapshot) -> DuelVerdict {
        if let winner = snapshot.winnerIndex { return winner == snapshot.localPlayerIndex ? .won : .lost }
        let local = standings(snapshot).first { $0.isLocal }
        return local?.place == 1 ? .draw : .lost
    }

    /// TS `Math.max(...scores) - Math.min(...scores)`.
    public static func scoreGap(_ snapshot: DuelSessionSnapshot) -> Double {
        let scores = snapshot.results.compactMap { $0?.score }
        guard let high = scores.max(), let low = scores.min() else { return 0 }
        return high - low
    }
}
