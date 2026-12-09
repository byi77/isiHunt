import Foundation
import Testing
@testable import IsiHuntCore

/// Prueft `SaveData`, `SaveSystem`, Namen, Daten und Laden gegen den echten
/// TypeScript-Code (`fixtures/save.fixtures.ts`, ADR-0043).
@Suite("Spielstand gegen TypeScript")
struct SaveFixtureTests {
    private let fixture = SaveFixtures.all

    @Test("SAVE_VERSION stimmt mit dem Web-Spiel ueberein")
    func saveVersion() {
        #expect(fixture["saveVersion"].int == GameConfig.saveVersion)
    }

    @Test("Standardstand entspricht createDefaultSave()")
    func defaultSave() {
        expectSameSave(saveRaw(SaveData.makeDefault()), fixture["defaultSave"].revivedRaw, "Standardstand")
        #expect(SaveData() == SaveData.makeDefault())
    }

    @Test("reconcile/migrate: Formen, Zahlenformen und alle historischen Fassungen")
    func reconcileCases() {
        let cases = fixture["reconcile"].array
        #expect(cases.count > 300)
        for entry in cases {
            let label = entry["label"].string
            let result = SaveSystem.normalizeForComparison(entry["input"].revivedRaw)
            expectSameSave(saveRaw(result), entry["output"].revivedRaw, label)
        }
    }

    @Test("Dekodieren ist reconcile (ohne Migration)")
    func decoderIsReconcile() throws {
        for entry in fixture["reconcile"].array {
            guard let input = entry["input"].revivedRaw, case .object(let fields) = input,
                fields["version"]?.numberValue == Double(GameConfig.saveVersion)
            else { continue }
            // Bei aktueller Fassung ist migrate() == reconcile() bis auf XP auf Maximalstufe.
            let decoded = try JSONDecoder().decode(SaveData.self, from: JSONEncoder().encode(input))
            var expected = SaveSystem.normalizeForComparison(input)
            if decoded.level >= Balance.shared.maxLevel { expected.xp = decoded.xp }
            #expect(decoded == expected, "\(entry["label"].string)")
        }
    }

    @Test("migrate rechnet jede Stufe der eingefrorenen XP-Kurven wie TypeScript")
    func migrationSweep() {
        let sweep = fixture["migrationSweep"].array
        #expect(sweep.count == 7 * 100 * 2)
        for entry in sweep {
            let version = entry["version"].int
            let level = entry["level"].int
            let input: RawJSON = [
                "version": .number(Double(version)), "level": .number(Double(level)),
                "xp": .number(entry["xp"].double), "coins": 25,
                "talentPoints": .number(entry["talentPoints"].double),
            ]
            let result = SaveSystem.normalizeForComparison(input)
            let expected = entry["result"]
            #expect(result.level == expected["level"].int, "v\(version) Level \(level)")
            #expect(result.xp == expected["xp"].int, "v\(version) Level \(level) xp")
            #expect(result.coins == expected["coins"].int, "v\(version) Level \(level) coins")
            #expect(result.talentPoints == expected["talentPoints"].int, "v\(version) Level \(level) tp")
        }
    }

    @Test("250 beschaedigte Staende aus dem Fuzz-Test ergeben dieselben Staende")
    func fuzz() {
        let cases = fixture["fuzz"].array
        #expect(cases.count == 250)
        for entry in cases {
            let result = SaveSystem.normalizeForComparison(entry["input"].revivedRaw)
            expectSameSave(saveRaw(result), entry["output"].revivedRaw, "Fuzz \(entry["seed"].int)")
        }
    }

    @Test("Number(value) fuer alle Eingabeformen")
    func numberForms() {
        for entry in fixture["numberForms"].array {
            let have = RawJSON.toNumber(entry["input"].revivedRaw)
            let want = entry["number"].revivedRaw?.numberValue ?? .nan
            let same = have.isNaN ? want.isNaN : have == want
            #expect(same, "Number(\(entry["input"])) = \(have), erwartet \(want)")
        }
    }

    @Test("Spielernamen bereinigen und pruefen")
    func names() {
        for entry in fixture["names"].array {
            let raw = entry["raw"].string
            #expect(PlayerName.sanitize(raw) == entry["sanitized"].string, "sanitize(\(raw))")
            #expect(PlayerName.isValid(raw) == entry["valid"].bool, "isValid(\(raw))")
            #expect(PlayerName.isValid(raw, minimumLength: 3) == entry["valid3"].bool, "isValid3(\(raw))")
        }
    }

    @Test("ISO-Daten wie Date.parse und toISOString")
    func dates() {
        let timeZoneFree = fixture["dates"].array.filter { entry in
            // Altformate, die nur V8 liest (siehe JSDate): nicht Teil des Vertrags.
            !JSDateLegacyForms.contains(entry["text"].string)
        }
        #expect(timeZoneFree.count > 30)
        for entry in timeZoneFree {
            let text = entry["text"].string
            let parsed = JSDate.parse(text)
            #expect(parsed == entry["ms"].saveOptionalDouble, "parse(\(text))")
            if let parsed {
                #expect(JSDate.isoString(ms: parsed) == entry["iso"].optionalString, "iso(\(text))")
            }
        }
    }

    @Test("load() und Persistenz fuer jeden Speicherzustand")
    func load() {
        for entry in fixture["load"].array {
            let label = entry["label"].string
            let (system, storage) = makeTestSaveSystem(
                entry["stored"].optionalString.map { [GameConfig.saveKey: $0] } ?? [:])
            let loaded = system.load()
            expectSameSave(saveRaw(loaded), entry["loaded"].revivedRaw, "\(label): geladen")

            let persisted = try! storage.read(GameConfig.saveKey)
            let expected = entry["persisted"]
            if case .object(let fields) = expected, case .string(let text)? = fields["$raw"] {
                #expect(persisted == text, "\(label): unlesbarer Stand bleibt stehen")
            } else if case .null = expected {
                // Nichts geschrieben: Der Speicher haelt weiter, was vorher drin stand.
                #expect(persisted == entry["stored"].optionalString, "\(label): nichts geschrieben")
            } else {
                let parsed = persisted.flatMap { try? RawJSON.parse($0) }
                expectSameSave(parsed ?? .null, expected.revivedRaw, "\(label): geschrieben")
            }

            let backup = try! storage.read(SaveConfig.legacySaveBackupKey).flatMap { try? RawJSON.parse($0) }
            #expect(backup == entry["backup"].revivedRaw.flatMap { $0 == .null ? nil : $0 }, "\(label): Sicherung")
        }
    }

    @Test("adoptRemote und adoptProfileProgress mischen Besitz und Marken wie TypeScript")
    func adopt() {
        for entry in fixture["adopt"].array {
            let label = entry["label"].string
            let local = try! RawJSON.object(entry["local"].revivedRaw!.fields).stringified()
            let (system, _) = makeTestSaveSystem([GameConfig.saveKey: local])
            let remote = entry["remote"].revivedRaw!
            let result: SaveData
            if entry["profile"].bool {
                result = system.adoptProfileProgress(remote)
            } else {
                result = system.adoptRemote(
                    remote, cloudId: "cloud-1", resetDetected: entry["resetDetected"].bool,
                    accessToken: entry["accessToken"].optionalString,
                    cloudUpdatedAt: entry["cloudUpdatedAt"].optionalString)
            }
            expectSameSave(saveRaw(result), entry["result"].revivedRaw, label)
            #expect(system.getCloudAccessToken() == entry["token"].optionalString, "\(label): Token")
        }
    }

    @Test("Testprofil an- und abschalten")
    func testProfile() {
        let expected = fixture["testProfile"]
        let (system, _) = makeTestSaveSystem()
        system.update { data in
            data.level = 30
            data.coins = 5000
            data.totalRuns = 120
            data.totalCoinsEarned = 7
            data.pendingDailyKey = "k"
            data.pendingDailyEventId = "e"
            data.pendingDailyCoins = 5
            data.pendingDailyScore = 6
            data.cloudId = "cloud-x"
            data.talents = [.reach: 2]
        }
        expectSameSave(saveRaw(system.load()), expected["before"].revivedRaw, "vorher")
        let enabled = system.enableTestProfile()
        expectSameSave(saveRaw(enabled!), expected["enabled"].revivedRaw, "Testprofil")
        #expect(system.isTestProfileActive() == expected["active"].bool)
        let restored = system.disableTestProfile()
        expectSameSave(saveRaw(restored!), expected["restored"].revivedRaw, "wiederhergestellt")
        #expect(system.isTestProfileActive() == expected["activeAfter"].bool)
    }
}

/// ISO-fremde Formen aus `dateSamples()`, die V8 trotzdem liest.
private let JSDateLegacyForms: Set<String> = [
    "2026-8-17", "2026-08-17T10", "2026-08-17T10:00:00+0200", " 2026-08-17", "2026-08-17 ", "12345",
    "2026-08-17t10:00:00z", "2026-08-17T10:00:00.123456Z", "2026-08-17T10:00Z",
]

extension JSONValue {
    var saveOptionalDouble: Double? {
        if case .null = self { return nil }
        return double
    }
}
