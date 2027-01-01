import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct BidPriceTests {
    private struct Example: Decodable {
        struct Input: Decodable {
            let base: Int?
            let charges: [[Int]]
            var price: BidPrice { BidPrice(base: base, charges: charges.map { ($0[0], $0[1]) }) }
        }
        let label: String
        let a: Input
        let b: Input
        let quoted: Int?
        let known: [Int]?
        let shape: String
        let reverses: Bool
    }

    @Test func checkIntervalsAgainstBrowserExamplesAndSwapBothSides() throws {
        let samples = try VectorFixtures.decode([Example].self, fromVector: "bid-prices.json")
        #expect(samples.count == 25)
        for s in samples {
            let a = s.a.price
            let b = s.b.price
            let d = BidDifference(a, b)
            #expect(d.shape.rawValue == s.shape, "\(s.label)")
            #expect(d.quoted == s.quoted && d.reverses == s.reverses, "\(s.label)")
            #expect(d.known.map { [$0.lowerBound, $0.upperBound] } == s.known, "\(s.label)")
            let r = BidDifference(b, a)
            #expect(d.reverses == r.reverses)
            #expect(r.known == d.known.map { (-$0.upperBound)...(-$0.lowerBound) })
            if s.a.base == 0 { #expect(a.base == 0 && a.subtotal == nil) }
        }
        let d = BidDifference(BidPrice(base: 485000, charges: []), BidPrice(base: 428000, charges: [(65000, 110000)]))
        #expect(d.quoteText == "B is $570.00 lower")
        #expect(d.knownText == "B is $80.00–$530.00 higher")
        #expect(BidPrice(base: Int.max, charges: []).subtotal == nil)
        #expect(BidPrice(base: 1, charges: [(Int.min, Int.max)]).subtotal == nil)
        #expect(BidPrice(base: Int.min, charges: [(1, 1)]).subtotal == nil)
        #expect(BidPrice(base: 1, charges: [(0, 0)]).additionsLabel.contains("$0.00"))
        #expect(BidPrice(base: 1, charges: []).additionsLabel == "None priced")
    }

    @Test func exhaustEveryCentInSmallIntervals() {
        var covered = 0
        for a in 1...9 {
            for b in 1...9 {
                for x in 0...6 {
                    for y in 0...6 {
                        var amounts = Set<Int>()
                        for left in a...(a + x) {
                            for right in b...(b + y) { amounts.insert(right - left) }
                        }
                        let d = BidDifference(
                            BidPrice(base: a, charges: [(0, x)]), BidPrice(base: b, charges: [(0, y)]))
                        let overlap = [BidDifference.Shape.overlaps, .touches, .equal, .sameRange].contains(d.shape)
                        let reversed =
                            (a < b && amounts.allSatisfy { $0 < 0 }) || (a > b && amounts.allSatisfy { $0 > 0 })
                        if d.known?.lowerBound != amounts.min() || d.known?.upperBound != amounts.max()
                            || overlap != amounts.contains(0) || reversed != d.reverses
                        {
                            Issue.record("Intervals \(a), \(x) against \(b), \(y)")
                        }
                        covered += 1
                    }
                }
            }
        }
        #expect(covered == 3969)
    }
}
