import Foundation

/// Haengt die echte `ProgressionSystem` an die Naht des Duells.
///
/// TS ruft `ProgressionSystem.applyDailyBonus()` direkt auf; dort liest und
/// schreibt es den Modul-Spielstand. Hier laeuft dieselbe Rechnung ueber
/// `SaveSystem.update`, also mit genau einem Schreibvorgang je Bonus.
public struct ProgressionChallengeBonuses: ChallengeBonusGranting {
    private let save: SaveSystem

    public init(save: SaveSystem) {
        self.save = save
    }

    public func applyDailyBonus(coins: Int, xp: Int) -> ChallengeBonusGrant {
        grant { ProgressionSystem.applyDailyBonus(coins: Double(coins), xp: Double(xp), to: &$0) }
    }

    public func applyBotVictoryBonus(coins: Int, xp: Int) -> ChallengeBonusGrant {
        grant { ProgressionSystem.applyBotVictoryBonus(coins: Double(coins), xp: Double(xp), to: &$0) }
    }

    private func grant(_ apply: (inout SaveData) -> BonusGrantResult) -> ChallengeBonusGrant {
        var result: BonusGrantResult?
        save.update { result = apply(&$0) }
        // `update` ruft die Schliessung immer genau einmal auf.
        let granted = result!
        return ChallengeBonusGrant(
            coinsGained: granted.coinsGained, xpGained: granted.xpGained,
            levelsGained: granted.levelsGained, talentPointsGained: granted.talentPointsGained)
    }
}
