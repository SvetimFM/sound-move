import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

/// `QuoteAnalysisReverseMapper` is the inverse of `QuoteAnalysisBuilder`'s own flag mapping - these
/// tests round-trip every `QuoteRiskSource` shape through forward-then-reverse and check the
/// result matches the original, which is what makes `AttentionCardBuilder.inventoryGapsActions`
/// pick the right actions once a flag has gone through a committed `quote.analyzed` event and
/// back (docs/briefs/phase-1d-wiring.md deliverable 3).

private func roundTrip(_ flag: QuoteRiskFlag) -> QuoteRiskFlag? {
    let analysis = QuoteAnalysisBuilder.build(inventoryMatch: nil, riskAssessment: QuoteRiskAssessment(flags: [flag], checkNotes: []), costRange: nil)
    return QuoteAnalysisReverseMapper.riskFlags(from: analysis.flags).first
}

@Test func aQuoteFactSourcedFlagRoundTrips() {
    let flag = QuoteRiskFlag(rule: .brokerOnly, severity: .high, explanation: "it's a broker", source: .quoteFact("vendor.role"))
    #expect(roundTrip(flag) == flag)
}

@Test func aVendorRegistrationSourcedFlagRoundTrips() {
    let flag = QuoteRiskFlag(rule: .vendorNotAuthorizedOrOutOfService, severity: .critical, explanation: "not authorized", source: .vendorRegistration("operatingStatus"))
    #expect(roundTrip(flag) == flag)
}

@Test func anInventoryMatchMissingItemsSourcedFlagRoundTrips() {
    let flag = QuoteRiskFlag(rule: .inventoryGaps, severity: .high, explanation: "missing", source: .inventoryMatch(.missingItems))
    #expect(roundTrip(flag) == flag)
}

@Test func anInventoryMatchBoxShortfallSourcedFlagRoundTrips() {
    let flag = QuoteRiskFlag(rule: .inventoryGaps, severity: .high, explanation: "shortfall", source: .inventoryMatch(.boxShortfall))
    #expect(roundTrip(flag) == flag)
}

@Test func anInventoryMatchBothSourcedFlagRoundTrips() {
    let flag = QuoteRiskFlag(rule: .inventoryGaps, severity: .high, explanation: "both", source: .inventoryMatch(.both))
    #expect(roundTrip(flag) == flag)
}

@Test func everyRiskRuleRoundTrips() {
    for rule in QuoteRiskRule.allCases {
        let flag = QuoteRiskFlag(rule: rule, severity: .medium, explanation: "x", source: .quoteFact("total"))
        #expect(roundTrip(flag) == flag)
    }
}

/// The reconstructed flags feed straight into `AttentionCardBuilder`, exactly as the move-home
/// wiring does - this is the thing the round-trip above actually exists to make correct: an
/// inventory-gaps flag's card shows only the actions matching its original trigger.
@Test func aRoundTrippedInventoryGapsFlagStillPicksTheRightCardActions() {
    let flag = QuoteRiskFlag(rule: .inventoryGaps, severity: .high, explanation: "box shortfall", source: .inventoryMatch(.boxShortfall))
    let reconstructed = try! #require(roundTrip(flag))
    let cards = AttentionCardBuilder.attentionCards(from: [(documentId: UUID(), flag: reconstructed)])
    #expect(cards.first?.actions == ["Get the box count confirmed in writing"])
}

@Test func anUnrecognizedRuleIsDroppedRatherThanGuessed() {
    let flags = [QuoteAnalysisFlag(rule: .unrecognized("future_rule"), severity: .high, explanation: "from a newer app", sourceFactPaths: ["total"])]
    #expect(QuoteAnalysisReverseMapper.riskFlags(from: flags).isEmpty)
}

@Test func anUnrecognizedSeverityDefaultsToMedium() {
    let flags = [QuoteAnalysisFlag(rule: .noTotalStated, severity: .unrecognized("future_severity"), explanation: "x", sourceFactPaths: [])]
    #expect(QuoteAnalysisReverseMapper.riskFlags(from: flags).first?.severity == .medium)
}
