import Foundation
import Testing
@testable import IsiHuntCore

private func decode(_ json: String) -> PackageJSON {
    try! JSONDecoder().decode(PackageJSON.self, from: Data(json.utf8))
}

@Suite("RewardPackageSystem")
struct RewardPackageSystemTests {
    @Test("akzeptiert nur whitelisted Grants")
    func whitelist() {
        let result = RewardPackageSystem.validateRewardPackage(decode("""
            {"version":1,"grants":[
              {"type":"coins","amount":500},
              {"type":"cosmetic_grant","cosmeticType":"ship_color","cosmeticId":"sunset"},
              {"type":"xp_run_boost","factor":1.5,"applications":2}]}
            """))
        guard case .valid(let package) = result else {
            Issue.record("gueltiges Paket abgelehnt: \(result)")
            return
        }
        #expect(package.grants.count == 3)
    }

    @Test("weist freie Save-Patches und ungueltige Mengen zurueck")
    func rejects() {
        let patch = RewardPackageSystem.validateRewardPackage(decode(
            #"{"version":1,"grants":[{"type":"save_patch","path":"coins","value":999999}]}"#))
        #expect(patch == .invalid("unknown_grant_type"))
        let tooMany = RewardPackageSystem.validateRewardPackage(decode(
            #"{"version":1,"grants":[{"type":"coins","amount":100001}]}"#))
        #expect(tooMany == .invalid("invalid_coin_grant"))
    }
}

@Suite("RewardPackageSystem gegen TypeScript")
struct RewardPackageGoldenTests {
    private static let part = ProgressionFixture.shared.rewardPackage

    @Test("Grenzen stimmen mit config/rewardCodes.ts ueberein")
    func constants() {
        let c = Self.part.constants
        #expect(RewardCodes.maxCoins == c.maxCoins)
        #expect(RewardCodes.maxLevel == c.maxLevel)
        #expect(RewardCodes.maxBoostApplications == c.maxBoostApplications)
        #expect(RewardCodes.xpFactors == c.xpFactors)
    }

    /// Das Ergebnis in der Form, die TS als JSON liefert.
    private func jsonShape(_ result: RewardPackageValidation) throws -> JSONValue {
        switch result {
        case .invalid(let error):
            return .object(["ok": .bool(false), "error": .string(error)])
        case .valid(let package):
            let data = try JSONEncoder().encode(package)
            return .object(["ok": .bool(true), "value": try JSONDecoder().decode(JSONValue.self, from: data)])
        }
    }

    @Test("Antwort auf ueber 100 gueltige und ungueltige Pakete")
    func cases() throws {
        #expect(Self.part.cases.count > 100)
        var valid = 0
        var invalid = 0
        for (index, entry) in Self.part.cases.enumerated() {
            let actual = try jsonShape(RewardPackageSystem.validateRewardPackage(entry.input))
            #expect(actual == entry.result, "Fall \(index): \(entry.input)")
            if case .object(let o) = entry.result, o["ok"] == .bool(true) { valid += 1 } else { invalid += 1 }
        }
        #expect(valid >= 4)
        #expect(invalid >= 80)
    }
}
