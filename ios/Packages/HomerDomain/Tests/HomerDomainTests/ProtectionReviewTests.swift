import Foundation
import Testing

@testable import HomerDomain

@Suite struct ProtectionReviewTests {
    typealias Review = ProtectionReview

    struct Input: Decodable {
        let route, kind: String
        let one, range: Bool
        let rate, low, high, price: String
    }
    struct Oracle: Decodable {
        let low, high, rate, min, max: Int
        let price, gapMin, gapMax: Int?
        let rounded: Bool
    }
    struct Vector: Decodable {
        let input: Input
        let state: String
        let example: Oracle?
    }

    @Test func sharedTermsAndDecimalExamples() throws {
        let vectors = try VectorFixtures.decode([Vector].self, fromVector: "one-article.json")
        #expect(vectors.count >= 240)
        var computed = 0
        for (i, row) in vectors.enumerated() {
            var d = Review()
            let v = row.input
            d.route = try #require(Review.Route(rawValue: v.route))
            d.kind = try #require(Review.Kind(rawValue: v.kind))
            d.one = v.one
            d.range = v.range
            d.low = v.low
            d.high = v.high
            d.rate = v.rate
            d.price = v.price
            switch d.decision {
            case .guide: #expect(row.state == "guide", "Case \(i)")
            case .check(let key): #expect(row.state == key.rawValue, "Case \(i)")
            case .example(let e):
                let a = try #require(row.example, "Case \(i)")
                #expect(row.state == "example")
                #expect(e.rate == a.rate && e.low == a.low && e.high == a.high)
                #expect(e.min == a.min && e.max == a.max && e.rounded == a.rounded)
                #expect(e.price == a.price && e.gapMin == a.gapMin && e.gapMax == a.gapMax)
                #expect((e.difference != nil) == ((e.gapMax ?? 0) > 0))
                if i == 0 {
                    #expect(e.inputs == "60¢ × 25 lb")
                    #expect(e.amount == "$15.00")
                    #expect(e.difference == "$685.00")
                }
                computed += 1
            }
        }
        #expect(computed > 140)
    }

    @Test func theQuestionRemainsUsefulWithoutAnAmountAndClearsWhenSwitching() throws {
        var d = Review()
        #expect(d.decision == .guide)
        #expect(!d.one && d.price.isEmpty && d.rate.isEmpty && d.low.isEmpty)
        for route in Review.Route.allCases {
            for kind in Review.Kind.allCases {
                d.route = route
                d.kind = kind
                for spanish in [true, false] {
                    let w = ProtectionWords(spanish: spanish)
                    let steps = route.steps.map { w[$0] }.joined(separator: " ")
                    #expect(!steps.isEmpty && !w[kind.question].isEmpty)
                    #expect(steps.contains("60") == (route == .interstate))
                    #expect(!steps.contains("72") && !steps.contains("74"))
                    #expect(!route.links.isEmpty)
                    for link in route.links {
                        let target = try #require(ProtectionWords.link(link))
                        #expect(target.scheme == "https")
                        #expect(target.host == "www.utc.wa.gov" || target.host == "www.fmcsa.dot.gov")
                    }
                }
                #expect(d.eligible == (kind == .weight && route != .unsure))
            }
        }
        d.route = .washington
        d.kind = .weight
        d.one = true
        #expect(d.decision == .check(.checkRate))
        d.rate = "72"
        d.low = "25"
        d.price = "700"
        d.range = true
        #expect(d.decision == .check(.checkHigh))
        d.high = "25.55"
        d.range = false
        #expect(d.high.isEmpty)
        guard case .example(let example) = d.decision else {
            Issue.record("Missing illustration")
            return
        }
        #expect(example.amount == "$18.00")
        d.route = .interstate
        #expect(!d.one && !d.range && d.kind == .unclear && d.price.isEmpty && d.rate.isEmpty && d.low.isEmpty)
        d.kind = .weight
        d.one = true
        d.rate = "72"
        #expect(d.decision == .check(.differentRate))
        d.kind = .replacement
        #expect(!d.eligible && d.rate.isEmpty && !d.one)
        #expect(d.decision == .guide)
    }
}
