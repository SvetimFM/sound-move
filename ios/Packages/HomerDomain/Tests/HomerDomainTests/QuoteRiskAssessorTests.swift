import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

// --- Rule 1: not allowed to operate, or out of service (critical) -------------------------------

@Test func notAuthorizedRegistrationFlagsAsCritical() {
    let quote = makeQuote(totalCents: 100_000)
    let result = QuoteRiskAssessor.assessQuoteRisk(
        quote: quote, verifiedFactPaths: [], vendorRegistration: registration(operatingStatus: .notAuthorized), inventoryMatch: nil,
    )
    let flag = result.flags.first { $0.rule == .vendorNotAuthorizedOrOutOfService }
    #expect(flag?.severity == .critical)
    #expect(flag?.source == .vendorRegistration("operatingStatus"))
}

@Test func outOfServiceRegistrationFlagsAsCritical() {
    let quote = makeQuote(totalCents: 100_000)
    let result = QuoteRiskAssessor.assessQuoteRisk(
        quote: quote, verifiedFactPaths: [], vendorRegistration: registration(operatingStatus: .outOfService), inventoryMatch: nil,
    )
    let flag = result.flags.first { $0.rule == .vendorNotAuthorizedOrOutOfService }
    #expect(flag?.severity == .critical)
    #expect(flag?.explanation.contains("out-of-service") == true)
}

@Test func activeOrMissingRegistrationNeverFlagsAuthority() {
    let quote = makeQuote(totalCents: 100_000)
    let withActive = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: [], vendorRegistration: registration(), inventoryMatch: nil)
    let withNone = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: [], vendorRegistration: nil, inventoryMatch: nil)
    #expect(!withActive.flags.contains { $0.rule == .vendorNotAuthorizedOrOutOfService })
    #expect(!withNone.flags.contains { $0.rule == .vendorNotAuthorizedOrOutOfService })
}

// --- Rule 2: broker authority only, or the quote says broker (high) -----------------------------

@Test func brokerOnlyAuthorityFlagsViaRegistrationRegardlessOfQuoteRole() {
    let quote = makeQuote(vendorRole: .carrier, totalCents: 100_000)
    let brokerOnlyRegistration = registration(authorities: [
        VendorRegistrationAuthority(kind: .carrierCommon, status: .none),
        VendorRegistrationAuthority(kind: .carrierContract, status: .none),
        VendorRegistrationAuthority(kind: .broker, status: .active),
    ])
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: ["vendor.role"], vendorRegistration: brokerOnlyRegistration, inventoryMatch: nil)
    let flag = result.flags.first { $0.rule == .brokerOnly }
    #expect(flag?.severity == .high)
    #expect(flag?.source == .vendorRegistration("authorities"))
}

@Test func dualAuthorityRegistrationDoesNotFlagBrokerOnlyByItself() {
    let quote = makeQuote(vendorRole: .carrier, totalCents: 100_000)
    let dualRegistration = registration(authorities: [
        VendorRegistrationAuthority(kind: .carrierCommon, status: .active),
        VendorRegistrationAuthority(kind: .carrierContract, status: .none),
        VendorRegistrationAuthority(kind: .broker, status: .active),
    ])
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: ["vendor.role"], vendorRegistration: dualRegistration, inventoryMatch: nil)
    #expect(!result.flags.contains { $0.rule == .brokerOnly })
}

@Test func quoteSaysBrokerAndVerifiedFlagsBrokerOnly() {
    let quote = makeQuote(vendorRole: .broker, totalCents: 100_000)
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: ["vendor.role"], vendorRegistration: nil, inventoryMatch: nil)
    let flag = result.flags.first { $0.rule == .brokerOnly }
    #expect(flag?.severity == .high)
    #expect(flag?.source == .quoteFact("vendor.role"))
}

@Test func quoteSaysBrokerButUnverifiedProducesACheckNoteNotAFlag() {
    let quote = makeQuote(vendorRole: .broker, totalCents: 100_000)
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: [], vendorRegistration: nil, inventoryMatch: nil)
    #expect(!result.flags.contains { $0.rule == .brokerOnly })
    #expect(result.checkNotes.contains { $0.rule == .brokerOnly && $0.factPaths == ["vendor.role"] })
}

@Test func carrierRoleNeverFlagsBrokerOnly() {
    let quote = makeQuote(vendorRole: .carrier, totalCents: 100_000)
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: ["vendor.role"], vendorRegistration: nil, inventoryMatch: nil)
    #expect(!result.flags.contains { $0.rule == .brokerOnly })
    #expect(result.checkNotes.isEmpty)
}

// --- Rule 3: nonbinding quote (medium) -----------------------------------------------------------

@Test func nonbindingVerifiedFlagsAsMedium() {
    let quote = makeQuote(quoteType: .nonbinding, totalCents: 100_000)
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: ["quoteType"], vendorRegistration: nil, inventoryMatch: nil)
    let flag = result.flags.first { $0.rule == .nonbindingQuote }
    #expect(flag?.severity == .medium)
    #expect(flag?.explanation.contains("110%") == false)
    #expect(flag?.explanation.contains("added services") == true)
    #expect(flag?.explanation.contains("tariff exceptions") == true)
    #expect(flag?.source == .quoteFact("quoteType"))
}

@Test func nonbindingUnverifiedProducesACheckNoteNotAFlag() {
    let quote = makeQuote(quoteType: .nonbinding, totalCents: 100_000)
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: [], vendorRegistration: nil, inventoryMatch: nil)
    #expect(!result.flags.contains { $0.rule == .nonbindingQuote })
    #expect(result.checkNotes.contains { $0.rule == .nonbindingQuote && $0.factPaths == ["quoteType"] })
}

@Test func bindingQuoteTypeNeverFlagsNonbinding() {
    let quote = makeQuote(quoteType: .binding, totalCents: 100_000)
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: ["quoteType"], vendorRegistration: nil, inventoryMatch: nil)
    #expect(!result.flags.contains { $0.rule == .nonbindingQuote })
    #expect(result.checkNotes.isEmpty)
}

// --- Rule 4: Released Value Protection (medium) ---------------------------------------------------

@Test func releasedValueDependsOnTheRouteAndNeverPricesTheWeightOfAGroup() throws {
    let quote = makeQuote(totalCents: 100_000, valuation: .releasedValue)
    let weight = WeightRange(lowLb: 100, highLb: 100, confidence: nil, method: nil)
    let inputs: [InventoryMatchResult?] = [nil, .init(
        matched: [.init(label: "TV", category: .electronics, householdQuantity: 1, quotedQuantity: 1, weightRange: weight)],
        missing: [.init(label: "Chairs", category: .furniture, householdQuantity: 6, quotedQuantity: 3, weightRange: weight)],
        extra: [], boxes: .init(quotedCount: 0, estimatedCount: 0))]
    for route: MoveRoute in [.unknown, .otherState, .interstate, .washington] {
        var text = Set<String>()
        for input in inputs {
            let result = QuoteRiskAssessor.assessQuoteRisk(
                quote: quote, verifiedFactPaths: ["valuation"], vendorRegistration: nil, inventoryMatch: input, route: route)
            let flag = try #require(result.flags.first { $0.rule == .releasedValueProtection })
            #expect(flag.severity == .medium && flag.source == .quoteFact("valuation"))
            #expect(flag.explanation.contains("$0.60") == (route == .interstate))
            #expect(flag.explanation.contains("UTC tariff") == (route == .washington))
            #expect(flag.explanation.contains("signed") || flag.explanation.contains("sign for"))
            for invalid in ["payout", "would pay", "TV", "Chairs", "$60", "100 lb"] {
                #expect(!flag.explanation.contains(invalid))
            }
            text.insert(flag.explanation)
        }
        #expect(text.count == 1)
    }
}

@Test func noRouteIsNeverAFederalAssumption() throws {
    let quote = makeQuote(totalCents: 100_000, valuation: .releasedValue)
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: ["valuation"], vendorRegistration: nil, inventoryMatch: nil)
    let flag = try #require(result.flags.first { $0.rule == .releasedValueProtection })
    #expect(flag.explanation.contains("Confirm which rules"))
    #expect(!flag.explanation.contains("$"))
}

@Test func noSingleArticleWeightForAGroupedOrFoldedMatch() {
    func chair(_ count: Int) -> InventoryItemSummary {
        .init(label: "Chair", category: .furniture, quantity: count, volumeRange: nil,
            weightRange: .init(lowLb: 20, highLb: 95, confidence: 0.3, method: "packed_size_v1"))
    }
    for rows in [[chair(6)], [chair(1), chair(1)], [chair(6), chair(4)]] {
        let result = QuoteInventoryMatcher.matchInventory(household: rows, quote: [], verifiedFactPaths: [])
        #expect(result.missing.count == 1)
        #expect(result.missing.first?.weightRange == nil)
        #expect(result.missing.first?.householdQuantity == rows.reduce(0) { $0 + $1.quantity })
    }
}

@Test func releasedValueUnverifiedProducesACheckNoteNotAFlag() {
    let quote = makeQuote(totalCents: 100_000, valuation: .releasedValue)
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: [], vendorRegistration: nil, inventoryMatch: nil)
    #expect(!result.flags.contains { $0.rule == .releasedValueProtection })
    #expect(result.checkNotes.contains { $0.rule == .releasedValueProtection && $0.factPaths == ["valuation"] })
}

@Test func fullValueProtectionNeverFlagsReleasedValueRule() {
    let quote = makeQuote(totalCents: 100_000, valuation: .fullValue)
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: ["valuation"], vendorRegistration: nil, inventoryMatch: nil)
    #expect(!result.flags.contains { $0.rule == .releasedValueProtection })
}

// --- Rule 5: inventory gaps (high) ----------------------------------------------------------------

@Test func missingItemsFlagInventoryGapsAsHigh() {
    let quote = makeQuote(totalCents: 100_000)
    let match = InventoryMatchResult(
        matched: [], missing: [MissingInventoryItem(label: "Sectional", category: .furniture, householdQuantity: 1, quotedQuantity: 0, weightRange: nil)],
        extra: [], boxes: BoxCountComparison(quotedCount: 0, estimatedCount: 0),
    )
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: [], vendorRegistration: nil, inventoryMatch: match)
    let flag = result.flags.first { $0.rule == .inventoryGaps }
    #expect(flag?.severity == .high)
    #expect(flag?.explanation.contains("Sectional") == true)
    #expect(flag?.source == .inventoryMatch(.missingItems))
}

@Test func boxShortfallOverThresholdFlagsInventoryGaps() {
    let quote = makeQuote(totalCents: 100_000)
    let match = InventoryMatchResult(matched: [], missing: [], extra: [], boxes: BoxCountComparison(quotedCount: 10, estimatedCount: 20))
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: [], vendorRegistration: nil, inventoryMatch: match)
    let flag = result.flags.first { $0.rule == .inventoryGaps }
    #expect(flag?.explanation.contains("10") == true)
    #expect(flag?.explanation.contains("20") == true)
    #expect(flag?.source == .inventoryMatch(.boxShortfall))
}

@Test func bothMissingItemsAndBoxShortfallTriggerTheBothCase() {
    let quote = makeQuote(totalCents: 100_000)
    let match = InventoryMatchResult(
        matched: [], missing: [MissingInventoryItem(label: "Sectional", category: .furniture, householdQuantity: 1, quotedQuantity: 0, weightRange: nil)],
        extra: [], boxes: BoxCountComparison(quotedCount: 10, estimatedCount: 20),
    )
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: [], vendorRegistration: nil, inventoryMatch: match)
    let flag = result.flags.first { $0.rule == .inventoryGaps }
    #expect(flag?.source == .inventoryMatch(.both))
}

@Test func noGapsAndNoShortfallDoesNotFlag() {
    let quote = makeQuote(totalCents: 100_000)
    let match = InventoryMatchResult(matched: [], missing: [], extra: [], boxes: BoxCountComparison(quotedCount: 18, estimatedCount: 20))
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: [], vendorRegistration: nil, inventoryMatch: match)
    #expect(!result.flags.contains { $0.rule == .inventoryGaps })
}

@Test func noHouseholdInventoryYetNeverFlagsInventoryGaps() {
    let quote = makeQuote(totalCents: 100_000)
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: [], vendorRegistration: nil, inventoryMatch: nil)
    #expect(!result.flags.contains { $0.rule == .inventoryGaps })
}

// --- Rule 5: respects verification end-to-end through the real matcher (fix round 1, item 3) ----

@Test func unverifiedInventoryEntryIsExcludedSoTheHouseholdItemStillFlagsAsMissing() {
    // "Sofa" would otherwise match the household's "Sectional", but it's never verified against
    // the document, so it must not count as coverage - the gap must still flag.
    let household = [householdItem("Sectional")]
    let quoteInventory = [quoteItem("Sofa")]
    let quote = makeQuote(totalCents: 100_000, inventory: quoteInventory)
    let match = QuoteInventoryMatcher.matchInventory(household: household, quote: quoteInventory, verifiedFactPaths: [])
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: [], vendorRegistration: nil, inventoryMatch: match)
    #expect(result.flags.contains { $0.rule == .inventoryGaps })
    #expect(result.checkNotes.contains { $0.rule == .inventoryGaps && $0.factPaths == ["inventory[0]"] })
}

@Test func unverifiedEntryAddsOnlyACheckNoteWhenTheVerifiedSubsetHasNoGaps() {
    // The household's one item is matched by a *verified* entry; a second, unrelated entry is
    // left unverified. The unverified entry must surface only as a note, never its own flag
    // (brief: "unverified entries produce a check note, never a flag").
    let household = [householdItem("Desk")]
    let quoteInventory = [quoteItem("Desk"), quoteItem("Piano")]
    let quote = makeQuote(totalCents: 100_000, inventory: quoteInventory)
    let verified: Set<String> = ["inventory[0]"]
    let match = QuoteInventoryMatcher.matchInventory(household: household, quote: quoteInventory, verifiedFactPaths: verified)
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: verified, vendorRegistration: nil, inventoryMatch: match)
    #expect(!result.flags.contains { $0.rule == .inventoryGaps })
    #expect(result.checkNotes.contains { $0.rule == .inventoryGaps && $0.factPaths == ["inventory[1]"] })
}

@Test func fullyVerifiedInventoryNeverAddsACheckNote() {
    let household = [householdItem("Desk")]
    let quoteInventory = [quoteItem("Desk")]
    let quote = makeQuote(totalCents: 100_000, inventory: quoteInventory)
    let verified = allVerified(quoteInventory)
    let match = QuoteInventoryMatcher.matchInventory(household: household, quote: quoteInventory, verifiedFactPaths: verified)
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: verified, vendorRegistration: nil, inventoryMatch: match)
    #expect(!result.checkNotes.contains { $0.rule == .inventoryGaps })
}

// --- Rule 6: deposit over 20% of the total (medium) -----------------------------------------------

@Test func highDepositVerifiedFlagsAboveTwentyPercent() {
    let quote = makeQuote(totalCents: 100_000, depositCents: 25_000)
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: ["total", "deposit"], vendorRegistration: nil, inventoryMatch: nil)
    let flag = result.flags.first { $0.rule == .highDeposit }
    #expect(flag?.severity == .medium)
    #expect(flag?.explanation.contains("25%") == true)
}

@Test func depositAtExactlyTwentyPercentDoesNotFlag() {
    let quote = makeQuote(totalCents: 100_000, depositCents: 20_000)
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: ["total", "deposit"], vendorRegistration: nil, inventoryMatch: nil)
    #expect(!result.flags.contains { $0.rule == .highDeposit })
}

@Test func highDepositUnverifiedProducesACheckNoteNotAFlag() {
    let quote = makeQuote(totalCents: 100_000, depositCents: 25_000)
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: [], vendorRegistration: nil, inventoryMatch: nil)
    #expect(!result.flags.contains { $0.rule == .highDeposit })
    #expect(result.checkNotes.contains { $0.rule == .highDeposit })
}

@Test func noDepositNeverFlagsOrNotes() {
    let quote = makeQuote(totalCents: 100_000, depositCents: nil)
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: [], vendorRegistration: nil, inventoryMatch: nil)
    #expect(!result.flags.contains { $0.rule == .highDeposit })
    #expect(!result.checkNotes.contains { $0.rule == .highDeposit })
}

// --- Rule 6: check note lists every unverified path, not just one (fix round 1, item 5) ---------

@Test(arguments: [
    (["deposit"], ["total"]),  // deposit verified, total is not
    (["total"], ["deposit"]),  // total verified, deposit is not
    ([], ["deposit", "total"]),  // neither verified - both must be listed
])
func highDepositCheckNoteListsEveryUnverifiedPath(verified: [String], expectedUnverifiedPaths: [String]) {
    let quote = makeQuote(totalCents: 100_000, depositCents: 25_000)
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: Set(verified), vendorRegistration: nil, inventoryMatch: nil)
    let note = result.checkNotes.first { $0.rule == .highDeposit }
    #expect(note?.factPaths == expectedUnverifiedPaths)
}

// --- Rule 7: line items don't add up (high) --------------------------------------------------------

@Test func lineItemsDontAddUpVerifiedFlagsAsHigh() {
    let quote = makeQuote(totalCents: 60_000, lineItemCents: [30_000, 20_000])
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: ["total", "lineItems[0]", "lineItems[1]"], vendorRegistration: nil, inventoryMatch: nil)
    let flag = result.flags.first { $0.rule == .lineItemsDontAddUp }
    #expect(flag?.severity == .high)
    #expect(flag?.explanation.contains("$500.00") == true)
    #expect(flag?.explanation.contains("$600.00") == true)
}

@Test func lineItemsWithinToleranceDoesNotFlag() {
    let quote = makeQuote(totalCents: 50_050, lineItemCents: [30_000, 20_000])  // off by 50 cents
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: ["total", "lineItems[0]", "lineItems[1]"], vendorRegistration: nil, inventoryMatch: nil)
    #expect(!result.flags.contains { $0.rule == .lineItemsDontAddUp })
}

@Test func lineItemsDontAddUpUnverifiedProducesACheckNoteNotAFlag() {
    let quote = makeQuote(totalCents: 60_000, lineItemCents: [30_000, 20_000])
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: ["total"], vendorRegistration: nil, inventoryMatch: nil)  // neither line item verified
    #expect(!result.flags.contains { $0.rule == .lineItemsDontAddUp })
    #expect(result.checkNotes.contains { $0.rule == .lineItemsDontAddUp })
}

@Test func noLineItemsNeverFlagsOrNotes() {
    let quote = makeQuote(totalCents: 60_000, lineItemCents: [])
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: [], vendorRegistration: nil, inventoryMatch: nil)
    #expect(!result.flags.contains { $0.rule == .lineItemsDontAddUp })
    #expect(!result.checkNotes.contains { $0.rule == .lineItemsDontAddUp })
}

// --- Rule 7: check note lists unverified line items, then total only if it's unverified too
// (fix round 1, item 5) ----------------------------------------------------------------------------

@Test(arguments: [
    (["total"], ["lineItems[0]", "lineItems[1]"]),  // total verified, neither line item is
    (["total", "lineItems[0]"], ["lineItems[1]"]),  // total + one line item verified
    (["lineItems[0]", "lineItems[1]"], ["total"]),  // both line items verified, total is not
    ([], ["lineItems[0]", "lineItems[1]", "total"]),  // nothing verified - total listed last
])
func lineItemsCheckNoteListsUnverifiedLineItemsThenTotalOnlyIfUnverified(verified: [String], expectedUnverifiedPaths: [String]) {
    let quote = makeQuote(totalCents: 60_000, lineItemCents: [30_000, 20_000])
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: Set(verified), vendorRegistration: nil, inventoryMatch: nil)
    let note = result.checkNotes.first { $0.rule == .lineItemsDontAddUp }
    #expect(note?.factPaths == expectedUnverifiedPaths)
}

// --- Rule 8: no total stated (medium) - absence, never gated by verification --------------------

@Test func missingTotalAlwaysFlagsRegardlessOfVerification() {
    let quote = makeQuote(totalCents: nil)
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: [], vendorRegistration: nil, inventoryMatch: nil)
    let flag = result.flags.first { $0.rule == .noTotalStated }
    #expect(flag?.severity == .medium)
}

@Test func statedTotalNeverFlagsNoTotalRule() {
    let quote = makeQuote(totalCents: 100_000)
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: [], vendorRegistration: nil, inventoryMatch: nil)
    #expect(!result.flags.contains { $0.rule == .noTotalStated })
}

// --- Rule 9: USDOT/MC cross-check mismatch (high, fix round 1 item 7) ---------------------------

private func quoteStatingBothIdentifiers(usdot: String, mcNumber: String) -> QuoteExtraction {
    QuoteExtraction(
        vendor: QuoteVendor(name: nil, usdot: SourcedText(value: usdot, span: span()), mcNumber: SourcedText(value: mcNumber, span: span()), role: SourcedVendorRole(value: .carrier, span: span())),
        quoteType: SourcedQuoteType(value: .binding, span: span()), total: nil, lineItems: [], includedServices: [], excludedServices: [], inventory: [],
        basis: SourcedQuoteBasis(value: .weight, span: span()), estimatedWeightLb: nil, estimatedVolumeCuFt: nil,
        valuation: SourcedValuationType(value: .fullValue, span: span()), pickupWindow: nil, deliveryWindow: nil, deposit: nil, cancellationTerms: nil,
    )
}

@Test func mismatchedIdentifiersFlagAsHighSeverityWhenBothAreVerified() {
    // registration()'s own defaults: usdot "1234567", mcNumbers ["7654321"].
    let quote = quoteStatingBothIdentifiers(usdot: "1234567", mcNumber: "9999999")
    let result = QuoteRiskAssessor.assessQuoteRisk(
        quote: quote, verifiedFactPaths: ["vendor.usdot", "vendor.mcNumber"], vendorRegistration: registration(), inventoryMatch: nil,
    )
    let flag = result.flags.first { $0.rule == .identifierMismatch }
    #expect(flag?.severity == .high)
    #expect(flag?.explanation.isEmpty == false)
}

@Test func matchingIdentifiersNeverFlagAMismatch() {
    let quote = quoteStatingBothIdentifiers(usdot: "1234567", mcNumber: "7654321")
    let result = QuoteRiskAssessor.assessQuoteRisk(
        quote: quote, verifiedFactPaths: ["vendor.usdot", "vendor.mcNumber"], vendorRegistration: registration(), inventoryMatch: nil,
    )
    #expect(!result.flags.contains { $0.rule == .identifierMismatch })
}

@Test func unverifiedIdentifiersAddACheckNoteRatherThanAFlag() {
    let quote = quoteStatingBothIdentifiers(usdot: "1234567", mcNumber: "9999999")
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: [], vendorRegistration: registration(), inventoryMatch: nil)
    #expect(!result.flags.contains { $0.rule == .identifierMismatch })
    #expect(result.checkNotes.contains { $0.rule == .identifierMismatch })
}

@Test func aQuoteStatingOnlyOneIdentifierNeverFlagsAMismatch() {
    let quote = makeQuote(totalCents: nil)  // usdot only, mcNumber nil
    let result = QuoteRiskAssessor.assessQuoteRisk(
        quote: quote, verifiedFactPaths: ["vendor.usdot"], vendorRegistration: registration(), inventoryMatch: nil,
    )
    #expect(!result.flags.contains { $0.rule == .identifierMismatch })
    #expect(!result.checkNotes.contains { $0.rule == .identifierMismatch })
}

// --- Holistic: unverified facts never trigger flags, only check notes ---------------------------

@Test func whenNothingIsVerifiedOnlyAbsenceBasedRulesCanStillFlag() {
    // Every quote-fact rule's condition is true, but verifiedFactPaths is empty throughout - none
    // of them may produce a flag (brief: "Use only verified facts; an unverified fact can't
    // trigger or clear a flag. Instead it adds a 'check this' note").
    let quote = makeQuote(vendorRole: .broker, quoteType: .nonbinding, totalCents: 100_000, valuation: .releasedValue)
    let result = QuoteRiskAssessor.assessQuoteRisk(quote: quote, verifiedFactPaths: [], vendorRegistration: nil, inventoryMatch: nil)
    #expect(result.flags.isEmpty)
    #expect(result.checkNotes.count == 3)  // vendor.role, quoteType, valuation
}
