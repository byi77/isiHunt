import Foundation

/// Endlosmodus - Port von `src/config/endless.ts`.
public enum Endless {
    public static let roundMs: Double = 30_000
    public static let easyGates: [Double] = [500, 700, 900, 1_100]
    public static let laterGateBase: Double = 1_300
    public static let laterGateStep: Double = 300
    public static let doubleTalentEvery = 4
    public static let talentChoices = 3
    public static let xpBonusPerRound = 0.04
    public static let coinBonusPerRound: Double = 2
    /// Runde N zaehlt jeden Punkt N-fach; das Ziel waechst mit demselben
    /// Faktor, damit es nicht zur Formsache wird. Den Druck machen das
    /// schrumpfende Serienfenster und kuerzer sichtbare Relikte.
    public static let scoreMultiplierPerRound: Double = 1
    /// Die aus der Vorrunde mitgenommene Serie kann so lange nicht reissen.
    public static let seriesShieldMs: Double = 3_000
    public static let seriesGraceShrinkPerRound = 0.03
    public static let seriesGraceFloor = 0.6
    public static let lifetimeShrinkPerRound = 0.025
    public static let lifetimeFloor = 0.65
    public static let difficultyRound8 = 1.6
    public static let difficultyRound9 = 2.1
    public static let difficultyRound10 = 2.8
    // Ab diesen Runden greifen die drei Schwierigkeitsstufen oben.
    private static let difficultyStartRound8 = 8
    private static let difficultyStartRound9 = 9
    private static let difficultyStartRound10 = 10
    /// Zwei Runden je Welt, dann die naechste.
    private static let roundsPerWorld = 2

    public static let talents: [TalentId] = [
        .reach, .swiftness, .magnetism, .focus, .prospector, .insight, .fortune, .resonance, .shield, .luck,
    ]

    public struct Rewards: Sendable, Equatable {
        public let scoreMultiplier: Double
        public let xpMultiplier: Double
        public let bonusCoins: Double
    }

    private static func extraRounds(_ round: Double) -> Double {
        Swift.max(0, round.rounded(.down) - 1)
    }

    public static func difficultyScale(_ round: Int) -> Double {
        if round >= difficultyStartRound10 { return difficultyRound10 }
        if round >= difficultyStartRound9 { return difficultyRound9 }
        if round >= difficultyStartRound8 { return difficultyRound8 }
        return 1
    }

    /// Punkteziel dieser Runde, bereits mit dem Rundenmultiplikator gerechnet.
    public static func gate(_ round: Int) -> Double {
        let index = Swift.max(1, round) - 1
        let base = easyGates.indices.contains(index)
            ? easyGates[index]
            : laterGateBase + Double(index - easyGates.count) * laterGateStep
        return base * rewards(round).scoreMultiplier
    }

    /// Gesamtstand, der am Ende dieser Runde mindestens erreicht sein muss.
    public static func totalGate(_ round: Int) -> Double {
        let lastRound = Swift.max(1, round)
        var total = 0.0
        for current in 1...lastRound { total += gate(current) }
        return total
    }

    public static func world(_ round: Int) -> WorldDef {
        let index = (Swift.max(1, round) - 1) / roundsPerWorld
        return Worlds.all[Swift.min(Worlds.all.count - 1, index)]
    }

    public static func rewards(_ round: Int) -> Rewards {
        let extra = extraRounds(Double(round))
        return Rewards(
            scoreMultiplier: 1 + extra * scoreMultiplierPerRound,
            xpMultiplier: 1 + extra * xpBonusPerRound,
            bonusCoins: extra * coinBonusPerRound
        )
    }

    /// Faktor auf das Serienfenster: spaete Runden verzeihen weniger.
    public static func seriesGraceScale(_ round: Int) -> Double {
        Swift.max(seriesGraceFloor, 1 - extraRounds(Double(round)) * seriesGraceShrinkPerRound)
    }

    /// Faktor auf die Sichtdauer der Relikte - ohne ein Hindernis mehr.
    public static func lifetimeScale(_ round: Int) -> Double {
        Swift.max(lifetimeFloor, 1 - extraRounds(Double(round)) * lifetimeShrinkPerRound)
    }

    /// Talente, die in dieser Endlos-Sitzung noch steigerbar sind.
    public static func talentChoices(_ ranks: TalentRanks) -> [TalentId] {
        talents.filter { id in
            (ranks.raw[id.rawValue] ?? 0) < Double(Talents.maxRank(id))
        }
    }
}

/// Zustand einer laufenden Endlos-Sitzung.
public struct EndlessState: Codable, Sendable, Equatable {
    public var sessionId: String
    public var round: Int
    public var totalScore: Int
    public var totalXp: Int
    public var totalCoins: Int
    public var rescueUsed: Bool?
    /// Serie am Ende der Vorrunde - sie laeuft in der naechsten weiter.
    public var carriedCombo: Int?
    /// Weisse Teilstufe der mitgenommenen Serie.
    public var carriedHoldProgress: Double?
    public var talents: TalentRanks
    /// Regel des Starttags (`ArenaRule.endless`). Optional, weil aeltere
    /// Zustaende (eingefrorene Referenzdaten) das Feld nicht kennen. Der
    /// Zustand lebt nur im Speicher von Runde zu Runde - er wird weder im
    /// Spielstand gespeichert noch an den Server geschickt.
    public var rule: WorldModifier?

    public init(
        sessionId: String, round: Int, totalScore: Int, totalXp: Int, totalCoins: Int,
        rescueUsed: Bool? = nil, carriedCombo: Int? = nil, carriedHoldProgress: Double? = nil,
        talents: TalentRanks, rule: WorldModifier? = nil
    ) {
        self.sessionId = sessionId
        self.round = round
        self.totalScore = totalScore
        self.totalXp = totalXp
        self.totalCoins = totalCoins
        self.rescueUsed = rescueUsed
        self.carriedCombo = carriedCombo
        self.carriedHoldProgress = carriedHoldProgress
        self.talents = talents
        self.rule = rule
    }
}
