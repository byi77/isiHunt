import Foundation

/// Was ein Bonus-Pfad der Progression gutgeschrieben hat.
public struct ChallengeBonusGrant: Sendable, Equatable {
    public var coinsGained: Int
    public var xpGained: Int
    public var levelsGained: Int
    public var talentPointsGained: Int

    public init(coinsGained: Int, xpGained: Int, levelsGained: Int = 0, talentPointsGained: Int = 0) {
        self.coinsGained = coinsGained
        self.xpGained = xpGained
        self.levelsGained = levelsGained
        self.talentPointsGained = talentPointsGained
    }
}

/// Naht zur Progression: TS ruft `ProgressionSystem.applyDailyBonus()` und
/// `applyBotVictoryBonus()` direkt auf. Die App haengt hier die echte
/// Progression ein; das Duell kennt sie nicht, damit `ChallengeSystem` und
/// `ProgressionSystem` einander nicht importieren muessen.
public protocol ChallengeBonusGranting: Sendable {
    func applyDailyBonus(coins: Int, xp: Int) -> ChallengeBonusGrant
    func applyBotVictoryBonus(coins: Int, xp: Int) -> ChallengeBonusGrant
}

public struct DailyReward: Sendable, Equatable {
    public var coins: Int
    public var xp: Int
    public var performanceTier: Int
}

/// Zustand eines laufenden Duells - Port von `ChallengeSystem.ts`.
///
/// Reine Logik ohne Darstellung und ohne Duell-Persistenz. Ein Duell lebt nur,
/// solange die App laeuft - bewusst: Spielerduelle sind ein gemeinsamer
/// Vergleich am Geraet. Nur der einmalige Bot-Siegbonus wird in den Spielstand
/// geschrieben (Begruendung in `ChallengeConfig`).
///
/// Warum ein langlebiges Objekt und kein Scene-Feld: Das Duell ueberspannt vier
/// Scene-Wechsel (Einfuehrung, Runde 1, Uebergabe, Runde 2, Ergebnis).
/// Scene-Zustand ueberlebt den Wechsel nicht, dieser Zustand muss das aber.
///
/// Anders als in TS sind `getState()` und die Rueckgaben Wertkopien: Wer eine
/// Rueckgabe aendert, aendert nicht das Duell.
public final class ChallengeSystem: @unchecked Sendable {
    private let lock = NSRecursiveLock()
    private var state: ChallengeState?

    private let save: SaveSystem
    private let bonuses: ChallengeBonusGranting
    private let isSignedIn: @Sendable () -> Bool
    private let makeSeed: @Sendable () -> String
    private let calendar: Calendar

    /// - Parameters:
    ///   - isSignedIn: TS `AuthSystem.isSignedIn()` - entscheidet, ob eine
    ///     Bot-Praemie ohne Match-ID nur lokal steht.
    ///   - makeSeed: Zeitanteil sorgt fuer Eindeutigkeit ueber Sitzungen,
    ///     Zufallsanteil dafuer, dass zwei schnell gestartete Duelle nicht
    ///     dieselbe Jagd bekommen. Der Seed ist kein Geheimnis.
    public init(
        save: SaveSystem,
        bonuses: ChallengeBonusGranting,
        isSignedIn: @escaping @Sendable () -> Bool = { false },
        makeSeed: @escaping @Sendable () -> String = ChallengeSystem.randomSeed,
        calendar: Calendar = .current
    ) {
        self.save = save
        self.bonuses = bonuses
        self.isSignedIn = isSignedIn
        self.makeSeed = makeSeed
        self.calendar = calendar
    }

    // MARK: - Hilfen

    private static let seedRadix = 36
    private static let seedRandomLength = 6

    public static func randomSeed() -> String {
        let time = String(UInt64(Date().timeIntervalSince1970 * 1_000), radix: seedRadix)
        let digits = Array("0123456789abcdefghijklmnopqrstuvwxyz")
        let random = String((0..<seedRandomLength).map { _ in digits[Int.random(in: 0..<digits.count)] })
        return "\(time)-\(random)"
    }

    private func normalizePlayerCount(_ value: Int) -> Int {
        Swift.min(ChallengeConfig.maxPlayerCount, Swift.max(ChallengeConfig.minPlayerCount, value))
    }

    private func normalizeOnlinePlayerIndex(_ value: Int) -> Int {
        value >= 0 && value < ChallengeConfig.maxPlayerCount ? value : 0
    }

    private func copyDuelTalentDrafts(_ drafts: [TalentRanks]?, playerCount: Int) -> [TalentRanks] {
        (0..<normalizePlayerCount(playerCount)).map { index in
            TalentAllocationSystem.normalizeTalentRanks(
                drafts.flatMap { $0.indices.contains(index) ? $0[index] : nil } ?? TalentRanks(),
                budget: ChallengeConfig.duelTalentPointBudget)
        }
    }

    private func cleanOnlinePlayerName(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let clean = PlayerName.sanitize(raw)
        return clean.isEmpty ? nil : clean
    }

    // MARK: - Tagesschluessel

    /// Formatiert ein lokales Kalenderdatum als stabilen Tageslauf-Schluessel.
    public func dailyKey(for date: Date) -> String {
        Self.dailyKey(for: date, calendar: calendar)
    }

    /// Ohne Duell-Objekt - die Outbox prueft alte Tagesboni ohne eines.
    public static func dailyKey(for date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        func pad(_ value: Int?) -> String { String(format: "%02d", value ?? 0) }
        return "\(parts.year ?? 0)-\(pad(parts.month))-\(pad(parts.day))"
    }

    public func dailyKeyForToday(_ date: Date = Date()) -> String { dailyKey(for: date) }

    /// Spiegelt das serverseitige Fenster aus `phase_2_13_daily_key_window.sql`.
    ///
    /// Der Schluessel selbst bleibt lokale Geraetezeit, damit der angezeigte
    /// Tageslauf zum Kalender des Spielers passt. Der Server verwendet UTC und
    /// akzeptiert Vortag, heute und Folgetag. Diese Pruefung erspart nur
    /// aussichtslose Aufrufe fuer alte Offline-Eintraege; der Server bleibt die
    /// verbindliche Instanz.
    public func isDailyKeyWithinClientWindow(_ dailyKey: String, now: Date = Date()) -> Bool {
        Self.isDailyKeyWithinClientWindow(dailyKey, now: now, calendar: calendar)
    }

    public static func isDailyKeyWithinClientWindow(
        _ dailyKey: String, now: Date = Date(), calendar: Calendar = .current
    ) -> Bool {
        let scalars = Array(dailyKey.unicodeScalars)
        // Form `JJJJ-MM-TT` mit ASCII-Ziffern, wie `\\d{4}-\\d{2}-\\d{2}` in JS.
        let dashPositions: Set<Int> = [4, 7]
        guard scalars.count == 10, scalars.enumerated().allSatisfy({ index, scalar in
            dashPositions.contains(index) ? scalar == "-" : (scalar.value >= 48 && scalar.value <= 57)
        }) else { return false }

        guard let parsed = JSDate.parse("\(dailyKey)T00:00:00Z"),
            // Kalender-Rollover ("02-30" wird zum Maerz) ist kein gueltiger Tag.
            let canonical = JSDate.isoString(ms: parsed), canonical.hasPrefix(dailyKey)
        else { return false }

        guard let today = JSDate.parse("\(Self.dailyKey(for: now, calendar: calendar))T00:00:00Z") else { return false }
        return abs(today - parsed) <= SaveConfig.dailyKeyToleranceMs
    }

    /// Seed des Tageslaufs: Tag und Welt bestimmen die Abfolge, nicht das Geraet.
    public static func dailySeed(worldId: String, key: String) -> String {
        "daily-\(key)-\(worldId)"
    }

    /// FNV-1a ueber die UTF-16-Einheiten, wie `charCodeAt` sie liefert.
    static func hashSeed(_ seed: String) -> UInt32 {
        var hash: UInt32 = 2_166_136_261
        for unit in seed.utf16 {
            hash ^= UInt32(unit)
            hash = hash &* 16_777_619
        }
        return hash
    }

    private func botRound(_ player: RunStats, seed: String, difficulty: BotDifficulty) -> ChallengeRound {
        let hash = Int(Self.hashSeed("\(seed)-\(difficulty.rawValue)"))
        let noise = Double(hash % ChallengeConfig.botNoiseModulo - ChallengeConfig.botNoiseOffset)
            / ChallengeConfig.botNoiseScale
        let factor = ChallengeConfig.botDifficultyRatio(difficulty) + noise
        func scaled(_ value: Int) -> Int { Swift.max(0, JS.roundToInt(Double(value) * factor)) }
        return ChallengeRound(
            score: scaled(player.score),
            bestCombo: scaled(player.bestCombo),
            totalCollected: scaled(player.totalCollected))
    }

    // MARK: - Start

    /// Startet ein neues Duell in der angegebenen Welt.
    @discardableResult
    public func start(
        _ worldId: String, suggestedDrafts: [TalentRanks]? = nil,
        playerCount: Int = ChallengeConfig.defaultPlayerCount
    ) -> ChallengeState {
        lock.lock()
        defer { lock.unlock() }
        let count = normalizePlayerCount(playerCount)
        var next = ChallengeState(seed: makeSeed(), worldId: worldId)
        next.kind = .duel
        next.playerCount = count
        next.duelTalentDrafts = copyDuelTalentDrafts(suggestedDrafts, playerCount: count)
        state = next
        return next
    }

    @discardableResult
    public func startDaily(_ worldId: String) -> ChallengeState {
        lock.lock()
        defer { lock.unlock() }
        let key = dailyKeyForToday()
        var next = ChallengeState(seed: Self.dailySeed(worldId: worldId, key: key), worldId: worldId)
        next.kind = .daily
        next.dailyKey = key
        next.dailyCompleted = save.load().lastDailyKey == key
        state = next
        return next
    }

    /// Belohnt den Tageslauf genau einmal pro Tagesschluessel.
    @discardableResult
    public func completeDaily(_ stats: RunStats, eventId: String? = nil) -> DailyReward? {
        lock.lock()
        defer { lock.unlock() }
        guard var current = state, current.kind == .daily, let key = current.dailyKey, !key.isEmpty
        else { return nil }
        if save.load().lastDailyKey == key {
            current.dailyCompleted = true
            state = current
            return nil
        }

        let reward = Self.dailyReward(score: stats.score)
        let progression = bonuses.applyDailyBonus(coins: reward.coins, xp: reward.xp)
        save.update { data in
            Self.recordDailyCompletion(
                &data, key: key, score: stats.score, eventId: eventId, coinsGained: progression.coinsGained)
        }
        current.dailyCompleted = true
        current.dailyRewardCoins = progression.coinsGained
        current.dailyRewardXp = reward.xp
        current.dailyPerformanceTier = reward.performanceTier
        state = current
        return reward
    }

    /// Belohnung eines Tageslaufs: Grundbonus plus je erreichter Leistungsstufe.
    public static func dailyReward(score: Int) -> DailyReward {
        let performanceTier = Swift.min(
            Balance.shared.dailyScoreBonusMaxTiers,
            Swift.max(0, score) / Balance.shared.dailyScoreBonusStep)
        return DailyReward(
            coins: Balance.shared.dailyCompletionBonusCoins + performanceTier * Balance.shared.dailyScoreBonusCoins,
            xp: Balance.shared.dailyCompletionBonusXp + performanceTier * Balance.shared.dailyScoreBonusXp,
            performanceTier: performanceTier)
    }

    /// Die Merker eines abgeschlossenen Tageslaufs im Spielstand.
    private static func recordDailyCompletion(
        _ data: inout SaveData, key: String, score: Int, eventId: String?, coinsGained: Int
    ) {
        data.lastDailyKey = key
        data.dailyBestScore = Swift.max(data.dailyBestScore, score)
        data.totalDailyRuns += 1
        // Ohne angemeldetes Profil gibt es kein Cloud-Ereignis, an das der
        // serverseitige Bonus sicher gebunden werden kann. Der lokale
        // Spielstand enthaelt die Belohnung bereits; eine Cloud-Nachholung
        // wird erst fuer eingeloggte Runs mit Event-ID vorgemerkt.
        data.pendingDailyKey = eventId == nil ? nil : key
        data.pendingDailyEventId = eventId
        data.pendingDailyCoins = eventId == nil ? 0 : coinsGained
        data.pendingDailyScore = eventId == nil ? 0 : score
    }

    /// Was ein verbuchter Tageslauf ergeben hat.
    public struct DailyCompletion: Sendable, Equatable {
        public let reward: DailyReward
        /// Gutgeschriebene Coins samt Level-Coins - TS `dailyRewardCoins`.
        public let coinsGained: Int
        public let levelsGained: Int
    }

    /// `completeDaily` als reine Rechnung auf einem Spielstand, der schon den
    /// Run enthaelt. So kann die App Run und Tagesbonus in EINEM Schreibvorgang
    /// sichern (CLAUDE.md: einmal pro Run), statt wie TS dreimal.
    ///
    /// `nil`, wenn der Tagesschluessel schon verbucht ist - dieselbe Sperre wie
    /// `completeDaily`, nur gegen den uebergebenen Stand statt den gespeicherten.
    public static func applyDailyCompletion(
        score: Int, key: String, eventId: String? = nil, to data: inout SaveData
    ) -> DailyCompletion? {
        guard !key.isEmpty, data.lastDailyKey != key else { return nil }
        let reward = dailyReward(score: score)
        let granted = ProgressionSystem.applyDailyBonus(
            coins: Double(reward.coins), xp: Double(reward.xp), to: &data)
        recordDailyCompletion(&data, key: key, score: score, eventId: eventId, coinsGained: granted.coinsGained)
        return DailyCompletion(reward: reward, coinsGained: granted.coinsGained, levelsGained: granted.levelsGained)
    }

    @discardableResult
    public func startBot(
        _ worldId: String, difficulty: BotDifficulty = ChallengeConfig.botDefaultDifficulty,
        suggestedDrafts: [TalentRanks]? = nil, botMatchId: String? = nil
    ) -> ChallengeState {
        lock.lock()
        defer { lock.unlock() }
        var next = ChallengeState(seed: makeSeed(), worldId: worldId)
        next.kind = .bot
        next.botDifficulty = difficulty
        next.botMatchId = botMatchId
        next.playerCount = ChallengeConfig.defaultPlayerCount
        next.duelTalentDrafts = copyDuelTalentDrafts(suggestedDrafts, playerCount: ChallengeConfig.defaultPlayerCount)
        state = next
        return next
    }

    /// Startet ein Netzwerk-Duell mit bereits bekanntem Seed und Raum-Code.
    ///
    /// Anders als `start()`/`startBot()` erzeugt diese Funktion keinen eigenen
    /// Seed - der kommt vom Raum, damit beide Geraete garantiert dieselbe
    /// Relikt-Abfolge sehen.
    @discardableResult
    public func startOnline(
        _ worldId: String, seed: String, roomCode: String, localPlayerIndex: Int,
        participantToken: String = "", suggestedDrafts: [TalentRanks]? = nil,
        playerCount: Int = ChallengeConfig.defaultPlayerCount
    ) -> ChallengeState {
        lock.lock()
        defer { lock.unlock() }
        let playerIndex = normalizeOnlinePlayerIndex(localPlayerIndex)
        let count = normalizePlayerCount(playerCount)
        var playerNames = [String?](repeating: nil, count: ChallengeConfig.maxPlayerCount)
        playerNames[playerIndex] = cleanOnlinePlayerName(save.load().playerName)

        var next = ChallengeState(seed: seed, worldId: worldId)
        next.kind = .duelOnline
        next.online = OnlineDuelInfo(
            roomCode: roomCode, participantToken: participantToken, localPlayerIndex: playerIndex,
            playerNames: playerNames, clockOffsetMs: 0, startAtServerMs: nil)
        next.duelMatchNumber = 1
        next.playerCount = count
        next.duelTalentDrafts = copyDuelTalentDrafts(suggestedDrafts, playerCount: count)
        next.onlineRounds = [ChallengeRound?](repeating: nil, count: count)
        state = next
        return next
    }

    // MARK: - Talent-Builds

    /// Liefert den temporaeren Build eines Spielers als defensive Kopie.
    public func duelTalentDraft(for index: Int) -> TalentRanks {
        lock.lock()
        defer { lock.unlock() }
        let draft = state?.duelTalentDrafts.flatMap { $0.indices.contains(index) ? $0[index] : nil }
        return TalentAllocationSystem.normalizeTalentRanks(
            draft ?? TalentRanks(), budget: ChallengeConfig.duelTalentPointBudget)
    }

    /// Speichert einen temporaeren Build, ohne den persistenten Spielstand anzufassen.
    @discardableResult
    public func setDuelTalentDraft(_ index: Int, _ ranks: TalentRanks) -> TalentRanks {
        lock.lock()
        defer { lock.unlock() }
        let normalized = TalentAllocationSystem.normalizeTalentRanks(
            ranks, budget: ChallengeConfig.duelTalentPointBudget)
        guard var current = state else { return normalized }
        var drafts = copyDuelTalentDrafts(
            current.duelTalentDrafts,
            playerCount: current.playerCount ?? ChallengeConfig.defaultPlayerCount)
        guard drafts.indices.contains(index) else { return normalized }
        drafts[index] = normalized
        current.duelTalentDrafts = drafts
        state = current
        return drafts[index]
    }

    /// Aendert einen Rang im aktuellen temporaeren Build.
    @discardableResult
    public func changeDuelTalentRank(
        _ index: Int, talentId: TalentId, delta: Int, budget: Int
    ) -> TalentRanks? {
        lock.lock()
        defer { lock.unlock() }
        guard let next = TalentAllocationSystem.changeTalentRank(
            duelTalentDraft(for: index), talentId: talentId, delta: delta, budget: budget)
        else { return nil }
        return setDuelTalentDraft(index, next)
    }

    // MARK: - Online-Zustand

    /// Aktualisiert den Online-Zustand nach einem serverseitig gestarteten Rematch.
    @discardableResult
    public func resetOnlineMatch(
        seed: String, matchNumber: Int, suggestedDrafts: [TalentRanks]? = nil
    ) -> ChallengeState? {
        lock.lock()
        defer { lock.unlock() }
        guard var current = state, current.kind == .duelOnline else { return nil }
        let count = current.playerCount ?? ChallengeConfig.defaultPlayerCount
        current.seed = seed
        current.rounds = []
        current.onlineRounds = (0..<count).map { index in
            current.onlineRounds.flatMap { $0.indices.contains(index) ? $0[index] : nil }
        }
        current.duelMatchNumber = matchNumber
        current.duelTalentDrafts = copyDuelTalentDrafts(
            suggestedDrafts ?? current.duelTalentDrafts, playerCount: count)
        current.online?.startAtServerMs = nil
        state = current
        return current
    }

    /// Aktualisiert Uhr-Offset und Startzeit eines laufenden Netzwerk-Duells.
    public func updateOnlineSync(clockOffsetMs: Double, startAtServerMs: Double?) {
        lock.lock()
        defer { lock.unlock() }
        guard state?.online != nil else { return }
        state?.online?.clockOffsetMs = clockOffsetMs
        state?.online?.startAtServerMs = startAtServerMs
    }

    /// Aktualisiert die tatsaechliche Anzahl beigetretener Online-Spieler.
    public func updateOnlinePlayerCount(_ count: Int) {
        lock.lock()
        defer { lock.unlock() }
        guard var current = state, current.online != nil else { return }
        let normalized = normalizePlayerCount(count)
        current.playerCount = normalized
        current.duelTalentDrafts = copyDuelTalentDrafts(current.duelTalentDrafts, playerCount: normalized)
        current.onlineRounds = (0..<normalized).map { index in
            current.onlineRounds.flatMap { $0.indices.contains(index) ? $0[index] : nil }
        }
        state = current
    }

    /// Uebernimmt die Namen, die der Realtime-Kanal per Presence bekannt macht.
    public func updateOnlinePlayerNames(_ names: [String?], replaceExisting: Bool = false) {
        lock.lock()
        defer { lock.unlock() }
        guard var current = state, var online = current.online else { return }

        var playerNames = (0..<ChallengeConfig.maxPlayerCount).map { index -> String? in
            replaceExisting ? nil : (online.playerNames.indices.contains(index) ? online.playerNames[index] : nil)
        }
        for index in 0..<ChallengeConfig.maxPlayerCount {
            let raw = names.indices.contains(index) ? names[index] : nil
            if let name = cleanOnlinePlayerName(raw) { playerNames[index] = name }
        }
        online.playerNames = playerNames
        current.online = online
        state = current
    }

    // MARK: - Ablauf

    /// Haengt die Server-Kennung nachtraeglich an ein Bot-Duell.
    ///
    /// Das Web wartet vor dem Duell auf `start_bot_match`; die App fragt
    /// parallel zur Talentvergabe. Damit eine spaete Antwort nie an einem
    /// anderen Duell landet, muss der Seed noch derselbe sein, und gewertet
    /// sein darf noch nichts - die Praemie ist sonst schon ohne ID vergeben.
    /// `nil` loest eine alte Kennung (Rematch: ein neues Duell braucht ein
    /// neues Match, die alte ID ist verbraucht oder gehoert zur Niederlage).
    @discardableResult
    public func setBotMatchId(_ matchId: String?, forSeed seed: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard var current = state, current.kind == .bot, current.seed == seed,
            current.rounds.isEmpty, current.botVictoryReward == nil
        else { return false }
        current.botMatchId = matchId.flatMap { $0.isEmpty ? nil : $0 }
        state = current
        return true
    }

    /// Neues lokales Duell mit frischem Seed; Online-Rematches laufen ueber den Raum-RPC.
    @discardableResult
    public func rematch() -> ChallengeState {
        lock.lock()
        defer { lock.unlock() }
        guard let current = state else { return start("") }
        switch current.kind {
        case .daily:
            return startDaily(current.worldId)
        case .bot:
            return startBot(
                current.worldId, difficulty: current.botDifficulty ?? ChallengeConfig.botDefaultDifficulty,
                suggestedDrafts: current.duelTalentDrafts, botMatchId: current.botMatchId)
        case .duelOnline:
            return current
        default:
            return start(
                current.worldId, suggestedDrafts: current.duelTalentDrafts,
                playerCount: current.playerCount ?? ChallengeConfig.defaultPlayerCount)
        }
    }

    public func getState() -> ChallengeState? {
        lock.withLock { state }
    }

    /// Beendet das Duell und gibt den Speicher frei.
    public func clear() {
        lock.withLock { state = nil }
    }

    /// Index des Spielers, der als naechstes dran ist (0-basiert).
    ///
    /// Bei `duel-online` spielen beide Geraete gleichzeitig - "als naechstes
    /// dran" ist dort bedeutungslos. Stattdessen kommt der `localPlayerIndex`
    /// des eigenen Geraets, damit die Spielszene ohne Sonderfall denselben
    /// Aufruf nutzen kann.
    public func currentPlayerIndex() -> Int {
        lock.lock()
        defer { lock.unlock() }
        guard let current = state else { return 0 }
        if current.kind == .duelOnline { return current.online?.localPlayerIndex ?? 0 }
        return current.kind == .bot ? 0 : current.rounds.count
    }

    /// Traegt das Ergebnis des gerade beendeten Durchgangs ein.
    ///
    /// Bei `duel-online` **nicht** verwenden - dort kommen die Ergebnisse
    /// unabhaengig voneinander und muessen an einer festen Position landen,
    /// nicht per Ankunftsreihenfolge. Siehe `submitOnlineRound()`.
    public func submitRound(_ stats: RunStats) {
        lock.lock()
        defer { lock.unlock() }
        guard var current = state, current.kind != .duelOnline, !isComplete() else { return }

        current.rounds.append(
            ChallengeRound(score: stats.score, bestCombo: stats.bestCombo, totalCollected: stats.totalCollected))
        if current.kind == .bot {
            current.rounds.append(
                botRound(stats, seed: current.seed, difficulty: current.botDifficulty ?? .normal))
        }
        state = current
    }

    /// Gutschrift des Bot-Siegbonus, exakt einmal pro abgeschlossenem Duell.
    public func awardBotVictory() -> BotVictoryReward? {
        lock.lock()
        defer { lock.unlock() }
        guard var current = state, current.kind == .bot else { return nil }
        if let reward = current.botVictoryReward { return reward }
        if winnerIndex() != 0 { return nil }

        let progression = bonuses.applyBotVictoryBonus(
            coins: Balance.shared.botVictoryBonusCoins, xp: Balance.shared.botVictoryBonusXp)
        // Ein nicht angemeldeter Spieler behaelt seine lokale Gutschrift
        // dauerhaft - es gibt keinen Serverstand, der sie ueberschreiben
        // koennte. Nur der angemeldete Spieler ohne Match-ID verliert sie beim
        // naechsten Abgleich.
        let matchId = current.botMatchId.flatMap { $0.isEmpty ? nil : $0 }
        let localOnly = isSignedIn() && matchId == nil
        let reward = BotVictoryReward(
            coins: progression.coinsGained, xp: progression.xpGained,
            matchId: matchId, localOnly: localOnly ? true : nil)
        current.botVictoryReward = reward
        state = current
        return reward
    }

    /// Traegt ein Netzwerk-Duell-Ergebnis an einer festen Spielerposition ein.
    ///
    /// Anders als `submitRound()` treffen beim Netzwerk-Duell die Ergebnisse
    /// unabhaengig voneinander ein - das eigene sofort, das des Gegners sobald
    /// sein Broadcast ankommt, moeglicherweise zuerst. Ohne feste
    /// Positionszuordnung wuerde `winnerIndex()` je nach Netzwerktiming den
    /// falschen Spieler als "Spieler 1"/"Spieler 2" ausweisen.
    public func submitOnlineRound(_ index: Int, _ round: ChallengeRound) {
        lock.lock()
        defer { lock.unlock() }
        guard var current = state, current.kind == .duelOnline else { return }

        let playerCount = current.playerCount ?? ChallengeConfig.defaultPlayerCount
        guard index >= 0, index < playerCount else { return }
        var onlineRounds: [ChallengeRound?] = (0..<playerCount).map { playerIndex in
            current.onlineRounds.flatMap { $0.indices.contains(playerIndex) ? $0[playerIndex] : nil }
        }
        onlineRounds[index] = round
        current.onlineRounds = onlineRounds

        // `rounds` erst befuellen, wenn alle Positionen feststehen - vorher
        // wuerden winnerIndex()/scoreToBeat() mit nur einem Ergebnis rechnen,
        // das je nach Netzwerktiming das des Gastgebers oder des Gasts sein koennte.
        if onlineRounds.allSatisfy({ $0 != nil }) {
            current.rounds = onlineRounds.compactMap { $0 }
        }
        state = current
    }

    public func isComplete() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let current = state else { return false }
        let expected = current.playerCount ?? ChallengeConfig.defaultPlayerCount
        if current.kind == .duelOnline { return current.rounds.count == expected }
        return current.rounds.count >= (current.kind == .duel ? expected : 1)
    }

    public func kind() -> ChallengeKind {
        lock.withLock { state?.kind ?? .duel }
    }

    public func playerLabel(_ index: Int) -> String {
        lock.lock()
        defer { lock.unlock() }
        if state?.kind == .duelOnline,
            let names = state?.online?.playerNames, names.indices.contains(index),
            let name = names[index], !name.isEmpty
        {
            return name
        }
        if state?.kind == .bot && index == 1 { return "Bot" }
        if state?.kind == .daily { return "Tageslauf" }
        return "Spieler \(index + 1)"
    }

    /// Punktzahl, die der aktuelle Spieler schlagen muss - `nil`, wenn er der
    /// erste ist. Das HUD zeigt sie waehrend des zweiten Durchgangs an.
    public func scoreToBeat() -> Int? {
        lock.lock()
        defer { lock.unlock() }
        guard let current = state, !current.rounds.isEmpty else { return nil }
        return current.rounds.map(\.score).max()
    }

    /// Index des Siegers, oder `nil` bei Gleichstand oder unfertigem Duell.
    public func winnerIndex() -> Int? {
        lock.lock()
        defer { lock.unlock() }
        guard let current = state, isComplete() else { return nil }

        var bestIndex = 0
        var tied = false
        for (index, round) in current.rounds.enumerated() {
            let best = current.rounds[bestIndex]
            if round.score > best.score {
                bestIndex = index
                tied = false
            } else if index != bestIndex && round.score == best.score {
                tied = true
            }
        }
        return tied ? nil : bestIndex
    }
}
