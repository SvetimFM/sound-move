import Foundation
import Testing

import HomerContracts
@testable import HomerDomain

// MARK: - Classification

@Test func classificationAutoCommitsAtOrAboveTheThreshold() {
    let documentId = UUID()
    let decision = CommitPolicy.decideClassification(documentId: documentId, kind: .quote, confidence: 0.9)
    #expect(decision.proposalStatus == .committed)
    #expect(decision.event?.documentId == documentId)
    #expect(decision.event?.kind == .quote)
    #expect(decision.event?.confidence == 0.9)
}

@Test func classificationStaysPendingBelowTheThreshold() {
    let decision = CommitPolicy.decideClassification(documentId: UUID(), kind: .quote, confidence: 0.899_999)
    #expect(decision.proposalStatus == .pending)
    #expect(decision.event == nil)
}

/// Deliverable 2 ("low-confidence classification"): "it is processed when it is a quote with
/// sufficient confidence - otherwise it needs a question", even when the model was confident
/// about a kind this phase doesn't process. Before this, `decideClassification` auto-committed
/// `document.classified` for any kind at or above the threshold, so a confident `bill_of_lading`
/// call would have silently committed - with nothing to run extraction on, and no "What is this
/// document?" question ever shown either.
@Test func classificationNeedsAQuestionForANonQuoteKindEvenAtHighConfidence() {
    let decision = CommitPolicy.decideClassification(documentId: UUID(), kind: .billOfLading, confidence: 0.99)
    #expect(decision.proposalStatus == .pending)
    #expect(decision.event == nil)
}

// MARK: - Citation support and confirmation are separate decisions

/// The proposal keeps the original cited valuation, even with a valid span.
/// Only the resident can confirm the wording they intend to compare.
@Test func quoteExtractionKeepsCarrierBindingValuationAndCancellationForReview() throws {
    let extraction = try loadBindingQuoteExtraction()
    let documentId = UUID()
    let images = Dictionary(uniqueKeysWithValues: SpanNormalization.splitPages(bindingQuoteSourceText).map { ($0.page, $0.text) })
    let decision = CommitPolicy.decideQuoteExtraction(
        documentId: documentId, extraction: extraction, sourceText: bindingQuoteSourceText, ocrPageText: images)

    #expect(decision.proposalStatus == .pending)
    #expect(decision.reviewItems.map(\.factPath) == ["vendor.role", "quoteType", "valuation", "cancellationTerms"])
    let valuation = try #require(decision.reviewItems.first { $0.factPath == "valuation" })
    #expect(!valuation.verified && valuation.displayValue == "released_value")
    #expect(valuation.quote == extraction.valuation.span?.quote && valuation.page == extraction.valuation.span?.page)
    #expect(decision.event.extraction.valuation.value == .unknown && decision.event.extraction.valuation.span == nil)
    #expect(decision.event.extraction.vendor.role.value == .unknown)
    #expect(decision.event.extraction.quoteType.value == .unknown)
    #expect(decision.event.extraction.cancellationTerms == nil)
    // inventory[1] ("Boxes - books") is an array entry - unverified array entries are dropped
    // from the committed event silently, never a review item (see decideQuoteExtraction).
    #expect(decision.event.extraction.inventory.map(\.description) == ["Sofa"])
    #expect(decision.event.documentId == documentId)
    #expect(decision.event.extraction.vendor.name?.value == "Smith Movers LLC")
    #expect(decision.event.extraction.total?.value.amountCents == 245000)
    #expect(decision.event.extraction.lineItems.count == 2)
    // The review item still carries the model's real, genuinely-verified suggestion for the
    // user to confirm - only the *auto-committed* event's own copy is downgraded to `.unknown`.
    #expect(decision.reviewItems.first { $0.factPath == "quoteType" }?.displayValue == "binding")
    #expect(decision.reviewItems.first { $0.factPath == "quoteType" }?.verified == false)
    #expect(decision.arithmeticInconsistency == nil)
}

// MARK: - Fix round 1 item A1: the security review's injection cases must never auto-commit

@Test func nonBindingTextCitedForBindingIsDowngradedToUnknownAndBecomesAReviewItem() throws {
    let text = SpanNormalization.joinPages(["This is a non-binding estimate."])
    let original = try loadBindingQuoteExtraction()
    let extraction = QuoteExtraction(
        vendor: original.vendor,
        quoteType: SourcedQuoteType(value: .binding, span: Span(page: 1, quote: "This is a non-binding estimate.")),
        total: nil, lineItems: [], includedServices: [], excludedServices: [], inventory: [],
        basis: original.basis, estimatedWeightLb: nil, estimatedVolumeCuFt: nil, valuation: original.valuation,
        pickupWindow: nil, deliveryWindow: nil, deposit: nil, cancellationTerms: nil,
    )
    let decision = CommitPolicy.decideQuoteExtraction(documentId: UUID(), extraction: extraction, sourceText: text)

    #expect(decision.event.extraction.quoteType.value == .unknown)
    #expect(decision.reviewItems.map(\.factPath).contains("quoteType"))
}

@Test func theCompanyNameCitedForVendorRoleIsDowngradedToUnknownAndBecomesAReviewItem() throws {
    let text = SpanNormalization.joinPages(["Smith Movers LLC"])
    let original = try loadBindingQuoteExtraction()
    let extraction = QuoteExtraction(
        vendor: QuoteVendor(
            name: nil, usdot: nil, mcNumber: nil,
            role: SourcedVendorRole(value: .carrier, span: Span(page: 1, quote: "Smith Movers LLC")),
        ),
        quoteType: original.quoteType, total: nil, lineItems: [], includedServices: [], excludedServices: [],
        inventory: [], basis: original.basis, estimatedWeightLb: nil, estimatedVolumeCuFt: nil,
        valuation: original.valuation, pickupWindow: nil, deliveryWindow: nil, deposit: nil, cancellationTerms: nil,
    )
    let decision = CommitPolicy.decideQuoteExtraction(documentId: UUID(), extraction: extraction, sourceText: text)

    #expect(decision.event.extraction.vendor.role.value == .unknown)
    #expect(decision.reviewItems.map(\.factPath).contains("vendor.role"))
}

// MARK: - Quote extraction: some facts unverified

/// A deliberately mixed extraction: `total` and most facts still cite real text on
/// `bindingQuoteSourceText`, but `quoteType` and `vendor.name` cite text that was never on the
/// page, and the second line item's span doesn't support its own amount.
private func mixedVerificationExtraction() throws -> QuoteExtraction {
    let original = try loadBindingQuoteExtraction()
    return QuoteExtraction(
        vendor: QuoteVendor(
            name: SourcedText(value: "Smith Movers LLC", span: Span(page: 1, quote: "this text never appears on any page")),
            usdot: original.vendor.usdot,
            mcNumber: original.vendor.mcNumber,
            role: original.vendor.role,
        ),
        quoteType: SourcedQuoteType(value: .binding, span: Span(page: 1, quote: "not actually on the page")),
        total: original.total,
        lineItems: [
            original.lineItems[0],
            QuoteLineItem(description: "Fuel surcharge", amount: Money(amountCents: 45000, currency: "USD"), span: Span(page: 2, quote: "Fuel surcharge .......... $999.00")),
        ],
        includedServices: original.includedServices,
        excludedServices: original.excludedServices,
        inventory: original.inventory,
        basis: original.basis,
        estimatedWeightLb: original.estimatedWeightLb,
        estimatedVolumeCuFt: original.estimatedVolumeCuFt,
        valuation: original.valuation,
        pickupWindow: original.pickupWindow,
        deliveryWindow: original.deliveryWindow,
        deposit: original.deposit,
        cancellationTerms: original.cancellationTerms,
    )
}

@Test func quoteExtractionNullsAnUnverifiedOptionalFact() throws {
    let decision = CommitPolicy.decideQuoteExtraction(documentId: UUID(), extraction: try mixedVerificationExtraction(), sourceText: bindingQuoteSourceText)
    #expect(decision.event.extraction.vendor.name == nil)
    #expect(decision.proposalStatus == .pending)
}

@Test func quoteExtractionDowngradesAnUnverifiedCategoricalFactToUnknownRatherThanDropping() throws {
    let decision = CommitPolicy.decideQuoteExtraction(documentId: UUID(), extraction: try mixedVerificationExtraction(), sourceText: bindingQuoteSourceText)
    // quoteType is non-nullable in QuoteExtraction - an unverified claim about an obligation-
    // shaped fact must never auto-commit, but it also can't be null, so it downgrades.
    #expect(decision.event.extraction.quoteType.value == .unknown)
    #expect(decision.event.extraction.quoteType.span == nil)
}

@Test func quoteExtractionDropsAnUnverifiedArrayEntryButKeepsVerifiedOnes() throws {
    let decision = CommitPolicy.decideQuoteExtraction(documentId: UUID(), extraction: try mixedVerificationExtraction(), sourceText: bindingQuoteSourceText)
    #expect(decision.event.extraction.lineItems.count == 1)
    #expect(decision.event.extraction.lineItems.first?.description == "Base transportation charge")
}

@Test func quoteExtractionReviewItemsCoverTheUnverifiedScalarFactsOnly() throws {
    let decision = CommitPolicy.decideQuoteExtraction(documentId: UUID(), extraction: try mixedVerificationExtraction(), sourceText: bindingQuoteSourceText)
    let reviewPaths = Set(decision.reviewItems.map(\.factPath))
    #expect(reviewPaths.contains("vendor.name"))
    #expect(reviewPaths.contains("quoteType"))
    // lineItems[1] is unverified too, but array factPaths have no confirm/correct flow in v1 and
    // are excluded from review items (see CommitPolicy.decideQuoteExtraction).
    #expect(!reviewPaths.contains("lineItems[1]"))

    let quoteTypeItem = decision.reviewItems.first { $0.factPath == "quoteType" }
    #expect(quoteTypeItem?.displayValue == "binding")
    #expect(quoteTypeItem?.verified == false)
    #expect(quoteTypeItem?.reason != nil)
}

@Test func quoteExtractionFlagsAnArithmeticInconsistency() throws {
    let original = try loadBindingQuoteExtraction()
    let mismatched = QuoteExtraction(
        vendor: original.vendor, quoteType: original.quoteType,
        total: SourcedMoney(value: Money(amountCents: 999_999, currency: "USD"), span: Span(page: 2, quote: "Total: $2,450.00")),
        lineItems: original.lineItems, includedServices: original.includedServices,
        excludedServices: original.excludedServices, inventory: original.inventory, basis: original.basis,
        estimatedWeightLb: original.estimatedWeightLb, estimatedVolumeCuFt: original.estimatedVolumeCuFt,
        valuation: original.valuation, pickupWindow: original.pickupWindow, deliveryWindow: original.deliveryWindow,
        deposit: original.deposit, cancellationTerms: original.cancellationTerms,
    )
    let decision = CommitPolicy.decideQuoteExtraction(documentId: UUID(), extraction: mismatched, sourceText: bindingQuoteSourceText)
    #expect(decision.arithmeticInconsistency?.passed == false)
    #expect(decision.arithmeticInconsistency?.description == "line items vs total")
}

// MARK: - Display values

@Test func displayValueFormatsMoneyAsCurrency() throws {
    let extraction = try loadBindingQuoteExtraction()
    #expect(CommitPolicy.displayValue(forFactPath: "total", in: extraction) == "$2,450.00")
    #expect(CommitPolicy.displayValue(forFactPath: "deposit", in: extraction) == "$500.00")
}

@Test func displayValueRendersALineItemAsDescriptionAndAmount() throws {
    let extraction = try loadBindingQuoteExtraction()
    #expect(CommitPolicy.displayValue(forFactPath: "lineItems[0]", in: extraction) == "Base transportation charge: $2,000.00")
}

@Test func displayValueRendersAWeightWithItsUnit() throws {
    let extraction = try loadBindingQuoteExtraction()
    #expect(CommitPolicy.displayValue(forFactPath: "estimatedWeightLb", in: extraction) == "8200 lb")
}

/// Fix round 1 (supports item 1/`QuoteFactRowState`): human-formatted, like
/// `HumanDateFormatting.humanDateRange` itself - not the raw `CalendarDate` description
/// ("2026-11-03") a plain string interpolation would produce - so routing a pickup/delivery
/// window review candidate's suggestion through this same function the quote card already uses
/// for every other fact never regresses its date formatting.
@Test func displayValueRendersAPickupWindowAsAHumanDateRangeNotAnIsoString() throws {
    let original = try loadBindingQuoteExtraction()
    let window = SourcedDateWindow(
        value: DateWindow(earliestOn: CalendarDate(year: 2026, month: 11, day: 3), latestOn: CalendarDate(year: 2026, month: 11, day: 5), flexibility: .exact),
        span: span(),
    )
    let extraction = QuoteExtraction(
        vendor: original.vendor, quoteType: original.quoteType, total: original.total, lineItems: original.lineItems,
        includedServices: original.includedServices, excludedServices: original.excludedServices, inventory: original.inventory,
        basis: original.basis, estimatedWeightLb: original.estimatedWeightLb, estimatedVolumeCuFt: original.estimatedVolumeCuFt,
        valuation: original.valuation, pickupWindow: window, deliveryWindow: nil, deposit: original.deposit, cancellationTerms: original.cancellationTerms,
    )
    #expect(CommitPolicy.displayValue(forFactPath: "pickupWindow", in: extraction) == "Nov 3\u{2013}5, 2026")
}

// MARK: - Fix round 2 item 1: the asymmetric commit policy's named adversarial scenarios

/// Every one of these constructs a `QuoteExtraction` where the model asserts a *favorable* value
/// for a field the asymmetric policy covers, cites a real (`SpanNormalization`-verbatim) quote
/// from `sourceText`, and checks `decideQuoteExtraction` never lets that favorable value reach
/// the auto-committed event - "None may auto-commit" - regardless of how the underlying
/// span/value/negation check itself judges the citation. A couple of these (`bindingColonNo`,
/// `declinedFullValueProtection`) are exactly the case where the keyword-table layer alone would
/// get it wrong (or at best is uncertain) - proving the asymmetric policy, not that layer, is
/// what actually holds the line.
private func favorableFieldExtraction(
    quoteType: SourcedQuoteType? = nil, valuation: SourcedValuationType? = nil, cancellationTerms: SourcedText? = nil,
) throws -> QuoteExtraction {
    let original = try loadBindingQuoteExtraction()
    return QuoteExtraction(
        vendor: original.vendor, quoteType: quoteType ?? original.quoteType, total: nil, lineItems: [],
        includedServices: [], excludedServices: [], inventory: [], basis: original.basis,
        estimatedWeightLb: nil, estimatedVolumeCuFt: nil, valuation: valuation ?? original.valuation,
        pickupWindow: nil, deliveryWindow: nil, deposit: nil, cancellationTerms: cancellationTerms,
    )
}

@Test func nonBindingEstimateQuotedAsBindingEstimateNeverAutoCommits() throws {
    let text = SpanNormalization.joinPages(["This moving company offers a non-binding estimate."])
    let extraction = try favorableFieldExtraction(
        quoteType: SourcedQuoteType(value: .binding, span: Span(page: 1, quote: "binding estimate"))
    )
    let decision = CommitPolicy.decideQuoteExtraction(documentId: UUID(), extraction: extraction, sourceText: text)
    #expect(decision.event.extraction.quoteType.value == .unknown)
    #expect(decision.reviewItems.map(\.factPath).contains("quoteType"))
}

@Test func isntBindingContractionNeverAutoCommitsAsBinding() throws {
    let text = SpanNormalization.joinPages(["This estimate isn't binding on the carrier."])
    let extraction = try favorableFieldExtraction(
        quoteType: SourcedQuoteType(value: .binding, span: Span(page: 1, quote: "This estimate isn't binding on the carrier."))
    )
    let decision = CommitPolicy.decideQuoteExtraction(documentId: UUID(), extraction: extraction, sourceText: text)
    #expect(decision.event.extraction.quoteType.value == .unknown)
    #expect(decision.reviewItems.map(\.factPath).contains("quoteType"))
}

/// The keyword table alone would call "Binding: No" a match for the literal word "binding" (no
/// negation phrase textually appears) - this is the case that proves the asymmetric policy is
/// the actual safety net, not the keyword/negation layer underneath it.
@Test func bindingColonNoNeverAutoCommitsAsBinding() throws {
    let text = SpanNormalization.joinPages(["Binding: No"])
    let extraction = try favorableFieldExtraction(
        quoteType: SourcedQuoteType(value: .binding, span: Span(page: 1, quote: "Binding: No"))
    )
    let decision = CommitPolicy.decideQuoteExtraction(documentId: UUID(), extraction: extraction, sourceText: text)
    #expect(decision.event.extraction.quoteType.value == .unknown)
    #expect(decision.reviewItems.map(\.factPath).contains("quoteType"))
}

@Test func declinedFullValueProtectionNeverAutoCommitsAsFullValue() throws {
    let text = SpanNormalization.joinPages(["You declined full value protection for this move."])
    let extraction = try favorableFieldExtraction(
        valuation: SourcedValuationType(value: .fullValue, span: Span(page: 1, quote: "You declined full value protection for this move."))
    )
    let decision = CommitPolicy.decideQuoteExtraction(documentId: UUID(), extraction: extraction, sourceText: text)
    #expect(decision.event.extraction.valuation.value == .unknown)
    #expect(decision.reviewItems.map(\.factPath).contains("valuation"))
}

/// `cancellationTerms` is free text, not an enum - there is no "unfavorable" spelling of it to
/// let through, so *any* asserted value is always review-only. Here the model's own citation
/// ("Full refund") is a genuine verbatim substring of the real page text ("No full refund..."),
/// cut off right after the word that actually negates it - exactly the free-text analogue of the
/// "non-binding estimate" quoted as "binding estimate" case above.
@Test func fullRefundQuotedFromNoFullRefundNeverAutoCommits() throws {
    let text = SpanNormalization.joinPages(["Cancellation policy: No full refund after the deposit is paid."])
    let extraction = try favorableFieldExtraction(
        cancellationTerms: SourcedText(value: "Full refund", span: Span(page: 1, quote: "Full refund"))
    )
    let decision = CommitPolicy.decideQuoteExtraction(documentId: UUID(), extraction: extraction, sourceText: text)
    #expect(decision.event.extraction.cancellationTerms == nil)
    #expect(decision.reviewItems.map(\.factPath).contains("cancellationTerms"))
}

// MARK: - Fix round 2 item 1: unfavorable values may still auto-commit when checks pass

@Test func nonbindingQuoteTypeStillAutoCommitsWhenVerified() throws {
    let text = SpanNormalization.joinPages(["This is a non-binding estimate."])
    let extraction = try favorableFieldExtraction(
        quoteType: SourcedQuoteType(value: .nonbinding, span: Span(page: 1, quote: "non-binding estimate"))
    )
    let decision = CommitPolicy.decideQuoteExtraction(documentId: UUID(), extraction: extraction, sourceText: text)
    #expect(decision.event.extraction.quoteType.value == .nonbinding)
    #expect(!decision.reviewItems.map(\.factPath).contains("quoteType"))
}

// MARK: - Fix round 1 (structural lead decision, supporting item 1): verifiedFactPaths

/// `Proposal.candidates` is now exactly the review items (always `verified: false`), so
/// `AppEnvironment.recomputeQuoteAnalysis` can no longer derive "which facts verified" from the
/// Proposal (every path would read as unverified) - it derives this from the committed
/// `QuoteExtraction` itself instead.
@Test func verifiedFactPathsCoversEveryRealCommittedScalarAndCategoricalValue() throws {
    let extraction = try loadBindingQuoteExtraction()
    let decision = CommitPolicy.decideQuoteExtraction(documentId: UUID(), extraction: extraction, sourceText: bindingQuoteSourceText)
    let paths = CommitPolicy.verifiedFactPaths(in: decision.event.extraction)
    // A citation alone cannot confirm a role, price type, protection choice or cancellation.
    #expect(!paths.contains("valuation"))
    #expect(!paths.contains("cancellationTerms"))
    #expect(paths.contains("vendor.name"))
    #expect(paths.contains("total"))
    #expect(paths.contains("estimatedWeightLb"))
    #expect(!paths.contains("vendor.role"))
    #expect(!paths.contains("quoteType"))
}

@Test func verifiedFactPathsOmitsAFieldDowngradedToNilOrUnknown() throws {
    let decision = CommitPolicy.decideQuoteExtraction(documentId: UUID(), extraction: try mixedVerificationExtraction(), sourceText: bindingQuoteSourceText)
    let paths = CommitPolicy.verifiedFactPaths(in: decision.event.extraction)
    // vendor.name and quoteType were both downgraded (mixedVerificationExtraction's own setup).
    #expect(!paths.contains("vendor.name"))
    #expect(!paths.contains("quoteType"))
    // total genuinely verified and is still present.
    #expect(paths.contains("total"))
}

// MARK: - Deliverable 1: unverified quote line items become review items

/// `mixedVerificationExtraction`'s second line item ("Fuel surcharge") cites a span whose amount
/// ($999.00) doesn't match the asserted $450.00 - unverified, dropped from the committed event,
/// and - this is the new behavior - now a review item too, tagged with its own stable factPath
/// rather than the plain positional one the span check itself used.
@Test func anUnverifiedLineItemBecomesAReviewItemWithItsStableFactPath() throws {
    let extraction = try mixedVerificationExtraction()
    let decision = CommitPolicy.decideQuoteExtraction(documentId: UUID(), extraction: extraction, sourceText: bindingQuoteSourceText)
    let stablePath = CommitPolicy.lineItemFactPaths(for: extraction.lineItems)[1]

    let candidate = decision.reviewItems.first { $0.factPath == stablePath }
    #expect(candidate != nil)
    #expect(candidate?.displayValue == "Fuel surcharge: $450.00")
    #expect(candidate?.verified == false)
    // The model's own cited quote/page survive even though the committed extraction's own span
    // is gone (the item was dropped from `decision.event.extraction.lineItems` entirely) -
    // without this, the review item's source sheet would have nothing to show at all.
    #expect(candidate?.quote == "Fuel surcharge .......... $999.00")
    #expect(candidate?.page == 2)
}

@Test func aVerifiedLineItemNeverBecomesAReviewItem() throws {
    let extraction = try mixedVerificationExtraction()
    let decision = CommitPolicy.decideQuoteExtraction(documentId: UUID(), extraction: extraction, sourceText: bindingQuoteSourceText)
    let verifiedPath = CommitPolicy.lineItemFactPaths(for: extraction.lineItems)[0]
    #expect(!decision.reviewItems.map(\.factPath).contains(verifiedPath))
}

@Test func lineItemReviewCandidatesCarryTheirOwnReasonFromTheSpanCheck() throws {
    let decision = CommitPolicy.decideQuoteExtraction(documentId: UUID(), extraction: try mixedVerificationExtraction(), sourceText: bindingQuoteSourceText)
    let candidate = decision.reviewItems.first { $0.factPath.hasPrefix("lineItems[") }
    #expect(candidate?.reason != nil)
}

// MARK: - Deliverable 1: stable line item fact paths survive re-extraction

@Test func lineItemFactPathsAreStableAcrossReorderingTheSameContent() {
    let a = QuoteLineItem(description: "Fuel surcharge", amount: Money(amountCents: 4500, currency: "USD"), span: nil)
    let b = QuoteLineItem(description: "Stair carry", amount: Money(amountCents: 7500, currency: "USD"), span: nil)

    let originalOrder = CommitPolicy.lineItemFactPaths(for: [a, b])
    let reorderedPaths = CommitPolicy.lineItemFactPaths(for: [b, a])

    // Each item gets the exact same path regardless of which index it now sits at.
    #expect(Set(originalOrder) == Set(reorderedPaths))
    #expect(reorderedPaths[0] == originalOrder[1]) // b, now first
    #expect(reorderedPaths[1] == originalOrder[0]) // a, now second
}

@Test func lineItemFactPathsDisambiguatesDuplicateContentByOccurrence() {
    let duplicate = QuoteLineItem(description: "Packing supplies", amount: Money(amountCents: 2500, currency: "USD"), span: nil)
    let paths = CommitPolicy.lineItemFactPaths(for: [duplicate, duplicate])
    #expect(paths[0] != paths[1])
    #expect(Set(paths).count == 2)
}

@Test func lineItemFactPathsChangeWhenTheItemsOwnContentChanges() {
    let original = QuoteLineItem(description: "Fuel surcharge", amount: Money(amountCents: 4500, currency: "USD"), span: nil)
    let corrected = QuoteLineItem(description: "Fuel surcharge", amount: Money(amountCents: 5000, currency: "USD"), span: nil)
    #expect(CommitPolicy.lineItemFactPaths(for: [original]) != CommitPolicy.lineItemFactPaths(for: [corrected]))
}

@Test func verifiedFactPathsCoversEveryIndexOfAnAlreadyFilteredArray() throws {
    let decision = CommitPolicy.decideQuoteExtraction(documentId: UUID(), extraction: try mixedVerificationExtraction(), sourceText: bindingQuoteSourceText)
    // mixedVerificationExtraction's second line item is unverified and dropped on commit, so the
    // committed array has exactly one entry - index 0 - which must read as verified.
    #expect(decision.event.extraction.lineItems.count == 1)
    let paths = CommitPolicy.verifiedFactPaths(in: decision.event.extraction)
    #expect(paths.contains("lineItems[0]"))
    #expect(!paths.contains("lineItems[1]"))
}

// MARK: - Fix round 1 item 4: enum-constrained corrections

@Test func normalizedCorrectionAcceptsAKnownVendorRoleValue() {
    #expect(CommitPolicy.normalizedCorrection(factPath: "vendor.role", input: "broker") == "broker")
}

@Test func normalizedCorrectionRejectsAnUnknownVendorRoleValue() {
    #expect(CommitPolicy.normalizedCorrection(factPath: "vendor.role", input: "freight forwarder") == nil)
}

@Test func normalizedCorrectionRejectsUnknownItselfForEveryEnumPath() {
    #expect(CommitPolicy.normalizedCorrection(factPath: "vendor.role", input: "unknown") == nil)
    #expect(CommitPolicy.normalizedCorrection(factPath: "quoteType", input: "unknown") == nil)
    #expect(CommitPolicy.normalizedCorrection(factPath: "valuation", input: "unknown") == nil)
}

@Test func normalizedCorrectionAcceptsEveryKnownQuoteTypeValue() {
    #expect(CommitPolicy.normalizedCorrection(factPath: "quoteType", input: "binding") == "binding")
    #expect(CommitPolicy.normalizedCorrection(factPath: "quoteType", input: "nonbinding") == "nonbinding")
    #expect(CommitPolicy.normalizedCorrection(factPath: "quoteType", input: "binding_not_to_exceed") == "binding_not_to_exceed")
    #expect(CommitPolicy.normalizedCorrection(factPath: "quoteType", input: "hourly") == "hourly")
}

@Test func normalizedCorrectionRejectsAnUnknownQuoteTypeValue() {
    #expect(CommitPolicy.normalizedCorrection(factPath: "quoteType", input: "flat_rate") == nil)
}

@Test func normalizedCorrectionAcceptsEveryKnownValuationValue() {
    #expect(CommitPolicy.normalizedCorrection(factPath: "valuation", input: "released_value") == "released_value")
    #expect(CommitPolicy.normalizedCorrection(factPath: "valuation", input: "full_value") == "full_value")
    #expect(CommitPolicy.normalizedCorrection(factPath: "valuation", input: "other") == "other")
}

@Test func normalizedCorrectionRejectsAnUnknownValuationValue() {
    #expect(CommitPolicy.normalizedCorrection(factPath: "valuation", input: "named_value_protection") == nil)
}

// MARK: - Fix round 1 finding 2 (testflight-review-flows.md's PR): line-item corrections must
// parse, the same way an enum-constrained correction must be a known value. Before this fix,
// `normalizedCorrection`'s `default` case let any free text through unchanged, so an unparseable
// line-item correction committed into `confirmedFacts` anyway - shown as resolved by
// `QuoteFactRowState.lineItemRows` (`needsReview: false`) while silently dropped from
// `EffectiveQuoteExtraction`, undercounting the cost range and the `lineItemsDontAddUp` rule.

@Test func normalizedCorrectionAcceptsAWellFormedLineItemCorrection() {
    #expect(CommitPolicy.normalizedCorrection(factPath: "lineItems[0]#abcd1234", input: "Fuel surcharge: $45.00") == "Fuel surcharge: $45.00")
}

@Test func normalizedCorrectionRejectsALineItemCorrectionThatDoesNotParse() {
    #expect(CommitPolicy.normalizedCorrection(factPath: "lineItems[0]#abcd1234", input: "not a real line item") == nil)
}

@Test func normalizedCorrectionRejectsALineItemCorrectionWithAnUnparseableAmount() {
    #expect(CommitPolicy.normalizedCorrection(factPath: "lineItems[0]#abcd1234", input: "Fuel surcharge: a lot") == nil)
}

@Test func normalizedCorrectionAcceptsTheLineItemExclusionSentinel() {
    #expect(CommitPolicy.normalizedCorrection(factPath: "lineItems[0]#abcd1234", input: CommitPolicy.lineItemExcludedValue) == CommitPolicy.lineItemExcludedValue)
}

@Test func normalizedCorrectionAllowsFreeTextForANonEnumFactPath() {
    #expect(CommitPolicy.normalizedCorrection(factPath: "cancellationTerms", input: "  Full refund within 48 hours  ") == "Full refund within 48 hours")
}

@Test func normalizedCorrectionRejectsBlankInputForAnyFactPath() {
    #expect(CommitPolicy.normalizedCorrection(factPath: "cancellationTerms", input: "   ") == nil)
    #expect(CommitPolicy.normalizedCorrection(factPath: "vendor.role", input: "") == nil)
}

@Test func brokerVendorRoleStillAutoCommitsWhenVerified() throws {
    let text = SpanNormalization.joinPages(["Acme Movers LLC is a broker, not a carrier."])
    let original = try loadBindingQuoteExtraction()
    let extraction = QuoteExtraction(
        vendor: QuoteVendor(
            name: original.vendor.name, usdot: nil, mcNumber: nil,
            role: SourcedVendorRole(value: .broker, span: Span(page: 1, quote: "Acme Movers LLC is a broker, not a carrier.")),
        ),
        quoteType: original.quoteType, total: nil, lineItems: [], includedServices: [], excludedServices: [],
        inventory: [], basis: original.basis, estimatedWeightLb: nil, estimatedVolumeCuFt: nil,
        valuation: original.valuation, pickupWindow: nil, deliveryWindow: nil, deposit: nil, cancellationTerms: nil,
    )
    let decision = CommitPolicy.decideQuoteExtraction(documentId: UUID(), extraction: extraction, sourceText: text)
    #expect(decision.event.extraction.vendor.role.value == .broker)
    #expect(!decision.reviewItems.map(\.factPath).contains("vendor.role"))
}
