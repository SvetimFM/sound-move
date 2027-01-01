import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

// Reuses QuoteFixtures.swift's makeQuote/quoteItem/householdItem/registration/allVerified/span
// helpers (shared across the phase-1d-core test files).

// MARK: - computeAnalysis (recompute triggers)

/// Wraps `quote`/`verifiedFactPaths` as the "no confirmations yet" `EffectiveQuoteExtraction` -
/// these tests are about inventory/registration/volume inputs, not about the confirmation
/// overlay itself (`EffectiveQuoteExtractionTests` covers that).
private func noOverlay(_ quote: QuoteExtraction, verifiedFactPaths: Set<String> = []) -> EffectiveQuoteExtraction {
    EffectiveQuoteExtraction(extraction: quote, verifiedFactPaths: verifiedFactPaths)
}

@Test func computeAnalysisIsDeterministicGivenTheSameInputs() {
    let quote = makeQuote(totalCents: 245_000)
    let items = [householdItem("Sofa")]
    let first = QuoteAnalysisWiring.computeAnalysis(effectiveExtraction: noOverlay(quote, verifiedFactPaths: allVerified(quote.inventory)), vendorRegistration: nil, householdItems: items)
    let second = QuoteAnalysisWiring.computeAnalysis(effectiveExtraction: noOverlay(quote, verifiedFactPaths: allVerified(quote.inventory)), vendorRegistration: nil, householdItems: items)
    #expect(first == second)
}

@Test func computeAnalysisWithNoHouseholdItemsRecordsNoInventoryComparison() {
    let quote = makeQuote(totalCents: 245_000)
    let analysis = QuoteAnalysisWiring.computeAnalysis(effectiveExtraction: noOverlay(quote), vendorRegistration: nil, householdItems: [])
    #expect(analysis.inventoryComparison == nil)
}

/// "Recompute when items change": the same quote, with a household item added, produces a
/// different analysis (its inventory comparison appears) - this is what makes recomputing after
/// an `item.added`/`item.corrected` worth doing at all, rather than always being a no-op.
@Test func addingAHouseholdItemChangesTheComputedAnalysis() {
    let quote = makeQuote(totalCents: 245_000, inventory: [quoteItem("Dresser")])
    let withoutItems = QuoteAnalysisWiring.computeAnalysis(effectiveExtraction: noOverlay(quote, verifiedFactPaths: allVerified(quote.inventory)), vendorRegistration: nil, householdItems: [])
    let withAnItem = QuoteAnalysisWiring.computeAnalysis(effectiveExtraction: noOverlay(quote, verifiedFactPaths: allVerified(quote.inventory)), vendorRegistration: nil, householdItems: [householdItem("Sofa")])
    #expect(withoutItems != withAnItem)
}

/// "Recompute when a vendor is verified": the same quote and items, with a vendor registration
/// added, produces a different analysis (the authority flag appears).
@Test func addingAVendorRegistrationChangesTheComputedAnalysis() {
    let quote = makeQuote(totalCents: 245_000)
    let withoutRegistration = QuoteAnalysisWiring.computeAnalysis(effectiveExtraction: noOverlay(quote), vendorRegistration: nil, householdItems: [])
    let notAuthorized = registration(operatingStatus: .notAuthorized)
    let withRegistration = QuoteAnalysisWiring.computeAnalysis(effectiveExtraction: noOverlay(quote), vendorRegistration: notAuthorized, householdItems: [])
    #expect(withoutRegistration != withRegistration)
}

@Test func computeAnalysisUsesTheHouseholdsOwnVolumeEstimateForTheCostRange() {
    // Nonbinding with no volume estimate falls back to the volumeless +30% method; with a volume
    // estimate it switches to the volume-ratio method - proof `computeAnalysis` actually threads
    // `householdItems`' volume through to `QuoteCostEstimator`, not just to the inventory match.
    let quote = makeQuote(quoteType: .nonbinding, totalCents: 100_000, estimatedVolumeCuFt: 1000)
    let withoutVolume = QuoteAnalysisWiring.computeAnalysis(effectiveExtraction: noOverlay(quote, verifiedFactPaths: ["total", "estimatedVolumeCuFt"]), vendorRegistration: nil, householdItems: [])
    #expect(withoutVolume.costRange?.method == "nonbinding_plus_30pct")

    let itemWithVolume = InventoryItemSummary(label: "Sofa", category: .furniture, quantity: 1, volumeRange: VolumeRange(lowCuFt: 700, highCuFt: 900, confidence: nil, method: nil), weightRange: nil)
    let withVolume = QuoteAnalysisWiring.computeAnalysis(effectiveExtraction: noOverlay(quote, verifiedFactPaths: ["total", "estimatedVolumeCuFt"]), vendorRegistration: nil, householdItems: [itemWithVolume])
    #expect(withVolume.costRange?.method == "nonbinding_volume_ratio")
}

// MARK: - movingHouseholdItemSummaries / computeAnalysis's disposition filtering (fix round 1,
// finding 2: "the fit and the totals count only what moves" has to hold here too, not just on
// "Make everything fit" itself).

@Test func movingHouseholdItemSummariesExcludesSetAsideItems() {
    let items = [
        householdItemProjection("Sofa", disposition: .move),
        householdItemProjection("Lamp", disposition: .undecided),
        householdItemProjection("Rug", disposition: .sell),
        householdItemProjection("Bike", disposition: .donate),
        householdItemProjection("Boxes", disposition: .storage),
        householdItemProjection("Old TV", disposition: .discard),
    ]
    let summaries = QuoteAnalysisWiring.movingHouseholdItemSummaries(items)
    #expect(summaries.map(\.label).sorted() == ["Lamp", "Sofa"])
}

/// The scenario finding 2 names directly: a household item the quote never mentions used to show
/// up as "missing from the quote" even after the household set it aside - it was never going to
/// move, so there was nothing for the quote to be missing.
@Test func aSetAsideItemNoLongerCountsAsMissingFromAQuote() {
    let quote = makeQuote(totalCents: 100_000, inventory: [quoteItem("Sofa")])
    let sofa = householdItemProjection("Sofa", disposition: .move)
    let lamp = householdItemProjection("Floor Lamp", disposition: .donate) // set aside; the quote never mentions it
    let householdItems = QuoteAnalysisWiring.movingHouseholdItemSummaries([sofa, lamp])
    let analysis = QuoteAnalysisWiring.computeAnalysis(
        effectiveExtraction: noOverlay(quote, verifiedFactPaths: allVerified(quote.inventory)), vendorRegistration: nil, householdItems: householdItems,
    )
    #expect(analysis.inventoryComparison?.missing.isEmpty == true)
    #expect(analysis.inventoryComparison?.matched.map(\.label) == ["Sofa"])
}

/// Mirrors `computeAnalysisUsesTheHouseholdsOwnVolumeEstimateForTheCostRange` above: the same
/// item's volume feeds the cost range's "our volume estimate" input only while it's still
/// disposition `.move` - set aside, it no longer counts toward the household volume midpoint, and
/// the estimator falls back to the volumeless method.
@Test func aSetAsideItemNoLongerCountsTowardTheHouseholdVolumeMidpoint() {
    let quote = makeQuote(quoteType: .nonbinding, totalCents: 100_000, estimatedVolumeCuFt: 1000)
    let movingSofa = householdItemProjection("Sofa", volumeCuFt: (700, 900), disposition: .move)
    let setAsideSofa = householdItemProjection("Sofa", volumeCuFt: (700, 900), disposition: .storage)

    let withMovingItem = QuoteAnalysisWiring.computeAnalysis(
        effectiveExtraction: noOverlay(quote, verifiedFactPaths: ["total", "estimatedVolumeCuFt"]), vendorRegistration: nil, householdItems: QuoteAnalysisWiring.movingHouseholdItemSummaries([movingSofa]),
    )
    #expect(withMovingItem.costRange?.method == "nonbinding_volume_ratio")

    let withSetAsideItem = QuoteAnalysisWiring.computeAnalysis(
        effectiveExtraction: noOverlay(quote, verifiedFactPaths: ["total", "estimatedVolumeCuFt"]), vendorRegistration: nil, householdItems: QuoteAnalysisWiring.movingHouseholdItemSummaries([setAsideSofa]),
    )
    #expect(withSetAsideItem.costRange?.method == "nonbinding_plus_30pct")
}

/// "Changing it back restores it" - the determinism `commitQuoteAnalysisIfChanged` leans on
/// (idempotent commits) only holds if the same inputs always produce the same analysis, including
/// after a disposition round-trips.
@Test func changingDispositionChangesTheAnalysisAndChangingItBackRestoresIt() {
    let quote = makeQuote(totalCents: 245_000, inventory: [quoteItem("Dresser")])
    let effectiveExtraction = noOverlay(quote, verifiedFactPaths: allVerified(quote.inventory))

    let moving = householdItemProjection("Sofa", disposition: .move)
    let movingAnalysis = QuoteAnalysisWiring.computeAnalysis(
        effectiveExtraction: effectiveExtraction, vendorRegistration: nil, householdItems: QuoteAnalysisWiring.movingHouseholdItemSummaries([moving]),
    )

    let setAside = householdItemProjection("Sofa", disposition: .donate)
    let setAsideAnalysis = QuoteAnalysisWiring.computeAnalysis(
        effectiveExtraction: effectiveExtraction, vendorRegistration: nil, householdItems: QuoteAnalysisWiring.movingHouseholdItemSummaries([setAside]),
    )
    #expect(movingAnalysis != setAsideAnalysis)

    let backToMoving = householdItemProjection("Sofa", disposition: .move)
    let restoredAnalysis = QuoteAnalysisWiring.computeAnalysis(
        effectiveExtraction: effectiveExtraction, vendorRegistration: nil, householdItems: QuoteAnalysisWiring.movingHouseholdItemSummaries([backToMoving]),
    )
    #expect(restoredAnalysis == movingAnalysis)
}

// MARK: - fmcsaLookupInput

@Test func fmcsaLookupInputUsesTheVerifiedUsdotWhenPresent() {
    let quote = makeQuote(totalCents: nil)
    let input = QuoteAnalysisWiring.fmcsaLookupInput(quote: quote, alreadyVerified: false)
    #expect(input == FmcsaLookupInput(usdot: quote.vendor.usdot?.value, mcNumber: nil))
    #expect(quote.vendor.usdot?.value != nil)
}

@Test func fmcsaLookupInputFallsBackToMcNumberWhenThereIsNoUsdot() {
    let quote = QuoteExtraction(
        vendor: QuoteVendor(name: nil, usdot: nil, mcNumber: SourcedText(value: "654321", span: span()), role: SourcedVendorRole(value: .carrier, span: span())),
        quoteType: SourcedQuoteType(value: .binding, span: span()), total: nil, lineItems: [], includedServices: [], excludedServices: [], inventory: [],
        basis: SourcedQuoteBasis(value: .weight, span: span()), estimatedWeightLb: nil, estimatedVolumeCuFt: nil,
        valuation: SourcedValuationType(value: .fullValue, span: span()), pickupWindow: nil, deliveryWindow: nil, deposit: nil, cancellationTerms: nil,
    )
    let input = QuoteAnalysisWiring.fmcsaLookupInput(quote: quote, alreadyVerified: false)
    #expect(input == FmcsaLookupInput(usdot: nil, mcNumber: "654321"))
}

@Test func fmcsaLookupInputIsNilWithNeitherIdentifierVerified() {
    let quote = QuoteExtraction(
        vendor: QuoteVendor(name: nil, usdot: nil, mcNumber: nil, role: SourcedVendorRole(value: .unknown, span: nil)),
        quoteType: SourcedQuoteType(value: .binding, span: span()), total: nil, lineItems: [], includedServices: [], excludedServices: [], inventory: [],
        basis: SourcedQuoteBasis(value: .weight, span: span()), estimatedWeightLb: nil, estimatedVolumeCuFt: nil,
        valuation: SourcedValuationType(value: .fullValue, span: span()), pickupWindow: nil, deliveryWindow: nil, deposit: nil, cancellationTerms: nil,
    )
    #expect(QuoteAnalysisWiring.fmcsaLookupInput(quote: quote, alreadyVerified: false) == nil)
}

@Test func fmcsaLookupInputIsNilOnceAlreadyVerified() {
    let quote = makeQuote(totalCents: nil)
    #expect(QuoteAnalysisWiring.fmcsaLookupInput(quote: quote, alreadyVerified: true) == nil)
}

// MARK: - resolveVendorRole (vendor.role resolution rules)

/// Every `resolveVendorRole` test uses a quote with no MC number (the fixture's default) so the
/// item 7 cross-check never applies here - `identifiersMismatch`'s own tests below cover that.
private let noCrossCheckQuote = makeQuote(totalCents: nil)

@Test func resolveVendorRoleResolvesToCarrierWhenOnlyCarrierAuthorityIsActive() {
    let activeCarrier = registration(authorities: [
        VendorRegistrationAuthority(kind: .carrierCommon, status: .active),
        VendorRegistrationAuthority(kind: .carrierContract, status: .none),
        VendorRegistrationAuthority(kind: .broker, status: .none),
    ])
    #expect(QuoteAnalysisWiring.resolveVendorRole(quote: noCrossCheckQuote, registration: activeCarrier) == .carrier)
}

@Test func resolveVendorRoleResolvesToCarrierContractAuthorityToo() {
    let activeCarrierContract = registration(authorities: [
        VendorRegistrationAuthority(kind: .carrierCommon, status: .none),
        VendorRegistrationAuthority(kind: .carrierContract, status: .active),
        VendorRegistrationAuthority(kind: .broker, status: .none),
    ])
    #expect(QuoteAnalysisWiring.resolveVendorRole(quote: noCrossCheckQuote, registration: activeCarrierContract) == .carrier)
}

@Test func resolveVendorRoleResolvesToBrokerWhenOnlyBrokerAuthorityIsActive() {
    let brokerOnly = registration(authorities: [
        VendorRegistrationAuthority(kind: .carrierCommon, status: .none),
        VendorRegistrationAuthority(kind: .carrierContract, status: .none),
        VendorRegistrationAuthority(kind: .broker, status: .active),
    ])
    #expect(QuoteAnalysisWiring.resolveVendorRole(quote: noCrossCheckQuote, registration: brokerOnly) == .broker)
}

@Test func resolveVendorRoleStaysAReviewItemWhenBothCarrierAndBrokerAuthorityAreActive() {
    let both = registration(authorities: [
        VendorRegistrationAuthority(kind: .carrierCommon, status: .active),
        VendorRegistrationAuthority(kind: .carrierContract, status: .none),
        VendorRegistrationAuthority(kind: .broker, status: .active),
    ])
    #expect(QuoteAnalysisWiring.resolveVendorRole(quote: noCrossCheckQuote, registration: both) == .staysReviewItem)
}

@Test func resolveVendorRoleStaysAReviewItemWhenNeitherAuthorityIsActive() {
    let neither = registration(authorities: [
        VendorRegistrationAuthority(kind: .carrierCommon, status: .inactive),
        VendorRegistrationAuthority(kind: .carrierContract, status: .none),
        VendorRegistrationAuthority(kind: .broker, status: .pending),
    ])
    #expect(QuoteAnalysisWiring.resolveVendorRole(quote: noCrossCheckQuote, registration: neither) == .staysReviewItem)
}

/// Fix round 1 item 6: an out-of-service carrier's authorities are irrelevant - it never
/// resolves, even though a naive authority-only check (the code on 90eace1) would call this
/// `.carrier`. The `registration()` fixture already ties `allowedToOperate` to `operatingStatus`
/// the way real FMCSA data does, so this also covers `allowedToOperate == false`.
@Test func resolveVendorRoleStaysAReviewItemWhenOutOfServiceEvenWithAnActiveCarrierAuthority() {
    let outOfServiceButActiveCarrier = registration(
        operatingStatus: .outOfService,
        authorities: [
            VendorRegistrationAuthority(kind: .carrierCommon, status: .active),
            VendorRegistrationAuthority(kind: .carrierContract, status: .none),
            VendorRegistrationAuthority(kind: .broker, status: .none),
        ],
    )
    #expect(QuoteAnalysisWiring.resolveVendorRole(quote: noCrossCheckQuote, registration: outOfServiceButActiveCarrier) == .staysReviewItem)
}

@Test func resolveVendorRoleStaysAReviewItemWhenNotAllowedToOperateEvenIfOperatingStatusWereActive() {
    // Constructed directly (not through the `registration()` fixture) so `allowedToOperate` and
    // `operatingStatus` can disagree, proving `resolveVendorRole` checks both independently.
    let activeStatusButNotAllowed = VendorRegistration(
        source: .fmcsaQcmobile, usdot: "1234567", legalName: "Acme Movers LLC", dbaName: nil, mcNumbers: [],
        allowedToOperate: false, operatingStatus: .active,
        authorities: [
            VendorRegistrationAuthority(kind: .carrierCommon, status: .active),
            VendorRegistrationAuthority(kind: .carrierContract, status: .none),
            VendorRegistrationAuthority(kind: .broker, status: .none),
        ],
        householdGoods: true, outOfServiceOn: nil, safetyRating: nil, checkedAt: Date(),
    )
    #expect(QuoteAnalysisWiring.resolveVendorRole(quote: noCrossCheckQuote, registration: activeStatusButNotAllowed) == .staysReviewItem)
}

// MARK: - identifiersMismatch / resolveVendorRole's item 7 cross-check

private func quoteStatingBothIdentifiers(usdot: String, mcNumber: String) -> QuoteExtraction {
    QuoteExtraction(
        vendor: QuoteVendor(name: nil, usdot: SourcedText(value: usdot, span: span()), mcNumber: SourcedText(value: mcNumber, span: span()), role: SourcedVendorRole(value: .carrier, span: span())),
        quoteType: SourcedQuoteType(value: .binding, span: span()), total: nil, lineItems: [], includedServices: [], excludedServices: [], inventory: [],
        basis: SourcedQuoteBasis(value: .weight, span: span()), estimatedWeightLb: nil, estimatedVolumeCuFt: nil,
        valuation: SourcedValuationType(value: .fullValue, span: span()), pickupWindow: nil, deliveryWindow: nil, deposit: nil, cancellationTerms: nil,
    )
}

@Test func identifiersMismatchIsFalseWhenTheQuoteStatesOnlyOneIdentifier() {
    #expect(QuoteAnalysisWiring.identifiersMismatch(quote: noCrossCheckQuote, registration: registration()) == false)
}

@Test func identifiersMismatchIsFalseWhenBothIdentifiersAgreeWithTheRegistration() {
    // registration()'s own defaults: usdot "1234567", mcNumbers ["7654321"].
    let quote = quoteStatingBothIdentifiers(usdot: "1234567", mcNumber: "7654321")
    #expect(QuoteAnalysisWiring.identifiersMismatch(quote: quote, registration: registration()) == false)
}

@Test func identifiersMismatchIsTrueWhenTheMcNumberIsNotOneOfTheRegistrationsOwn() {
    let quote = quoteStatingBothIdentifiers(usdot: "1234567", mcNumber: "9999999")
    #expect(QuoteAnalysisWiring.identifiersMismatch(quote: quote, registration: registration()) == true)
}

/// Item 7's end-to-end scenario: a mismatch keeps `vendor.role` a review item even though the
/// registration's own authorities would otherwise resolve cleanly to carrier.
@Test func resolveVendorRoleStaysAReviewItemOnAnIdentifierMismatch() {
    let mismatchedQuote = quoteStatingBothIdentifiers(usdot: "1234567", mcNumber: "9999999")
    let cleanCarrierRegistration = registration(authorities: [
        VendorRegistrationAuthority(kind: .carrierCommon, status: .active),
        VendorRegistrationAuthority(kind: .carrierContract, status: .none),
        VendorRegistrationAuthority(kind: .broker, status: .none),
    ])
    #expect(QuoteAnalysisWiring.resolveVendorRole(quote: mismatchedQuote, registration: cleanCarrierRegistration) == .staysReviewItem)
}
