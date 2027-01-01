import Foundation
import Testing

import HomerContracts
@testable import HomerDomain

/// `checkSpans` has no dedicated TypeScript unit test to mirror (packages/ai has no
/// `spans.test.ts`; it's exercised only through the gateway's integration tests), so these are
/// hand-written against the real `QuoteExtraction` fixture every other binding-quote test in this
/// repo uses (schemas/fixtures/QuoteExtraction/binding-quote.json), with a source document whose
/// pages contain every one of its spans verbatim.
func loadBindingQuoteExtraction() throws -> QuoteExtraction {
    let data = try VectorFixtures.load("schemas/fixtures/QuoteExtraction/binding-quote.json")
    return try HomerJSON.decoder.decode(QuoteExtraction.self, from: data)
}

/// Shared with CommitPolicyTests.swift and DocumentCommandsTests.swift - not `private` so those
/// files can reuse the same fully-verifiable source document.
let bindingQuoteSourceText = SpanNormalization.joinPages([
    """
    Smith Movers LLC
    USDOT# 1234567
    MC# 654321
    We are the carrier for this shipment.
    This is a binding estimate.
    charges are based on the actual weight of your shipment
    estimated weight: 8,200 lbs
    """,
    """
    Total: $2,450.00
    Base transportation charge .......... $2,000.00
    Fuel surcharge .......... $450.00
    Includes furniture pads and wrapping
    Packing materials not included
    Pickup window: Nov 3 - Nov 5, 2026
    Delivery window: Nov 8 - Nov 12, 2026
    Deposit required: $500.00
    """,
    """
    1 - Sofa
    12 - Boxes (books)
    Released Value Protection at $0.60 per pound per article.
    """,
    "Full refund if cancelled at least 7 days before the scheduled pickup date.",
])

@Test func checkSpansVerifiesEveryFactWhoseQuoteAndValueAreOnTheStatedPage() throws {
    let extraction = try loadBindingQuoteExtraction()
    let checks = Dictionary(uniqueKeysWithValues: QuoteSpanVerification.checkSpans(extraction, sourceText: bindingQuoteSourceText).map { ($0.factPath, $0) })

    let expectedVerifiedPaths = [
        "vendor.name", "vendor.usdot", "vendor.mcNumber", "vendor.role", "quoteType", "total",
        "lineItems[0]", "lineItems[1]", "includedServices[0]", "excludedServices[0]",
        "inventory[0]", "basis", "estimatedWeightLb", "valuation",
        "pickupWindow", "deliveryWindow", "deposit",
    ]
    for path in expectedVerifiedPaths {
        let check = checks[path]
        #expect(check?.verified == true, "expected \(path) to verify, got \(String(describing: check))")
    }

    // estimatedVolumeCuFt is null in the fixture - no span, no value, correctly unverified.
    #expect(checks["estimatedVolumeCuFt"]?.verified == false)
    #expect(checks["estimatedVolumeCuFt"]?.reason == "no span provided")

    // Fix round 2 item 1: vendor.role is now a real categorical check against
    // vendorRoleKeywordTable (replacing the old unconditional "never verified" rule), so this
    // fixture's genuine "We are the carrier for this shipment." citation *does* verify here -
    // `CommitPolicy`'s asymmetric commit policy (not this span check) is what actually keeps
    // `carrier` review-only regardless (see CommitPolicyTests.swift).
    #expect(checks["vendor.role"]?.page == 1)

    // Fix round 1 item A1: this fixture's own cancellationTerms.value ("Full refund if cancelled
    // at least 7 days before pickup.") and inventory[1].description ("Boxes - books") are each a
    // lightly cleaned-up rendering of their quote, not a literal substring of it ("...before the
    // scheduled pickup date."; "12 - Boxes (books)") - exactly the gap item A1 closes: a quote
    // being genuinely on the page is no longer enough on its own for these to auto-verify.
    #expect(checks["cancellationTerms"]?.verified == false)
    #expect(checks["cancellationTerms"]?.reason == "the quote does not contain the fact's own stated value")
    #expect(checks["inventory[1]"]?.verified == false)
    #expect(checks["inventory[1]"]?.reason == "the quote does not contain the fact's own stated value")

    // Every fact-bearing field produced exactly one check, vendor/line items/services/inventory
    // included - checkSpans should never silently skip a field. The 19 expected-verified paths
    // above, plus estimatedVolumeCuFt (present but unverified since the fixture has no value).
    #expect(checks.count == 20)
}

/// Every generated contract type is an immutable `let`-only struct (schemas/README.md), so a
/// negative-case fixture is built by reconstructing `QuoteExtraction` through its full
/// initializer with only `total` replaced, rather than mutating the decoded fixture in place.
private func bindingQuoteExtraction(replacingTotalWith total: SourcedMoney?) throws -> QuoteExtraction {
    let extraction = try loadBindingQuoteExtraction()
    return QuoteExtraction(
        vendor: extraction.vendor,
        quoteType: extraction.quoteType,
        total: total,
        lineItems: extraction.lineItems,
        includedServices: extraction.includedServices,
        excludedServices: extraction.excludedServices,
        inventory: extraction.inventory,
        basis: extraction.basis,
        estimatedWeightLb: extraction.estimatedWeightLb,
        estimatedVolumeCuFt: extraction.estimatedVolumeCuFt,
        valuation: extraction.valuation,
        pickupWindow: extraction.pickupWindow,
        deliveryWindow: extraction.deliveryWindow,
        deposit: extraction.deposit,
        cancellationTerms: extraction.cancellationTerms,
    )
}

@Test func checkSpansRejectsAQuoteNotFoundOnTheStatedPage() throws {
    let extraction = try bindingQuoteExtraction(replacingTotalWith: SourcedMoney(
        value: Money(amountCents: 245000, currency: "USD"),
        span: Span(page: 2, quote: "Total: $9,999.00 (never appears on the page)"),
    ))
    let checks = QuoteSpanVerification.checkSpans(extraction, sourceText: bindingQuoteSourceText)
    let totalCheck = checks.first { $0.factPath == "total" }
    #expect(totalCheck?.verified == false)
    #expect(totalCheck?.reason == "quote not found, whitespace-normalized, on the stated page")
}

@Test func checkSpansRejectsATrivialQuote() throws {
    let extraction = try bindingQuoteExtraction(replacingTotalWith: SourcedMoney(
        value: Money(amountCents: 245000, currency: "USD"),
        span: Span(page: 2, quote: ": "),
    ))
    let checks = QuoteSpanVerification.checkSpans(extraction, sourceText: bindingQuoteSourceText)
    let totalCheck = checks.first { $0.factPath == "total" }
    #expect(totalCheck?.verified == false)
    #expect(totalCheck?.reason == "quote is too short, or has no letters or digits, to be a verifiable citation")
}

@Test func checkSpansRejectsAGenuineQuoteThatDoesNotSupportTheStatedValue() throws {
    // "Total: $2,450.00" is genuinely on page 2, but the fact claims a different amount.
    let extraction = try bindingQuoteExtraction(replacingTotalWith: SourcedMoney(
        value: Money(amountCents: 999_999, currency: "USD"),
        span: Span(page: 2, quote: "Total: $2,450.00"),
    ))
    let checks = QuoteSpanVerification.checkSpans(extraction, sourceText: bindingQuoteSourceText)
    let totalCheck = checks.first { $0.factPath == "total" }
    #expect(totalCheck?.verified == false)
    #expect(totalCheck?.reason == "the quote does not contain the fact's own stated value")
}

// MARK: - Fix round 1 item A1: categorical and free-text value checks

/// Every generated contract type is an immutable `let`-only struct, so a negative-case fixture
/// is built by reconstructing `QuoteExtraction` through its full initializer with one field
/// replaced, rather than mutating the decoded fixture in place - same pattern as
/// `bindingQuoteExtraction(replacingTotalWith:)` above, generalized to any field.
private func bindingQuoteExtraction(
    quoteType: SourcedQuoteType? = nil,
    vendorRole: SourcedVendorRole? = nil,
    valuation: SourcedValuationType? = nil,
    cancellationTerms: SourcedText? = nil,
    includedServices: [QuoteService]? = nil,
    inventory: [QuoteInventoryItem]? = nil,
) throws -> QuoteExtraction {
    let extraction = try loadBindingQuoteExtraction()
    return QuoteExtraction(
        vendor: QuoteVendor(
            name: extraction.vendor.name, usdot: extraction.vendor.usdot, mcNumber: extraction.vendor.mcNumber,
            role: vendorRole ?? extraction.vendor.role,
        ),
        quoteType: quoteType ?? extraction.quoteType,
        total: extraction.total,
        lineItems: extraction.lineItems,
        includedServices: includedServices ?? extraction.includedServices,
        excludedServices: extraction.excludedServices,
        inventory: inventory ?? extraction.inventory,
        basis: extraction.basis,
        estimatedWeightLb: extraction.estimatedWeightLb,
        estimatedVolumeCuFt: extraction.estimatedVolumeCuFt,
        valuation: valuation ?? extraction.valuation,
        pickupWindow: extraction.pickupWindow,
        deliveryWindow: extraction.deliveryWindow,
        deposit: extraction.deposit,
        cancellationTerms: cancellationTerms ?? extraction.cancellationTerms,
    )
}

/// The security review's own injection case: "This is a non-binding estimate" cited for
/// `binding` must never verify, even though the literal substring "binding" is right there.
@Test func checkSpansRejectsNonBindingTextCitedForBinding() throws {
    let text = SpanNormalization.joinPages(["This is a non-binding estimate."])
    let extraction = try bindingQuoteExtraction(
        quoteType: SourcedQuoteType(value: .binding, span: Span(page: 1, quote: "This is a non-binding estimate.")),
    )
    let check = QuoteSpanVerification.checkSpans(extraction, sourceText: text).first { $0.factPath == "quoteType" }
    #expect(check?.verified == false)
}

@Test func checkSpansVerifiesNonbindingFromTheSameNonBindingText() throws {
    let text = SpanNormalization.joinPages(["This is a non-binding estimate."])
    let extraction = try bindingQuoteExtraction(
        quoteType: SourcedQuoteType(value: .nonbinding, span: Span(page: 1, quote: "This is a non-binding estimate.")),
    )
    let check = QuoteSpanVerification.checkSpans(extraction, sourceText: text).first { $0.factPath == "quoteType" }
    #expect(check?.verified == true)
}

/// The security review's other named injection case: the company name cited for `vendor.role`
/// must never verify in v1 - it always needs review, independent of the keyword table.
@Test func checkSpansRejectsTheCompanyNameCitedForVendorRole() throws {
    let text = SpanNormalization.joinPages(["Smith Movers LLC"])
    let extraction = try bindingQuoteExtraction(
        vendorRole: SourcedVendorRole(value: .carrier, span: Span(page: 1, quote: "Smith Movers LLC")),
    )
    let check = QuoteSpanVerification.checkSpans(extraction, sourceText: text).first { $0.factPath == "vendor.role" }
    #expect(check?.verified == false)
}

@Test func checkSpansVerifiesVendorRoleOnceTheCallerConfirmsTheFmcsaRegistryLookup() throws {
    let text = SpanNormalization.joinPages(["Smith Movers LLC"])
    let extraction = try bindingQuoteExtraction(
        vendorRole: SourcedVendorRole(value: .carrier, span: Span(page: 1, quote: "Smith Movers LLC")),
    )
    let check = QuoteSpanVerification.checkSpans(extraction, sourceText: text, vendorRoleConfirmedByRegistry: true)
        .first { $0.factPath == "vendor.role" }
    #expect(check?.verified == true)
}

@Test func checkValuationLanguageAgainstTheWholeLineAndNeverAssumeTheChoice() throws {
    struct Example: Decodable {
        let value, quote, page: String
        let expected: Bool
    }
    let cases = try VectorFixtures.decode([Example].self, fromVector: "valuation-wording.json")
    #expect(cases.count >= 107)
    for (i, fixture) in cases.enumerated() {
        let text = SpanNormalization.joinPages([fixture.page])
        let extracted = try bindingQuoteExtraction(
            valuation: .init(value: ValuationType(rawValue: fixture.value), span: .init(page: 1, quote: fixture.quote)))
        let decision = CommitPolicy.decideQuoteExtraction(documentId: UUID(), extraction: extracted, sourceText: text)
        let check = decision.verificationReport.spans.first { $0.factPath == "valuation" }
        #expect(check?.verified == fixture.expected, "Example \(i)")
        #expect(decision.event.extraction.valuation.value == .unknown)
        let proposal = decision.reviewItems.first { $0.factPath == "valuation" }
        #expect(proposal?.verified == false && proposal?.displayValue == fixture.value)
    }
}

@Test func checkSpansRecognizesPerArticleWordingInAnExplicitValuationClause() throws {
    let text = SpanNormalization.joinPages(["Valuation coverage is provided at $0.60 per pound per article."])
    let extraction = try bindingQuoteExtraction(
        valuation: SourcedValuationType(
            value: .releasedValue,
            span: Span(page: 1, quote: "Valuation coverage is provided at $0.60 per pound per article."),
        ),
    )
    let check = QuoteSpanVerification.checkSpans(extraction, sourceText: text).first { $0.factPath == "valuation" }
    #expect(check?.verified == true)
}

@Test func checkSpansRejectsCancellationTermsWhoseOwnTextIsNotInItsQuote() throws {
    let text = SpanNormalization.joinPages(["Full refund if cancelled at least 7 days before pickup."])
    let extraction = try bindingQuoteExtraction(
        cancellationTerms: SourcedText(
            value: "No refunds under any circumstances",
            span: Span(page: 1, quote: "Full refund if cancelled at least 7 days before pickup."),
        ),
    )
    let check = QuoteSpanVerification.checkSpans(extraction, sourceText: text).first { $0.factPath == "cancellationTerms" }
    #expect(check?.verified == false)
}

@Test func checkSpansRejectsAnIncludedServiceWhoseOwnDescriptionIsNotInItsQuote() throws {
    let text = SpanNormalization.joinPages(["Includes furniture pads and wrapping."])
    let extraction = try bindingQuoteExtraction(
        includedServices: [QuoteService(description: "Full packing of the kitchen", span: Span(page: 1, quote: "Includes furniture pads and wrapping."))],
    )
    let check = QuoteSpanVerification.checkSpans(extraction, sourceText: text).first { $0.factPath == "includedServices[0]" }
    #expect(check?.verified == false)
}

@Test func checkSpansRejectsAnInventoryItemWhoseOwnDescriptionIsNotInItsQuote() throws {
    let text = SpanNormalization.joinPages(["1 - Sofa"])
    let extraction = try bindingQuoteExtraction(
        inventory: [QuoteInventoryItem(description: "Grand piano", quantity: 1, span: Span(page: 1, quote: "1 - Sofa"))],
    )
    let check = QuoteSpanVerification.checkSpans(extraction, sourceText: text).first { $0.factPath == "inventory[0]" }
    #expect(check?.verified == false)
}

// MARK: - Fix round 1 item A2: invisible text can't verify

/// The reviewer's exact scenario: a PDF whose text *layer* says "Total: $1,200.00" (perhaps
/// hidden or white-on-white) while the page's visible, rendered content - what Vision OCR would
/// actually see - says "$4,800". Text-only verification (no `ocrPageText`) can't tell the
/// difference and verifies; passing the (simulated) OCR text of that page must downgrade it.
@Test func aSpanVerifiedByTextAloneIsDowngradedWhenOCROfItsPageDisagrees() throws {
    let text = SpanNormalization.joinPages(["Total: $1,200.00"])
    let extraction = try loadBindingQuoteExtraction()
    let withTotal = QuoteExtraction(
        vendor: extraction.vendor, quoteType: extraction.quoteType,
        total: SourcedMoney(value: Money(amountCents: 120000, currency: "USD"), span: Span(page: 1, quote: "Total: $1,200.00")),
        lineItems: [], includedServices: [], excludedServices: [], inventory: [], basis: extraction.basis,
        estimatedWeightLb: nil, estimatedVolumeCuFt: nil, valuation: extraction.valuation,
        pickupWindow: nil, deliveryWindow: nil, deposit: nil, cancellationTerms: nil,
    )

    // Pass 1: text-only (no OCR) - the hidden text verifies, since it's genuinely in the
    // extracted text layer.
    let textOnlyChecks = QuoteSpanVerification.checkSpans(withTotal, sourceText: text)
    #expect(textOnlyChecks.first { $0.factPath == "total" }?.verified == true)
    #expect(QuoteSpanVerification.pagesNeedingOCR(textOnlyChecks) == [1])

    // Pass 2: the page's real, visible content (what OCR of the rendered image would return)
    // says $4,800, not $1,200 - the span must be downgraded, not left verified.
    let ocrChecks = QuoteSpanVerification.checkSpans(withTotal, sourceText: text, ocrPageText: [1: "Total: $4,800.00"])
    let ocrTotalCheck = ocrChecks.first { $0.factPath == "total" }
    #expect(ocrTotalCheck?.verified == false)
    #expect(ocrTotalCheck?.reason?.contains("OCR") == true)
}

@Test func aSpanConfirmedByOCRStaysVerified() throws {
    let text = SpanNormalization.joinPages(["Total: $1,200.00"])
    let extraction = try loadBindingQuoteExtraction()
    let withTotal = QuoteExtraction(
        vendor: extraction.vendor, quoteType: extraction.quoteType,
        total: SourcedMoney(value: Money(amountCents: 120000, currency: "USD"), span: Span(page: 1, quote: "Total: $1,200.00")),
        lineItems: [], includedServices: [], excludedServices: [], inventory: [], basis: extraction.basis,
        estimatedWeightLb: nil, estimatedVolumeCuFt: nil, valuation: extraction.valuation,
        pickupWindow: nil, deliveryWindow: nil, deposit: nil, cancellationTerms: nil,
    )
    let checks = QuoteSpanVerification.checkSpans(withTotal, sourceText: text, ocrPageText: [1: "Total: $1,200.00"])
    #expect(checks.first { $0.factPath == "total" }?.verified == true)
}

@Test func checkDecideQuoteExtractionDowngradesAHiddenTextTotalOnceOCRDisagrees() throws {
    let text = SpanNormalization.joinPages(["Total: $1,200.00"])
    let original = try loadBindingQuoteExtraction()
    let withHiddenTotal = QuoteExtraction(
        vendor: original.vendor, quoteType: original.quoteType,
        total: SourcedMoney(value: Money(amountCents: 120000, currency: "USD"), span: Span(page: 1, quote: "Total: $1,200.00")),
        lineItems: [], includedServices: [], excludedServices: [], inventory: [], basis: original.basis,
        estimatedWeightLb: nil, estimatedVolumeCuFt: nil, valuation: original.valuation,
        pickupWindow: nil, deliveryWindow: nil, deposit: nil, cancellationTerms: nil,
    )
    let decision = CommitPolicy.decideQuoteExtraction(
        documentId: UUID(), extraction: withHiddenTotal, sourceText: text, ocrPageText: [1: "Total: $4,800.00"],
    )
    #expect(decision.event.extraction.total == nil)
    #expect(decision.reviewItems.map(\.factPath).contains("total"))
}

@Test func pagesNeedingOCROnlyIncludesPagesBehindAVerifiedCheck() throws {
    let checks = [
        FactSpanCheck(factPath: "a", page: 1, quote: "x", verified: true, reason: nil),
        FactSpanCheck(factPath: "b", page: 2, quote: "y", verified: false, reason: "no"),
        FactSpanCheck(factPath: "c", page: nil, quote: nil, verified: false, reason: "no span provided"),
    ]
    #expect(QuoteSpanVerification.pagesNeedingOCR(checks) == [1])
}

private struct CategoricalCase: Decodable {
    let name: String
    let table: String
    let value: String
    let quote: String
    /// Fix round 2 item 1: about 40 characters of page text immediately before the quote's own
    /// start - a negation may sit just outside the model's cited span. Absent in most vectors.
    let precedingContext: String?
    let expected: Bool
}

private struct CategoricalVectors: Decodable {
    let description: String
    let cases: [CategoricalCase]
}

/// Parity with `packages/ai/src/verifiers/spans.ts`'s keyword tables, driven entirely from
/// `schemas/vectors/categorical-quote-match.json` - run against the real production tables
/// (`QuoteSpanVerification.quoteTypeKeywordTable` etc.), the same pattern `classERedactionVectors`
/// and `valueQuoteMatchVectors` already use.
@Test func categoricalQuoteMatchVectors() throws {
    let vectors = try VectorFixtures.decode(CategoricalVectors.self, fromVector: "categorical-quote-match.json")
    #expect(vectors.cases.count >= 20)

    let tables: [String: QuoteSpanVerification.CategoricalKeywordTable] = [
        "quoteType": QuoteSpanVerification.quoteTypeKeywordTable,
        "basis": QuoteSpanVerification.quoteBasisKeywordTable,
        "valuation": QuoteSpanVerification.valuationKeywordTable,
        "vendorRole": QuoteSpanVerification.vendorRoleKeywordTable,
    ]

    for testCase in vectors.cases {
        guard let table = tables[testCase.table] else {
            Issue.record("unknown table \"\(testCase.table)\" in case \"\(testCase.name)\"")
            continue
        }
        let actual = QuoteSpanVerification.quoteSupportsCategoricalValue(
            testCase.quote, testCase.value, table, precedingContext: testCase.precedingContext ?? "",
        )
        #expect(actual == testCase.expected, "case \"\(testCase.name)\": expected \(testCase.expected), got \(actual)")
    }
}
