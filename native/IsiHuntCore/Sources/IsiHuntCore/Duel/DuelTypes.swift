import Foundation

// Wertetypen des Netzwerk-Duells - die Ergebnistypen aus `NetworkDuelSystem.ts`.
// Zahlen bleiben dort `Double`, wo das Web `Number()` auf Serverdaten anwendet:
// wer hier rundet, laese eine schiefe Antwort anders als der Browser.

/// Ein Rundenergebnis (TS `DuelRoundResult`). `durationMs` und `collected`
/// prueft der Server seit phase_2_46; alte Clients liessen sie weg.
public struct DuelRoundResult: Sendable, Equatable, Codable {
    public var score: Double
    public var bestCombo: Double
    public var totalCollected: Double
    public var durationMs: Double?
    public var collected: [String: Double]?

    public init(
        score: Double, bestCombo: Double, totalCollected: Double,
        durationMs: Double? = nil, collected: [String: Double]? = nil
    ) {
        self.score = score
        self.bestCombo = bestCombo
        self.totalCollected = totalCollected
        self.durationMs = durationMs
        self.collected = collected
    }

    /// Nutzlast wie `{ score, bestCombo, totalCollected, durationMs?, collected? }`.
    public var json: [String: RawJSON] {
        var fields: [String: RawJSON] = [
            "score": .number(score), "bestCombo": .number(bestCombo), "totalCollected": .number(totalCollected),
        ]
        if let durationMs { fields["durationMs"] = .number(durationMs) }
        if let collected { fields["collected"] = .object(collected.mapValues(RawJSON.number)) }
        return fields
    }

    /// Fuer `ChallengeSystem.submitOnlineRound`: Der Server liefert ganze
    /// Zahlen; ein krummer Broadcast wird abgeschnitten statt zu runden.
    public var challengeRound: ChallengeRound {
        func whole(_ value: Double) -> Int {
            guard value.isFinite else { return 0 }
            return Int(Swift.max(Double(Int.min / 2), Swift.min(Double(Int.max / 2), value.rounded(.towardZero))))
        }
        return ChallengeRound(score: whole(score), bestCombo: whole(bestCombo), totalCollected: whole(totalCollected))
    }
}

/// Zugang zu einem Raum - aus `createRoom`, `joinRoom` oder
/// `acceptDuelInvitation` (TS `DuelRoomInfo` / `AcceptedDuelInvitation`).
public struct DuelRoomAccess: Sendable, Equatable {
    public var code: String
    public var seed: String
    public var worldId: String
    public var participantToken: String
    public var playerIndex: Int
    public var playerCount: Int
    public var maxPlayers: Int
    /// Nur `acceptDuelInvitation` liefert die Generation mit.
    public var matchNumber: Int?

    public init(
        code: String, seed: String, worldId: String, participantToken: String, playerIndex: Int,
        playerCount: Int, maxPlayers: Int, matchNumber: Int? = nil
    ) {
        self.code = code
        self.seed = seed
        self.worldId = worldId
        self.participantToken = participantToken
        self.playerIndex = playerIndex
        self.playerCount = playerCount
        self.maxPlayers = maxPlayers
        self.matchNumber = matchNumber
    }

    public var isHost: Bool { playerIndex == OnlineDuelConfig.hostPlayerIndex }
}

/// TS `DuelInvitation`.
public struct DuelInvitation: Sendable, Equatable, Identifiable {
    public var id: String
    public var inviterName: String
    public var worldId: String
    public var expiresAt: String

    public init(id: String, inviterName: String, worldId: String, expiresAt: String) {
        self.id = id
        self.inviterName = inviterName
        self.worldId = worldId
        self.expiresAt = expiresAt
    }
}

/// TS `CreatedDuelInvitation`. `participantToken` ist leer, wenn der Host
/// bereits in einem Raum sass und nur weiter eingeladen hat.
public struct CreatedDuelInvitation: Sendable, Equatable {
    public var invitation: DuelInvitation
    public var code: String
    public var seed: String
    public var participantToken: String
    /// Bereinigter Zielname - fuer den Lobby-Broadcast an den Eingeladenen.
    public var targetPlayerName: String
}

public enum DuelLobbyAvailability: String, Sendable, Equatable {
    case available, busy
}

/// Ein Eintrag der globalen Bereitschaftslobby (TS `DuelLobbyPlayer`).
public struct DuelLobbyPlayer: Sendable, Equatable, Identifiable {
    public var presenceKey: String
    public var playerName: String
    public var availability: DuelLobbyAvailability
    public var id: String { presenceKey }
}

/// TS `DuelLobbySlot`.
public struct DuelLobbySlot: Sendable, Equatable {
    public enum State: String, Sendable, Equatable { case free, invited, connected, ready }
    public var index: Int
    public var state: State
    public var playerName: String?
    public var talentReady: Bool
}

/// TS `PendingDuelInvitation`.
public struct PendingDuelInvitation: Sendable, Equatable {
    public var id: String
    public var inviteeName: String
    public var expiresAt: String
}

/// Serverautoritative Lobbyansicht (TS `DuelLobbyState`, phase_2_65/2_66).
public struct DuelLobbyState: Sendable, Equatable {
    public enum Phase: String, Sendable, Equatable { case open, talent, started }
    public var code: String
    public var phase: Phase
    public var playerCount: Int
    public var maxPlayers: Int
    public var slots: [DuelLobbySlot]
    public var pendingInvitations: [PendingDuelInvitation]
}

/// Persistenter Raumstatus (TS `DuelRoomStatus`). Zeitpunkte sind
/// Serverzeit in ms; ein unlesbarer Zeitstempel bleibt wie im Web `NaN`.
public struct DuelRoomStatus: Sendable, Equatable {
    public var seed: String
    public var worldId: String
    public var matchNumber: Int
    public var hostReady: Bool
    public var guestReady: Bool
    public var guestJoined: Bool
    public var hostTalentReady: Bool
    public var guestTalentReady: Bool
    public var hostTalentDraft: TalentRanks
    public var guestTalentDraft: TalentRanks
    public var talentDraftStartedAtMs: Double?
    public var talentReadyCount: Int
    public var startAtMs: Double?
    public var hostResult: DuelRoundResult?
    public var guestResult: DuelRoundResult?
    public var playerCount: Int
    public var maxPlayers: Int
    /// Immer `OnlineDuelConfig.maxPlayerCount` Eintraege, an fester Position.
    public var playerResults: [DuelRoundResult?]

    public static func == (lhs: DuelRoomStatus, rhs: DuelRoomStatus) -> Bool {
        func same(_ a: Double?, _ b: Double?) -> Bool {
            switch (a, b) {
            case (nil, nil): true
            case let (x?, y?): x == y || (x.isNaN && y.isNaN)
            default: false
            }
        }
        return lhs.seed == rhs.seed && lhs.worldId == rhs.worldId && lhs.matchNumber == rhs.matchNumber
            && lhs.hostReady == rhs.hostReady && lhs.guestReady == rhs.guestReady
            && lhs.guestJoined == rhs.guestJoined && lhs.hostTalentReady == rhs.hostTalentReady
            && lhs.guestTalentReady == rhs.guestTalentReady && lhs.hostTalentDraft == rhs.hostTalentDraft
            && lhs.guestTalentDraft == rhs.guestTalentDraft
            && same(lhs.talentDraftStartedAtMs, rhs.talentDraftStartedAtMs)
            && lhs.talentReadyCount == rhs.talentReadyCount && same(lhs.startAtMs, rhs.startAtMs)
            && lhs.hostResult == rhs.hostResult && lhs.guestResult == rhs.guestResult
            && lhs.playerCount == rhs.playerCount && lhs.maxPlayers == rhs.maxPlayers
            && lhs.playerResults == rhs.playerResults
    }
}

/// Antwort von `request_duel_rematch`.
public struct DuelRematchResponse: Sendable, Equatable {
    public var ready: Bool
    public var matchNumber: Int
    /// Nur gesetzt, wenn beide bereit sind und die neue Generation steht.
    public var seed: String?
}

/// TS `DuelOpponentActivity`. `away` heisst NICHT angehalten - im Duell
/// laeuft die Runde beim Pausieren weiter (Fairness-Regel).
public enum DuelActivity: String, Sendable, Equatable, CaseIterable {
    case playing, away, left, finished
}

/// TS `DuelLiveState`.
public struct DuelLiveState: Sendable, Equatable {
    public var score: Double
    public var activity: DuelActivity

    public init(score: Double, activity: DuelActivity) {
        self.score = score
        self.activity = activity
    }
}

/// Warum ein Duell-Aufruf nicht klappte.
///
/// Die Einteilung folgt CLAUDE.md ("Ein error ... heisst nicht fachlich
/// abgelehnt"): Funkloch und Zeitueberschreitung sind `offline`/`timeout`,
/// nur eine Antwort des Servers ist `rejected`. `message` ist der Text, den
/// das Web an derselben Stelle zeigt (Servermeldung oder eigene Pruefung).
public struct DuelFailure: Error, Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        case offline
        case timeout
        case rejected
        /// Die Antwort ist da, aber unbrauchbar (TS "Ungueltige ... vom Server").
        case invalidResponse
        /// Eingabe vor dem Aufruf abgelehnt (Code zu kurz, Name leer).
        case invalidInput
        case session
        case notConfigured
    }

    public let kind: Kind
    public let message: String

    public init(_ kind: Kind, _ message: String = "") {
        self.kind = kind
        self.message = message
    }

    /// Kam die Absage vom Netz statt vom Server?
    public var isTransport: Bool { kind == .offline || kind == .timeout }

    /// Text fuer die Oberflaeche.
    public var text: String {
        switch kind {
        case .offline: return AccountText.unreachable
        case .timeout: return AccountText.serverTimeout
        case .session: return AccountText.sessionLost
        case .notConfigured: return AccountText.notConfigured
        case .rejected, .invalidResponse, .invalidInput:
            return message.isEmpty ? AccountText.invalidResponse : message
        }
    }
}

extension DuelRoundResult {
    /// GameScene.ts `endRun`, Zweig `duel-online`: dieselben Zahlen wie der
    /// Spielstand sie saehe - Punkte samt Abschlusspraemie, Dauer der Runde,
    /// Fang je Seltenheit (der Server prueft sie seit phase_2_46 gegeneinander).
    public init(stats: RunStats) {
        self.init(
            score: Double(stats.score), bestCombo: Double(stats.bestCombo),
            totalCollected: Double(stats.totalCollected), durationMs: stats.durationMs,
            collected: Dictionary(uniqueKeysWithValues: RarityId.allCases.map {
                ($0.rawValue, Double(stats.collected[$0]))
            }))
    }
}
