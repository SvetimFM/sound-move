import Foundation
import HomerContracts

/// The pure decisions behind phase 1d's wiring (docs/briefs/phase-1d-wiring.md): computing one
/// quote's full `QuoteAnalysis` from its current inputs, whether FMCSA should be looked up for a
/// quote's vendor, and how an FMCSA registration resolves (or doesn't) the `vendor.role` review
/// item. Everything here is deterministic and has no side effects - `HouseholdStore`/
/// `AppEnvironment` call these with data already read from the store/network and commit whatever
/// they return; nothing here touches storage, the gateway, or an event's envelope.
public enum QuoteAnalysisWiring {
    /// Recomputes one quote's analysis (docs/briefs/phase-1d-wiring.md deliverable 2): matches
    /// the household's inventory against the quote, assesses every risk rule, and estimates a
    /// realistic cost range - then maps the three onto one `QuoteAnalysis`
    /// (`QuoteAnalysisBuilder`). The caller decides whether the result actually differs from the
    /// last committed one (`DocumentCommands.commitQuoteAnalysisIfChanged`'s own idempotency
    /// check) - this always returns a fresh value.
    ///
    /// - Parameters:
    ///   - effectiveExtraction: Fix round 1 (structural lead decision): the committed extraction
    ///     with `confirmedFacts` overlaid (`EffectiveQuoteExtraction.compute`), not the committed
    ///     extraction alone - otherwise a confirmation or correction can never change the
    ///     analysis (confirming a forced-review total never updates the cost range; correcting
    ///     `quoteType` to `nonbinding` never adds the nonbinding-quote flag), since the risk rules
    ///     and cost estimator would only ever see the pre-confirmation value.
    ///   - householdItems: The origin home's items, already mapped to `InventoryItemSummary`
    ///     (`ItemProjection.inventorySummary`) and, as of docs/briefs/phase-2b-make-everything-fit.md
    ///     ("the fit and the totals count only what moves"), already narrowed to what's actually
    ///     moving (`movingHouseholdItemSummaries(_:)` below) - a caller should never hand this the
    ///     origin home's full item list unfiltered. Empty means "no inventory yet" - the household
    ///     hasn't scanned any items, not that scanning found zero of everything.
    public static func computeAnalysis(
        effectiveExtraction: EffectiveQuoteExtraction, vendorRegistration: VendorRegistration?, householdItems: [InventoryItemSummary],
        route: MoveRoute = .unknown,
    ) -> QuoteAnalysis {
        let quote = effectiveExtraction.extraction
        let verifiedFactPaths = effectiveExtraction.verifiedFactPaths
        let inventoryMatch: InventoryMatchResult? =
            householdItems.isEmpty ? nil : QuoteInventoryMatcher.matchInventory(household: householdItems, quote: quote.inventory, verifiedFactPaths: verifiedFactPaths)

        return computeAnalysis(
            effectiveExtraction: effectiveExtraction, vendorRegistration: vendorRegistration,
            householdItems: householdItems, route: route, inventoryMatch: inventoryMatch)
    }

    /// Live comparisons use only checked complete rows. The separately
    /// callable concept grouper predates explicit count verification.
    static func computeAnalysis(
        effectiveExtraction: EffectiveQuoteExtraction, vendorRegistration: VendorRegistration?,
        householdItems: [InventoryItemSummary], route: MoveRoute, inventoryMatch: InventoryMatchResult?
    ) -> QuoteAnalysis {
        let quote = effectiveExtraction.extraction
        let verifiedFactPaths = effectiveExtraction.verifiedFactPaths
        let riskAssessment = QuoteRiskAssessor.assessQuoteRisk(
            quote: quote, verifiedFactPaths: verifiedFactPaths, vendorRegistration: vendorRegistration, inventoryMatch: inventoryMatch, route: route,
        )

        let volume = verifiedFactPaths.contains("estimatedVolumeCuFt") ? householdVolumeMidpointCuFt(householdItems) : nil
        let costRange = verifiedFactPaths.contains("total")
            ? QuoteCostEstimator.realisticCostRange(quote: quote, householdVolumeEstimateCuFt: volume)
            : nil

        return QuoteAnalysisBuilder.build(inventoryMatch: inventoryMatch, riskAssessment: riskAssessment, costRange: costRange)
    }

    /// The household's own estimated shipment volume, summed from each item's volume range
    /// midpoint (`QuoteCostEstimator.realisticCostRange`'s own "our volume estimate" input). `nil`
    /// when there are no items or any moving line is missing a usable volume.
    private static func householdVolumeMidpointCuFt(_ items: [InventoryItemSummary]) -> Double? {
        let withVolume = items.compactMap(\.volumeRange)
        guard !withVolume.isEmpty, withVolume.count == items.count, withVolume.allSatisfy({
            $0.highCuFt.isFinite && $0.highCuFt > 0 && $0.lowCuFt >= 0 && $0.lowCuFt <= $0.highCuFt
                && $0.method != "review_quantity" && $0.method != "unmeasured_group"
        }) else { return nil }
        var total = 0.0
        for value in withVolume {
            total += value.lowCuFt / 2 + value.highCuFt / 2
            guard total.isFinite, total < 10_000_000 else { return nil }
        }
        return total
    }

    /// Fix round 1 (finding 2, docs/briefs/phase-2b-make-everything-fit.md: "the fit and the
    /// totals count only what moves" has to hold everywhere - including here, not just on the
    /// "Make everything fit" screen). The single decision for which of a home's items feed a
    /// quote's inventory match and cost estimate: `InventoryTotals.movingItems` (disposition
    /// `.move` or still `.undecided`) narrowed to the `InventoryItemSummary` shape `computeAnalysis`
    /// takes. Lives here, not in `AppEnvironment`, so the app target only ever reads the origin
    /// home's raw, unfiltered items and hands them straight to this call - it never decides for
    /// itself which of them count toward a quote.
    public static func movingHouseholdItemSummaries(_ items: [ItemProjection]) -> [InventoryItemSummary] {
        InventoryTotals.movingItems(items).map(\.inventorySummary)
    }

    /// Whether FMCSA should be looked up for this quote's vendor right now (docs/briefs/
    /// phase-1d-wiring.md deliverable 1: "When a committed quote has a verified USDOT or MC
    /// number, look it up once per vendor"). `quote.vendor.usdot`/`.mcNumber` are non-nil in a
    /// *committed* `QuoteExtraction` if and only if their span verified - `CommitPolicy.
    /// downgradeUnverifiedFacts` nils out anything that didn't - so reading them directly off the
    /// committed quote already is the "verified" check; no separate fact-path set is needed here.
    /// `nil` when there is nothing to look up, or `alreadyVerified` says this document already has
    /// a `vendor.verified` event (looked up once per vendor, never re-checked on every recompute).
    public static func fmcsaLookupInput(quote: QuoteExtraction, alreadyVerified: Bool) -> FmcsaLookupInput? {
        guard !alreadyVerified else { return nil }
        if let usdot = quote.vendor.usdot?.value {
            return FmcsaLookupInput(usdot: usdot, mcNumber: nil)
        }
        if let mcNumber = quote.vendor.mcNumber?.value {
            return FmcsaLookupInput(usdot: nil, mcNumber: mcNumber)
        }
        return nil
    }

    /// Whether an FMCSA registration resolves the quote's `vendor.role` review item, and to what
    /// (docs/briefs/phase-1d-wiring.md deliverable 1): active carrier authority with no active
    /// broker authority resolves to carrier; active broker authority alone resolves to broker
    /// ("broker-only resolves to broker"); holding both, or neither, leaves it a review item -
    /// mirrors `QuoteRiskAssessor.appendBrokerFlag`'s own carrier-vs-broker-authority check.
    public enum VendorRoleResolution: Hashable, Sendable {
        case carrier
        case broker
        case staysReviewItem
    }

    /// Fix round 1 item 6: never resolves at all unless FMCSA currently shows this carrier
    /// `operatingStatus == .active` *and* `allowedToOperate` - an out-of-service or unauthorized
    /// carrier stays a review item regardless of which authority kinds it holds on paper; an
    /// out-of-service order, in particular, says nothing reliable about which authority the
    /// mover is actually operating under right now. Fix round 1 item 7: also never resolves when
    /// `identifiersMismatch` finds the quote's stated USDOT and MC number don't agree with the
    /// same registration - the registration itself is then suspect for *this* quote, not just
    /// the role it would otherwise suggest.
    public static func resolveVendorRole(quote: QuoteExtraction, registration: VendorRegistration) -> VendorRoleResolution {
        guard registration.operatingStatus == .active, registration.allowedToOperate else { return .staysReviewItem }
        guard !identifiersMismatch(quote: quote, registration: registration) else { return .staysReviewItem }

        let carrierActive = registration.authorities.contains { ($0.kind == .carrierCommon || $0.kind == .carrierContract) && $0.status == .active }
        let brokerActive = registration.authorities.contains { $0.kind == .broker && $0.status == .active }
        if carrierActive && !brokerActive { return .carrier }
        if brokerActive && !carrierActive { return .broker }
        return .staysReviewItem
    }

    /// Fix round 1 item 7 ("USDOT/MC cross-check"): `true` only when the quote states *both* a
    /// USDOT and an MC number and at least one of them disagrees with this registration - a real
    /// carrier can hold several MC numbers, so "the MC number is one of them" (not an exact
    /// match), while the USDOT is checked exactly (`fmcsaLookupInput` always looks up by USDOT
    /// when the quote states one, so the MC number is normally "the other identifier" that
    /// lookup itself never checked; checking both directions also covers a USDOT confirmed or
    /// corrected after the registration was already looked up by MC number alone). `false` - no
    /// mismatch, or nothing to cross-check - whenever the quote states only one identifier or
    /// neither.
    public static func identifiersMismatch(quote: QuoteExtraction, registration: VendorRegistration) -> Bool {
        guard let usdot = quote.vendor.usdot?.value, let mcNumber = quote.vendor.mcNumber?.value else { return false }
        return usdot != registration.usdot || !registration.mcNumbers.contains(mcNumber)
    }
}
