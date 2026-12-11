import Foundation

/// Antwort von `get_profile_progress` / `initialize_profile_progress` -
/// TS `RemoteProfileProgress`.
///
/// `data` bleibt bewusst roh: Geprueft und migriert wird erst beim
/// Uebernehmen (`SaveSystem.adoptRemote`). Eine zweite Migration hier wuerde
/// bereits umgerechnete XP erneut umrechnen und dabei Level senken - der
/// Fehler, den `CloudSystem.ts` an genau dieser Stelle beschreibt.
public struct RemoteProfileProgress: Sendable, Equatable {
    public let data: RawJSON
    public let totalXp: Double
    public let updatedAt: String

    public init(data: RawJSON, totalXp: Double, updatedAt: String) {
        self.data = data
        self.totalXp = totalXp
        self.updatedAt = updatedAt
    }
}

/// Vergleich und Uebernahme des Server-Profils - Port der reinen Teile von
/// `CloudSystem.ts` (`normalizeProfileProgress`, `isRemoteReset`,
/// `isRemoteAhead`, `isLocalAhead`) und `SyncGateSystem.ts`.
public enum ProfileSync {
    /// TS `normalizeProfileProgress`: erste Zeile einer Liste, `data` muss ein
    /// Objekt sein, Zahlen ueber `Number()` und nie negativ.
    public static func normalize(_ raw: RawJSON?) -> RemoteProfileProgress? {
        let row: RawJSON?
        if case .array(let rows)? = raw { row = rows.first } else { row = raw }
        guard case .object(let fields)? = row, case .object? = fields["data"], let data = fields["data"]
        else { return nil }
        let number = RawJSON.toNumber(fields["total_xp"])
        return RemoteProfileProgress(
            data: data,
            totalXp: number.isFinite ? Swift.max(0, number) : 0,
            updatedAt: fields["updated_at"]?.stringValue ?? ""
        )
    }

    // MARK: Vergleich

    /// Beide Seiten auf die aktuelle Fassung bringen, bevor verglichen wird.
    /// Einseitig angeglichen stuende ein migrierter lokaler Stand gegen einen
    /// unmigrierten Cloud-Stand - nach der XP-Umstellung ergab das eine
    /// endlose Uebernahme-Schleife (`normalizedPair` in TS).
    private static func normalizedPair(_ local: SaveData, _ remote: RawJSON) -> (local: SaveData, remote: SaveData) {
        let localRaw = (try? JSONDecoder().decode(RawJSON.self, from: JSONEncoder().encode(local))) ?? .null
        return (SaveSystem.normalizeForComparison(localRaw), SaveSystem.normalizeForComparison(remote))
    }

    /// Ausgeben ist kein Rueckschritt: Kontostand plus Ausgegebenes waechst
    /// monoton. Der blosse Kontostand liesse einen Ladenkauf wie einen
    /// Rueckschritt aussehen.
    private static func totalCoinsEver(_ save: SaveData) -> Int {
        save.coins + save.coinsSpent
    }

    private static func totalTalentRanks(_ save: SaveData) -> Double {
        save.talents.raw.values.reduce(0, +)
    }

    private static func totalXp(_ save: SaveData) -> Int {
        Balance.shared.totalXpForLevel(save.level) + save.xp
    }

    /// Hat der Server einen sichtbaren Fortschritt, den das Geraet nicht hat?
    public static func isRemoteAhead(local: SaveData, remote: RawJSON) -> Bool {
        let pair = normalizedPair(local, remote)
        let lokal = pair.local
        let fern = pair.remote
        return fern.level > lokal.level
            || fern.bestScore > lokal.bestScore
            || fern.totalRuns > lokal.totalRuns
            || fern.totalScore > lokal.totalScore
            || totalCoinsEver(fern) > totalCoinsEver(lokal)
            || totalXp(fern) > totalXp(lokal)
            || totalTalentRanks(fern) > totalTalentRanks(lokal)
            || fern.unlockedAchievements.count > lokal.unlockedAchievements.count
    }

    /// Das Gegenstueck. In Phase 4a nur zur Auskunft - hochgeladen wird erst
    /// in Phase 4b.
    public static func isLocalAhead(local: SaveData, remote: RawJSON) -> Bool {
        let pair = normalizedPair(local, remote)
        let lokal = pair.local
        let fern = pair.remote
        return lokal.level > fern.level
            || lokal.bestScore > fern.bestScore
            || lokal.totalRuns > fern.totalRuns
            || lokal.totalScore > fern.totalScore
            || totalCoinsEver(lokal) > totalCoinsEver(fern)
            || totalXp(lokal) > totalXp(fern)
            || totalTalentRanks(lokal) > totalTalentRanks(fern)
            || lokal.unlockedAchievements.count > fern.unlockedAchievements.count
    }

    /// Wurde das Profil serverseitig zurueckgesetzt? Ein Reset ist nie
    /// "weiter" und muss trotzdem uebernommen werden - sonst laedt der
    /// naechste Lauf die alten Werte wieder hoch.
    ///
    /// Nur Felder, die der Login-Bonus nicht anfasst; dazu alle drei
    /// Besitzkategorien, weil eine Aura schon auf Stufe 1 kaufbar ist.
    public static func isRemoteReset(local: SaveData, remote: RawJSON) -> Bool {
        let pair = normalizedPair(local, remote)
        let lokal = pair.local
        let fern = pair.remote
        let remoteEmpty = fern.level == 1 && fern.xp == 0 && fern.totalRuns == 0
            && fern.totalScore == 0 && fern.bestScore == 0 && fern.unlockedAchievements.isEmpty
        let localHasMore = lokal.totalRuns > 0 || lokal.level > 1 || lokal.bestScore > 0
            || !lokal.unlockedAchievements.isEmpty
            || lokal.ownedShipShapes.count > fern.ownedShipShapes.count
            || lokal.ownedShipColors.count > fern.ownedShipColors.count
            || lokal.ownedShipAuras.count > fern.ownedShipAuras.count
        return remoteEmpty && localHasMore
    }

    /// Was der Abgleich beim Start mit einem Server-Stand tun soll
    /// (`MenuScene.checkCloudSave`).
    public enum StartDecision: Sendable, Equatable {
        case keepLocal
        case adopt(resetDetected: Bool)
    }

    public static func startDecision(local: SaveData, remote: RawJSON) -> StartDecision {
        let reset = isRemoteReset(local: local, remote: remote)
        if reset || isRemoteAhead(local: local, remote: remote) { return .adopt(resetDetected: reset) }
        return .keepLocal
    }

    // MARK: Sichtbare Aenderung (`hasVisibleChange`)

    public struct VisibleProgress: Sendable, Equatable {
        public let level: Int
        public let coins: Int
        public let bestScore: Int
        public let totalRuns: Int

        public init(level: Int, coins: Int, bestScore: Int, totalRuns: Int) {
            self.level = level
            self.coins = coins
            self.bestScore = bestScore
            self.totalRuns = totalRuns
        }

        public init(_ save: SaveData) {
            self.init(level: save.level, coins: save.coins, bestScore: save.bestScore, totalRuns: save.totalRuns)
        }
    }

    public static func hasVisibleChange(before: VisibleProgress, after: VisibleProgress, resetDetected: Bool) -> Bool {
        resetDetected || before != after
    }
}

/// Ob ein Abgleich jetzt laufen darf - Port von `decideSyncGate`.
///
/// Reihenfolge wie im Web: Ein laufender Abgleich zuerst; dann die beiden
/// Zweige, die nur den Status setzen und kein Netz kosten (sie duerfen nicht
/// gedrosselt werden, sonst bliebe ein veralteter Status stehen); erst dann
/// die Drossel.
public enum SyncGate {
    public struct Input: Sendable, Equatable {
        public var busy: Bool
        public var cloudAvailable: Bool
        public var testProfile: Bool
        public var online: Bool
        public var force: Bool
        public var lastStartedAt: Double
        public var now: Double

        public init(busy: Bool, cloudAvailable: Bool, testProfile: Bool, online: Bool, force: Bool,
                    lastStartedAt: Double, now: Double)
        {
            self.busy = busy
            self.cloudAvailable = cloudAvailable
            self.testProfile = testProfile
            self.online = online
            self.force = force
            self.lastStartedAt = lastStartedAt
            self.now = now
        }
    }

    public enum Reason: String, Sendable {
        case busy
        case localOnly = "local-only"
        case offline
        case throttled
    }

    public enum Decision: Sendable, Equatable {
        case run
        case skip(Reason)
    }

    public static func decide(_ input: Input) -> Decision {
        if input.busy { return .skip(.busy) }
        if !input.cloudAvailable || input.testProfile { return .skip(.localOnly) }
        if !input.online { return .skip(.offline) }
        let since = input.now - input.lastStartedAt
        if !input.force && input.lastStartedAt > 0 && since < AccountConfig.syncMinIntervalMs {
            return .skip(.throttled)
        }
        return .run
    }
}
