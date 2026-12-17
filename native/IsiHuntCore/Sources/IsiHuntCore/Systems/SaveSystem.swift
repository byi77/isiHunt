import Foundation

/// Persistenz des Spielstands - Port von `src/systems/SaveSystem.ts`.
///
/// Gekapselt hinter einer schmalen API, damit der lokale Offline-Stand und der
/// spaetere Cloud-Abgleich getrennt bleiben. Alles Lesende geht ueber `load()`,
/// alles Schreibende ueber `save()`/`update()`.
///
/// Der Cache liegt wie in TS im System selbst (dort Modul-Variable). Tests
/// legen fuer jeden Fall eine neue Instanz an - das ersetzt `vi.resetModules()`.
///
/// **Nicht Teil dieses Ports (Phase 4):** Supabase-Abgleich, Outbox,
/// Schluesselbund. Die Stellen, an denen TS in `SyncStatusSystem` oder die
/// Cloud schreibt, sind als Rueckruf-Naehte (`onLocalSaveFailureChanged`,
/// `onWarning`) markiert.
public final class SaveSystem: @unchecked Sendable {
    /// Der Speicher der App. Tests bauen eine eigene Instanz mit `InMemorySaveStorage`.
    public static let shared = SaveSystem(storage: UserDefaultsSaveStorage())

    private let storage: SaveStorage
    private let lock = NSRecursiveLock()
    private var cache: SaveData?
    private var saveFailed = false

    // MARK: Naehte fuer Phase 4 und die App

    /// TS: `SyncStatusSystem.setLocalSaveFailed()`. Die Statusanzeige haengt
    /// sich hier ein, sobald es sie gibt.
    public var onLocalSaveFailureChanged: (@Sendable (Bool) -> Void)?
    /// TS: `console.warn`. Auf dem Geraet sieht das niemand, deshalb ein Rueckruf.
    public var onWarning: (@Sendable (String) -> Void)?
    /// TS: `createUuid()`.
    public var makeUuid: @Sendable () -> String = { UUID().uuidString.lowercased() }
    /// TS: `crypto.getRandomValues`.
    public var makeRandomBytes: @Sendable (Int) -> [UInt8] = { count in
        var generator = SystemRandomNumberGenerator()
        return (0..<count).map { _ in UInt8.random(in: UInt8.min...UInt8.max, using: &generator) }
    }

    public init(storage: SaveStorage) {
        self.storage = storage
    }

    private func warn(_ message: String) {
        onWarning?(message)
    }

    private func setSaveFailed(_ failed: Bool) {
        saveFailed = failed
        onLocalSaveFailureChanged?(failed)
    }

    // MARK: - Standard, reconcile, migrate

    public static func createDefaultSave() -> SaveData { SaveData() }

    /// TS `versionOf`: Fehlt das Feld, stammt der Stand aus der Zeit vor der
    /// Versionierung - das ist Version 1, nicht die aktuelle. `load()` und
    /// `migrate()` lasen diese Luecke zeitweise verschieden (Audit 2026-08-19);
    /// beide fragen deshalb hier.
    static func versionOf(_ raw: RawJSON?) -> Int {
        guard let version = raw?["version"]?.numberValue, version.isFinite else { return 1 }
        return Reconcile.saturatingInt(version.rounded(.down))
    }

    /// Die historischen XP-Kurven bleiben fuer alte Migrationsdaten eingefroren.
    private static func legacyXpForLevel(_ level: Int) -> Double {
        (SaveConfig.legacyV1XpBase * pow(Double(level), SaveConfig.legacyV1XpExponent)).rounded(.down)
    }

    private static func xpForLevelV6(_ level: Int) -> Double {
        if level >= Balance.shared.maxLevel { return 0 }
        let curve = SaveConfig.legacyV6XpSqrtFactor * Double(level).squareRoot()
            + SaveConfig.legacyV6XpPowFactor * pow(Double(level), SaveConfig.legacyV6XpExponent)
        return curve.rounded(.down)
    }

    private static func currentXpForLevel(_ level: Int) -> Double {
        Double(Balance.shared.xpForLevel(level))
    }

    /// Legt die gesammelte XP von einer Kurve auf eine andere um. Rechnet in
    /// Double wie JS: ein beschaedigter Stand mit riesiger XP darf nicht ueberlaufen.
    private static func redistributeXp(
        _ save: inout SaveData, from oldCurve: (Int) -> Double, to newCurve: (Int) -> Double
    ) {
        let maxLevel = Balance.shared.maxLevel
        var totalXp = Double(save.xp)
        var level = 1
        while level < save.level {
            totalXp += oldCurve(level)
            level += 1
        }

        level = 1
        var rest = totalXp
        while level < maxLevel && rest >= newCurve(level) {
            rest -= newCurve(level)
            level += 1
        }

        save.level = level
        save.xp = level >= maxLevel ? 0 : Reconcile.saturatingInt(rest)
    }

    private static func add(_ lhs: Int, _ rhs: Int) -> Int {
        let (sum, overflow) = lhs.addingReportingOverflow(rhs)
        return overflow ? (rhs > 0 ? Int.max : Int.min) : sum
    }

    private static func multiply(_ lhs: Int, _ rhs: Int) -> Int {
        let (product, overflow) = lhs.multipliedReportingOverflow(by: rhs)
        return overflow ? Int.max : product
    }

    /// Startet bestehende Teststaende fuer die neue Talentpunkt-Wirtschaft
    /// sauber neu. Profilidentitaet und lokale Einstellungen bleiben erhalten;
    /// Fortschritt, Besitz und Wirtschaft werden auf den frischen Stand gesetzt.
    private static func resetForTalentPointEconomy(_ save: SaveData) -> SaveData {
        var fresh = SaveData()
        fresh.playerName = save.playerName
        fresh.pendingPlayerName = save.pendingPlayerName
        fresh.cloudId = save.cloudId
        fresh.cloudUpdatedAt = save.cloudUpdatedAt
        fresh.soundEnabled = save.soundEnabled
        fresh.hapticsEnabled = save.hapticsEnabled
        fresh.showFrameRate = save.showFrameRate
        fresh.effectsQuality = save.effectsQuality
        fresh.effectsQualityAutoLowered = save.effectsQualityAutoLowered
        fresh.effectsDefaultRevision = save.effectsDefaultRevision
        fresh.dailyReminderEnabled = save.dailyReminderEnabled
        return fresh
    }

    /// Uebersetzt die alte XP-Kurve in die neue, ohne Fortschritt zu verschenken.
    static func migrate(_ raw: RawJSON?) -> SaveData {
        var save = SaveData.reconcile(raw)
        let rawVersion = versionOf(raw)
        let maxLevel = Balance.shared.maxLevel
        if rawVersion >= GameConfig.saveVersion {
            if save.level >= maxLevel { save.xp = 0 }
            return save
        }

        // Die bisherige Fassung nutzte Coins fuer Talente. Da die vorhandenen
        // Profile ausdruecklich nur Testdaten sind, gibt es keine Umrechnung:
        // Alle alten Fortschrittsstaende beginnen mit der neuen kostenlosen
        // Wirtschaft.
        if rawVersion == GameConfig.saveVersion - 1 { return resetForTalentPointEconomy(save) }

        // Version 1 hatte noch die alte XP-Kurve. Version 2 bekam bereits die
        // aktuelle Kurve; Version 3 fuegt nur das Coins-Feld hinzu.
        if rawVersion < SaveConfig.versionNewXpCurveV6 {
            // Gegen die damals aktuelle Kurve rechnen (xpForLevelV6), nicht
            // gegen die heutige - sonst laeuft ein v1-Stand durch zwei Umrechnungen.
            redistributeXp(&save, from: legacyXpForLevel, to: xpForLevelV6)
        }
        if rawVersion < SaveConfig.versionCoinsMerge {
            // Talentpunkte waren vor Phase 4 eine separate Waehrung. Nichts
            // verlieren: vorhandene Punkte werden beim Wechsel zu Coins.
            save.coins = add(save.coins, multiply(save.talentPoints, Balance.coinsPerExtraTalentPoint))
            save.talentPoints = 0
        }
        if rawVersion < SaveConfig.versionLevelCoins {
            // Beim Wechsel auf die reine Coin-Waehrung werden die bisher nicht
            // gutgeschriebenen Level-Coins einmalig nachgetragen.
            save.coins = add(save.coins, multiply(Swift.max(0, save.level - 1), Balance.shared.coinsPerLevel))
        }
        if rawVersion < SaveConfig.versionXpCurveV7 {
            // Neue XP-Kurve (2026-08-19): Die gesamte gesammelte XP wird auf
            // sie umgelegt. Das kann das Level senken - die neue Kurve
            // verlangt in den fruehen Stufen mehr XP als die alte, und wer
            // schon oben ist, hat diese Differenz nie bezahlt. Bewusst so
            // entschieden: Die Kurve soll fuer alle dieselbe sein, auch
            // rueckwirkend.
            redistributeXp(&save, from: xpForLevelV6, to: currentXpForLevel)
        }
        if rawVersion < SaveConfig.versionShopShapes {
            // Die Schiffsformen haengen nicht mehr am Level, sondern werden im
            // Laden gekauft. Wer eine Form ueber sein Level bereits
            // freigeschaltet hatte, behaelt sie. Massgeblich ist das Level,
            // das der Spieler jetzt sieht - also nach der XP-Umstellung.
            save.ownedShipShapes = Reconcile.unique(
                save.ownedShipShapes + Shop.shapesEarnedByLegacyLevel(save.level))
        }
        if save.level >= maxLevel { save.xp = 0 }
        return save
    }

    /// Bringt einen fremden Spielstand auf die aktuelle Fassung, ohne ihn zu
    /// speichern - fuer Vergleiche zwischen lokalem und Cloud-Stand.
    ///
    /// Ein Cloud-Stand, der vor einer Migration hochgeladen wurde, traegt noch
    /// die alten Werte. Ungefiltert mit dem bereits migrierten lokalen Stand
    /// verglichen, wirkt er faelschlich "weiter" - das erzeugte nach der
    /// XP-Umstellung (SAVE_VERSION 7) eine Endlosschleife aus Uebernehmen und
    /// erneutem Migrieren.
    public static func normalizeForComparison(_ raw: RawJSON?) -> SaveData {
        migrate(raw)
    }

    // MARK: - Lesen und Schreiben

    private static func encoded(_ data: SaveData) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return String(decoding: try encoder.encode(data), as: UTF8.self)
    }

    @discardableResult
    public func load() -> SaveData {
        lock.lock()
        defer { lock.unlock() }
        if let cache { return cache }

        do {
            let stored = try storage.read(GameConfig.saveKey)
            // `stored ? JSON.parse(stored) : null`; `JSON.parse("null")` ist ebenfalls null.
            let parsed: RawJSON? = try stored.flatMap { $0.isEmpty ? nil : try RawJSON.parse($0) }
            let raw = parsed == .null ? nil : parsed
            let usable = raw?.isTruthy ?? false
            let rawVersion = usable ? Self.versionOf(raw) : GameConfig.saveVersion
            // v8 wird in Phase 2.23 absichtlich auf die neue Talentwirtschaft
            // gesetzt. Vor dem Reset muss der lokale Rohstand aber mindestens
            // einmal separat archiviert sein - sonst kann ein voller Speicher
            // den alten Stand unwiederbringlich machen (Audit Punkt 6).
            let legacyBackupReady = rawVersion != GameConfig.saveVersion - 1 || !usable || backupLegacySave(raw)
            let loaded: SaveData
            if usable {
                loaded = rawVersion == GameConfig.saveVersion - 1 && !legacyBackupReady
                    ? SaveData.reconcile(raw)
                    : Self.migrate(raw)
            } else {
                loaded = SaveData()
            }
            cache = loaded

            // Migrationen und lokale Datenbereinigungen muessen sofort
            // persistiert werden. Sonst wuerde ein alter Spielstand nach jedem
            // Neustart erneut Talentpunkte und Level-Coins umwandeln und die
            // Waehrung vervielfachen. Eigener Fehlerpfad: Scheitert nur das
            // Schreiben, bleibt der migrierte Stand im Speicher gueltig - der
            // aeussere Fall wuerde ihn faelschlich durch einen leeren ersetzen.
            let persisted = try Self.encoded(loaded)
            let differs = try parsed.map { try $0 != RawJSON.parse(persisted) } ?? false
            if raw != nil && legacyBackupReady && (rawVersion < GameConfig.saveVersion || differs) {
                do {
                    try storage.write(persisted, for: GameConfig.saveKey)
                } catch {
                    warn("[SaveSystem] Migration nicht persistierbar, Stand bleibt im Speicher.")
                    setSaveFailed(true)
                }
            }
        } catch {
            // Gesperrter Speicher, volles Kontingent, kaputtes JSON: nie den Start blockieren.
            warn("[SaveSystem] Spielstand nicht lesbar, starte neu.")
            cache = SaveData()
        }
        return cache ?? SaveData()
    }

    /// Schreibt den Spielstand und meldet, **ob** das gelungen ist.
    ///
    /// Der Rueckgabewert ist keine Formsache. Vorher verschluckte die Funktion
    /// den Fehlschlag still: Der Cache trug den neuen Stand, jeder Aufrufer sah
    /// einen Erfolg, im Speicher stand nichts. Der Spieler sammelte eine ganze
    /// Sitzung lang Muenzen und Level und fand beim naechsten Start alles
    /// geloescht (Audit 2026-08-23).
    ///
    /// Der Cache wird trotzdem gesetzt: Die laufende Sitzung soll
    /// weiterspielbar bleiben. Nur darf das niemand mehr mit "ist gespeichert"
    /// verwechseln.
    @discardableResult
    public func save(_ data: SaveData) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        cache = data
        do {
            try storage.write(try Self.encoded(data), for: GameConfig.saveKey)
            setSaveFailed(false)
            return true
        } catch {
            warn("[SaveSystem] Spielstand nicht speicherbar.")
            setSaveFailed(true)
            return false
        }
    }

    /// Ob der letzte Schreibversuch fehlschlug. Bewusst im Speicher statt im
    /// Spielstand: Ein Stand, der sich nicht schreiben laesst, kann diese
    /// Information auch nicht mitschreiben.
    public func lastSaveFailed() -> Bool {
        lock.withLock { saveFailed }
    }

    /// Liest, veraendert und schreibt in einem Schritt. Ob das Schreiben
    /// gelang, beantwortet `lastSaveFailed()`.
    @discardableResult
    public func update(_ mutator: (inout SaveData) -> Void) -> SaveData {
        lock.lock()
        defer { lock.unlock() }
        var data = load()
        mutator(&data)
        save(data)
        return data
    }

    /// Merkt einen Kauf fuer die Shop-Uebersicht als neu und zuletzt gekauft.
    @discardableResult
    public func recordCosmeticPurchase(_ category: CosmeticCategory, id: String) -> SaveData {
        update { data in
            let key = "\(category.rawValue):\(id)"
            data.newCosmeticIds = Reconcile.unique((data.newCosmeticIds ?? []) + [key])
            data.lastPurchasedCosmetic = LastPurchasedCosmetic(category: category, id: id)
        }
    }

    /// Entfernt die Neu-Markierung des besuchten Shop-Reiters.
    @discardableResult
    public func markCosmeticsSeen(_ category: CosmeticCategory) -> SaveData {
        let prefix = "\(category.rawValue):"
        return update { data in
            data.newCosmeticIds = (data.newCosmeticIds ?? []).filter { !$0.hasPrefix(prefix) }
        }
    }

    /// Setzt den Spielstand zurueck (Debug-Taste / spaeter Einstellungsmenue).
    @discardableResult
    public func reset() -> SaveData {
        let fresh = SaveData()
        clearCloudAccessToken()
        save(fresh)
        return fresh
    }

    /// Entfernt den auf diesem Geraet zwischengespeicherten Profilstand nach
    /// einer Abmeldung. Der Cloud-Stand bleibt unveraendert und wird beim
    /// naechsten Login wieder geladen. Geraeteeinstellungen wie der Ton bleiben.
    @discardableResult
    public func clearLocalProfile() -> SaveData {
        lock.lock()
        defer { lock.unlock() }
        let current = load()
        var fresh = SaveData()
        fresh.soundEnabled = current.soundEnabled
        fresh.hapticsEnabled = current.hapticsEnabled
        fresh.effectsQuality = current.effectsQuality
        fresh.effectsQualityAutoLowered = current.effectsQualityAutoLowered
        fresh.effectsDefaultRevision = current.effectsDefaultRevision
        fresh.dailyReminderEnabled = current.dailyReminderEnabled
        clearCloudAccessToken()
        save(fresh)
        return fresh
    }

    // MARK: - Cloud-Zugriffstoken

    private static func isValidToken(_ token: String) -> Bool {
        token.utf8.count == SaveConfig.cloudAccessTokenHexLength
            && token.unicodeScalars.allSatisfy { $0.properties.isASCIIHexDigit }
    }

    /// Liest das lokale Save-Capability-Token nur fuer die aktuelle Cloud-ID.
    public func getCloudAccessToken() -> String? {
        lock.lock()
        defer { lock.unlock() }
        guard let cloudId = load().cloudId, !cloudId.isEmpty else { return nil }
        guard let stored = try? storage.read(SaveConfig.cloudAccessTokenKey),
            let parsed = try? RawJSON.parse(stored),
            let storedId = parsed["cloudId"]?.stringValue, !storedId.isEmpty,
            let token = parsed["token"]?.stringValue, Self.isValidToken(token),
            storedId == cloudId
        else { return nil }
        return token
    }

    /// Speichert ein vom Server ausgestelltes Token, ohne es im Spielstand abzulegen.
    @discardableResult
    public func setCloudAccessToken(_ token: String, cloudId: String? = nil) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let id = cloudId ?? load().cloudId, !id.isEmpty, Self.isValidToken(token) else { return false }
        do {
            let payload = try RawJSON.object(["cloudId": .string(id), "token": .string(token)]).stringified()
            try storage.write(payload, for: SaveConfig.cloudAccessTokenKey)
            return true
        } catch {
            warn("[SaveSystem] Cloud-Zugriffstoken nicht speicherbar.")
            return false
        }
    }

    /// Erzeugt das langlebige Token fuer einen neuen oder bereits bekannten Gast-Save.
    public func ensureCloudAccessToken() -> String {
        lock.lock()
        defer { lock.unlock() }
        if let existing = getCloudAccessToken() { return existing }

        let cloudId = ensureCloudId()
        let token = makeRandomBytes(SaveConfig.cloudAccessTokenBytes)
            .map { String(format: "%02x", $0) }.joined()
        setCloudAccessToken(token, cloudId: cloudId)
        return token
    }

    /// Entfernt das lokale Capability-Token beim Profilwechsel oder Reset.
    public func clearCloudAccessToken() {
        // Gesperrter Speicher: Der aktuelle Stand bleibt nutzbar.
        try? storage.remove(SaveConfig.cloudAccessTokenKey)
    }

    // MARK: - Sicherung vor der Wirtschaftsmigration

    /// Zeigt an, ob ein alter v8-Stand vor dem sicheren Reset gesichert wurde.
    public func hasLegacySaveBackup() -> Bool {
        ((try? storage.read(SaveConfig.legacySaveBackupKey)) ?? nil) != nil
    }

    private func backupLegacySave(_ raw: RawJSON?) -> Bool {
        do {
            if try storage.read(SaveConfig.legacySaveBackupKey) != nil { return true }
            try storage.write(try (raw ?? .null).stringified(), for: SaveConfig.legacySaveBackupKey)
            return true
        } catch {
            warn("[SaveSystem] v8-Stand nicht sicher archiviert; Wirtschaftsmigration wird verschoben.")
            return false
        }
    }

    // MARK: - Wartungs-Testprofil

    /// True, wenn der lokale Wartungs-Teststand aktiv ist.
    public func isTestProfileActive() -> Bool {
        ((try? storage.read(SaveConfig.testProfileKey)) ?? nil) == "1"
    }

    /// Aktiviert einen lokalen Teststand, ohne den normalen Spielstand zu verlieren.
    ///
    /// `nil`, wenn das Backup nicht geschrieben werden konnte. Das muss
    /// abbrechen: Vorher lief die Funktion nach einem fehlgeschlagenen Backup
    /// weiter und ueberschrieb den echten Stand mit dem Testprofil. Das Backup
    /// fehlte dann - aus Stufe 30 mit 5 000 Muenzen wurde Stufe 1,
    /// unwiederbringlich. Ohne Backup gibt es kein Testprofil (Audit 2026-08-23).
    public func enableTestProfile() -> SaveData? {
        lock.lock()
        defer { lock.unlock() }
        if isTestProfileActive() { return load() }

        let original = load()
        do {
            try storage.write(try Self.encoded(original), for: SaveConfig.testProfileBackupKey)
            try storage.write("1", for: SaveConfig.testProfileKey)
        } catch {
            warn("[SaveSystem] Testprofil nicht aktivierbar - Spielstand bleibt unberuehrt.")
            // Halbfertigen Zustand aufraeumen: Scheiterte nur der zweite
            // Schluessel, stuende sonst ein Backup ohne Marker im Speicher.
            try? storage.remove(SaveConfig.testProfileBackupKey)
            try? storage.remove(SaveConfig.testProfileKey)
            return nil
        }

        var testProfile = original
        testProfile.level = Balance.shared.maxLevel
        testProfile.xp = 0
        testProfile.talentPoints = 0
        testProfile.coins = SaveConfig.testProfileCoins
        testProfile.talents = TalentRanks()
        testProfile.totalCoinsEarned = Swift.max(original.totalCoinsEarned, SaveConfig.testProfileCoins)
        testProfile.pendingDailyKey = nil
        testProfile.pendingDailyCoins = 0
        testProfile.pendingDailyScore = 0
        testProfile.cloudId = nil
        save(testProfile)
        return testProfile
    }

    /// Deaktiviert den lokalen Teststand und stellt den vorherigen Stand wieder her.
    ///
    /// `nil`, wenn kein Backup gefunden wurde. Ein fehlendes Backup heisst
    /// nicht "der Spieler hatte nichts", sondern "wir wissen nicht mehr, was er
    /// hatte" - ein leerer Stand als Antwort loescht genau das, was noch zu
    /// retten waere. Lieber im Testprofil stehen bleiben (Audit 2026-08-23).
    public func disableTestProfile() -> SaveData? {
        lock.lock()
        defer { lock.unlock() }
        let backup: RawJSON?
        do {
            backup = try storage.read(SaveConfig.testProfileBackupKey).flatMap { $0.isEmpty ? nil : try RawJSON.parse($0) }
        } catch {
            warn("[SaveSystem] Testprofil-Backup nicht lesbar.")
            return nil
        }
        guard let backup, backup != .null else { return nil }

        let restored = Self.migrate(backup)
        // Erst schreiben, dann die Marker entfernen: Scheitert das Schreiben,
        // bleibt das Testprofil aktiv und das Backup erhalten - ein zweiter
        // Versuch ist dann noch moeglich.
        if !save(restored) { return nil }

        do {
            try storage.remove(SaveConfig.testProfileKey)
            try storage.remove(SaveConfig.testProfileBackupKey)
        } catch {
            warn("[SaveSystem] Testprofil-Marker nicht entfernbar.")
        }
        return restored
    }

    // MARK: - Online-Abgleich (nur die lokale Seite; Supabase folgt in Phase 4)

    /// Liefert die Cloud-Kennung und legt sie beim ersten Aufruf an. Bewusst
    /// traege: Wer nie spielt, bekommt keine Kennung und hinterlaesst damit
    /// auch nichts im Online-Speicher.
    @discardableResult
    public func ensureCloudId() -> String {
        lock.lock()
        defer { lock.unlock() }
        if let existing = load().cloudId, !existing.isEmpty { return existing }

        let id = makeUuid()
        update { $0.cloudId = id }
        return id
    }

    public func setPlayerName(_ name: String) {
        let safeName = PlayerName.sanitize(name)
        update { data in
            data.playerName = safeName
            data.pendingPlayerName = nil
        }
    }

    /// Speichert einen Namen offline, ohne den Serverstand als bestaetigt auszugeben.
    public func setOfflinePlayerName(_ name: String) {
        let safeName = PlayerName.sanitize(name)
        update { data in
            data.playerName = safeName
            data.pendingPlayerName = safeName
        }
    }

    private static func hasExplicitShopSelection(_ remote: RawJSON?) -> Bool {
        ["shipShape", "shipColor", "shipAura"].contains { remote?[$0]?.stringValue != nil }
    }

    /// Vereinigt gekaufte Formen, Farben und Auren aus beiden Staenden.
    ///
    /// Ein uebernommener Cloud-Stand ersetzt den lokalen vollstaendig. Kennt er
    /// die Shop-Felder nicht - weil er vor diesem Update hochgeladen wurde -,
    /// fuellt `reconcile()` sie mit dem Standard, und alles Gekaufte ist weg.
    /// Besitz wird deshalb nie ersetzt, sondern zusammengelegt: Wer auf zwei
    /// Geraeten kauft, hat am Ende beides - die Muenzen sind ohnehin
    /// abgebucht, und etwas wegzunehmen waere der schwerere Fehler.
    ///
    /// Das **Getragene** kommt dagegen vom Cloud-Stand, sofern er es kennt und
    /// besitzt: So sieht die Figur auf beiden Geraeten gleich aus.
    private static func mergeShopOwnership(
        local: SaveData, adopted: SaveData, remoteSelectionKnown: Bool, resetDetected: Bool
    ) -> SaveData {
        // Ein zurueckgesetztes Profil raeumt auch den Laden aus. `admin_reset_user()`
        // setzt serverseitig alles auf Anfang, auch die Ladenkaeufe; ohne diese
        // Ausnahme holte die Vereinigung unten sie zurueck. Erkannt wird der
        // Reset an einem leeren Cloud-Stand, waehrend lokal noch Spielzeit
        // steht - ein frisch angelegtes Profil darf einen Kauf nicht verlieren.
        // Die eigene Herleitung ist nur die Rueckfallebene fuer Aufrufer ohne
        // Antwort; wo `CloudSystem.isRemoteReset()` vorliegt, gewinnt sie
        // (Audit 2026-08-23).
        let remoteEmpty = adopted.level == 1 && adopted.xp == 0 && adopted.totalRuns == 0
        let localPlayed = local.totalRuns > 0 || local.level > 1
        let wasReset = resetDetected || (remoteEmpty && localPlayed)

        if wasReset {
            var cleared = adopted
            cleared.ownedShipShapes = [Shop.defaultShipShape]
            cleared.ownedShipColors = [Shop.defaultShipColor]
            cleared.ownedShipAuras = [Shop.defaultShipAura]
            cleared.shipShape = Shop.defaultShipShape
            cleared.shipColor = Shop.defaultShipColor
            cleared.shipAura = Shop.defaultShipAura
            cleared.newCosmeticIds = []
            cleared.lastPurchasedCosmetic = nil
            return cleared
        }

        let ownedShapes = Reconcile.unique(local.ownedShipShapes + adopted.ownedShipShapes)
        let ownedColors = Reconcile.unique(local.ownedShipColors + adopted.ownedShipColors)
        let ownedAuras = Reconcile.unique(local.ownedShipAuras + adopted.ownedShipAuras)

        // Ein lokaler Shopkauf wird zuerst abgebucht und dann ueber die
        // Kosmetik-Outbox uebertragen. Kommt dazwischen ein alter Profil-Pull,
        // darf dessen Guthaben den Kauf nicht rueckgaengig machen. `coinsSpent`
        // ist monoton; die Differenz ist genau der lokale Spend, den der
        // Remote-Stand noch nicht kennt.
        let unconfirmedLocalSpend = Swift.max(0, local.coinsSpent - adopted.coinsSpent)

        var merged = adopted
        merged.ownedShipShapes = ownedShapes
        merged.ownedShipColors = ownedColors
        merged.ownedShipAuras = ownedAuras
        merged.coins = Swift.max(0, adopted.coins - unconfirmedLocalSpend)
        merged.coinsSpent = Swift.max(adopted.coinsSpent, local.coinsSpent)
        // Kaufhinweise bleiben lokal erhalten; die Cloud-Synchronisation dieser
        // Metadaten ist bewusst Teil von P2-08.
        merged.newCosmeticIds = Reconcile.unique((local.newCosmeticIds ?? []) + (adopted.newCosmeticIds ?? []))
        merged.lastPurchasedCosmetic = local.lastPurchasedCosmetic ?? adopted.lastPurchasedCosmetic

        // Auth-Profilstaende enthalten die serverseitig gespeicherte letzte
        // Auswahl. Fehlt das Feld bei einem alten anonymen Stand, bleibt die
        // lokale Auswahl, damit ein veralteter Cloud-Stand keinen Kauf
        // zuruecksetzt. Kennt der Cloud-Stand den lokalen Gegenstand, darf
        // seine Auswahl auf beide Geraete uebernommen werden.
        merged.shipShape = remoteSelectionKnown
            && adopted.ownedShipShapes.contains(local.shipShape)
            && ownedShapes.contains(adopted.shipShape) ? adopted.shipShape : local.shipShape
        merged.shipColor = remoteSelectionKnown
            && adopted.ownedShipColors.contains(local.shipColor)
            && ownedColors.contains(adopted.shipColor) ? adopted.shipColor : local.shipColor
        merged.shipAura = remoteSelectionKnown
            && adopted.ownedShipAuras.contains(local.shipAura)
            && ownedAuras.contains(adopted.shipAura) ? adopted.shipAura : local.shipAura
        return merged
    }

    /// Ein nicht bestaetigter Offline-Name, ein offener Tagesbonus und die
    /// Geraeteeinstellung der Tageslauf-Erinnerung duerfen einen Remote-Pull
    /// nicht verlieren.
    private static func preservePendingLocalMarkers(_ local: SaveData, _ merged: SaveData) -> SaveData {
        var result = merged
        if let pendingName = local.pendingPlayerName, !pendingName.isEmpty {
            result.playerName = local.playerName
            result.pendingPlayerName = local.pendingPlayerName
        }
        if let key = local.pendingDailyKey, !key.isEmpty,
            let eventId = local.pendingDailyEventId, !eventId.isEmpty,
            local.pendingDailyCoins > 0
        {
            result.pendingDailyKey = local.pendingDailyKey
            result.pendingDailyEventId = local.pendingDailyEventId
            result.pendingDailyCoins = local.pendingDailyCoins
            result.pendingDailyScore = local.pendingDailyScore
        }
        // Der Cloud-Stand kennt die Erinnerung nicht (Geraeteeinstellung,
        // `SaveData.dailyReminderEnabled`); uebernommen fiele sie bei jedem
        // Abgleich still auf "aus" zurueck.
        result.dailyReminderEnabled = local.dailyReminderEnabled
        return result
    }

    /// Ersetzt den lokalen Spielstand durch einen heruntergeladenen.
    ///
    /// Der Aufrufer muss den Nutzer vorher entscheiden lassen - hier wird
    /// nichts abgewogen, sondern ueberschrieben. `reconcile()` faengt dabei ab,
    /// dass ein fremder Stand aus einer aelteren Fassung Felder vermissen
    /// laesst. Die Cloud-Kennung wird mit uebernommen: ab jetzt zeigen beide
    /// Geraete auf denselben Eintrag.
    ///
    /// - Parameter resetDetected: Hat der Aufrufer bereits einen serverseitigen
    ///   Reset festgestellt? `CloudSystem.isRemoteReset()` beantwortet das mit
    ///   mehr Kriterien (u. a. dem Ladenbesitz); die Antwort muss durchgereicht
    ///   statt neu hergeleitet werden, sonst raeumt der zweite Reset eines
    ///   Spielers auf Stufe 1 den Laden nicht mehr aus (Audit 2026-08-23).
    @discardableResult
    public func adoptRemote(
        _ remote: RawJSON, cloudId: String, resetDetected: Bool = false,
        accessToken: String? = nil, cloudUpdatedAt: String? = nil
    ) -> SaveData {
        lock.lock()
        defer { lock.unlock() }
        let local = load()
        var merged = Self.preservePendingLocalMarkers(
            local,
            Self.mergeShopOwnership(
                local: local, adopted: Self.migrate(remote),
                remoteSelectionKnown: Self.hasExplicitShopSelection(remote), resetDetected: resetDetected))
        merged.cloudId = cloudId
        merged.cloudUpdatedAt = cloudUpdatedAt.flatMap { JSDate.parse($0) != nil ? $0 : nil }
        if let accessToken, !accessToken.isEmpty { setCloudAccessToken(accessToken, cloudId: cloudId) }
        save(merged)
        return merged
    }

    /// Uebernimmt den gemeinsamen Auth-Profilstand und bewahrt die lokale Sync-ID.
    @discardableResult
    public func adoptProfileProgress(_ remote: RawJSON) -> SaveData {
        lock.lock()
        defer { lock.unlock() }
        let local = load()
        var merged = Self.preservePendingLocalMarkers(
            local,
            Self.mergeShopOwnership(
                local: local, adopted: Self.migrate(remote),
                remoteSelectionKnown: Self.hasExplicitShopSelection(remote), resetDetected: false))
        merged.cloudId = local.cloudId
        save(merged)
        return merged
    }

    /// Setzt die Save-Revision nach einem erfolgreichen CAS-Read/Write.
    @discardableResult
    public func setCloudUpdatedAt(_ updatedAt: String?, cloudId: String? = nil) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let id = cloudId ?? load().cloudId, !id.isEmpty,
            let updatedAt, JSDate.parse(updatedAt) != nil
        else { return false }
        if load().cloudId != id { return false }
        update { $0.cloudUpdatedAt = updatedAt }
        return true
    }
}
