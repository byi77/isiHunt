import Foundation

/// Steuert, wann und wo Relikte auftauchen - Port von `src/systems/SpawnSystem.ts`.
///
/// Zwei Regeln machen den Run spielbar statt zufaellig:
/// 1. Ramping - gegen Ende des Runs spawnt es dichter (Endspurt-Gefuehl).
/// 2. Mindestabstand zur Figur - nichts erscheint direkt unter dem Finger,
///    sonst waeren seltene Relikte reines Glueck statt Reaktion.
///
/// ## Warum der Zufall hier streng getaktet ist
///
/// Im Duell spielen beide Spieler denselben Seed und muessen dieselbe Abfolge
/// von Relikten sehen. Das gelingt nur, wenn der Zufallsgenerator
/// **unabhaengig vom Spielverlauf** verbraucht wird:
///
/// - **Volles Feld darf den Takt nicht anhalten.** Der Takt laeuft weiter und
///   ein faelliger Spawn faellt bei vollem Feld einfach aus.
/// - **Die Positionssuche darf nicht frueh abbrechen.** Je nach Figurposition
///   unterschiedlich viele Zufallszahlen zu ziehen liesse die Generatoren
///   beider Spieler auseinanderlaufen. Es werden immer alle Kandidaten gezogen.

/// Achsenparalleles Rechteck - die reine Rechnung von `Phaser.Geom.Rectangle`,
/// die `SpawnSystem` braucht (CLAUDE.md Regel 6).
public struct PlayfieldRect: Sendable, Equatable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var left: Double { x }
    public var right: Double { x + width }
    public var top: Double { y }
    public var bottom: Double { y + height }
    // Genau wie Phaser: `x + width / 2`, nicht `x + width * 0.5` - beides ist
    // bei Doubles gleich, die Schreibweise folgt der Quelle.
    public var centerX: Double { x + width / 2 }
    public var centerY: Double { y + height / 2 }
}

/// Die drei Ziehungen, die `SpawnSystem` braucht. Als Protokoll, damit Tests
/// einen zaehlenden oder festen Generator einsetzen koennen wie in TS
/// (`FakeRng as never`); im Spiel steht der echte `RandomDataGenerator` dahinter.
public protocol SpawnRandomSource: AnyObject {
    func frac() -> Double
    func realInRange(_ min: Double, _ max: Double) -> Double
    func between(_ min: Double, _ max: Double) -> Double
}

extension RandomDataGenerator: SpawnRandomSource {}

public enum SpawnKind: String, Sendable, Equatable {
    case collectible, obstacle
}

public struct SpawnRequest: Sendable, Equatable {
    public var x: Double
    public var y: Double
    public var kind: SpawnKind
    public var rarity: RarityDef
    public var lifetimeScale: Double?
    public var driftMultiplier: Double?
    public var blinking: Bool?
    /// Nie `.none` - TS: `Exclude<ObstacleMode, 'none'>`.
    public var obstacleMode: ObstacleMode?
    /// Driftrichtung in Radiant, aus dem geteilten Generator gezogen, damit
    /// dieselben Relikte bei beiden Duellanten in dieselbe Richtung treiben.
    public var driftAngle: Double
}

public enum SpawnRules {
    /// Hinderniswahrscheinlichkeit aus Welt, Schwierigkeit und Run-Fortschritt.
    public static func phase5ObstacleChance(
        obstacleMode: ObstacleMode, difficultyScale: Double, runProgress: Double
    ) -> Double {
        if obstacleMode == .none { return 0 }
        let progress = Swift.min(1, Swift.max(0, runProgress))
        let baseChance = GameConfig.worldObstacleBaseChance
            + (GameConfig.worldObstacleEndChance - GameConfig.worldObstacleBaseChance) * progress
        return Swift.min(GameConfig.worldObstacleMaxChance, baseChance * difficultyScale)
    }

    /// Sichtfenster-Skalierung der Phase-5-Schwierigkeit vor Welt-Sonderregeln.
    public static func phase5LifetimeScale(difficultyScale: Double) -> Double {
        Swift.max(
            GameConfig.worldLifetimeScaleFloor,
            1 - (difficultyScale - 1) * GameConfig.worldLifetimeScalePerDifficulty
        )
    }

    /// `rollRarity` aus `Rarities`, aber ueber das Protokoll statt den
    /// konkreten Generator. Eine Ziehung, gleiche Rechnung - die Golden-Fixtures
    /// belegen, dass beide dasselbe liefern.
    static func rollRarity(_ rng: SpawnRandomSource) -> RarityDef {
        let all = Rarities.all
        let total = all.reduce(0.0) { $0 + $1.weight }
        var ticket = rng.frac() * total
        for rarity in all {
            ticket -= rarity.weight
            if ticket <= 0 { return rarity }
        }
        // Nur bei Fliesskomma-Rundung am Rand erreichbar.
        return all[0]
    }

    /// Weltbonus und Spuersinn foerdern jeweils nur um eine Stufe, damit ein
    /// Talent keine direkte Legendary-Garantie erzeugt.
    static func promoted(_ id: RarityId) -> RarityId? {
        switch id {
        case .poor: .common
        case .common: .uncommon
        case .uncommon: .rare
        case .rare: .epic
        case .epic: .legendary
        case .legendary: nil
        }
    }
}

public final class SpawnSystem {
    private var timerMs = 0.0

    private let rng: SpawnRandomSource
    private let bounds: PlayfieldRect
    /// Regel der Runde (`ArenaRule`), nicht die fruehere Eigenheit der Welt.
    private let modifier: WorldModifier
    private let obstacleMode: ObstacleMode
    private let difficultyScale: Double
    /// Duelle brauchen wirklich dieselben Positionen. Im Solo-Modus wird ein
    /// Spawn vom Spieler ferngehalten; im Duell darf die Position dagegen nicht
    /// vom Bewegungsverlauf des vorherigen Spielers abhaengen.
    private let synchronizedPositions: Bool
    /// Zusatzchance aus Spuersinn-Talent und Weltbeute (`WorldDef.lootPromotion`).
    private let rarityPromotionChance: Double

    public init(
        rng: SpawnRandomSource,
        bounds: PlayfieldRect,
        modifier: WorldModifier = .none,
        obstacleMode: ObstacleMode = .none,
        difficultyScale: Double = 1,
        synchronizedPositions: Bool = false,
        rarityPromotionChance: Double = 0
    ) {
        self.rng = rng
        self.bounds = bounds
        self.modifier = modifier
        self.obstacleMode = obstacleMode
        self.difficultyScale = difficultyScale
        self.synchronizedPositions = synchronizedPositions
        self.rarityPromotionChance = rarityPromotionChance
    }

    /// - Parameter runProgress: 0 bei Start, 1 am Ende des Runs.
    /// - Returns: Ein Spawn oder nil, wenn gerade keiner faellig ist oder das
    ///   Feld voll war. Der Zufallsgenerator wird in beiden Faellen gleich verbraucht.
    public func update(
        deltaMs: Double, runProgress: Double, activeCount: Int, playerX: Double, playerY: Double
    ) -> SpawnRequest? {
        timerMs -= deltaMs
        if timerMs > 0 { return nil }

        let ramp = PhaserMath.linear(1, GameConfig.spawnRampFactor, PhaserMath.clamp(runProgress, 0, 1))
        // `+=` statt `=`: Der Timer steht hier auf einem negativen Rest - dem
        // Teil des Frames, der ueber die Faelligkeit hinausging. Wuerde er
        // verworfen, hinge die Spawn-Zahl pro Run an der Bildrate.
        timerMs += GameConfig.spawnIntervalMs * ramp
            * rng.realInRange(GameConfig.spawnIntervalJitterMin, GameConfig.spawnIntervalJitterMax)

        // Bewusst VOR der Kapazitaetspruefung: der Verbrauch muss gleich bleiben,
        // auch wenn der Spawn gleich verworfen wird.
        let position = findPosition(playerX: playerX, playerY: playerY)
        let rarity = rollWorldRarity()

        // Immer gezogen, auch fuer Hindernisse, die nicht driften.
        let driftAngle = rng.realInRange(0, Double.pi * 2)

        let obstacleRoll = rng.frac()
        let scaledObstacleChance = SpawnRules.phase5ObstacleChance(
            obstacleMode: obstacleMode, difficultyScale: difficultyScale, runProgress: runProgress
        )

        // Im Duell darf ein langsamerer erster Spieler den Spawn-Plan nicht durch
        // ein volles Feld veraendern.
        if activeCount >= GameConfig.maxActiveCollectibles && !synchronizedPositions { return nil }

        if obstacleRoll < scaledObstacleChance {
            return SpawnRequest(
                x: position.x, y: position.y, kind: .obstacle, rarity: rarity,
                lifetimeScale: nil, driftMultiplier: nil, blinking: nil,
                obstacleMode: obstacleMode == .none ? nil : obstacleMode,
                driftAngle: driftAngle
            )
        }

        let worldLifetimeScale = SpawnRules.phase5LifetimeScale(difficultyScale: difficultyScale)
        let modifierScale: Double = switch modifier {
        case .rareBonus: GameConfig.worldRareLifetimeScale
        case .shortLived: GameConfig.worldShortLifetimeScale
        default: 1
        }
        return SpawnRequest(
            x: position.x, y: position.y, kind: .collectible, rarity: rarity,
            lifetimeScale: modifierScale * worldLifetimeScale,
            driftMultiplier: modifier == .inertia ? GameConfig.worldDriftMultiplier : 1,
            blinking: modifier == .blink,
            obstacleMode: nil,
            driftAngle: driftAngle
        )
    }

    /// Erzwingt einen Spawn - fuer Debug-Tasten und spaetere Ereignisse.
    public func forceSpawn(rarity: RarityDef, playerX: Double, playerY: Double) -> SpawnRequest {
        let position = findPosition(playerX: playerX, playerY: playerY)
        return SpawnRequest(
            x: position.x, y: position.y, kind: .collectible, rarity: rarity,
            lifetimeScale: nil, driftMultiplier: nil, blinking: nil, obstacleMode: nil,
            driftAngle: rng.realInRange(0, Double.pi * 2)
        )
    }

    private func rollWorldRarity() -> RarityDef {
        let rarity = SpawnRules.rollRarity(rng)
        let promotionChance = Swift.min(
            1,
            (modifier == .rareBonus ? GameConfig.worldRarePromotionChance : 0)
                + Swift.max(0, rarityPromotionChance)
        )
        // Die Zufallszahl wird IMMER gezogen, auch bei Chance 0. Sonst
        // verschiebt schon ein einzelner Spuersinn-Rang den gesamten weiteren
        // Zufallsverbrauch: die beiden Duellanten spielten verschiedene Runden.
        let promotionRoll = rng.frac()
        if promotionChance <= 0 || promotionRoll >= promotionChance { return rarity }

        guard let promotedId = SpawnRules.promoted(rarity.id) else { return rarity }
        // Die Tabelle gibt es schon in `Rarities`; hier wird nur nachgeschlagen,
        // damit keine zweite Balancing-Tabelle entsteht.
        return Rarities.byId(promotedId)
    }

    /// Zieht eine feste Anzahl Kandidaten und nimmt den ersten mit genug Abstand
    /// zur Figur; sonst den letzten - lieber ein naher Spawn als ein Frame, in dem
    /// nichts erscheint. Alle Kandidaten werden gezogen, auch wenn der erste
    /// schon passt (siehe Dateikopf).
    private func findPosition(playerX: Double, playerY: Double) -> (x: Double, y: Double) {
        var chosen: (x: Double, y: Double)?
        var last = (x: bounds.centerX, y: bounds.centerY)
        let referenceX = synchronizedPositions ? bounds.centerX : playerX
        let referenceY = synchronizedPositions ? bounds.centerY : playerY

        for _ in 0..<GameConfig.spawnPositionCandidates {
            let candidate = (
                x: rng.between(bounds.left, bounds.right),
                y: rng.between(bounds.top, bounds.bottom)
            )
            last = candidate

            if chosen == nil,
               hypot(candidate.x - referenceX, candidate.y - referenceY) >= GameConfig.spawnMinDistanceToPlayer {
                chosen = candidate
            }
        }

        return chosen ?? last
    }

    public func reset() {
        timerMs = 0
    }
}
