import Foundation
import Testing
@testable import IsiHuntCore

/// Port von `TalentAllocationSystem.test.ts` plus Abgleich mit TypeScript.
@Suite("TalentAllocationSystem")
struct TalentAllocationTests {
    @Test("vergibt und entfernt einzelne Raenge mit Plus und Minus")
    func plusAndMinus() throws {
        let first = TalentAllocationSystem.changeTalentRank(TalentRanks(), talentId: .reach, delta: 1, budget: 10)
        let second = TalentAllocationSystem.changeTalentRank(try #require(first), talentId: .reach, delta: 1, budget: 10)
        let removed = TalentAllocationSystem.changeTalentRank(try #require(second), talentId: .reach, delta: -1, budget: 10)

        #expect(second == [.reach: 2])
        #expect(removed == [.reach: 1])
        #expect(TalentAllocationSystem.talentPointsSpent(try #require(removed)) == 1)
    }

    @Test("begrenzt einen Build auf Budget und Maximalrang")
    func limits() {
        #expect(TalentAllocationSystem.changeTalentRank([.reach: 5], talentId: .reach, delta: 1, budget: 10) == nil)
        #expect(TalentAllocationSystem.changeTalentRank(
            [.reach: 5, .swiftness: 5], talentId: .magnetism, delta: 1, budget: 10) == nil)
        #expect(TalentAllocationSystem.normalizeTalentRanks(
            [.reach: 5, .swiftness: 5, .magnetism: 4], budget: 10) == [.reach: 5, .swiftness: 5])
    }

    @Test("entfernt den letzten Rang aus dem sparsamen Rangobjekt")
    func removesLastRank() {
        #expect(TalentAllocationSystem.changeTalentRank([.reach: 1], talentId: .reach, delta: -1, budget: 10) == TalentRanks())
        #expect(TalentAllocationSystem.changeTalentRank(TalentRanks(), talentId: .reach, delta: -1, budget: 10) == nil)
    }

    @Test("Normalisieren und Aendern entsprechen TypeScript")
    func againstTypeScript() {
        let fixture = SaveFixtures.all["talentAllocation"]

        func ranks(_ value: JSONValue) -> TalentRanks {
            var result = TalentRanks()
            for (key, entry) in value.revivedRaw!.fields {
                result.raw[key] = entry.numberValue ?? .nan
            }
            return result
        }
        func expected(_ value: JSONValue) -> TalentRanks? {
            guard value.revivedRaw != .null else { return nil }
            return ranks(value)
        }

        let normalize = fixture["normalize"].array
        #expect(normalize.count == 35)
        for entry in normalize {
            let budget = entry["budget"].optionalDouble
            let input = ranks(entry["ranks"])
            let result = budget.map { TalentAllocationSystem.normalizeTalentRanks(input, budget: $0) }
                ?? TalentAllocationSystem.normalizeTalentRanks(input)
            #expect(result == expected(entry["result"]), "normalize \(entry["ranks"]) Budget \(String(describing: budget))")
            #expect(TalentAllocationSystem.talentPointsSpent(input) == entry["spent"].int, "spent \(entry["ranks"])")
        }

        let change = fixture["change"].array
        #expect(change.count == 330)
        for entry in change {
            let budget = entry["budget"].optionalDouble
            let id = TalentId(rawValue: entry["talent"].string)!
            let input = ranks(entry["ranks"])
            let result = budget.map {
                TalentAllocationSystem.changeTalentRank(input, talentId: id, delta: entry["delta"].int, budget: $0)
            } ?? TalentAllocationSystem.changeTalentRank(input, talentId: id, delta: entry["delta"].int)
            #expect(result == expected(entry["result"]), "change \(id) \(entry["delta"].int) \(entry["ranks"])")
        }
    }
}

extension JSONValue {
    fileprivate var optionalDouble: Double? {
        if case .null = self { return nil }
        return double
    }
}
