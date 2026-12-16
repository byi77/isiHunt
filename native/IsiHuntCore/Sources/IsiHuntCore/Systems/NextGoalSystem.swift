import Foundation

public enum NextGoalKind: String, Codable, Sendable {
    case talent, world, shop, daily, run
}

public struct NextGoal: Codable, Sendable, Equatable {
    public let kind: NextGoalKind
    /// Kurze Aussage, die direkt unter dem Ergebnis stehen kann.
    public let title: String
    /// Erklaert, was der Spieler als Naechstes tun kann.
    public let detail: String
    /// Optionaler Fortschritt fuer spaetere Balken oder Tests.
    public let current: Int?
    public let target: Int?
}

/// Eine kaufbare Schiffsform, soweit das naechste Ziel sie braucht.
///
/// Die Formen selbst liegen in `config/shop.ts` und gehoeren zum Shop-Port;
/// bis der fertig ist, reicht der Aufrufer die Liste herein.
public struct ShapeOffer: Codable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let cost: Int

    public init(id: String, name: String, cost: Int) {
        self.id = id
        self.name = name
        self.cost = cost
    }
}

/// Leitet genau ein naechstes Ziel aus dem gemeinsamen Spielstand ab - Port
/// von `src/systems/NextGoalSystem.ts`.
///
/// Ergebnis-, Menue- und Profilansichten duerfen keine eigene Ziel-Logik
/// entwickeln. Dieses Modul kennt nur die verfuegbaren Fortschrittsquellen und
/// liefert eine kurze, handlungsorientierte Aussage fuer die Oberflaeche.
public enum NextGoalSystem {
    /// Wie nah (in Leveln) eine Welt sein muss, damit sie vor dem Shop erscheint.
    private static let nearWorldMaxMissingLevels = 2

    private struct TalentTarget {
        let name: String
        let nextRank: Int
        let missingPoints: Int
    }

    private static func nextTalentTarget(_ save: SaveData) -> TalentTarget? {
        // Kleinster naechster Rang; bei Gleichstand der frueheste Eintrag
        // (die Sortierung in TS ist stabil).
        var best: TalentTarget?
        for talent in Talents.all {
            let currentRank = save.talents[talent.id] ?? 0
            guard currentRank < talent.maxRank else { continue }
            let target = TalentTarget(
                name: talent.name,
                nextRank: currentRank + 1,
                missingPoints: Swift.max(0, 1 - save.talentPoints)
            )
            if best == nil || target.nextRank < best!.nextRank { best = target }
        }
        return best
    }

    private static func nextWorldTarget(_ save: SaveData) -> (name: String, level: Int, missingLevels: Int)? {
        // Der Spieler waehlt Stufen, keine Welten (Arena, N-16) - das Ziel
        // nennt deshalb die Stufennummer statt des Weltnamens.
        guard let stage = ArenaStage.nextLocked(level: save.level) else { return nil }
        let level = ArenaStage.unlockLevel(stage)
        return (ArenaStage.name(stage), level, Swift.max(0, level - save.level))
    }

    private static func nextShopTarget(
        _ save: SaveData, _ shapes: [ShapeOffer]
    ) -> (name: String, cost: Int, missingCoins: Int)? {
        var cheapest: ShapeOffer?
        for shape in shapes where !save.ownedShipShapes.contains(shape.id) {
            if cheapest == nil || shape.cost < cheapest!.cost { cheapest = shape }
        }
        guard let shape = cheapest else { return nil }
        return (shape.name, shape.cost, Swift.max(0, shape.cost - save.coins))
    }

    /// Liefert genau eine Prioritaet:
    ///
    /// 1. Ein Talent, das sofort gekauft werden kann.
    /// 2. Der naechste Talent-Rang.
    /// 3. Ein nahe liegendes naechstes Gebiet bzw. eine kaufbare Form.
    /// 4. Ein stabiler Tages-/Run-Fallback, wenn die sichtbaren Systeme fertig sind.
    ///
    /// Es gibt keine versteckten Talentvoraussetzungen. Die Reihenfolge dient
    /// nur der Darstellung und aendert weder Kaufregeln noch Freischaltungen.
    public static func getNextGoal(_ save: SaveData, shapes: [ShapeOffer]) -> NextGoal {
        if let talent = nextTalentTarget(save) {
            if talent.missingPoints == 0 {
                return NextGoal(
                    kind: .talent,
                    title: "Talent bereit: \(talent.name)",
                    detail: "Rang \(talent.nextRank) jetzt fuer 1 Talentpunkt kaufen.",
                    current: save.talentPoints,
                    target: 1
                )
            }
            return NextGoal(
                kind: .talent,
                title: "Noch 1 Talentpunkt bis \(talent.name)",
                detail: talent.nextRank == 1
                    ? "Dein erstes Talent: Spiele weiter, dann kannst du \(talent.name) freischalten."
                    : "Level weiter, dann kannst du Rang \(talent.nextRank) kaufen.",
                current: save.talentPoints,
                target: 1
            )
        }

        let world = nextWorldTarget(save)
        if let world, world.missingLevels <= nearWorldMaxMissingLevels {
            return NextGoal(
                kind: .world,
                title: "Noch \(world.missingLevels) Level bis \(world.name)",
                detail: "Spiele weiter, um Level \(world.level) zu erreichen und die Stufe zu oeffnen.",
                current: save.level,
                target: world.level
            )
        }

        if let shop = nextShopTarget(save, shapes) {
            if shop.missingCoins == 0 {
                return NextGoal(
                    kind: .shop,
                    title: "Neue Form bereit: \(shop.name)",
                    detail: "Oeffne den Shop und probiere deine neue Schiffsform aus.",
                    current: save.coins,
                    target: shop.cost
                )
            }
            return NextGoal(
                kind: .shop,
                title: "Noch \(Achievements.formatGerman(Double(shop.missingCoins))) Coins bis \(shop.name)",
                detail: "Jeder Run bringt dich der naechsten Form naeher.",
                current: save.coins,
                target: shop.cost
            )
        }

        if let world {
            return NextGoal(
                kind: .world,
                title: "Noch \(world.missingLevels) Level bis \(world.name)",
                detail: "Spiele weiter, um Level \(world.level) zu erreichen.",
                current: save.level,
                target: world.level
            )
        }

        if save.level >= Balance.shared.maxLevel {
            return NextGoal(
                kind: .daily,
                title: "Naechstes Ziel: der Tageslauf",
                detail: "Hol dir heute die zusaetzliche Belohnung und verbessere deinen Tagesrekord.",
                current: nil,
                target: nil
            )
        }

        return NextGoal(
            kind: .run,
            title: "Naechstes Ziel: noch ein Run",
            detail: "Jeder Run bringt XP, Coins und neue Chancen auf seltene Relikte.",
            current: nil,
            target: nil
        )
    }
}
