import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

// Regression tests for fix round 1's structural lead decision: this logic previously lived,
// duplicated and inconsistently, in QuoteCardView (the untested app target) - none of these
// scenarios could even be expressed as a test before QuoteFactRowState existed.

// MARK: - Item 2: forced-review facts stay a review item, with the model's own suggestion

@Test func needsReviewIsTrueForAForcedReviewCandidateNotYetConfirmed() {
    // "This is a binding estimate" whose span verifies: CommitPolicy still downgrades the
    // committed extraction's quoteType to .unknown (the asymmetric commit policy) and produces a
    // review candidate with verified: false and the model's real suggestion as its displayValue.
    let extraction = makeQuote(quoteType: .unknown, totalCents: nil)
    let candidate = Proposal.Candidate(factPath: "quoteType", displayValue: "binding", verified: false, reason: "this term always needs your confirmation before it's final")

    let row = QuoteFactRowState.compute(factPath: "quoteType", extraction: extraction, reviewCandidate: candidate, confirmedFacts: [:])

    #expect(row.needsReview == true)
    #expect(row.displayValue == "binding")
}

@Test func aNeverAssertedDepositIsNotAReviewItem() {
    // The model never asserted a deposit at all: there is no committed value and, correctly, no
    // review candidate for it either (CommitPolicy.decideQuoteExtraction never makes one for an
    // unasserted fact) - this must never read as "needs review".
    let extraction = makeQuote(totalCents: nil, depositCents: nil)

    let row = QuoteFactRowState.compute(factPath: "deposit", extraction: extraction, reviewCandidate: nil, confirmedFacts: [:])

    #expect(row.needsReview == false)
    #expect(row.displayValue == "")
}

// MARK: - Item 3: review state clears after confirmation

@Test func needsReviewClearsOnceTheFactIsConfirmed() {
    let extraction = makeQuote(quoteType: .unknown, totalCents: nil)
    let candidate = Proposal.Candidate(factPath: "quoteType", displayValue: "binding", verified: false, reason: "always review")

    let beforeConfirming = QuoteFactRowState.compute(factPath: "quoteType", extraction: extraction, reviewCandidate: candidate, confirmedFacts: [:])
    let afterConfirming = QuoteFactRowState.compute(
        factPath: "quoteType", extraction: extraction, reviewCandidate: candidate, confirmedFacts: ["quoteType": "binding"],
    )

    #expect(beforeConfirming.needsReview == true)
    #expect(afterConfirming.needsReview == false)
    #expect(afterConfirming.displayValue == "binding")
}

@Test func needsReviewClearsOnceTheFactIsCorrectedToADifferentValue() {
    let extraction = makeQuote(quoteType: .unknown, totalCents: nil)
    let candidate = Proposal.Candidate(factPath: "quoteType", displayValue: "binding", verified: false, reason: "always review")

    let row = QuoteFactRowState.compute(
        factPath: "quoteType", extraction: extraction, reviewCandidate: candidate, confirmedFacts: ["quoteType": "nonbinding"],
    )

    #expect(row.needsReview == false)
    #expect(row.displayValue == "nonbinding")
}

// MARK: - Item 5: valuation shows confirmed values

@Test func valuationRowUsesTheConfirmedValueOverTheCommittedOne() {
    let extraction = makeQuote(totalCents: nil, valuation: .unknown)
    let candidate = Proposal.Candidate(factPath: "valuation", displayValue: "full_value", verified: false, reason: "always review")

    let row = QuoteFactRowState.compute(
        factPath: "valuation", extraction: extraction, reviewCandidate: candidate, confirmedFacts: ["valuation": "released_value"],
    )

    #expect(row.displayValue == "released_value")
    #expect(row.needsReview == false)
}

@Test func valuationRowFallsBackToTheModelsSuggestionWhenNotYetConfirmed() {
    let extraction = makeQuote(totalCents: nil, valuation: .unknown)
    let candidate = Proposal.Candidate(factPath: "valuation", displayValue: "full_value", verified: false, reason: "always review")

    let row = QuoteFactRowState.compute(factPath: "valuation", extraction: extraction, reviewCandidate: candidate, confirmedFacts: [:])

    #expect(row.displayValue == "full_value")
    #expect(row.needsReview == true)
}

// MARK: - Baseline: a plain, fully-verified fact needs no review and shows its committed value

@Test func aVerifiedCommittedFactNeedsNoReviewAndShowsItsOwnValue() {
    let extraction = makeQuote(totalCents: 245_000)

    let row = QuoteFactRowState.compute(factPath: "total", extraction: extraction, reviewCandidate: nil, confirmedFacts: [:])

    #expect(row.displayValue == "$2,450.00")
    #expect(row.needsReview == false)
}

// MARK: - Deliverable 1 (testflight-review-flows.md): line item rows, "the same treatment as
// scalar facts"

@Test func lineItemRowsShowsACommittedItemAsNotNeedingReview() {
    let extraction = makeQuote(totalCents: nil, lineItemCents: [200_000])
    let rows = QuoteFactRowState.lineItemRows(extraction: extraction, lineItemCandidates: [], confirmedFacts: [:])

    #expect(rows.count == 1)
    #expect(rows[0].factPath == "lineItems[0]")
    #expect(rows[0].displayValue == "Line 0: $2,000.00")
    #expect(rows[0].needsReview == false)
}

@Test func lineItemRowsShowsAPendingReviewCandidateAsNeedingReview() {
    let extraction = makeQuote(totalCents: nil, lineItemCents: [])
    let candidate = Proposal.Candidate(
        factPath: "lineItems[0]#abcd1234", displayValue: "Fuel surcharge: $450.00", verified: false, reason: "span not found",
        quote: "Fuel surcharge .......... $999.00", page: 2,
    )

    let rows = QuoteFactRowState.lineItemRows(extraction: extraction, lineItemCandidates: [candidate], confirmedFacts: [:])

    #expect(rows.count == 1)
    #expect(rows[0].factPath == "lineItems[0]#abcd1234")
    #expect(rows[0].displayValue == "Fuel surcharge: $450.00")
    #expect(rows[0].needsReview == true)
    #expect(rows[0].quote == "Fuel surcharge .......... $999.00")
    #expect(rows[0].page == 2)
}

@Test func lineItemRowsShowsAConfirmedCandidateAsResolved() {
    let extraction = makeQuote(totalCents: nil, lineItemCents: [])
    let candidate = Proposal.Candidate(factPath: "lineItems[0]#abcd1234", displayValue: "Fuel surcharge: $450.00", verified: false, reason: "span not found")

    let rows = QuoteFactRowState.lineItemRows(
        extraction: extraction, lineItemCandidates: [candidate], confirmedFacts: ["lineItems[0]#abcd1234": "Fuel surcharge: $450.00"],
    )

    #expect(rows.count == 1)
    #expect(rows[0].needsReview == false)
    #expect(rows[0].displayValue == "Fuel surcharge: $450.00")
}

@Test func lineItemRowsDropsAnExcludedCandidateEntirely() {
    let extraction = makeQuote(totalCents: nil, lineItemCents: [])
    let candidate = Proposal.Candidate(factPath: "lineItems[0]#abcd1234", displayValue: "Fuel surcharge: $450.00", verified: false, reason: "span not found")

    let rows = QuoteFactRowState.lineItemRows(
        extraction: extraction, lineItemCandidates: [candidate], confirmedFacts: ["lineItems[0]#abcd1234": CommitPolicy.lineItemExcludedValue],
    )

    #expect(rows.isEmpty)
}

@Test func lineItemRowsCombinesCommittedAndReviewRows() {
    let extraction = makeQuote(totalCents: nil, lineItemCents: [200_000])
    let candidate = Proposal.Candidate(factPath: "lineItems[0]#abcd1234", displayValue: "Fuel surcharge: $450.00", verified: false, reason: "span not found")

    let rows = QuoteFactRowState.lineItemRows(extraction: extraction, lineItemCandidates: [candidate], confirmedFacts: [:])

    #expect(rows.map(\.factPath) == ["lineItems[0]", "lineItems[0]#abcd1234"])
}
