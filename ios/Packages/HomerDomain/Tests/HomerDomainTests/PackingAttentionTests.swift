import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct PackingAttentionTests {
    private struct Examples: Decodable {
        struct Row: Decodable {
            let label, notes: String
            let expected: [String]
            init(from decoder: Decoder) throws {
                var parts = try decoder.unkeyedContainer()
                label = try parts.decode(String.self)
                notes = try parts.decode(String.self)
                expected = try parts.decode([String].self)
                #expect(parts.isAtEnd)
            }
        }
        let cases: [Row]
    }

    @Test func privateRemindersMatchTheBilingualGuide() throws {
        let data = try VectorFixtures.decode(Examples.self, fromVector: "packing-attention.json")
        #expect(data.cases.count >= 300)
        for item in data.cases {
            let reasons = PackingReason.check(item.label, notes: item.notes)
            #expect(reasons.map(\.rawValue) == item.expected, "Check \(item.label) with \(item.notes)")
        }
    }

    @Test func aNeutralAccessoryNeverHidesAnotherProduct() {
        for (kind, list) in PackingReason.lists {
            for token in list.split(separator: "|") {
                let word = String(token)
                let matches = PackingReason.check(word)
                if let kind {
                    #expect(matches.contains(kind), "\(word) missing from \(kind)")
                    #expect(PackingReason.check("lamp", notes: word).contains(kind))
                } else {
                    #expect(matches.isEmpty, "Unexpected match for \(word)")
                    #expect(PackingReason.check(word + " + gasoline") == [.chemical])
                    #expect(PackingReason.check("Gasolina y " + word) == [.chemical])
                }
            }
        }
    }

    @Test func longOrUnfamiliarNamesNeverGetAStampOfApproval() {
        let long = String(repeating: "x", count: 90_000)
        #expect(PackingReason.check(long).isEmpty)
        #expect(PackingReason.check("meds " + long + "   PROPANO") == [.chemical, .health])
        let many = String(repeating: "pesticidas, pilas, botellas y cajas ", count: 2_000)
        #expect(PackingReason.check(many + "HISSING BATTERY") == [.urgent, .chemical, .power])
        let english = PackingWords()
        let spanish = PackingWords(spanish: true)
        #expect(english[.limitations].contains("no match"))
        for reason in PackingReason.allCases {
            #expect(!reason.sources.isEmpty)
            for key in reason.sources {
                #expect(PackingWords.links[key]?.hasPrefix("https://") == true)
                #expect(english[key] != spanish[key])
            }
            #expect(english.title(reason) != spanish.title(reason))
            #expect(english.advice(reason) != spanish.advice(reason))
        }
    }
}
