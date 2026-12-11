import Foundation

/// Die lokalen Warteschlangen zwischen Rundenende und bestaetigter
/// Serverbuchung - Port der Ablagen aus `ProgressSyncSystem.ts` und
/// `CloudSystem.ts` (Kosmetik, Bestwert).
///
/// Alles liegt **je Konto** getrennt: Ein Lauf darf nie still einem anderen
/// Login gehoeren. Wer nicht angemeldet ist, reiht nichts ein - wie im Web,
/// wo `enqueueRun` ohne Konto `null` liefert.
///
/// Anders als im Web steht jede Warteschlange unter einem einzigen
/// Schluessel. Das Web legt jeden Lauf einzeln ab, weil zwei Browser-Tabs
/// sonst einander Eintraege ueberschreiben koennten; die App hat nur einen
/// Prozess, und das Schloss hier ordnet alle Zugriffe.
public final class ProgressOutbox: @unchecked Sendable {
    /// Die Outbox der App, im selben Speicher wie der Spielstand.
    public static let shared = ProgressOutbox(storage: UserDefaultsSaveStorage(), saveSystem: .shared)

    private enum Key {
        static let events = "isihunt.progress-events.v2."
        static let rejected = "isihunt.progress-events.rejected.v1."
        static let invalid = "isihunt.progress-events.invalid.v1."
        static let botVictories = "isihunt.bot-victories.v1."
        static let rejectedBotVictories = "isihunt.bot-victories.rejected.v1."
        static let botVictoryAttempts = "isihunt.bot-victories.attempts.v1."
        static let cosmetics = "isihunt.pending-cosmetic-sync.v2."
        static let bestScore = "isihunt.pending-leaderboard-score.v2."
    }

    private let storage: SaveStorage
    private let saveSystem: SaveSystem
    private let lock = NSRecursiveLock()
    private var account: String?
    private var lastQueuedAt: Double = 0
    /// Laeufe, die nicht in den Speicher kamen (TS `volatileEvents`). Sie
    /// gehen trotzdem hoch, solange die App laeuft, und werden beim naechsten
    /// Zugriff erneut abgelegt.
    private var volatile: [String: [String: StoredProgressEvent]] = [:]

    /// TS `createUuid()`.
    public var makeUuid: @Sendable () -> String = { UUID().uuidString.lowercased() }
    /// TS `Date.now()`.
    public var nowMs: @Sendable () -> Double = { Date().timeIntervalSince1970 * 1_000 }
    /// Nach jeder Aenderung - die Statusanzeige zaehlt dann neu.
    public var onChange: (@Sendable () -> Void)?
    /// TS `console.warn`.
    public var onWarning: (@Sendable (String) -> Void)?

    public init(storage: SaveStorage, saveSystem: SaveSystem) {
        self.storage = storage
        self.saveSystem = saveSystem
    }

    /// Das angemeldete Konto - TS `AuthSystem.currentUserId()`. Die App setzt
    /// es bei Anmeldung und Abmeldung.
    public var activeAccountId: String? {
        get { lock.withLock { account } }
        set {
            lock.withLock { account = newValue.flatMap { $0.isEmpty ? nil : $0 } }
            onChange?()
        }
    }

    /// Ohne Konto oder im lokalen Teststand gibt es nichts hochzuladen.
    private func uploadAccount() -> String? {
        lock.withLock {
            guard let account, !saveSystem.isTestProfileActive() else { return nil }
            return account
        }
    }

    // MARK: Speicher

    private func read<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        guard let raw = try? storage.read(key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: Data(raw.utf8))
    }

    @discardableResult
    private func write<T: Encodable>(_ value: T, _ key: String) -> Bool {
        do {
            let data = try JSONEncoder().encode(value)
            try storage.write(String(decoding: data, as: UTF8.self), for: key)
            return true
        } catch {
            onWarning?("[ProgressOutbox] nicht speicherbar: \(key)")
            return false
        }
    }

    private func remove(_ key: String) {
        try? storage.remove(key)
    }

    private func changed() { onChange?() }

    private func nextQueuedAt() -> Double {
        lastQueuedAt = Swift.max(nowMs(), lastQueuedAt + 1)
        return lastQueuedAt
    }

    // MARK: Laufereignisse

    /// TS `enqueueRun`: legt einen Lauf ab, bevor irgendein Netzversuch
    /// startet. Gibt die Ereignis-ID zurueck, oder `nil` ohne Konto.
    @discardableResult
    public func enqueueRun(stats: RunStats, progression: ProgressionResult, dailyKey: String? = nil) -> String? {
        lock.lock()
        defer { lock.unlock() }
        guard let account = uploadAccount() else { return nil }
        let eventId = makeUuid()
        let createdAt = JSDate.isoString(ms: nowMs()) ?? ""
        let event = SyncPayloads.event(
            stats: stats, progression: progression, dailyKey: dailyKey, eventId: eventId, createdAt: createdAt)
        let stored = StoredProgressEvent(event: event, queuedAt: nextQueuedAt())
        if !storeEvents(account, entries: storedEvents(account) + [stored]) {
            volatile[account, default: [:]][eventId] = stored
        }
        changed()
        return eventId
    }

    private func storedEvents(_ account: String) -> [StoredProgressEvent] {
        guard let raw = try? storage.read(Key.events + account) else { return [] }
        guard case .array(let items)? = try? RawJSON.parse(raw) else {
            // Kein Array mehr - wie TS: der Eintrag ist nicht zu retten.
            remove(Key.events + account)
            return []
        }
        var valid: [StoredProgressEvent] = []
        var invalid: [RawJSON] = []
        for item in items {
            if let data = try? JSONEncoder().encode(item),
                let entry = try? JSONDecoder().decode(StoredProgressEvent.self, from: data),
                entry.queuedAt.isFinite, ProgressEventCheck.isValid(entry.event)
            {
                valid.append(entry)
            } else {
                invalid.append(item)
            }
        }
        if !invalid.isEmpty {
            // Beschaedigte Eintraege blockieren die Schlange nicht, verschwinden
            // aber auch nicht spurlos.
            write(invalid, Key.invalid + account)
            storeEvents(account, entries: valid)
        }
        return valid
    }

    @discardableResult
    private func storeEvents(_ account: String, entries: [StoredProgressEvent]) -> Bool {
        if entries.isEmpty {
            remove(Key.events + account)
            return true
        }
        let tooLarge = entries.filter {
            ((try? JSONEncoder().encode($0))?.count ?? 0) > SyncConfig.maxStoredEventBytes
        }
        if !tooLarge.isEmpty { onWarning?("[ProgressOutbox] Outbox-Ereignis zu gross.") }
        let fitting = entries.filter { entry in !tooLarge.contains { $0.event.eventId == entry.event.eventId } }
        return write(fitting, Key.events + account) && tooLarge.isEmpty
    }

    /// TS `readOutbox`: alle wartenden Laeufe in Einreihungsreihenfolge, ohne
    /// Doppelte. Fluechtige Eintraege werden dabei erneut abgelegt.
    public func pendingEvents(account: String) -> [ProgressEvent] {
        lock.lock()
        defer { lock.unlock() }
        var stored = storedEvents(account)
        if let pending = volatile[account], !pending.isEmpty {
            let known = Set(stored.map(\.event.eventId))
            let merged = stored + pending.values.filter { !known.contains($0.event.eventId) }
            if storeEvents(account, entries: merged) {
                volatile[account] = nil
                stored = merged
            } else {
                stored = merged
            }
        }
        var seen = Set<String>()
        return stored
            .sorted {
                if $0.queuedAt != $1.queuedAt { return $0.queuedAt < $1.queuedAt }
                if $0.event.createdAt != $1.event.createdAt { return $0.event.createdAt < $1.event.createdAt }
                return $0.event.eventId < $1.event.eventId
            }
            .map(\.event)
            .filter { seen.insert($0.eventId).inserted }
    }

    /// TS `dropSettledEvents`: entfernt Erledigtes aus dem **aktuellen** Stand,
    /// nicht aus einem alten Schnappschuss - waehrend eines Uploads darf ein
    /// neuer Lauf dazugekommen sein.
    @discardableResult
    public func removeSettled(account: String, eventIds: Set<String>) -> [ProgressEvent] {
        lock.lock()
        defer { lock.unlock() }
        guard !eventIds.isEmpty else { return pendingEvents(account: account) }
        for id in eventIds { volatile[account]?[id] = nil }
        storeEvents(account, entries: storedEvents(account).filter { !eventIds.contains($0.event.eventId) })
        changed()
        return pendingEvents(account: account)
    }

    /// TS `quarantineRejectedEvents`: beiseitelegen statt stumm loeschen - fuer
    /// den Server wertlos, fuer die Fehlersuche die einzige Spur.
    public func quarantine(account: String, events: [ProgressEvent]) {
        guard !events.isEmpty else { return }
        lock.withLock {
            let previous = read([ProgressEvent].self, Key.rejected + account) ?? []
            write(Array((previous + events).suffix(SyncConfig.quarantineMaxEvents)), Key.rejected + account)
        }
    }

    public func rejectedEvents(account: String) -> [ProgressEvent] {
        lock.withLock { read([ProgressEvent].self, Key.rejected + account) ?? [] }
    }

    public func invalidEventCount(account: String) -> Int {
        lock.withLock { read([RawJSON].self, Key.invalid + account)?.count ?? 0 }
    }

    /// TS `hasVolatileData`: Ein Lauf steht nur im Arbeitsspeicher.
    public var hasVolatileData: Bool {
        lock.withLock { volatile.values.contains { !$0.isEmpty } }
    }

    // MARK: Bot-Siege

    public func botVictories(account: String) -> [String] {
        lock.withLock {
            (read([String].self, Key.botVictories + account) ?? []).filter {
                ProgressEventCheck.isMatchId($0)
            }
        }
    }

    public func setBotVictories(account: String, _ matchIds: [String]) {
        lock.withLock {
            if matchIds.isEmpty { remove(Key.botVictories + account) } else { write(matchIds, Key.botVictories + account) }
        }
        changed()
    }

    /// TS `enqueueBotVictory`: `false`, wenn nichts vorgemerkt wurde - ohne
    /// Konto oder bei voller Warteschlange (ADR-0024: Anzahl, nicht Alter).
    @discardableResult
    public func enqueueBotVictory(matchId: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let account = uploadAccount() else { return false }
        let pending = botVictories(account: account)
        if pending.contains(matchId) { return true }
        guard pending.count < SyncConfig.botVictoryMaxPending else {
            onWarning?("[ProgressOutbox] Bot-Sieg wegen voller Warteschlange verworfen.")
            return false
        }
        setBotVictories(account: account, pending + [matchId])
        return true
    }

    public func botVictoryAttempts(account: String) -> Int {
        lock.withLock {
            guard let raw = try? storage.read(Key.botVictoryAttempts + account), let value = Int(raw), value > 0
            else { return 0 }
            return value
        }
    }

    public func setBotVictoryAttempts(account: String, _ attempts: Int) {
        lock.withLock {
            if attempts <= 0 {
                remove(Key.botVictoryAttempts + account)
            } else {
                try? storage.write(String(attempts), for: Key.botVictoryAttempts + account)
            }
        }
    }

    public func quarantineBotVictories(account: String, _ matchIds: [String]) {
        guard !matchIds.isEmpty else { return }
        lock.withLock {
            let previous = read([String].self, Key.rejectedBotVictories + account) ?? []
            write(Array((previous + matchIds).suffix(SyncConfig.botVictoryMaxPending)), Key.rejectedBotVictories + account)
        }
    }

    public func rejectedBotVictories(account: String) -> [String] {
        lock.withLock { read([String].self, Key.rejectedBotVictories + account) ?? [] }
    }

    // MARK: Kosmetik (`CloudSystem.queueCosmeticSync`)

    /// Merkt den aktuellen Kosmetikstand fuer den naechsten Abgleich vor. Nur
    /// der juengste Stand zaehlt - er enthaelt alle frueheren Kaeufe.
    public func queueCosmeticSync(_ save: SaveData) {
        lock.withLock {
            guard let account = uploadAccount() else { return }
            write(CosmeticSnapshot(identity: account, save: save), Key.cosmetics + account)
        }
        changed()
    }

    public func pendingCosmetics(account: String) -> CosmeticSnapshot? {
        lock.withLock {
            guard let snapshot = read(CosmeticSnapshot.self, Key.cosmetics + account), snapshot.identity == account
            else { return nil }
            return snapshot
        }
    }

    /// Nur entfernen, was hochgeladen wurde: Kam waehrend des Aufrufs ein
    /// neuerer Kauf dazu, bleibt dessen Stand fuer den naechsten Abgleich.
    public func clearCosmetics(account: String, ifUnchanged sent: CosmeticSnapshot? = nil) {
        lock.withLock {
            if let sent, pendingCosmetics(account: account) != sent { return }
            remove(Key.cosmetics + account)
        }
        changed()
    }

    // MARK: Bestwert (`CloudSystem.savePendingLeaderboardScore`)

    public func pendingBestScore(account: String) -> PendingBestScore? {
        lock.withLock {
            guard let pending = read(PendingBestScore.self, Key.bestScore + account),
                !pending.playerId.isEmpty, !pending.playerName.isEmpty, !pending.worldId.isEmpty
            else { return nil }
            return pending
        }
    }

    /// Ein niedrigerer Wert verdraengt nie einen hoeheren, der noch wartet.
    public func savePendingBestScore(account: String, _ score: PendingBestScore) {
        lock.withLock {
            if let existing = pendingBestScore(account: account), existing.playerId == score.playerId,
                existing.score > score.score
            {
                return
            }
            write(score, Key.bestScore + account)
        }
        changed()
    }

    public func clearPendingBestScore(account: String) {
        lock.withLock { remove(Key.bestScore + account) }
        changed()
    }

    // MARK: Ueberblick

    /// TS `clearOutbox`: nach einem Wartungs-Reset. Die Laeufe hat der Server
    /// gerade geloescht - hochgeladen, baute sich der Fortschritt sofort
    /// wieder auf.
    public func clearAfterReset(account: String) {
        lock.withLock {
            volatile[account] = nil
            remove(Key.events + account)
            remove(Key.botVictories + account)
            remove(Key.botVictoryAttempts + account)
        }
        changed()
    }

    /// Nach der Kontoloeschung: alles dieses Kontos weg, auch Quarantaene und
    /// Zaehler. Anders als `clearAfterReset` gibt es kein Konto mehr, dem ein
    /// spaeterer Upload etwas gutschreiben koennte - und eine liegengebliebene
    /// Warteschlange waere Spieldaten eines geloeschten Kontos auf dem Geraet.
    public func clearAccount(_ account: String) {
        lock.withLock {
            volatile[account] = nil
            for key in [Key.events, Key.rejected, Key.invalid, Key.botVictories, Key.rejectedBotVictories,
                        Key.botVictoryAttempts, Key.cosmetics, Key.bestScore]
            {
                remove(key + account)
            }
        }
        changed()
    }

    public func pendingCount(account: String) -> Int {
        pendingEvents(account: account).count
    }

    /// TS `hasPendingData`: Laeufe, Tagesbonus oder Bot-Siege warten noch.
    /// Kosmetik und Bestwert zaehlen dort nicht - sie sperren das Abmelden nicht.
    public func hasPendingData(account: String) -> Bool {
        let save = saveSystem.load()
        let dailyPending = !(save.pendingDailyKey ?? "").isEmpty && save.pendingDailyCoins > 0
        return pendingCount(account: account) > 0 || dailyPending || !botVictories(account: account).isEmpty
    }

    /// Alles, was die Statusanzeige als "wartet" zaehlt (MenuScene
    /// `hasPendingData` samt Kosmetik und Bestwert).
    public func hasAnythingPending(account: String) -> Bool {
        hasPendingData(account: account) || pendingCosmetics(account: account) != nil
            || pendingBestScore(account: account) != nil
    }
}

extension ProgressEventCheck {
    /// Dieselbe Form wie eine Ereignis-ID (`/^[0-9a-f-]{16,64}$/i`).
    public static func isMatchId(_ value: String) -> Bool {
        let scalars = value.unicodeScalars
        return scalars.count >= SyncConfig.EventLimits.idMinLength
            && scalars.count <= SyncConfig.EventLimits.idMaxLength
            && scalars.allSatisfy { $0 == "-" || $0.properties.isASCIIHexDigit }
    }
}
