// The app selects this client only in Debug. Also exclude the implementation
// and fixtures from both iOS Release binaries. A linker can retain a whole
// module even when production code never constructs the client. Host package
// tests still exercise these responses with optimizations enabled.
#if DEBUG || (SWIFT_PACKAGE && os(macOS))
import Foundation
import HomerContracts
import HomerData
import HomerDomain

/// Canned responses for simulator runs with no `ANTHROPIC_API_KEY` (docs/briefs/
/// phase-1b-ios-quote-flow.md: "A DEBUG-only `--homer-fake-gateway` launch argument serves canned
/// responses built from the eval corpus"). The app wires this in instead of `GatewayClient` when
/// that launch argument is present (`DebugLaunchSupport`), never in a Release build.
///
/// The single scenario here mirrors `schemas/fixtures/ExtractQuoteResponse/binding-quote.json`
/// and `schemas/fixtures/ClassifyDocumentResponse/quote.json` - the same binding-carrier-quote
/// case the eval corpus (`packages/evals/corpus/extract_quote/binding-carrier-released-value`)
/// scores against - rather than the corpus's own `expected.json` fixtures, which hold only the
/// scoring-relevant fields (vendor role, quote type, valuation, cents) and not a full, schema-
/// valid response. `FakeGatewayClientDemoDocument.swift` builds a matching demo PDF whose page
/// text contains every one of this scenario's spans verbatim, so a simulator run's on-device
/// span re-verification genuinely passes rather than merely being faked twice.
public struct FakeGatewayClient: GatewayClientProtocol {
    /// A small, realistic delay so the UI's "Reading your quote…" state is actually visible in a
    /// screenshot, rather than resolving instantly.
    private let delay: Duration

    /// Long enough to read the running screen's own steps, and shorter than the real thing.
    let moverDelay: Duration

    let permit: OnlinePermit?

    public init(delay: Duration = .milliseconds(500), permit: OnlinePermit? = nil, moverDelay: Duration? = nil) {
        self.delay = delay
        self.permit = permit
        self.moverDelay = moverDelay ?? delay
    }

    public func classifyDocument(_ input: RedactedDocumentText) async throws -> ClassifyDocumentResponse {
        try await Task.sleep(for: delay)
        #if DEBUG
        // Deliverable 2 ("low-confidence classification"): a screenshot of the "What is this
        // document?" card - swaps in a below-threshold confidence, everything else identical.
        if ProcessInfo.processInfo.arguments.contains("--homer-screenshot-classification-question") {
            return Self.classifyDocumentResponseLowConfidence
        }
        #endif
        return Self.classifyDocumentResponse
    }

    public func extractQuote(_ input: RedactedDocumentText) async throws -> ExtractQuoteResponse {
        try await Task.sleep(for: delay)
        #if DEBUG
        // Fix round 1 exit criteria: a screenshot of the inconsistency card. The normal fixture's
        // line items genuinely sum to its total, so there is no real-pipeline way to show that
        // card without a second canned scenario - `--homer-screenshot-inconsistency` (DEBUG-only,
        // like every other `--homer-*` flag) swaps in one whose total disagrees with its line
        // items, everything else identical (including every span, so on-device re-verification
        // still genuinely passes).
        if ProcessInfo.processInfo.arguments.contains("--homer-screenshot-inconsistency") {
            return Self.extractQuoteResponseWithArithmeticMismatch
        }
        // Deliverable 1 ("unverified quote line items"): a screenshot of the line-item review
        // state - swaps in a line item whose span cites text that isn't actually on the demo
        // PDF's page, so on-device re-verification genuinely fails it rather than being faked.
        if ProcessInfo.processInfo.arguments.contains("--homer-screenshot-line-item-review") {
            return Self.extractQuoteResponseWithUnverifiedLineItem
        }
        // Phase 2a (docs/briefs/phase-2a-compare-quotes.md "DEBUG seed: three synthetic quotes
        // for one move"): unlike every scenario above, these two are picked by the *document's
        // own content*, not a launch argument - `--homer-seed-demo-compare-quotes`
        // (`DebugLaunchSupport`) imports three distinct demo PDFs through the real pipeline in
        // one run, so each one's `extractQuote` call needs its own matching canned response
        // rather than all three getting the same one back.
        if input.text.contains(TwoPageQuote.company) {
            let report = QuoteVerification.buildReport(TwoPageQuote.proposal, sourceText: input.text)
            return .init(output: TwoPageQuote.proposal, verification: report, attempts: Self.extractQuoteResponse.attempts)
        }
        if input.text.contains(Self.figureVendor) { return Self.misreadFigures() }
        #endif
        if input.text.contains("Practice Pine Van Lines") {
            return Self.extractQuoteResponseCarrierNonbinding
        }
        if input.text.contains("Practice Harbor Brokers") {
            return Self.extractQuoteResponseBrokerNonbindingLowMatch
        }
        return Self.extractQuoteResponse
    }

    public func extractRentalReservation(_ input: ReservationDocument) async throws -> ExtractRentalReservationResponse {
        try await Task.sleep(for: delay)
        return input.demoResponse()
    }

    public func inventoryFromCapture(_ input: PreparedInventoryInput) async throws -> InventoryFromCaptureResponse {
        try await Task.sleep(for: delay)
        return Self.inventoryFromCaptureResponse
    }

    public func boxContentsStep(_ input: PreparedBoxStep) async throws -> BoxContentsStepResponse {
        try await Task.sleep(for: delay)
        return input.sampleResponse()
    }

    public func planPacking(_ input: PackingRequest) async throws -> PlanPackingResponse {
        try permit?.requirePacking(input)
        try await Task.sleep(for: delay)
        try permit?.requirePacking(input)
        return input.demoResponse()
    }

    public func packingGuidance(_ input: PreparedPackingGuidanceInput) async throws -> PackingGuidanceResponse {
        try permit?.requireGuidance(input)
        try await Task.sleep(for: delay)
        try permit?.requireGuidance(input)
        return Self.packingGuidanceResponse(for: input.value)
    }

    /// Mirrors `extractQuoteResponse`'s own vendor (USDOT# 99000002, "we are the carrier for this
    /// shipment") with an active carrier-only FMCSA registration, so the quote card's registration
    /// badge shows "Carrier" in the normal screenshot scenario (docs/briefs/phase-1d-wiring.md
    /// deliverable 3). Branches by USDOT (`input.usdot`), the same way `extractQuote` branches by
    /// content, for the comparison screen's own two extra demo vendors.
    public func lookupFmcsa(_ input: FmcsaLookupInput) async throws -> VendorRegistration {
        try await Task.sleep(for: delay)
        switch input.usdot {
        case Self.vendorRegistrationCarrierNonbinding.usdot: return Self.vendorRegistrationCarrierNonbinding
        case Self.vendorRegistrationBroker.usdot: return Self.vendorRegistrationBroker
        default: return Self.vendorRegistration
        }
    }

    /// No-op: a fake, DEBUG-only client has no App Attest credential of its own to delete.
    public func resetCredentials() async {}

    public static let vendorRegistration = VendorRegistration(
        source: .fmcsaQcmobile, usdot: "99000002", legalName: "PRACTICE CEDAR MOVERS", dbaName: nil, mcNumbers: ["654321"],
        allowedToOperate: true, operatingStatus: .active,
        authorities: [
            VendorRegistrationAuthority(kind: .carrierCommon, status: .active),
            VendorRegistrationAuthority(kind: .carrierContract, status: .none),
            VendorRegistrationAuthority(kind: .broker, status: .none),
        ],
        householdGoods: true, outOfServiceOn: nil, safetyRating: "Satisfactory", checkedAt: Date(),
    )

    /// `extractQuoteResponseCarrierNonbinding`'s vendor (Practice Pine Van Lines, USDOT# 99000003) -
    /// active carrier authority only, same shape as `vendorRegistration` above.
    public static let vendorRegistrationCarrierNonbinding = VendorRegistration(
        source: .fmcsaQcmobile, usdot: "99000003", legalName: "PRACTICE PINE VAN LINES", dbaName: nil, mcNumbers: ["765432"],
        allowedToOperate: true, operatingStatus: .active,
        authorities: [
            VendorRegistrationAuthority(kind: .carrierCommon, status: .active),
            VendorRegistrationAuthority(kind: .carrierContract, status: .none),
            VendorRegistrationAuthority(kind: .broker, status: .none),
        ],
        householdGoods: true, outOfServiceOn: nil, safetyRating: "Satisfactory", checkedAt: Date(),
    )

    /// `extractQuoteResponseBrokerNonbindingLowMatch`'s vendor (Practice Harbor Brokers, USDOT#
    /// 99000004) - active broker authority only, so `QuoteAnalysisWiring.resolveVendorRole`/
    /// `QuoteRiskAssessor.appendBrokerFlag` resolve it to broker from FMCSA directly, with no
    /// confirmation needed (docs/briefs/phase-2a-compare-quotes.md: "broker... from FMCSA").
    public static let vendorRegistrationBroker = VendorRegistration(
        source: .fmcsaQcmobile, usdot: "99000004", legalName: "PRACTICE HARBOR BROKERS", dbaName: nil, mcNumbers: ["876543"],
        allowedToOperate: true, operatingStatus: .active,
        authorities: [
            VendorRegistrationAuthority(kind: .carrierCommon, status: .none),
            VendorRegistrationAuthority(kind: .carrierContract, status: .none),
            VendorRegistrationAuthority(kind: .broker, status: .active),
        ],
        householdGoods: true, outOfServiceOn: nil, safetyRating: "Satisfactory", checkedAt: Date(),
    )

    /// Mirrors schemas/fixtures/ClassifyDocumentResponse/quote.json.
    public static let classifyDocumentResponse = ClassifyDocumentResponse(
        output: ClassifyDocumentOutput(kind: .quote, confidence: 0.93),
        verification: VerificationReport(spans: [], arithmetic: [], dates: []),
        attempts: [
            GatewayAttempt(
                task: "classify_document", taskVersion: "1", adapter: "anthropic", model: "claude-haiku-4-5",
                inputTokens: 900, outputTokens: 40, costMicroUsd: 1100, latencyMs: 800, outcome: .valid,
            )
        ],
    )

    /// Mirrors schemas/fixtures/ExtractQuoteResponse/binding-quote.json. The `verification` field
    /// is not load-bearing - the app always rebuilds its own `VerificationReport` from its own
    /// copy of the source text (`QuoteVerification.buildReport`) rather than trusting the
    /// gateway's - but is filled in here for realism, matching the fixture.
    public static let extractQuoteResponse = ExtractQuoteResponse(
        output: QuoteExtraction(
            vendor: QuoteVendor(
                name: SourcedText(value: "Practice Cedar Movers", span: Span(page: 1, quote: "Practice Cedar Movers")),
                usdot: SourcedText(value: "99000002", span: Span(page: 1, quote: "USDOT# 99000002")),
                mcNumber: SourcedText(value: "654321", span: Span(page: 1, quote: "MC# 654321")),
                role: SourcedVendorRole(value: .carrier, span: Span(page: 1, quote: "We are the carrier for this shipment.")),
            ),
            quoteType: SourcedQuoteType(value: .binding, span: Span(page: 1, quote: "This is a binding estimate.")),
            total: SourcedMoney(value: Money(amountCents: 245000, currency: "USD"), span: Span(page: 2, quote: "Total: $2,450.00")),
            lineItems: [
                QuoteLineItem(description: "Base transportation charge", amount: Money(amountCents: 200000, currency: "USD"), span: Span(page: 2, quote: "Base transportation charge .......... $2,000.00")),
                QuoteLineItem(description: "Fuel surcharge", amount: Money(amountCents: 45000, currency: "USD"), span: Span(page: 2, quote: "Fuel surcharge .......... $450.00")),
            ],
            includedServices: [
                QuoteService(description: "Furniture pads and wrapping", span: Span(page: 2, quote: "Includes furniture pads and wrapping"))
            ],
            excludedServices: [
                QuoteService(description: "Packing materials", span: Span(page: 2, quote: "Packing materials not included"))
            ],
            inventory: [
                QuoteInventoryItem(description: "Sofa", quantity: 1, span: Span(page: 3, quote: "1 - Sofa")),
                QuoteInventoryItem(description: "Boxes - books", quantity: 12, span: Span(page: 3, quote: "12 - Boxes (books)")),
            ],
            basis: SourcedQuoteBasis(value: .weight, span: Span(page: 1, quote: "charges are based on the actual weight of your shipment")),
            estimatedWeightLb: SourcedNumber(value: 8200, span: Span(page: 1, quote: "estimated weight: 8,200 lbs")),
            estimatedVolumeCuFt: nil,
            valuation: SourcedValuationType(value: .releasedValue, span: Span(page: 3, quote: "Released Value Protection at $0.60 per pound per article.")),
            pickupWindow: SourcedDateWindow(
                value: DateWindow(earliestOn: CalendarDate(year: 2026, month: 11, day: 3), latestOn: CalendarDate(year: 2026, month: 11, day: 5), flexibility: .flexible),
                span: Span(page: 2, quote: "Pickup window: Nov 3 - Nov 5, 2026"),
            ),
            deliveryWindow: SourcedDateWindow(
                value: DateWindow(earliestOn: CalendarDate(year: 2026, month: 11, day: 8), latestOn: CalendarDate(year: 2026, month: 11, day: 12), flexibility: .flexible),
                span: Span(page: 2, quote: "Delivery window: Nov 8 - Nov 12, 2026"),
            ),
            deposit: SourcedMoney(value: Money(amountCents: 50000, currency: "USD"), span: Span(page: 2, quote: "Deposit required: $500.00")),
            cancellationTerms: SourcedText(
                value: "Full refund if cancelled at least 7 days before pickup.",
                span: Span(page: 4, quote: "Full refund if cancelled at least 7 days before the scheduled pickup date."),
            ),
        ),
        verification: VerificationReport(
            spans: [FactSpanCheck(factPath: "vendor.name", page: 1, quote: "Practice Cedar Movers", verified: true, reason: nil)],
            arithmetic: [ArithmeticCheck(description: "line items vs total", expectedCents: 245000, actualCents: 245000, toleranceCents: 100, passed: true)],
            dates: [DateCheck(description: "pickup window is ordered (earliest <= latest)", passed: true, reason: nil)],
        ),
        attempts: [
            GatewayAttempt(
                task: "extract_quote", taskVersion: "1", adapter: "anthropic", model: "claude-sonnet-5",
                inputTokens: 1800, outputTokens: 650, costMicroUsd: 10100, latencyMs: 2200, outcome: .valid,
            )
        ],
    )

    /// Phase 2a's second demo quote (docs/briefs/phase-2a-compare-quotes.md "carrier
    /// nonbinding"): a different carrier (Practice Pine Van Lines, USDOT# 99000003 -
    /// `vendorRegistrationCarrierNonbinding`), a nonbinding quote type, and - deliberately, for
    /// variety across the three demo quotes - Full Value Protection, the favorable valuation
    /// CommitPolicy always forces to review, so the comparison screen's own "Check this" state
    /// has a real example to show. Its listed inventory (sofa, 6 medium boxes, a floor lamp)
    /// matches `inventoryFromCaptureResponse`'s own three items closely, for contrast with the
    /// third demo quote's deliberately low match. `DebugLaunchSupport.
    /// makeDemoQuotePDFDataCarrierNonbinding` is the matching demo PDF whose page text contains
    /// every span below verbatim.
    public static let extractQuoteResponseCarrierNonbinding = ExtractQuoteResponse(
        output: QuoteExtraction(
            vendor: QuoteVendor(
                name: SourcedText(value: "Practice Pine Van Lines", span: Span(page: 1, quote: "Practice Pine Van Lines")),
                usdot: SourcedText(value: "99000003", span: Span(page: 1, quote: "USDOT# 99000003")),
                mcNumber: SourcedText(value: "765432", span: Span(page: 1, quote: "MC# 765432")),
                role: SourcedVendorRole(value: .carrier, span: Span(page: 1, quote: "We are the carrier for this shipment.")),
            ),
            quoteType: SourcedQuoteType(value: .nonbinding, span: Span(page: 1, quote: "This is a nonbinding estimate.")),
            total: SourcedMoney(value: Money(amountCents: 310_000, currency: "USD"), span: Span(page: 2, quote: "Total: $3,100.00")),
            lineItems: [
                QuoteLineItem(
                    description: "Base transportation charge", amount: Money(amountCents: 260_000, currency: "USD"),
                    span: Span(page: 2, quote: "Base transportation charge .......... $2,600.00"),
                ),
                QuoteLineItem(
                    description: "Fuel surcharge", amount: Money(amountCents: 50_000, currency: "USD"),
                    span: Span(page: 2, quote: "Fuel surcharge .......... $500.00"),
                ),
            ],
            includedServices: [],
            excludedServices: [],
            inventory: [
                QuoteInventoryItem(description: "Sofa", quantity: 1, span: Span(page: 3, quote: "1 - Sofa")),
                QuoteInventoryItem(description: "Boxes (medium)", quantity: 6, span: Span(page: 3, quote: "6 - Boxes (medium)")),
                QuoteInventoryItem(description: "Floor lamp", quantity: 1, span: Span(page: 3, quote: "1 - Floor lamp")),
            ],
            basis: SourcedQuoteBasis(value: .weight, span: Span(page: 1, quote: "charges are based on the actual weight of your shipment")),
            estimatedWeightLb: SourcedNumber(value: 7900, span: Span(page: 1, quote: "estimated weight: 7,900 lbs")),
            estimatedVolumeCuFt: nil,
            valuation: SourcedValuationType(
                value: .fullValue, span: Span(page: 3, quote: "Full Value Protection included at no extra charge."),
            ),
            pickupWindow: SourcedDateWindow(
                value: DateWindow(earliestOn: CalendarDate(year: 2026, month: 11, day: 4), latestOn: CalendarDate(year: 2026, month: 11, day: 6), flexibility: .flexible),
                span: Span(page: 2, quote: "Pickup window: Nov 4 - Nov 6, 2026"),
            ),
            deliveryWindow: SourcedDateWindow(
                value: DateWindow(earliestOn: CalendarDate(year: 2026, month: 11, day: 9), latestOn: CalendarDate(year: 2026, month: 11, day: 13), flexibility: .flexible),
                span: Span(page: 2, quote: "Delivery window: Nov 9 - Nov 13, 2026"),
            ),
            deposit: SourcedMoney(value: Money(amountCents: 30_000, currency: "USD"), span: Span(page: 2, quote: "Deposit required: $300.00")),
            cancellationTerms: SourcedText(
                value: "Full refund if cancelled at least 5 days before pickup.",
                span: Span(page: 4, quote: "Full refund if cancelled at least 5 days before the scheduled pickup date."),
            ),
        ),
        verification: VerificationReport(
            spans: [FactSpanCheck(factPath: "vendor.name", page: 1, quote: "Practice Pine Van Lines", verified: true, reason: nil)],
            arithmetic: [ArithmeticCheck(description: "line items vs total", expectedCents: 310_000, actualCents: 310_000, toleranceCents: 100, passed: true)],
            dates: [DateCheck(description: "pickup window is ordered (earliest <= latest)", passed: true, reason: nil)],
        ),
        attempts: [
            GatewayAttempt(
                task: "extract_quote", taskVersion: "1", adapter: "anthropic", model: "claude-sonnet-5",
                inputTokens: 1800, outputTokens: 650, costMicroUsd: 10100, latencyMs: 2200, outcome: .valid,
            )
        ],
    )

    /// Phase 2a's third demo quote (docs/briefs/phase-2a-compare-quotes.md "broker nonbinding
    /// with a low match and a minimum-valuation flag"): a broker (Practice Harbor Brokers,
    /// USDOT# 99000004 - `vendorRegistrationBroker`, active broker authority only, so the
    /// comparison screen resolves "Who has your stuff" to Broker straight from FMCSA), nonbinding,
    /// and Released Value Protection (`QuoteRiskAssessor`'s `releasedValueProtection` rule - the
    /// brief's "minimum-valuation flag": "the FMCSA minimum... pays by weight, not value"). Its
    /// listed inventory (just a desk) covers almost none of `inventoryFromCaptureResponse`'s own
    /// sofa/boxes/floor lamp, so `QuoteComparisonBuilder`'s inventory-match row reads low.
    /// `DebugLaunchSupport.makeDemoQuotePDFDataBrokerNonbinding` is the matching demo PDF.
    public static let extractQuoteResponseBrokerNonbindingLowMatch = ExtractQuoteResponse(
        output: QuoteExtraction(
            vendor: QuoteVendor(
                name: SourcedText(value: "Practice Harbor Brokers", span: Span(page: 1, quote: "Practice Harbor Brokers")),
                usdot: SourcedText(value: "99000004", span: Span(page: 1, quote: "USDOT# 99000004")),
                mcNumber: SourcedText(value: "876543", span: Span(page: 1, quote: "MC# 876543")),
                role: SourcedVendorRole(value: .broker, span: Span(page: 1, quote: "We are a broker arranging your shipment.")),
            ),
            quoteType: SourcedQuoteType(value: .nonbinding, span: Span(page: 1, quote: "This is a nonbinding estimate.")),
            total: SourcedMoney(value: Money(amountCents: 289_000, currency: "USD"), span: Span(page: 2, quote: "Total: $2,890.00")),
            lineItems: [
                QuoteLineItem(
                    description: "Base transportation charge", amount: Money(amountCents: 240_000, currency: "USD"),
                    span: Span(page: 2, quote: "Base transportation charge .......... $2,400.00"),
                ),
                QuoteLineItem(
                    description: "Fuel surcharge", amount: Money(amountCents: 49_000, currency: "USD"),
                    span: Span(page: 2, quote: "Fuel surcharge .......... $490.00"),
                ),
            ],
            includedServices: [],
            excludedServices: [],
            inventory: [
                QuoteInventoryItem(description: "Desk", quantity: 1, span: Span(page: 3, quote: "1 - Desk"))
            ],
            basis: SourcedQuoteBasis(value: .weight, span: Span(page: 1, quote: "charges are based on the actual weight of your shipment")),
            estimatedWeightLb: SourcedNumber(value: 9500, span: Span(page: 1, quote: "estimated weight: 9,500 lbs")),
            estimatedVolumeCuFt: nil,
            valuation: SourcedValuationType(
                value: .releasedValue, span: Span(page: 3, quote: "Released Value Protection at $0.60 per pound per article."),
            ),
            pickupWindow: SourcedDateWindow(
                value: DateWindow(earliestOn: CalendarDate(year: 2026, month: 11, day: 5), latestOn: CalendarDate(year: 2026, month: 11, day: 7), flexibility: .flexible),
                span: Span(page: 2, quote: "Pickup window: Nov 5 - Nov 7, 2026"),
            ),
            deliveryWindow: SourcedDateWindow(
                value: DateWindow(earliestOn: CalendarDate(year: 2026, month: 11, day: 10), latestOn: CalendarDate(year: 2026, month: 11, day: 15), flexibility: .flexible),
                span: Span(page: 2, quote: "Delivery window: Nov 10 - Nov 15, 2026"),
            ),
            deposit: SourcedMoney(value: Money(amountCents: 20_000, currency: "USD"), span: Span(page: 2, quote: "Deposit required: $200.00")),
            cancellationTerms: SourcedText(
                value: "Full refund if cancelled at least 3 days before pickup.",
                span: Span(page: 4, quote: "Full refund if cancelled at least 3 days before the scheduled pickup date."),
            ),
        ),
        verification: VerificationReport(
            spans: [FactSpanCheck(factPath: "vendor.name", page: 1, quote: "Practice Harbor Brokers", verified: true, reason: nil)],
            arithmetic: [ArithmeticCheck(description: "line items vs total", expectedCents: 289_000, actualCents: 289_000, toleranceCents: 100, passed: true)],
            dates: [DateCheck(description: "pickup window is ordered (earliest <= latest)", passed: true, reason: nil)],
        ),
        attempts: [
            GatewayAttempt(
                task: "extract_quote", taskVersion: "1", adapter: "anthropic", model: "claude-sonnet-5",
                inputTokens: 1800, outputTokens: 650, costMicroUsd: 10100, latencyMs: 2200, outcome: .valid,
            )
        ],
    )

    /// `--homer-screenshot-classification-question`'s scenario (docs/briefs/
    /// testflight-review-flows.md deliverable 2): confidence below `CommitPolicy.
    /// classificationAutoCommitThreshold`, so the "What is this document?" card shows instead of
    /// extraction running automatically.
    static let classifyDocumentResponseLowConfidence = ClassifyDocumentResponse(
        output: ClassifyDocumentOutput(kind: .quote, confidence: 0.5),
        verification: VerificationReport(spans: [], arithmetic: [], dates: []),
        attempts: [
            GatewayAttempt(
                task: "classify_document", taskVersion: "1", adapter: "anthropic", model: "claude-haiku-4-5",
                inputTokens: 900, outputTokens: 40, costMicroUsd: 1100, latencyMs: 800, outcome: .valid,
            )
        ],
    )

    /// `--homer-screenshot-line-item-review`'s scenario (docs/briefs/testflight-review-flows.md
    /// deliverable 1): identical to `extractQuoteResponse` except the fuel surcharge's span cites
    /// text that was never actually on the demo PDF's page 2 - the same "hallucinated citation"
    /// shape `QuoteSpanVerificationTests`/`CommitPolicyTests.mixedVerificationExtraction` exercise
    /// - so on-device re-verification genuinely fails it, and it becomes a "Check this" line item
    /// review candidate instead of silently committing.
    static let extractQuoteResponseWithUnverifiedLineItem = ExtractQuoteResponse(
        output: QuoteExtraction(
            vendor: extractQuoteResponse.output.vendor,
            quoteType: extractQuoteResponse.output.quoteType,
            total: extractQuoteResponse.output.total,
            lineItems: [
                extractQuoteResponse.output.lineItems[0],
                QuoteLineItem(
                    description: "Fuel surcharge", amount: Money(amountCents: 45000, currency: "USD"),
                    span: Span(page: 2, quote: "Fuel surcharge .......... $999.00"),
                ),
            ],
            includedServices: extractQuoteResponse.output.includedServices,
            excludedServices: extractQuoteResponse.output.excludedServices,
            inventory: extractQuoteResponse.output.inventory,
            basis: extractQuoteResponse.output.basis,
            estimatedWeightLb: extractQuoteResponse.output.estimatedWeightLb,
            estimatedVolumeCuFt: extractQuoteResponse.output.estimatedVolumeCuFt,
            valuation: extractQuoteResponse.output.valuation,
            pickupWindow: extractQuoteResponse.output.pickupWindow,
            deliveryWindow: extractQuoteResponse.output.deliveryWindow,
            deposit: extractQuoteResponse.output.deposit,
            cancellationTerms: extractQuoteResponse.output.cancellationTerms,
        ),
        verification: extractQuoteResponse.verification,
        attempts: extractQuoteResponse.attempts,
    )

    /// `--homer-screenshot-inconsistency`'s scenario: identical to `extractQuoteResponse` except
    /// the total - $4,800.00 instead of the genuine $2,450.00 the line items ($2,000 + $450) sum
    /// to - so `checkArithmetic` flags it while every span (including `total`'s own, still citing
    /// the real "Total: $2,450.00" text) re-verifies normally. Fix round 1 item 14's "the
    /// inconsistency card shows the numbers" reads directly off this mismatch.
    static let extractQuoteResponseWithArithmeticMismatch = ExtractQuoteResponse(
        output: QuoteExtraction(
            vendor: extractQuoteResponse.output.vendor,
            quoteType: extractQuoteResponse.output.quoteType,
            total: SourcedMoney(value: Money(amountCents: 480000, currency: "USD"), span: extractQuoteResponse.output.total!.span),
            lineItems: extractQuoteResponse.output.lineItems,
            includedServices: extractQuoteResponse.output.includedServices,
            excludedServices: extractQuoteResponse.output.excludedServices,
            inventory: extractQuoteResponse.output.inventory,
            basis: extractQuoteResponse.output.basis,
            estimatedWeightLb: extractQuoteResponse.output.estimatedWeightLb,
            estimatedVolumeCuFt: extractQuoteResponse.output.estimatedVolumeCuFt,
            valuation: extractQuoteResponse.output.valuation,
            pickupWindow: extractQuoteResponse.output.pickupWindow,
            deliveryWindow: extractQuoteResponse.output.deliveryWindow,
            deposit: extractQuoteResponse.output.deposit,
            cancellationTerms: extractQuoteResponse.output.cancellationTerms,
        ),
        verification: extractQuoteResponse.verification,
        attempts: extractQuoteResponse.attempts,
    )

    /// Offline sample responses. No caller-provided prose, pretended
    /// provider or live usage is echoed into a practice session.
    public static func packingGuidanceResponse(for input: PackingGuidanceInput) -> PackingGuidanceResponse {
        let advice: [GuidanceCard]
        if input.whoPacks == .mover {
            let warning = input.item.fragile
                ? "Point out the fragile parts and ask how the crew plans to protect them."
                : "Confirm the crew will pack this piece and check which supplies are included."
            advice = [.guidanceWarningAction(.init(type: "warning", text: warning))]
        } else {
            let check = input.item.fragile
                ? "Check for cracks and protect each delicate piece separately."
                : "Check the condition and account for every part before packing."
            let warning = input.item.quantityIsEstimate
                ? "Confirm the count before choosing supplies."
                : "Check the actual weight and carton rating before closing a box."
            advice = [
                .guidanceTechniqueAction(.init(type: "technique", steps: [
                    check, "Keep padding between pieces. Leave room for it when checking the fit.",
                ])),
                .guidanceMaterialsAction(.init(
                    type: "materials", name: "Sheets of packing paper",
                    quantity: .init(lowCount: 2, highCount: 4, confidence: 0.4, method: "Sample group estimate"),
                    reason: "A starting example for separating surfaces. Check the actual size and count."
                )),
                .guidanceTimeEstimateAction(.init(
                    type: "time_estimate", label: "Prepare the group",
                    minutes: .init(lowMin: 10, highMin: 20, confidence: 0.4, method: "Sample group estimate")
                )),
                .guidanceWarningAction(.init(type: "warning", text: warning)),
                .guidanceAskUserAction(.init(
                    type: "ask_user", id: "q1", question: "Will you need part of this group before pickup?",
                    options: ["Keep some out", "Pack the full group", "Check later"]
                )),
                .guidanceNoteAction(.init(type: "note", text: "Keep a private list of what went into each carton.")),
            ]
        }
        return PackingGuidanceResponse(
            output: .init(actions: advice),
            verification: .init(spans: [], arithmetic: [], dates: []),
            attempts: [
                .init(
                    task: "packing_guidance", taskVersion: "2", adapter: "fake", model: "scripted",
                    inputTokens: 0, outputTokens: 0, costMicroUsd: 0, latencyMs: 0, outcome: .valid
                )
            ]
        )
    }

    public static let inventoryFromCaptureResponse = InventoryFromCaptureResponse(
        output: InventoryCandidates(
            items: [
                InventoryCandidateItem(
                    label: "Blue sofa", category: .furniture, quantity: 1, quantityIsEstimate: false,
                    volume: VolumeRange(lowCuFt: 30, highCuFt: 45, confidence: 0.6, method: "category_prior"),
                    weight: WeightRange(lowLb: 100, highLb: 180, confidence: 0.6, method: "category_prior"),
                    dimensionRange: DimensionRange(lowIn: 78, highIn: 84, confidence: 0.5, method: "category_prior"),
                    seenInImageIndex: 0, boundingBox: BoundingBox(x: 0.1, y: 0.4, width: 0.6, height: 0.4),
                    fragile: false, disassemblyNotes: nil, confidence: 0.85,
                ),
                InventoryCandidateItem(
                    label: "Moving boxes, medium", category: .boxes, quantity: 6, quantityIsEstimate: true,
                    volume: VolumeRange(lowCuFt: 12, highCuFt: 24, confidence: 0.6, method: "category_prior"),
                    weight: WeightRange(lowLb: 60, highLb: 180, confidence: 0.6, method: "category_prior"),
                    dimensionRange: nil,
                    seenInImageIndex: 0, boundingBox: BoundingBox(x: 0.65, y: 0.5, width: 0.3, height: 0.3),
                    fragile: false, disassemblyNotes: nil, confidence: 0.7,
                ),
                InventoryCandidateItem(
                    label: "Floor lamp", category: .decor, quantity: 1, quantityIsEstimate: false,
                    volume: VolumeRange(lowCuFt: 3, highCuFt: 5, confidence: 0.5, method: "category_prior"),
                    weight: WeightRange(lowLb: 8, highLb: 15, confidence: 0.5, method: "category_prior"),
                    dimensionRange: DimensionRange(lowIn: 55, highIn: 65, confidence: 0.5, method: "category_prior"),
                    seenInImageIndex: 1, boundingBox: BoundingBox(x: 0.3, y: 0.1, width: 0.2, height: 0.7),
                    // Fix round 1 item 1: a non-nil disassemblyNotes fixture value, so a
                    // screenshot of the review screen's row can actually show one.
                    fragile: true, disassemblyNotes: "Shade lifts off the base for transport.", confidence: 0.8,
                ),
            ],
            roomNotes: "Some clutter near the window; otherwise a clear view of the furniture.",
        ),
        verification: InventoryVerificationReport(
            structuralChecks: [
                InventoryCheck(description: "item 0 ('Blue sofa'): weight range", passed: true, reason: nil, itemIndices: [0]),
                InventoryCheck(description: "item 1 ('Moving boxes, medium'): weight range", passed: true, reason: nil, itemIndices: [1]),
                InventoryCheck(description: "item 2 ('Floor lamp'): weight range", passed: true, reason: nil, itemIndices: [2]),
            ],
            plausibilityChecks: [
                InventoryCheck(description: "item 0 ('Blue sofa', furniture): plausibility vs 'sofa' prior (x1)", passed: true, reason: nil, itemIndices: [0]),
                InventoryCheck(description: "item 1 ('Moving boxes, medium', boxes): plausibility vs 'box' prior (x6)", passed: true, reason: nil, itemIndices: [1]),
                InventoryCheck(description: "item 2 ('Floor lamp', decor): plausibility vs 'decor' prior (x1)", passed: true, reason: nil, itemIndices: [2]),
            ],
            duplicateFlags: [],
        ),
        attempts: [
            GatewayAttempt(
                task: "inventory_from_capture", taskVersion: "2", adapter: "anthropic", model: "claude-sonnet-5",
                inputTokens: 2200, outputTokens: 900, costMicroUsd: 13400, latencyMs: 3100, outcome: .valid,
            )
        ],
    )
}
#endif
