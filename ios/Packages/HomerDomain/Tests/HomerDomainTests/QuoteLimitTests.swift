import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct QuoteLimitTests {
    private func assess(_ raw: QuoteExtraction) -> QuoteRiskAssessment {
        QuoteRiskAssessor.assessQuoteRisk(
            quote: raw, verifiedFactPaths: ["total", "deposit", "lineItems[0]", "lineItems[1]"],
            vendorRegistration: nil, inventoryMatch: nil)
    }

    @Test func depositChecksExplainThresholdAndExtremeShares() {
        let examples: [(Int, String?)] = [
            (0, nil), (19999, nil), (20000, nil), (20001, "just over 20%"), (20499, "just over 20%"), (20500, "21%"),
            (99999, "nearly"), (100000, "100%"), (100001, "exceeds"),
        ]
        for (charge, words) in examples {
            let result = assess(makeQuote(totalCents: 100000, depositCents: charge))
            let review = result.flags.first { $0.rule == .highDeposit }
            if let words { #expect(review?.explanation.contains(words) == true) } else { #expect(review == nil) }
        }
        let several = [
            makeQuote(totalCents: 0, depositCents: 20),
            makeQuote(totalCents: 10, depositCents: Int.min),
            makeQuote(totalCents: Int.max, depositCents: 12_121_212),
            quoteNumbersFixture(total: quotePrice(100), deposit: quotePrice(40, nil, "CAD")),
        ]
        for quote in several {
            let result = assess(quote)
            #expect(!result.flags.contains { $0.rule == .highDeposit })
            #expect(result.checkNotes.contains { $0.rule == .highDeposit })
        }
    }

    @Test func lineArithmeticRequiresValidIndependentAmounts() {
        for items in [
            [quoteCharge("Freight", 200, "Freight $2.00", "EUR")],
            [quoteCharge("Credit", Int.min, "Return"), quoteCharge("Travel", Int.min, "Wages")],
            [quoteCharge("Travel", 123, "Travel $1.23"), quoteCharge("Travel", 123, " Travel   $1.23 ")],
            [quoteCharge("Travel", Int.max, "Travel"), quoteCharge("Labor", Int.max, "Wages")],
        ] {
            let result = assess(quoteNumbersFixture(total: quotePrice(70_000), items: items))
            #expect(!result.flags.contains { $0.rule == .lineItemsDontAddUp })
            #expect(result.checkNotes.contains { $0.rule == .lineItemsDontAddUp })
        }
    }
    @Test func volumeAnalysisUsesOnlySupportedFactsAndFiniteBounds() {
        let raw = makeQuote(quoteType: .nonbinding, totalCents: 100_000, estimatedVolumeCuFt: 100)
        func compare(_ keys: Set<String>, _ low: Double = 110, _ high: Double = 120) -> QuoteAnalysisCostRange? {
            let item = InventoryItemSummary(
                label: "Furniture", category: .furniture, quantity: 1,
                volumeRange: VolumeRange(lowCuFt: low, highCuFt: high, confidence: nil, method: nil), weightRange: nil)
            return QuoteAnalysisWiring.computeAnalysis(
                effectiveExtraction: .init(extraction: raw, verifiedFactPaths: keys), vendorRegistration: nil,
                householdItems: [item]
            ).costRange
        }
        let valid: Set<String> = ["estimatedVolumeCuFt", "total"]
        #expect(compare([]) == nil)
        #expect(compare(["estimatedVolumeCuFt"]) == nil)
        #expect(compare(["total"])?.method == "nonbinding_plus_30pct")
        #expect(compare(valid)?.high.amountCents == 115_000)
        for (lower, upper): (Double, Double) in [
            (-1, 2), (4, 3), (.nan, 2), (1, .infinity), (1, Double.greatestFiniteMagnitude), (1e7, 1e7),
        ] {
            #expect(compare(valid, lower, upper)?.method == "nonbinding_plus_30pct")
        }
    }
    @Test func halfCentAndLargeRatiosStayBounded() {
        func cost(_ q: QuoteExtraction, _ size: Double? = nil) -> QuoteCostRange? {
            QuoteCostEstimator.realisticCostRange(quote: q, householdVolumeEstimateCuFt: size)
        }
        for n in [Int.min, Int.max, -1, 0, 1, 4, 1_000_000_000] {
            #expect(cost(makeQuote(totalCents: n)) == nil)
        }
        #expect(cost(quoteNumbersFixture(total: quotePrice(40000, nil, "CAD"))) == nil)
        #expect(cost(makeQuote(totalCents: 5))?.high.amountCents == 6)
        #expect(cost(makeQuote(quoteType: .bindingNotToExceed, totalCents: 35))?.low.amountCents == 32)
        let small = makeQuote(quoteType: .nonbinding, totalCents: 35, estimatedVolumeCuFt: 10)
        #expect(cost(small, 7)?.low.amountCents == 25)
        #expect(cost(small, 15)?.high.amountCents == 53)
        let large = makeQuote(quoteType: .nonbinding, totalCents: 999_999_999, estimatedVolumeCuFt: 6_000_000)
        #expect(cost(large, 9_000_000)?.high.amountCents == 1_499_999_999)
        #expect(cost(large, 4_200_000)?.low.amountCents == 699_999_999)
        #expect(cost(large, 6_000_000)?.high.amountCents == 1_099_999_999)
        for v: Double in [0, -1, Double.greatestFiniteMagnitude, .infinity, .nan, 10_000_000] {
            #expect(cost(large, v)?.method == "nonbinding_plus_30pct")
        }
    }

    private func range(_ low: Int, _ high: Int, _ currency: String = "USD", score: Double = 0.7)
        -> QuoteAnalysisCostRange
    {
        .init(
            low: .init(amountCents: low, currency: "USD"), high: .init(amountCents: high, currency: currency),
            confidence: score, method: "binding_plus_10pct")
    }
    private func column(
        _ quote: QuoteExtraction, _ scenario: QuoteAnalysisCostRange?, price: String? = nil,
        comparison: QuoteAnalysisInventoryComparison? = nil
    ) -> QuoteComparisonColumn {
        let analysis = QuoteAnalysis(
            inventoryComparison: comparison, flags: [],
            checkNotes: [.init(rule: .inventoryGaps, factPaths: ["estimatedWeightLb"], note: "Check pounds.")],
            costRange: scenario)
        let input = QuoteComparisonInput(
            documentId: UUID(), extraction: quote, confirmedFacts: price.map { ["total": $0] } ?? [:],
            reviewCandidates: [], vendorRegistration: nil, analysis: analysis)
        return QuoteComparisonBuilder.build(quotes: [input]).columns[0]
    }
    @Test func outdatedOrDamagedRangesCannotRank() {
        let raw = makeQuote(totalCents: 100)
        for invalid in [
            range(-1, 100), range(200, 190), range(100, 100), range(100, 150, "CAD"), range(100, 150, score: .nan),
            range(100, 150, score: 1.001), range(Int.min, Int.max), range(Int.max - 50, Int.max),
            range(100, 1_500_000_000),
        ] {
            let result = column(raw, invalid)
            #expect(result.cell(for: .expectedFinal).state == .notStated)
            #expect(result.expectedFinalMidpointCents == nil)
        }
        let ordinary = range(100, 130)
        for price in ["3.00", "-1.00", "CAD 1.00", "0", CommitPolicy.lineItemExcludedValue] {
            let changed = column(raw, ordinary, price: price)
            #expect(changed.expectedFinalMidpointCents == nil)
        }
        let replaced = column(raw, ordinary, price: "3.00")
        #expect(replaced.cell(for: .quotedTotal).value == "3.00")
        let unreadable = column(raw, ordinary, price: "free or 0.00")
        #expect(unreadable.cell(for: .quotedTotal).state == .checkThis)
        #expect(unreadable.cell(for: .quotedTotal).value == "Check total")
        #expect(column(makeQuote(totalCents: nil), ordinary).expectedFinalMidpointCents == nil)
        #expect(column(makeQuote(totalCents: 0), ordinary).expectedFinalMidpointCents == nil)
        #expect(column(makeQuote(totalCents: Int.max), ordinary).expectedFinalMidpointCents == nil)
        #expect(column(makeQuote(totalCents: Int.min), ordinary).expectedFinalMidpointCents == nil)
        #expect(column(raw, ordinary).cell(for: .expectedFinal).isEmphasized == false)
        #expect(column(raw, range(100, 132)).cell(for: .expectedFinal).isEmphasized)
        #expect(
            column(makeQuote(totalCents: 999_999_999), range(999_999_999, 1_499_999_999)).expectedFinalMidpointCents
                == 1_249_999_999)
    }

    @Test func orderingAndEmphasisRespectHalfCents() {
        let raw = makeQuote(totalCents: 100)
        func bid(_ upper: Int) -> QuoteComparisonInput {
            .init(
                documentId: UUID(), extraction: raw, confirmedFacts: [:], reviewCandidates: [], vendorRegistration: nil,
                analysis: .init(inventoryComparison: nil, flags: [], checkNotes: [], costRange: range(100, upper)))
        }
        let first = bid(132)
        let second = bid(131)
        let third = bid(130)
        let fourth = bid(131)
        let columns = QuoteComparisonBuilder.build(quotes: [first, second, third, fourth]).columns
        #expect(
            columns.map(\.documentId) == [third.documentId, second.documentId, fourth.documentId, first.documentId])
        #expect(columns.map { $0.cell(for: .expectedFinal).isEmphasized } == [false, true, true, true])
        #expect(columns.map(\.expectedFinalMidpointCents) == [115, 116, 116, 116])
    }

    @Test func extremeItemCountsNeverReachPercentageMathAndPoundsDoNotHideCounts() {
        let raw = makeQuote(totalCents: 10000)
        func inventory(_ n: Int, _ boxes: Int) -> QuoteComparisonCell {
            let entry = QuoteAnalysisInventoryCount(
                label: "Box", category: .furniture, householdQuantity: n, quotedQuantity: n)
            let rows = QuoteAnalysisInventoryComparison(
                matched: [entry, entry], missing: [], extra: [], quotedBoxCount: boxes, estimatedBoxCount: boxes)
            return column(raw, nil, comparison: rows).cell(for: .inventoryMatch)
        }
        for n in [Int.max, Int.min, -1, 501] {
            #expect(inventory(n, 10).value == "Check counts")
        }
        for count in [Int.max, Int.min, -1, 100_001] {
            #expect(inventory(1, count).value == "Check counts")
        }
        #expect(inventory(500, 100_000).value == "100% match")
    }
}
