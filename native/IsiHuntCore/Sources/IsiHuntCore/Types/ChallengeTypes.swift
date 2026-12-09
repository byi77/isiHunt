import Foundation

public enum ChallengeKind: String, Codable, Sendable {
    case duel
    case daily
    case bot
    case duelOnline = "duel-online"
}

public enum BotDifficulty: String, Codable, Sendable, CaseIterable {
    case easy, normal, hard
}

/// Das Ergebnis eines einzelnen Duell-Durchgangs.
public struct ChallengeRound: Codable, Sendable, Equatable {
    public var score: Int
    public var bestCombo: Int
    public var totalCollected: Int

    public init(score: Int, bestCombo: Int, totalCollected: Int) {
        self.score = score
        self.bestCombo = bestCombo
        self.totalCollected = totalCollected
    }
}

/// Zusatzangaben nur fuer ein Netzwerk-Duell (`kind == .duelOnline`).
public struct OnlineDuelInfo: Codable, Sendable, Equatable {
    /// Raum-Code, ueber den die Geraete denselben Realtime-Kanal finden.
    public var roomCode: String
    /// Kurzlebiges Capability-Token des serverseitig zugewiesenen Slots.
    public var participantToken: String
    /// 0 = Gastgeber; weitere Spieler erhalten den naechsten freien Slot.
    public var localPlayerIndex: Int
    /// Anzeigenamen der bis zu vier Geraete, an fester Spielerposition.
    public var playerNames: [String?]
    /// localTime + offset ergibt die geschaetzte Supabase-Serverzeit.
    public var clockOffsetMs: Double
    /// Serverzeit (ms seit Epoch), zu der alle gleichzeitig starten sollen.
    public var startAtServerMs: Double?
}

public struct BotVictoryReward: Codable, Sendable, Equatable {
    public var coins: Int
    public var xp: Int
    /// Serverkennung fuer die Gutschrift; verhindert Doppelbuchung.
    public var matchId: String?
    /// Nur lokal gebucht - ohne Serverkennung geht die Praemie beim Abgleich verloren.
    public var localOnly: Bool?
}

/// Ein laufendes Duell. `rounds` waechst mit jedem beendeten Durchgang; die
/// Laenge sagt zugleich, welcher Spieler als naechstes dran ist.
public struct ChallengeState: Codable, Sendable, Equatable {
    /// Bestimmt die Relikt-Abfolge - alle Spieler bekommen denselben.
    public var seed: String
    public var worldId: String
    public var rounds: [ChallengeRound]
    public var kind: ChallengeKind?
    public var botDifficulty: BotDifficulty?
    /// Vom Server ausgestellte Kennung eines gestarteten Bot-Duells.
    public var botMatchId: String?
    public var dailyKey: String?
    public var dailyCompleted: Bool?
    public var dailyRewardCoins: Int?
    public var dailyRewardXp: Int?
    public var dailyPerformanceTier: Int?
    /// Temporaere Talent-Builds je Spieler; bleiben nur im Duellzustand.
    public var duelTalentDrafts: [TalentRanks]?
    /// Anzahl lokaler Spieler; alte Zustaende ohne Feld bedeuten zwei.
    public var playerCount: Int?
    public var botVictoryReward: BotVictoryReward?
    /// Serverseitige Generation des Netzwerk-Duells, wichtig fuer Rematches.
    public var duelMatchNumber: Int?
    public var online: OnlineDuelInfo?
    /// Netzwerk-Ergebnisse an fester Position, getrennt von `rounds`, weil sie
    /// unabhaengig voneinander eintreffen.
    public var onlineRounds: [ChallengeRound?]?

    public init(seed: String, worldId: String, rounds: [ChallengeRound] = []) {
        self.seed = seed
        self.worldId = worldId
        self.rounds = rounds
    }
}
