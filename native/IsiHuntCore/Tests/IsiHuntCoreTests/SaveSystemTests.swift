import Foundation
import Testing
@testable import IsiHuntCore

/// Merkt, was `SyncStatusSystem.setLocalSaveFailed()` in TS erfahren haette.
private final class FailureLog: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Bool] = []
    func record(_ value: Bool) { lock.withLock { values.append(value) } }
    var last: Bool? { lock.withLock { values.last } }
}

private func json(_ value: RawJSON) -> String { try! value.stringified() }

private func stored(_ storage: InMemorySaveStorage, _ key: String = GameConfig.saveKey) -> RawJSON? {
    try! storage.read(key).flatMap { try? RawJSON.parse($0) }
}

/// Port von `SaveSystem.test.ts`. Statt `vi.resetModules()` bekommt jeder Test
/// ein neues `SaveSystem` mit eigenem Speicher; "Modul neu laden" heisst hier
/// ein zweites `SaveSystem` auf demselben Speicher.
@Suite("SaveSystem.load Migration")
struct SaveSystemLoadTests {
    @Test("behaelt den migrierten Stand, wenn das Persistieren fehlschlaegt")
    func keepsMigratedStateWhenPersistFails() {
        // Alter Stand (version 3) mit erkennbar echtem Fortschritt, damit ein
        // Rueckfall auf den Standard (Level 1, 0 Coins) sichtbar waere.
        let (system, storage) = makeTestSaveSystem([
            GameConfig.saveKey: json(["version": 3, "level": 12, "xp": 100, "coins": 500, "talentPoints": 3]),
        ])
        storage.failsWrites = { _ in true }

        let data = system.load()

        // Level 12 unter der v6-Kurve wird durch die XP-Umstellung vom
        // 2026-08-19 zu Level 9. Entscheidend ist, dass der Stand NICHT auf
        // den Standard zurueckfaellt, wenn nur das Schreiben scheitert.
        #expect(data.level == 9)
        #expect(data.coins > 0)
        #expect(system.lastSaveFailed())
    }

    @Test("persistiert den migrierten Stand normal, wenn schreiben funktioniert")
    func persistsMigratedState() {
        let (system, storage) = makeTestSaveSystem([
            GameConfig.saveKey: json(["version": 3, "level": 5, "xp": 0, "coins": 100, "talentPoints": 2]),
        ])

        let data = system.load()

        #expect(stored(storage)?["version"]?.numberValue == Double(data.version))
    }

    @Test("persistiert die Migration auch, wenn der Stand gar kein version-Feld hat")
    func persistsMigrationWithoutVersionField() {
        // Regressionstest zum Audit 2026-08-19: `load()` las die Luecke als
        // aktuelle Fassung, `migrate()` als 1 - der Stand wurde migriert, die
        // Migration aber nicht geschrieben.
        let (system, storage) = makeTestSaveSystem([
            GameConfig.saveKey: json(["level": 5, "xp": 0, "coins": 0, "talentPoints": 3]),
        ])

        let data = system.load()
        let persisted = stored(storage)

        // Talentpunkte sind in Coins gewandelt (v4), Level-Coins nachgetragen (v5).
        #expect(data.talentPoints == 0)
        #expect(data.coins > 0)
        // Und es steht auf der Platte - sonst laeuft es bei jedem Start erneut.
        #expect(persisted?["version"]?.numberValue == Double(GameConfig.saveVersion))
        #expect(persisted?["coins"]?.numberValue == Double(data.coins))
    }

    @Test("bereinigt bereits gespeicherte Spielernamen beim Laden")
    func sanitizesStoredNames() {
        let (system, storage) = makeTestSaveSystem([
            GameConfig.saveKey: json([
                "version": .number(Double(GameConfig.saveVersion)),
                "playerName": "max_12345", "pendingPlayerName": "alt!2",
            ]),
        ])

        let data = system.load()
        let persisted = stored(storage)

        #expect(data.playerName == "Max1234")
        #expect(data.pendingPlayerName == "Alt2")
        #expect(persisted?["playerName"]?.stringValue == "Max1234")
        #expect(persisted?["pendingPlayerName"]?.stringValue == "Alt2")
    }

    @Test("setzt den bisherigen Produktionsstand fuer die kostenlose Talentwirtschaft zurueck")
    func resetsPreviousProductionState() throws {
        let (first, storage) = makeTestSaveSystem()
        var old = saveRaw(first.load()).fields
        old["version"] = .number(Double(GameConfig.saveVersion - 1))
        old["level"] = 30
        old["xp"] = 100
        old["talentPoints"] = 3
        old["coins"] = 5000
        old["talents"] = ["reach": 4]
        old["totalRuns"] = 80
        old["playerName"] = "Testprofil"
        try storage.write(json(.object(old)), for: GameConfig.saveKey)

        let migrated = SaveSystem(storage: storage).load()

        #expect(migrated.level == 1)
        #expect(migrated.xp == 0)
        #expect(migrated.talentPoints == 0)
        #expect(migrated.coins == 0)
        #expect(migrated.talents == TalentRanks())
        #expect(migrated.totalRuns == 0)
        #expect(migrated.playerName == "Testprofil")
        #expect(migrated.version == GameConfig.saveVersion)
    }

    @Test("archiviert einen v8-Stand vor dem sicheren Wirtschaftsmigrations-Reset")
    func archivesV8BeforeReset() {
        let (system, storage) = makeTestSaveSystem([
            GameConfig.saveKey: json([
                "version": .number(Double(GameConfig.saveVersion - 1)),
                "level": 30, "coins": 5000, "totalRuns": 80,
            ]),
        ])

        let migrated = system.load()
        let backup = stored(storage, SaveConfig.legacySaveBackupKey)

        #expect(migrated.version == GameConfig.saveVersion)
        #expect(system.hasLegacySaveBackup())
        #expect(backup?["version"]?.numberValue == Double(GameConfig.saveVersion - 1))
        #expect(backup?["level"]?.numberValue == 30)
    }

    @Test("schiebt die Wirtschaftsmigration auf, wenn die Sicherung nicht schreibbar ist")
    func defersResetWithoutBackup() {
        let (system, storage) = makeTestSaveSystem([
            GameConfig.saveKey: json([
                "version": .number(Double(GameConfig.saveVersion - 1)), "level": 30, "coins": 5000,
            ]),
        ])
        storage.failsWrites = { $0 == SaveConfig.legacySaveBackupKey }

        let loaded = system.load()

        // Ohne Sicherung wird nur aufgefuellt, nicht zurueckgesetzt.
        #expect(loaded.level == 30)
        #expect(loaded.coins == 5000)
        // Und die Migration wird nicht geschrieben: der alte Stand bleibt stehen.
        #expect(stored(storage)?["version"]?.numberValue == Double(GameConfig.saveVersion - 1))
    }

    @Test("bindet das Capability-Token an die Cloud-ID und haelt es aus SaveData heraus")
    func capabilityToken() {
        let (system, _) = makeTestSaveSystem()
        let cloudId = system.ensureCloudId()
        let token = system.ensureCloudAccessToken()

        #expect(token.count == 64)
        #expect(token.unicodeScalars.allSatisfy { $0.properties.isASCIIHexDigit })
        #expect(system.getCloudAccessToken() == token)
        #expect(saveRaw(system.load())["cloudAccessToken"] == nil)

        system.clearLocalProfile()
        #expect(system.getCloudAccessToken() == nil)
        #expect(system.load().cloudId == nil)
        #expect(UUID(uuidString: cloudId) != nil)
    }

    @Test("verweigert ein Token, das nicht zur Cloud-ID passt oder kein Hex ist")
    func rejectsForeignToken() {
        let (system, storage) = makeTestSaveSystem()
        system.ensureCloudId()
        #expect(!system.setCloudAccessToken("kurz"))
        #expect(!system.setCloudAccessToken(String(repeating: "g", count: 64)))
        #expect(system.setCloudAccessToken(String(repeating: "A", count: 64)))
        #expect(system.getCloudAccessToken() == String(repeating: "A", count: 64))

        try! storage.write(
            json(["cloudId": "fremd", "token": .string(String(repeating: "a", count: 64))]),
            for: SaveConfig.cloudAccessTokenKey)
        #expect(system.getCloudAccessToken() == nil)
    }

    @Test("bewahrt einen offline geaenderten Namen bei einem spaeteren Remote-Pull")
    func keepsOfflineName() {
        let (system, _) = makeTestSaveSystem()
        system.setOfflinePlayerName("OfflineName")

        let adopted = system.adoptProfileProgress(["level": 8, "playerName": "CloudName"])

        #expect(adopted.playerName == "OfflineName")
        #expect(adopted.pendingPlayerName == "OfflineName")
    }

    @Test("write-once: update() schreibt genau einmal und der Cache traegt den neuen Stand")
    func updateWritesOnce() {
        let (system, storage) = makeTestSaveSystem()
        system.load()
        let result = system.update { $0.coins = 42 }

        #expect(result.coins == 42)
        #expect(system.load().coins == 42)
        #expect(stored(storage)?["coins"]?.numberValue == 42)
    }
}

/// Audit 2026-08-23: Ein verschluckter Schreibfehler ist harmlos, solange
/// danach nichts passiert, was seinen Erfolg voraussetzt.
@Suite("Fehlgeschlagenes Speichern")
struct SaveFailureTests {
    @Test("meldet den Fehlschlag, statt still einen Erfolg vorzutaeuschen")
    func reportsFailure() {
        let (system, storage) = makeTestSaveSystem()
        let log = FailureLog()
        system.onLocalSaveFailureChanged = { log.record($0) }
        system.load()
        storage.failsWrites = { $0 == GameConfig.saveKey }

        var changed = system.load()
        changed.coins = 9999
        let succeeded = system.save(changed)
        storage.failsWrites = nil

        #expect(!succeeded)
        #expect(system.lastSaveFailed())
        #expect(log.last == true)
        // Die laufende Sitzung bleibt spielbar - nur gilt sie nicht als gesichert.
        #expect(system.load().coins == 9999)
    }

    @Test("meldet nach einem gelungenen Schreibvorgang wieder Erfolg")
    func reportsRecovery() {
        let (system, storage) = makeTestSaveSystem()
        let log = FailureLog()
        system.onLocalSaveFailureChanged = { log.record($0) }
        system.load()
        storage.failsWrites = { $0 == GameConfig.saveKey }
        var data = system.load()
        data.coins = 1
        system.save(data)
        storage.failsWrites = nil

        data.coins = 2
        #expect(system.save(data))
        #expect(!system.lastSaveFailed())
        #expect(log.last == false)
    }

    @Test("legt KEIN Testprofil an, wenn das Backup nicht geschrieben werden kann")
    func noTestProfileWithoutBackup() {
        // Der schwerste Fund des Audits: Die Funktion lief nach dem Fehler
        // weiter und ueberschrieb den echten Stand ohne Backup.
        let (system, storage) = makeTestSaveSystem()
        system.update { data in
            data.level = 30
            data.coins = 5000
            data.totalRuns = 120
        }
        storage.failsWrites = { $0.contains("test-profile") }

        let result = system.enableTestProfile()
        storage.failsWrites = nil

        #expect(result == nil)
        let after = system.load()
        #expect(after.level == 30)
        #expect(after.coins == 5000)
        #expect(after.totalRuns == 120)
        #expect(!system.isTestProfileActive())
    }

    @Test("ueberschreibt beim Abschalten nichts, wenn kein Backup vorliegt")
    func disableWithoutBackup() {
        let (system, _) = makeTestSaveSystem()
        system.update { data in
            data.level = 30
            data.coins = 5000
        }

        #expect(system.disableTestProfile() == nil)
        #expect(system.load().level == 30)
        #expect(system.load().coins == 5000)
    }

    @Test("stellt den Stand wieder her, wenn ein Backup vorliegt")
    func restoresWithBackup() {
        let (system, _) = makeTestSaveSystem()
        system.update { data in
            data.level = 30
            data.coins = 5000
        }

        #expect(system.enableTestProfile() != nil)
        #expect(system.load().coins == SaveConfig.testProfileCoins)

        let restored = system.disableTestProfile()
        #expect(restored?.level == 30)
        #expect(restored?.coins == 5000)
        #expect(!system.isTestProfileActive())
    }
}

/// Audit 2026-08-23: `adoptRemote()` leitete die Reset-Frage erneut her, statt
/// die Entscheidung des Aufrufers zu nutzen.
@Suite("Reset-Entscheidung durchreichen")
struct SaveResetDecisionTests {
    private let emptyCloudState: RawJSON = ["level": 1, "xp": 0, "totalRuns": 0, "coins": 0, "bestScore": 0]

    @Test("raeumt den Laden auch beim ZWEITEN Reset, wenn der Aufrufer ihn erkannt hat")
    func clearsShopOnSecondReset() {
        // Wer schon einmal zurueckgesetzt wurde, steht selbst auf Stufe 1 ohne
        // Runs - die eigene Herleitung sieht darin keinen "bespielten" Stand.
        let (system, _) = makeTestSaveSystem()
        system.update { data in
            data.level = 1
            data.totalRuns = 0
            data.ownedShipShapes += ["eagle"]
            data.ownedShipAuras += ["wingbeat"]
        }

        let after = system.adoptRemote(emptyCloudState, cloudId: "cloud-1", resetDetected: true)

        #expect(!after.ownedShipShapes.contains("eagle"))
        #expect(!after.ownedShipAuras.contains("wingbeat"))
    }

    @Test("behaelt ohne erkannten Reset das bisherige Verhalten")
    func keepsPurchaseWithoutReset() {
        // Ein Neuling, der vor seiner ersten Anmeldung kauft, behaelt den Kauf.
        let (system, _) = makeTestSaveSystem()
        system.update { data in
            data.level = 1
            data.totalRuns = 0
            data.ownedShipShapes += ["eagle"]
        }

        let after = system.adoptRemote(emptyCloudState, cloudId: "cloud-1")

        #expect(after.ownedShipShapes.contains("eagle"))
    }

    @Test("raeumt weiterhin ohne Zutun des Aufrufers, wenn lokal Spielzeit steht")
    func fallbackDerivation() {
        let (system, _) = makeTestSaveSystem()
        system.update { data in
            data.level = 30
            data.totalRuns = 40
            data.ownedShipShapes += ["eagle"]
        }

        let after = system.adoptRemote(emptyCloudState, cloudId: "cloud-1")

        #expect(!after.ownedShipShapes.contains("eagle"))
    }
}

// MARK: - SaveSystem.fuzz.test.ts

/// Gleicher Zufallsstrom wie `random()` in TS: LCG auf 32 Bit.
private struct FuzzRandom {
    private var value: UInt32
    init(seed: Int) { value = UInt32(truncatingIfNeeded: seed) }
    mutating func next() -> Double {
        value = value &* 1_664_525 &+ 1_013_904_223
        return Double(value) / 4_294_967_296
    }
}

/// `malformedSave(seed)` aus dem Fuzz-Test; `nil` heisst `undefined`.
private func malformedSave(_ seed: Int) -> RawJSON {
    var random = FuzzRandom(seed: seed)
    let weird: [RawJSON?] = [nil, .null, "", "NaN", .number(.nan), .number(.infinity), -42]
    func pick() -> RawJSON? { weird[Int((random.next() * Double(weird.count)).rounded(.down))] }
    var fields: [String: RawJSON] = [:]
    func set(_ key: String, _ value: RawJSON?) { fields[key] = value }

    set("version", pick())
    let levelRoll = random.next()
    set("level", levelRoll > 0.5 ? .number((random.next() * 1000).rounded(.down) - 500) : pick())
    for key in ["xp", "talentPoints", "coins", "bestScore", "bestCombo", "totalScore", "totalRuns",
                "totalPlayTimeMs", "totalCoinsEarned", "coinsSpent", "dailyBestScore", "totalDailyRuns",
                "pendingDailyCoins", "pendingDailyScore"] {
        set(key, pick())
    }
    if random.next() > 0.4 {
        var collected: [String: RawJSON] = [:]
        for id in RarityId.allCases { collected[id.rawValue] = pick() }
        set("collected", .object(collected))
    } else {
        set("collected", pick())
    }
    if random.next() > 0.4 {
        var talents: [String: RawJSON] = [:]
        for key in ["reach", "magnetism", "injected"] { talents[key] = pick() }
        set("talents", .object(talents))
    } else {
        set("talents", pick())
    }
    set("unlockedAchievements", random.next() > 0.4 ? ["first-run", 4, .null, "first-run"] : pick())
    set("ownedShipShapes", random.next() > 0.4 ? ["arrow", "star", 7, .null] : pick())
    set("ownedShipColors", random.next() > 0.4 ? ["world", "gold", [:], "gold"] : pick())
    set("ownedShipAuras", random.next() > 0.4 ? ["none", "ember", false, "ember"] : pick())
    set("shipShape", random.next() > 0.5 ? "not-owned" : pick())
    set("shipColor", random.next() > 0.5 ? "not-owned" : pick())
    set("shipAura", random.next() > 0.5 ? "not-owned" : pick())
    set("soundEnabled", pick())
    set("playerName", pick())
    set("cloudId", pick())
    return .object(fields)
}

private func expectValidSave(_ save: SaveData, _ label: String) {
    let maxLevel = Balance.shared.maxLevel
    #expect(save.version == GameConfig.saveVersion, "\(label)")
    #expect(save.level >= 1 && save.level <= maxLevel, "\(label): Level")
    #expect(save.xp >= 0, "\(label): xp")
    if save.level == maxLevel { #expect(save.xp == 0, "\(label): xp auf Maximalstufe") }

    let counters: [Int] = [
        save.talentPoints, save.coins, save.bestScore, save.bestCombo, save.totalScore, save.totalRuns,
        save.totalCoinsEarned, save.coinsSpent, save.dailyBestScore, save.totalDailyRuns,
        save.pendingDailyCoins, save.pendingDailyScore,
    ]
    #expect(counters.allSatisfy { $0 >= 0 }, "\(label): Zaehler")
    #expect(save.totalPlayTimeMs.isFinite && save.totalPlayTimeMs >= 0, "\(label): Spielzeit")

    #expect(save.ownedShipShapes.contains(Shop.defaultShipShape), "\(label)")
    #expect(save.ownedShipColors.contains(Shop.defaultShipColor), "\(label)")
    #expect(save.ownedShipAuras.contains(Shop.defaultShipAura), "\(label)")
    #expect(save.ownedShipShapes.contains(save.shipShape), "\(label)")
    #expect(save.ownedShipColors.contains(save.shipColor), "\(label)")
    #expect(save.ownedShipAuras.contains(save.shipAura), "\(label)")
    #expect(RarityId.allCases.allSatisfy { save.collected[$0] >= 0 }, "\(label): collected")
    let knownTalents = Set(Talents.all.map(\.id.rawValue))
    #expect(save.talents.raw.keys.allSatisfy { knownTalents.contains($0) }, "\(label): fremde Talente")
    #expect(save.talents.raw.values.allSatisfy { $0 >= 0 && $0 == $0.rounded(.down) }, "\(label): Raenge")
    for talent in Talents.all {
        #expect((save.talents.raw[talent.id.rawValue] ?? 0) <= Double(talent.maxRank), "\(label): \(talent.id)")
    }
}

@Suite("SaveSystem reconcile/migrate Robustheit")
struct SaveFuzzTests {
    @Test("der Swift-Generator erzeugt dieselben beschaedigten Payloads wie TypeScript")
    func generatorMatchesTypeScript() {
        for entry in SaveFixtures.all["fuzz"].array {
            let seed = entry["seed"].int
            #expect(malformedSave(seed) == entry["input"].revivedRaw, "Seed \(seed)")
        }
    }

    @Test("normalisiert 250 deterministische beschaedigte Payloads ohne zu werfen")
    func normalizesMalformed() {
        for seed in 1...250 {
            expectValidSave(SaveSystem.normalizeForComparison(malformedSave(seed)), "Seed \(seed)")
        }
    }

    @Test("ist fuer denselben beschaedigten Payload deterministisch")
    func deterministic() {
        let malformed = malformedSave(20_260_821)
        #expect(SaveSystem.normalizeForComparison(malformed) == SaveSystem.normalizeForComparison(malformed))
    }

    @Test("verliert bei ungueltiger Auswahl keine gueltige Standardausruestung")
    func keepsDefaultGear() {
        let save = SaveSystem.normalizeForComparison([
            "ownedShipShapes": ["star"], "ownedShipColors": ["gold"], "ownedShipAuras": ["ember"],
            "shipShape": "not-owned", "shipColor": "not-owned", "shipAura": "not-owned",
        ])

        #expect(save.ownedShipShapes.contains(Shop.defaultShipShape))
        #expect(save.ownedShipColors.contains(Shop.defaultShipColor))
        #expect(save.ownedShipAuras.contains(Shop.defaultShipAura))
        #expect(save.shipShape == Shop.defaultShipShape)
        #expect(save.shipColor == Shop.defaultShipColor)
        #expect(save.shipAura == Shop.defaultShipAura)
    }
}
