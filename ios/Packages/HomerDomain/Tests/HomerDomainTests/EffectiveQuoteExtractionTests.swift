import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

// Regression tests for fix round 1's structural lead decision (item 1: "the analysis uses
// confirmations and corrections"). On 90eace1, `AppEnvironment.recomputeQuoteAnalysis` passed the
// committed `QuoteExtraction` straight to `computeAnalysis`, so neither of these scenarios could
// ever change the analysis at all.

// MARK: - Overlay mechanics

@Test func computeIsANoOpWithNoConfirmedFacts() {
    let extraction = makeQuote(totalCents: 245_000)
    let effective = EffectiveQuoteExtraction.compute(extraction: extraction, confirmedFacts: [:], baseVerifiedFactPaths: ["total"])
    #expect(effective.extraction == extraction)
    #expect(effective.verifiedFactPaths == ["total"])
}

@Test func confirmingVendorRoleOverlaysTheTypedValueAndFoldsIntoVerifiedFactPaths() {
    let extraction = makeQuote(vendorRole: .unknown, totalCents: nil)
    let effective = EffectiveQuoteExtraction.compute(extraction: extraction, confirmedFacts: ["vendor.role": "broker"], baseVerifiedFactPaths: [])
    #expect(effective.extraction.vendor.role.value == .broker)
    #expect(effective.verifiedFactPaths.contains("vendor.role"))
}

@Test func correctingTotalWithALooseUserTypedNumberStillParses() {
    let extraction = makeQuote(totalCents: nil)
    let effective = EffectiveQuoteExtraction.compute(extraction: extraction, confirmedFacts: ["total": "2450"], baseVerifiedFactPaths: [])
    #expect(effective.extraction.total?.value.amountCents == 245_000)
}

@Test func anUnparsableCorrectionLeavesTheOriginalValueInPlace() {
    let extraction = makeQuote(totalCents: nil)
    let effective = EffectiveQuoteExtraction.compute(extraction: extraction, confirmedFacts: ["total": "not a number"], baseVerifiedFactPaths: [])
    #expect(effective.extraction.total == nil)
}

// MARK: - Item 1: "confirming a total changes the cost range"

@Test func confirmingATotalChangesTheCostRange() {
    // quoteType .binding with no committed total at all (never asserted, or downgraded) -
    // QuoteCostEstimator.realisticCostRange returns nil with nothing to estimate from.
    let extraction = makeQuote(quoteType: .binding, totalCents: nil)
    let withoutConfirmation = EffectiveQuoteExtraction(extraction: extraction, verifiedFactPaths: [])
    let before = QuoteAnalysisWiring.computeAnalysis(effectiveExtraction: withoutConfirmation, vendorRegistration: nil, householdItems: [])
    #expect(before.costRange == nil)

    let confirmed = EffectiveQuoteExtraction.compute(extraction: extraction, confirmedFacts: ["total": "$2,450.00"], baseVerifiedFactPaths: [])
    let after = QuoteAnalysisWiring.computeAnalysis(effectiveExtraction: confirmed, vendorRegistration: nil, householdItems: [])
    #expect(after.costRange != nil)
    #expect(after.costRange?.low.amountCents == 245_000)
}

// MARK: - Deliverable 1 (testflight-review-flows.md): confirmed/corrected line items overlay

@Test func confirmingALineItemAppendsItToTheEffectiveArrayAfterTheCommittedOnes() {
    let extraction = makeQuote(totalCents: 245_000, lineItemCents: [200_000])
    let effective = EffectiveQuoteExtraction.compute(
        extraction: extraction, confirmedFacts: ["lineItems[0]#abcd1234": "Fuel surcharge: $45.00"], baseVerifiedFactPaths: ["total", "lineItems[0]"],
    )
    #expect(effective.extraction.lineItems.count == 2)
    #expect(effective.extraction.lineItems.last?.description == "Fuel surcharge")
    #expect(effective.extraction.lineItems.last?.amount.amountCents == 4500)
    // Appended after the already-committed item, so its PLAIN positional path ("lineItems[1]",
    // the index it actually sits at in the effective array) is what QuoteRiskAssessor's own
    // arithmetic rule checks - not the stable hashed key the confirmation was itself keyed by.
    #expect(effective.verifiedFactPaths.contains("lineItems[1]"))
}

@Test func excludingALineItemNeverAddsItToTheEffectiveArray() {
    let extraction = makeQuote(totalCents: 245_000, lineItemCents: [200_000])
    let effective = EffectiveQuoteExtraction.compute(
        extraction: extraction, confirmedFacts: ["lineItems[0]#abcd1234": CommitPolicy.lineItemExcludedValue], baseVerifiedFactPaths: ["total", "lineItems[0]"],
    )
    #expect(effective.extraction.lineItems.count == 1)
}

@Test func anUnparsableLineItemCorrectionIsLeftOut() {
    let extraction = makeQuote(totalCents: 245_000, lineItemCents: [])
    let effective = EffectiveQuoteExtraction.compute(
        extraction: extraction, confirmedFacts: ["lineItems[0]#abcd1234": "not a real line item"], baseVerifiedFactPaths: ["total"],
    )
    #expect(effective.extraction.lineItems.isEmpty)
}

/// Dictionary iteration order is unspecified (and varies run to run) - sorted by factPath
/// instead, so `compute`'s result is reproducible across calls with the same input, which
/// `DocumentCommands.commitQuoteAnalysisIfChanged`'s "deterministic and idempotent" depends on.
@Test func lineItemOverlayOrderIsDeterministicRegardlessOfDictionaryOrder() {
    let extraction = makeQuote(totalCents: nil, lineItemCents: [])
    let facts = ["lineItems[0]#bbbb": "Second: $2.00", "lineItems[0]#aaaa": "First: $1.00"]
    let effective = EffectiveQuoteExtraction.compute(extraction: extraction, confirmedFacts: facts, baseVerifiedFactPaths: [])
    #expect(effective.extraction.lineItems.map(\.description) == ["First", "Second"])
}

/// Brief: "confirmed and corrected line items overlay EffectiveQuoteExtraction, so the cost
/// range, the risk rules ... and the analysis recompute." $2,000.00 (the one committed line
/// item) + $450.00 (the confirmed one) == $2,450.00 (the stated total) - once the confirmation
/// folds in, the mismatch rule has nothing left to flag.
@Test func confirmingALineItemResolvesAnArithmeticMismatch() {
    let extraction = makeQuote(totalCents: 245_000, lineItemCents: [200_000])
    let confirmed = EffectiveQuoteExtraction.compute(
        extraction: extraction, confirmedFacts: ["lineItems[0]#abcd1234": "Fuel surcharge: $450.00"],
        baseVerifiedFactPaths: CommitPolicy.verifiedFactPaths(in: extraction),
    )
    let analysis = QuoteAnalysisWiring.computeAnalysis(effectiveExtraction: confirmed, vendorRegistration: nil, householdItems: [])
    #expect(!analysis.flags.contains { $0.rule == .lineItemsDontAddUp })
}

// MARK: - Fix round 1 finding 3 (testflight-review-flows.md's PR): the overlay can't double-count
// a line item a re-extraction already committed on its own.

/// The exact scenario finding 3 names: the user confirmed/corrected a line item that was an
/// unverified review candidate on an *earlier* extraction (keyed by its stable, content-derived
/// factPath - `CommitPolicy.lineItemFactPaths`). A *later* re-extraction's span then verifies on
/// its own, landing that exact same content directly in the freshly committed `extraction.
/// lineItems` - the stable factPath no longer matches any index in the new array (that's the
/// whole point of the scheme), so without the content-hash check the overlay would append it a
/// second time, double-counting it in the cost range and the arithmetic check.
@Test func aConfirmedLineItemIsNotDoubledWhenAReExtractionCommitsTheSameContentDirectly() {
    let base = makeQuote(totalCents: 245_000, lineItemCents: [200_000])
    let reExtractedItem = QuoteLineItem(description: "Fuel surcharge", amount: Money(amountCents: 4500, currency: "USD"), span: span())
    let extraction = QuoteExtraction(
        vendor: base.vendor, quoteType: base.quoteType, total: base.total,
        lineItems: base.lineItems + [reExtractedItem], includedServices: base.includedServices,
        excludedServices: base.excludedServices, inventory: base.inventory, basis: base.basis,
        estimatedWeightLb: base.estimatedWeightLb, estimatedVolumeCuFt: base.estimatedVolumeCuFt,
        valuation: base.valuation, pickupWindow: base.pickupWindow, deliveryWindow: base.deliveryWindow,
        deposit: base.deposit, cancellationTerms: base.cancellationTerms,
    )

    // The confirmation's own stable factPath ("...#abcd1234") is some stale hash from the
    // *earlier* extraction - deliberately not recomputed to match `reExtractedItem`'s real
    // content hash, since a stable factPath never matching the current array by construction is
    // exactly the scenario this guards against.
    let effective = EffectiveQuoteExtraction.compute(
        extraction: extraction, confirmedFacts: ["lineItems[0]#abcd1234": "Fuel surcharge: $45.00"],
        baseVerifiedFactPaths: CommitPolicy.verifiedFactPaths(in: extraction),
    )

    // Two line items, not three: the committed "Line 0" plus the re-extracted "Fuel surcharge" -
    // the overlay must not append a second "Fuel surcharge".
    #expect(effective.extraction.lineItems.count == 2)
    #expect(effective.extraction.lineItems.filter { $0.description == "Fuel surcharge" }.count == 1)
}

/// The same content hash check must not suppress a *different* line item the overlay should
/// still add - only an exact content match (description and amount) is skipped.
@Test func anOverlaidLineItemWithDifferentContentFromAnyCommittedOneIsStillAdded() {
    let extraction = makeQuote(totalCents: 245_000, lineItemCents: [200_000])
    let effective = EffectiveQuoteExtraction.compute(
        extraction: extraction, confirmedFacts: ["lineItems[0]#abcd1234": "Fuel surcharge: $45.00"],
        baseVerifiedFactPaths: CommitPolicy.verifiedFactPaths(in: extraction),
    )
    #expect(effective.extraction.lineItems.count == 2)
    #expect(effective.extraction.lineItems.last?.description == "Fuel surcharge")
}

// MARK: - Item 1: "correcting quoteType to nonbinding adds the nonbinding flag"

@Test func correctingQuoteTypeToNonbindingAddsTheNonbindingFlag() {
    // .unknown stands in for the committed extraction's own downgraded value (the asymmetric
    // commit policy forces a forced-review quoteType like `binding` to `.unknown` once committed).
    let extraction = makeQuote(quoteType: .unknown, totalCents: nil)

    let withoutCorrection = EffectiveQuoteExtraction(extraction: extraction, verifiedFactPaths: [])
    let before = QuoteAnalysisWiring.computeAnalysis(effectiveExtraction: withoutCorrection, vendorRegistration: nil, householdItems: [])
    #expect(!before.flags.contains { $0.rule == .nonbindingQuote })

    let corrected = EffectiveQuoteExtraction.compute(extraction: extraction, confirmedFacts: ["quoteType": "nonbinding"], baseVerifiedFactPaths: [])
    #expect(corrected.extraction.quoteType.value == .nonbinding)
    #expect(corrected.verifiedFactPaths.contains("quoteType"))

    let after = QuoteAnalysisWiring.computeAnalysis(effectiveExtraction: corrected, vendorRegistration: nil, householdItems: [])
    #expect(after.flags.contains { $0.rule == .nonbindingQuote })
}
