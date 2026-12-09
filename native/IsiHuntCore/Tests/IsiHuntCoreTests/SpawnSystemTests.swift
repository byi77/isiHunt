import Foundation
import Testing
@testable import IsiHuntCore

/// Fester Generator: konstante Werte, wie `FakeRng` in `SpawnSystem.test.ts`.
private final class FakeRng: SpawnRandomSource {
    let fraction: Double
    init(_ fraction: Double = 0.5) { self.fraction = fraction }
    func realInRange(_ min: Double, _ max: Double) -> Double { 1 }
    func between(_ min: Double, _ max: Double) -> Double { min + 40 }
    func frac() -> Double { fraction }
}

/// Deterministisch UND zaehlend - nur so zeigen sich Bildratenunterschiede und
/// verschobener Zufallsverbrauch (AUDIT_2026-09-05, Befund 8 und 9).
private final class CountingRng: SpawnRandomSource {
    var draws = 0
    private var seed: UInt32 = 12345

    private func next() -> Double {
        draws += 1
        seed = seed &* 1_664_525 &+ 1_013_904_223
        return Double(seed) / 4_294_967_296
    }

    func frac() -> Double { next() }
    func realInRange(_ min: Double, _ max: Double) -> Double { min + (max - min) * next() }
    func between(_ min: Double, _ max: Double) -> Double { (min + (max - min + 1) * next()).rounded(.down) }
}

private let field = PlayfieldRect(x: 60, y: 170, width: 600, height: 990)

private func createSpawner(_ synchronized: Bool = true) -> SpawnSystem {
    SpawnSystem(rng: FakeRng(), bounds: field, modifier: .blink, obstacleMode: .penalty,
                difficultyScale: 1.4, synchronizedPositions: synchronized)
}

private func countingSpawner(_ rng: CountingRng, promotionChance: Double = 0) -> SpawnSystem {
    SpawnSystem(rng: rng, bounds: field, modifier: .none, obstacleMode: .none, difficultyScale: 1,
                synchronizedPositions: true, rarityPromotionChance: promotionChance)
}

@Suite("SpawnSystem - Duellfairness")
struct SpawnFairnessTests {
    @Test("liefert trotz unterschiedlicher Spielerbewegung dieselben Positionen")
    func samePositions() {
        let first = createSpawner().update(deltaMs: 1_000, runProgress: 0.25, activeCount: 0, playerX: 100, playerY: 250)
        let second = createSpawner().update(deltaMs: 1_000, runProgress: 0.25, activeCount: 0, playerX: 620, playerY: 1_000)
        #expect(first != nil)
        #expect(second == first)
    }

    @Test("verwirft im Duell keinen Spawn, nur weil das Feld voll ist")
    func duelKeepsFull() {
        #expect(createSpawner(true).update(deltaMs: 1_000, runProgress: 0.5, activeCount: 14, playerX: 360, playerY: 665) != nil)
    }

    @Test("setzt Spuersinn in normalen Welten nur als einstufige Aufstiegschance um")
    func promotionOneStep() {
        let spawner = SpawnSystem(rng: FakeRng(0.1), bounds: field, modifier: .blink, obstacleMode: .none,
                                  difficultyScale: 1, synchronizedPositions: false, rarityPromotionChance: 0.2)
        let spawn = spawner.update(deltaMs: 1_000, runProgress: 0, activeCount: 0, playerX: 360, playerY: 665)
        #expect(spawn?.rarity.id == .common)
    }
}

@Suite("SpawnSystem - Solo-Kapazitaetsguard")
struct SpawnCapacityTests {
    @Test("verwirft einen Spawn, wenn das Feld voll ist")
    func dropsWhenFull() {
        let spawn = createSpawner(false).update(deltaMs: 1_000, runProgress: 0.5,
                                                activeCount: GameConfig.maxActiveCollectibles, playerX: 360, playerY: 665)
        #expect(spawn == nil)
    }

    @Test("spawnt weiterhin, solange das Feld noch nicht voll ist")
    func spawnsBelowCap() {
        let spawn = createSpawner(false).update(deltaMs: 1_000, runProgress: 0.5,
                                                activeCount: GameConfig.maxActiveCollectibles - 1, playerX: 360, playerY: 665)
        #expect(spawn != nil)
    }

    @Test("verbraucht den Zufallsgenerator gleich, ob der Spawn verworfen wird oder nicht")
    func sameConsumption() {
        // Staerker als der TS-Test: dort wurde nur "wirft nicht" geprueft, weil
        // der FakeRng keinen Zaehler hat. Hier zaehlt der Generator wirklich.
        let full = CountingRng()
        let free = CountingRng()
        _ = SpawnSystem(rng: full, bounds: field).update(deltaMs: 1_000, runProgress: 0.5,
                                                         activeCount: GameConfig.maxActiveCollectibles, playerX: 360, playerY: 665)
        _ = SpawnSystem(rng: free, bounds: field).update(deltaMs: 1_000, runProgress: 0.5,
                                                         activeCount: 0, playerX: 360, playerY: 665)
        #expect(full.draws == free.draws)
    }
}

@Suite("SpawnSystem - reset")
struct SpawnResetTests {
    @Test("macht nach einem Countdown sofort wieder einen Spawn faellig")
    func resetMakesDue() {
        let spawner = createSpawner(true)
        // Ein Update mit wenig deltaMs laesst den internen Timer > 0 zurueck.
        _ = spawner.update(deltaMs: 50, runProgress: 0, activeCount: 0, playerX: 360, playerY: 665)
        #expect(spawner.update(deltaMs: 50, runProgress: 0, activeCount: 0, playerX: 360, playerY: 665) == nil)

        spawner.reset()

        #expect(spawner.update(deltaMs: 1, runProgress: 0, activeCount: 0, playerX: 360, playerY: 665) != nil)
    }
}

@Suite("SpawnSystem - Phase-5-Schwierigkeitsprofil")
struct SpawnDifficultyTests {
    @Test("erhoeht den Hindernisdruck kontrolliert mit Welt und Run-Fortschritt")
    func obstaclePressure() {
        let worlds = Worlds.all
        let start = worlds.map { SpawnRules.phase5ObstacleChance(obstacleMode: $0.obstacleMode, difficultyScale: $0.difficultyScale, runProgress: 0) }
        let end = worlds.map { SpawnRules.phase5ObstacleChance(obstacleMode: $0.obstacleMode, difficultyScale: $0.difficultyScale, runProgress: 1) }

        #expect(start[0] == 0)
        for index in 1..<start.count { #expect(start[index] > start[index - 1]) }
        for index in start.indices { #expect(end[index] >= start[index]) }
        #expect(end.last! <= GameConfig.worldObstacleMaxChance)
        #expect(SpawnRules.phase5ObstacleChance(obstacleMode: .penalty, difficultyScale: worlds.last!.difficultyScale, runProgress: 2) == end.last!)
    }

    @Test("verkleinert Sichtfenster monoton und behaelt den konfigurierten Boden")
    func lifetimeScale() {
        let scales = Worlds.all.map { SpawnRules.phase5LifetimeScale(difficultyScale: $0.difficultyScale) }
        #expect(scales[0] == 1)
        for index in 1..<scales.count { #expect(scales[index] < scales[index - 1]) }
        #expect(scales.last! >= GameConfig.worldLifetimeScaleFloor)
    }
}

@Suite("AUDIT_2026-09-05 Befund 8: Bildratenunabhaengigkeit")
struct SpawnFrameRateTests {
    @Test("spawnt bei 30, 60 und 120 fps gleich oft")
    func sameCountAtAllRates() {
        // 89 statt 90 Sekunden: ein Spawn auf 89,99 s liegt je nach Frame-Raster
        // knapp innerhalb oder ausserhalb der Runde - Randeffekt, kein Drift.
        let counts = [30.0, 60.0, 120.0].map { fps -> Int in
            let system = countingSpawner(CountingRng())
            let deltaMs = 1000 / fps
            let frames = JS.roundToInt((fps * 89_000) / 1000)
            var spawns = 0
            for frame in 0..<frames {
                if system.update(deltaMs: deltaMs, runProgress: Double(frame) / Double(frames), activeCount: 0, playerX: 360, playerY: 665) != nil {
                    spawns += 1
                }
            }
            return spawns
        }
        #expect(Set(counts).count == 1)
    }
}

@Suite("AUDIT_2026-09-05 Befund 9: gleicher Zufallsverbrauch")
struct SpawnConsumptionTests {
    @Test("zieht mit und ohne Spuersinn gleich viele Zufallszahlen")
    func sameDraws() {
        let without = CountingRng()
        let with = CountingRng()
        _ = countingSpawner(without, promotionChance: 0).update(deltaMs: 1_000, runProgress: 0, activeCount: 0, playerX: 360, playerY: 665)
        _ = countingSpawner(with, promotionChance: 0.03).update(deltaMs: 1_000, runProgress: 0, activeCount: 0, playerX: 360, playerY: 665)
        #expect(with.draws == without.draws)
    }

    @Test("laesst Spuersinn die Positionen der Folgespawns unveraendert")
    func samePositionsWithProspector() {
        let plain = countingSpawner(CountingRng(), promotionChance: 0)
        let prospector = countingSpawner(CountingRng(), promotionChance: 0.03)
        for _ in 0..<5 {
            let a = plain.update(deltaMs: 1_000, runProgress: 0, activeCount: 0, playerX: 360, playerY: 665)
            let b = prospector.update(deltaMs: 1_000, runProgress: 0, activeCount: 0, playerX: 360, playerY: 665)
            #expect(a != nil)
            #expect(b?.x == a?.x)
            #expect(b?.y == a?.y)
        }
    }

    @Test("gibt jedem Spawn eine Driftrichtung aus dem geteilten Generator mit")
    func driftAngle() {
        let first = countingSpawner(CountingRng()).update(deltaMs: 1_000, runProgress: 0, activeCount: 0, playerX: 360, playerY: 665)
        let second = countingSpawner(CountingRng()).update(deltaMs: 1_000, runProgress: 0, activeCount: 0, playerX: 360, playerY: 665)
        #expect(first != nil)
        #expect(second?.driftAngle == first?.driftAngle)
    }
}

// MARK: - Golden Master gegen den TypeScript-Code

private func optionalDouble(_ v: JSONValue) -> Double? {
    if case .null = v { return nil }
    return v.double
}

private func optionalBool(_ v: JSONValue) -> Bool? {
    if case .null = v { return nil }
    return v.bool
}

private func request(from j: JSONValue) -> SpawnRequest {
    SpawnRequest(
        x: j["x"].double, y: j["y"].double,
        kind: SpawnKind(rawValue: j["kind"].string)!,
        rarity: Rarities.byId(RarityId(rawValue: j["rarity"].string)!),
        lifetimeScale: optionalDouble(j["lifetimeScale"]),
        driftMultiplier: optionalDouble(j["driftMultiplier"]),
        blinking: optionalBool(j["blinking"]),
        obstacleMode: j["obstacleMode"].optionalString.flatMap { ObstacleMode(rawValue: $0) },
        driftAngle: j["driftAngle"].double
    )
}

@Suite("SpawnSystem gegen TypeScript")
struct SpawnGoldenTests {
    static let cases = RunFixture.json["spawn"]["cases"].array
    static var labels: [String] { cases.map { $0["label"].string } }

    @Test("Hinderniswahrscheinlichkeit und Sichtfenster-Skalierung")
    func tables() {
        let t = RunFixture.json["spawn"]["tables"]
        for row in t["obstacle"].array {
            let mode = ObstacleMode(rawValue: row["mode"].string)!
            let actual = SpawnRules.phase5ObstacleChance(obstacleMode: mode, difficultyScale: row["scale"].double, runProgress: row["progress"].double)
            #expect(actual == row["value"].double)
        }
        for row in t["lifetime"].array {
            #expect(SpawnRules.phase5LifetimeScale(difficultyScale: row["scale"].double) == row["value"].double)
        }
    }

    @Test("90 Sekunden Spawn-Entscheidungen mit echtem Phaser-Generator", arguments: labels)
    func fullRun(label: String) {
        let c = Self.cases.first { $0["label"].string == label }!
        let b = c["bounds"]
        let rng = RandomDataGenerator(seeds: c["seeds"].strings)
        let system = SpawnSystem(
            rng: rng,
            bounds: PlayfieldRect(x: b["x"].double, y: b["y"].double, width: b["width"].double, height: b["height"].double),
            modifier: WorldModifier(rawValue: c["modifier"].string)!,
            obstacleMode: ObstacleMode(rawValue: c["obstacleMode"].string)!,
            difficultyScale: c["difficultyScale"].double,
            synchronizedPositions: c["synchronizedPositions"].bool,
            rarityPromotionChance: c["promotion"].double
        )

        let deltas = c["deltas"].doubles
        let total = GameConfig.runDurationMs
        var elapsed = 0.0
        var frame = 0
        var actual: [(Int, SpawnRequest)] = []
        while elapsed < total {
            let dt = deltas[frame % deltas.count]
            elapsed += dt
            let playerX = Double(60 + (frame * 37) % 600)
            let playerY = Double(170 + (frame * 53) % 990)
            let activeCount = (frame * 7) % 17
            if let r = system.update(deltaMs: dt, runProgress: elapsed / total, activeCount: activeCount, playerX: playerX, playerY: playerY) {
                actual.append((frame, r))
            }
            frame += 1
        }

        #expect(frame == c["frames"].int)
        let expected = c["spawns"].array
        #expect(actual.count == expected.count)
        var mismatches: [String] = []
        for (a, e) in zip(actual, expected) {
            if a.0 != e["frame"].int || a.1 != request(from: e["request"]) {
                mismatches.append("Frame \(a.0): \(a.1)")
            }
        }
        #expect(mismatches.isEmpty, "\(mismatches.prefix(3))")

        let forced = c["forced"].array
        for (rarity, e) in zip(Rarities.all, forced) {
            #expect(system.forceSpawn(rarity: rarity, playerX: 100, playerY: 200) == request(from: e))
        }

        system.reset()
        let afterReset = system.update(deltaMs: 1, runProgress: 0, activeCount: 0, playerX: 360, playerY: 665)
        if case .null = c["afterReset"] {
            #expect(afterReset == nil)
        } else {
            #expect(afterReset == request(from: c["afterReset"]))
        }
        // Gleicher Endzustand heisst: auch die nicht aufgezeichneten Ziehungen stimmen.
        #expect(rng.state() == c["finalState"].string)
    }

    @Test("PlayfieldRect rechnet wie Phaser.Geom.Rectangle")
    func rectangle() {
        let r = PlayfieldRect(x: 10.5, y: 20.25, width: 333.3, height: 777.7)
        #expect(r.left == 10.5)
        #expect(r.right == 10.5 + 333.3)
        #expect(r.top == 20.25)
        #expect(r.bottom == 20.25 + 777.7)
        #expect(r.centerX == 10.5 + 333.3 / 2)
        #expect(r.centerY == 20.25 + 777.7 / 2)
    }
}
