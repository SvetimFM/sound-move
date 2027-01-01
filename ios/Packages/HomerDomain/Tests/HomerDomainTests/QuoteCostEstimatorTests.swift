import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

// --- Fixed-formula quote types: table-driven over the brief's own numbers -----------------------

@Test(arguments: [
    (QuoteType.binding, 100_000, 110_000, "binding_plus_10pct"),  // total to total + 10%
    (QuoteType.bindingNotToExceed, 90_000, 100_000, "not_to_exceed_minus_10pct"),  // total - 10% to total
])
func costRangeForFixedFormulaQuoteTypes(quoteType: QuoteType, expectedLowCents: Int, expectedHighCents: Int, expectedMethod: String) {
    let quote = makeQuote(quoteType: quoteType, totalCents: 100_000)
    let range = QuoteCostEstimator.realisticCostRange(quote: quote, householdVolumeEstimateCuFt: nil)
    #expect(range?.low.amountCents == expectedLowCents)
    #expect(range?.high.amountCents == expectedHighCents)
    #expect(range?.method == expectedMethod)
    #expect(range?.low.amountCents != range?.high.amountCents)  // never a point value
}

// --- Nonbinding: volume ratio when both volumes exist, else +30% --------------------------------

@Test func nonbindingWithoutAnyVolumeFallsBackToPlus30Percent() {
    let quote = makeQuote(quoteType: .nonbinding, totalCents: 100_000, estimatedVolumeCuFt: nil)
    let range = QuoteCostEstimator.realisticCostRange(quote: quote, householdVolumeEstimateCuFt: nil)
    #expect(range?.low.amountCents == 100_000)
    #expect(range?.high.amountCents == 130_000)
    #expect(range?.method == "nonbinding_plus_30pct")
}

@Test func nonbindingWithOnlyTheQuotedVolumeFallsBackToPlus30Percent() {
    // "Missing volume" case 1: the household has no volume estimate of its own yet.
    let quote = makeQuote(quoteType: .nonbinding, totalCents: 100_000, estimatedVolumeCuFt: 1000)
    let range = QuoteCostEstimator.realisticCostRange(quote: quote, householdVolumeEstimateCuFt: nil)
    #expect(range?.method == "nonbinding_plus_30pct")
}

@Test func nonbindingWithOnlyTheHouseholdVolumeFallsBackToPlus30Percent() {
    // "Missing volume" case 2: the quote itself states no volume figure.
    let quote = makeQuote(quoteType: .nonbinding, totalCents: 100_000, estimatedVolumeCuFt: nil)
    let range = QuoteCostEstimator.realisticCostRange(quote: quote, householdVolumeEstimateCuFt: 1200)
    #expect(range?.method == "nonbinding_plus_30pct")
}

@Test func nonbindingWithBothVolumesUsesTheirRatioAndKeepsTheQuotedTotalAsTheLowBound() {
    let quote = makeQuote(quoteType: .nonbinding, totalCents: 100_000, estimatedVolumeCuFt: 1000)
    let range = QuoteCostEstimator.realisticCostRange(quote: quote, householdVolumeEstimateCuFt: 1200)  // ratio 1.2
    #expect(range?.low.amountCents == 100_000)
    #expect(range?.high.amountCents == 120_000)
    #expect(range?.method == "nonbinding_volume_ratio")
}

@Test func nonbindingWithASmallerHouseholdVolumePutsTheAdjustedFigureOnTheLowBound() {
    let quote = makeQuote(quoteType: .nonbinding, totalCents: 100_000, estimatedVolumeCuFt: 1000)
    let range = QuoteCostEstimator.realisticCostRange(quote: quote, householdVolumeEstimateCuFt: 800)  // ratio 0.8
    #expect(range?.low.amountCents == 80_000)
    #expect(range?.high.amountCents == 100_000)
}

// --- The volume ratio is clamped, and the range never collapses to a point (fix round 1, item 1) -

@Test(arguments: [
    // (ourVolumeCuFt, quotedVolumeCuFt, expectedLowCents, expectedHighCents, methodIsClamped)
    (1000.0, 1000.0, 100_000, 110_000, false),  // ratio exactly 1.0 - still must be a range, not a point
    (1000.0, 0.5, 100_000, 150_000, true),  // raw ratio 2000 clamped down to the 1.5 ceiling
    (0.5, 1000.0, 70_000, 100_000, true),  // raw ratio 0.0005 clamped up to the 0.7 floor
])
func volumeRatioIsClampedAndTheRangeNeverCollapsesToAPoint(
    ourVolumeCuFt: Double, quotedVolumeCuFt: Double, expectedLowCents: Int, expectedHighCents: Int, methodIsClamped: Bool,
) {
    let quote = makeQuote(quoteType: .nonbinding, totalCents: 100_000, estimatedVolumeCuFt: quotedVolumeCuFt)
    let range = QuoteCostEstimator.realisticCostRange(quote: quote, householdVolumeEstimateCuFt: ourVolumeCuFt)
    #expect(range?.low.amountCents == expectedLowCents)
    #expect(range?.high.amountCents == expectedHighCents)
    #expect(range?.low.amountCents != range?.high.amountCents)  // never a point value
    #expect(range?.method.hasSuffix("_clamped") == methodIsClamped)
}

@Test func unclampedRatioStillGetsTheUnsuffixedMethodName() {
    let quote = makeQuote(quoteType: .nonbinding, totalCents: 100_000, estimatedVolumeCuFt: 1000)
    let range = QuoteCostEstimator.realisticCostRange(quote: quote, householdVolumeEstimateCuFt: 1200)  // ratio 1.2, within [0.7, 1.5]
    #expect(range?.method == "nonbinding_volume_ratio")
}

// --- Missing total: nothing to range -------------------------------------------------------------

@Test func missingTotalReturnsNoRangeRegardlessOfQuoteType() {
    for quoteType: QuoteType in [.binding, .nonbinding, .bindingNotToExceed, .hourly, .unknown] {
        let quote = makeQuote(quoteType: quoteType, totalCents: nil)
        #expect(QuoteCostEstimator.realisticCostRange(quote: quote, householdVolumeEstimateCuFt: nil) == nil)
    }
}

// --- Hourly / unknown: same shape as nonbinding, lower confidence --------------------------------

@Test(arguments: [QuoteType.hourly, QuoteType.unknown])
func hourlyAndUnknownQuoteTypesFallBackToTheUnclearMethodWithLowerConfidence(quoteType: QuoteType) {
    let quote = makeQuote(quoteType: quoteType, totalCents: 100_000)
    let range = QuoteCostEstimator.realisticCostRange(quote: quote, householdVolumeEstimateCuFt: nil)
    #expect(range?.method == "quote_type_unclear_plus_30pct")
    #expect(range?.confidence == 0.3)
    #expect(range!.confidence < 0.5)  // lower than nonbinding's fallback confidence
}

// --- Confidence and method are always present -----------------------------------------------------

@Test func confidenceIsAlwaysInZeroToOne() {
    for quoteType: QuoteType in [.binding, .nonbinding, .bindingNotToExceed, .hourly, .unknown] {
        let quote = makeQuote(quoteType: quoteType, totalCents: 100_000)
        let range = QuoteCostEstimator.realisticCostRange(quote: quote, householdVolumeEstimateCuFt: nil)
        #expect(range != nil)
        #expect((0...1).contains(range!.confidence))
        #expect(!range!.method.isEmpty)
    }
}
