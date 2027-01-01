import Foundation
import HomerContracts

@testable import HomerDomain

// Shared builders for the phase-1d-core test files (QuoteInventoryMatchingTests,
// QuoteRiskAssessorTests, QuoteCostEstimatorTests, AttentionCardBuilderTests): each test overrides
// only the fields it cares about instead of repeating QuoteExtraction's full 15-field shape.

func span(_ quote: String = "source text", page: Int = 1) -> Span {
    Span(page: page, quote: quote)
}

func makeQuote(
    vendorRole: VendorRole = .carrier,
    quoteType: QuoteType = .binding,
    totalCents: Int?,
    lineItemCents: [Int] = [],
    inventory: [QuoteInventoryItem] = [],
    valuation: ValuationType = .fullValue,
    depositCents: Int? = nil,
    estimatedVolumeCuFt: Double? = nil,
    // Phase 2c (docs/briefs/phase-2c-questions-to-send.md): `nil` lets a test exercise "the
    // document doesn't state a vendor name" without hand-building the full 15-field shape.
    vendorName: String? = "Acme Movers",
) -> QuoteExtraction {
    QuoteExtraction(
        vendor: QuoteVendor(
            name: vendorName.map { SourcedText(value: $0, span: span()) },
            usdot: SourcedText(value: "1234567", span: span()),
            mcNumber: nil,
            role: SourcedVendorRole(value: vendorRole, span: span()),
        ),
        quoteType: SourcedQuoteType(value: quoteType, span: span()),
        total: totalCents.map { SourcedMoney(value: Money(amountCents: $0, currency: "USD"), span: span()) },
        lineItems: lineItemCents.enumerated().map { index, cents in
            QuoteLineItem(description: "Line \(index)", amount: Money(amountCents: cents, currency: "USD"), span: span())
        },
        includedServices: [],
        excludedServices: [],
        inventory: inventory,
        basis: SourcedQuoteBasis(value: .weight, span: span()),
        estimatedWeightLb: nil,
        estimatedVolumeCuFt: estimatedVolumeCuFt.map { SourcedNumber(value: $0, span: span()) },
        valuation: SourcedValuationType(value: valuation, span: span()),
        pickupWindow: nil,
        deliveryWindow: nil,
        deposit: depositCents.map { SourcedMoney(value: Money(amountCents: $0, currency: "USD"), span: span()) },
        cancellationTerms: nil,
    )
}

func quoteItem(_ description: String, quantity: Int? = nil) -> QuoteInventoryItem {
    QuoteInventoryItem(description: description, quantity: quantity, span: span())
}

/// A verified-fact-path set covering every entry in `quote`, for `matchInventory` tests that
/// aren't themselves about verification (fix round 1, item 3 added a required `verifiedFactPaths`
/// parameter; this keeps those call sites' original "everything is verified" behavior explicit).
func allVerified(_ quote: [QuoteInventoryItem]) -> Set<String> {
    Set(quote.indices.map { "inventory[\($0)]" })
}

func householdItem(
    _ label: String, category: ItemCategory = .furniture, quantity: Int = 1,
    weightLb: (low: Double, high: Double)? = nil,
) -> InventoryItemSummary {
    InventoryItemSummary(
        label: label, category: category, quantity: quantity, volumeRange: nil,
        weightRange: weightLb.map { WeightRange(lowLb: $0.low, highLb: $0.high, confidence: nil, method: nil) },
    )
}

/// Like `householdItem(_:)` above, but the full `ItemProjection` that `QuoteAnalysisWiring.
/// movingHouseholdItemSummaries`/`InventoryTotals.movingItems` filter by disposition before
/// `computeAnalysis` ever sees them (docs/briefs/phase-2b-make-everything-fit.md fix round 1,
/// finding 2) - those tests need the whole projection, not just the narrower
/// `InventoryItemSummary` shape `computeAnalysis` itself takes.
func householdItemProjection(
    _ label: String, category: ItemCategory = .furniture, quantity: Int = 1,
    volumeCuFt: (low: Double, high: Double)? = nil, disposition: ItemDisposition = .move,
) -> ItemProjection {
    ItemProjection(
        id: UUID(), householdId: UUID(), homeId: UUID(), roomId: UUID(), label: label, category: category,
        quantity: quantity, quantityIsEstimate: false,
        volumeRange: VolumeRange(lowCuFt: volumeCuFt?.low ?? 0, highCuFt: volumeCuFt?.high ?? 0, confidence: nil, method: nil),
        weightRange: WeightRange(lowLb: 0, highLb: 0, confidence: nil, method: nil),
        dimensionRange: nil, fragile: false, disassemblyNotes: nil, disposition: disposition,
    )
}

func registration(
    source: VendorRegistrationSource = .fmcsaQcmobile,
    operatingStatus: VendorRegistrationOperatingStatus = .active,
    authorities: [VendorRegistrationAuthority] = [
        VendorRegistrationAuthority(kind: .carrierCommon, status: .active),
        VendorRegistrationAuthority(kind: .carrierContract, status: .none),
        VendorRegistrationAuthority(kind: .broker, status: .none),
    ],
) -> VendorRegistration {
    VendorRegistration(
        source: source, usdot: "1234567", legalName: "Acme Movers LLC", dbaName: nil, mcNumbers: ["7654321"],
        allowedToOperate: operatingStatus == .active, operatingStatus: operatingStatus, authorities: authorities,
        householdGoods: true, outOfServiceOn: nil, safetyRating: nil, checkedAt: Date(),
    )
}
