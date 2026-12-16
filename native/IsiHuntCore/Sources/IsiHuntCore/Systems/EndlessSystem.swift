import Foundation

/// Ablaufregeln einer Endlos-Sitzung - Port der Endlos-Pfade aus
/// `src/scenes/GameScene.ts` (`create`, `endEndlessRound`,
/// `showEndlessCheckpoint`).
///
/// In TS stehen diese Regeln inline in der Spielszene. Hier liegen sie im
/// Paket, damit die native Szene nur noch darstellt und die Regeln ohne
/// SpriteKit pruefbar bleiben: welche Werte eine Runde bekommt, wann sie das
/// Ziel erreicht, was in die naechste Runde mitwandert.
public enum EndlessSystem {
    /// Wie viele Talente der Checkpoint nach `round` vergibt - jede
    /// `Endless.doubleTalentEvery`-te Runde zwei statt einem
    /// (`showEndlessCheckpoint`, `remaining`).
    private static let regularTalentPicks = 1
    private static let doubleTalentPicks = 2

    /// GameScene.ts `create`: eine frische Sitzung ohne Talente und ohne
    /// verbrauchte Wiedergeburt. `rule` friert die Regel des Starttags fuer
    /// die ganze Sitzung ein.
    public static func newSession(id: String, rule: WorldModifier? = nil) -> EndlessState {
        EndlessState(
            sessionId: id, round: 1, totalScore: 0, totalXp: 0, totalCoins: 0,
            rescueUsed: false, talents: TalentRanks(), rule: rule
        )
    }

    // MARK: Werte einer Runde

    /// Serienfenster der Runde: das Talentfenster mal Rundenfaktor, ganzzahlig
    /// gerundet wie `Math.round` in TS.
    public static func comboGraceMs(base: Double, round: Int) -> Double {
        Double(JS.roundToInt(base * Endless.seriesGraceScale(round)))
    }

    /// Schutz der mitgenommenen Serie - ohne Serie gibt es nichts zu schuetzen.
    public static func shieldMs(carriedCombo: Int) -> Double {
        carriedCombo > 0 ? Endless.seriesShieldMs : 0
    }

    // MARK: Rundenende

    /// GameScene.ts `endEndlessRound`: Hat der Gesamtstand das Ziel dieser
    /// Runde erreicht? Gezaehlt wird der Rohstand - Endlos-Runden tragen
    /// keine Abschlusspraemie.
    public static func isPassed(_ state: EndlessState, roundScore: Int) -> Bool {
        Double(state.totalScore + roundScore) >= Endless.totalGate(state.round)
    }

    /// Die Statistik, die als Run in die Progression geht.
    public static func roundStats(_ raw: RunStats, state: EndlessState, completedAt: String?) -> RunStats {
        var stats = raw
        stats.endlessRound = state.round
        stats.endlessSessionId = state.sessionId
        stats.endlessTalents = state.talents
        stats.durationMs = Endless.roundMs
        stats.completedAt = completedAt
        return stats
    }

    /// Bucht eine gewertete Runde in den Sitzungszustand und merkt sich die
    /// Serie, die in die naechste Runde mitlaeuft.
    public static func record(
        _ state: inout EndlessState, stats: RunStats, coinsGained: Int,
        carriedCombo: Int, carriedHoldProgress: Int
    ) {
        state.totalScore += stats.score
        state.carriedCombo = carriedCombo
        state.carriedHoldProgress = Double(carriedHoldProgress)
        state.totalXp += stats.xpGained
        state.totalCoins += coinsGained
    }

    // MARK: Checkpoint

    /// Talente, die der Checkpoint nach `round` vergibt.
    public static func talentPicks(afterRound round: Int) -> Int {
        round % Endless.doubleTalentEvery == 0 ? doubleTalentPicks : regularTalentPicks
    }

    /// Die Auswahl einer Talentwahl: steigerbare Talente gemischt, die ersten
    /// `Endless.talentChoices`. `shuffle` ist injizierbar, damit Tests die
    /// Reihenfolge festlegen koennen (TS: `Phaser.Utils.Array.Shuffle`).
    public static func offer(
        _ state: EndlessState, shuffle: ([TalentId]) -> [TalentId] = { $0.shuffled() }
    ) -> [TalentId] {
        Array(shuffle(Endless.talentChoices(state.talents)).prefix(Endless.talentChoices))
    }

    /// Steigert ein Endlos-Talent um einen Rang. Abgelehnt, wenn es nicht zur
    /// Endlos-Auswahl gehoert oder schon am Maximum steht - sonst koennte eine
    /// veraltete Auswahl ueber das Maximum hinaus buchen.
    @discardableResult
    public static func pick(_ id: TalentId, in state: inout EndlessState) -> Bool {
        guard Endless.talentChoices(state.talents).contains(id) else { return false }
        state.talents.raw[id.rawValue] = (state.talents.raw[id.rawValue] ?? 0) + 1
        return true
    }

    /// GameScene.ts `nextRound`: dieselbe Sitzung, eine Runde weiter.
    public static func nextRound(_ state: EndlessState) -> EndlessState {
        var next = state
        next.round = state.round + 1
        return next
    }
}
