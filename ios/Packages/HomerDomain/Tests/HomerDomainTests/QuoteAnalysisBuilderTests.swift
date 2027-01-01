import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

/// `QuoteAnalysisBuilder` maps HomerDomain's own pure analysis results onto the generated,
/// serializable `QuoteAnalysis` (docs/briefs/phase-1d-wiring.md deliverable 2) - these tests pin
/// down that mapping field by field, since nothing else in this phase checks it directly.

@Test func noInventoryMatchMapsToANilInventoryComparison() {
    let analysis = QuoteAnalysisBuilder.build(
        inventoryMatch: nil, riskAssessment: QuoteRiskAssessment(flags: [], checkNotes: []), costRange: nil,
    )
    #expect(analysis.inventoryComparison == nil)
}

@Test func anInventoryMatchMapsMatchedMissingExtraAndBoxCounts() {
    let match = InventoryMatchResult(
        matched: [MatchedInventoryItem(label: "Dresser", category: .furniture, householdQuantity: 1, quotedQuantity: 1, weightRange: nil)],
        missing: [MissingInventoryItem(label: "Sofa", category: .furniture, householdQuantity: 1, quotedQuantity: 0, weightRange: nil)],
        extra: [ExtraQuoteItem(description: "Upright piano", quantity: 1)],
        boxes: BoxCountComparison(quotedCount: 18, estimatedCount: 34),
    )
    let analysis = QuoteAnalysisBuilder.build(inventoryMatch: match, riskAssessment: QuoteRiskAssessment(flags: [], checkNotes: []), costRange: nil)

    let comparison = try! #require(analysis.inventoryComparison)
    #expect(comparison.matched == [QuoteAnalysisInventoryCount(label: "Dresser", category: .furniture, householdQuantity: 1, quotedQuantity: 1)])
    #expect(comparison.missing == [QuoteAnalysisInventoryCount(label: "Sofa", category: .furniture, householdQuantity: 1, quotedQuantity: 0)])
    #expect(comparison.extra == [QuoteAnalysisExtraItem(description: "Upright piano", quantity: 1)])
    #expect(comparison.quotedBoxCount == 18)
    #expect(comparison.estimatedBoxCount == 34)
}

@Test func aQuoteFactSourcedFlagMapsItsFactPathAsIsIntoSourceFactPaths() {
    let flag = QuoteRiskFlag(rule: .brokerOnly, severity: .high, explanation: "it's a broker", source: .quoteFact("vendor.role"))
    let analysis = QuoteAnalysisBuilder.build(inventoryMatch: nil, riskAssessment: QuoteRiskAssessment(flags: [flag], checkNotes: []), costRange: nil)

    let mapped = try! #require(analysis.flags.first)
    #expect(mapped.rule == .brokerOnly)
    #expect(mapped.severity == .high)
    #expect(mapped.explanation == "it's a broker")
    #expect(mapped.sourceFactPaths == ["vendor.role"])
}

@Test func aVendorRegistrationSourcedFlagPrefixesItsFieldName() {
    let flag = QuoteRiskFlag(rule: .vendorNotAuthorizedOrOutOfService, severity: .critical, explanation: "not authorized", source: .vendorRegistration("operatingStatus"))
    let analysis = QuoteAnalysisBuilder.build(inventoryMatch: nil, riskAssessment: QuoteRiskAssessment(flags: [flag], checkNotes: []), costRange: nil)
    #expect(analysis.flags.first?.sourceFactPaths == ["vendorRegistration.operatingStatus"])
}

/// The inventory-match trigger must round-trip through `sourceFactPaths` losslessly
/// (`QuoteAnalysisReverseMapper` reconstructs it) - `AttentionCardBuilder.inventoryGapsActions`
/// needs to know which side fired to pick the right "Questions to ask this mover" actions.
@Test func anInventoryMatchSourcedFlagEncodesItsTriggerInSourceFactPaths() {
    #expect(sourcePaths(for: .missingItems) == ["inventoryMatch.missingItems"])
    #expect(sourcePaths(for: .boxShortfall) == ["inventoryMatch.boxShortfall"])
    #expect(sourcePaths(for: .both) == ["inventoryMatch.missingItems", "inventoryMatch.boxShortfall"])
}

private func sourcePaths(for trigger: InventoryGapsTrigger) -> [String] {
    let flag = QuoteRiskFlag(rule: .inventoryGaps, severity: .high, explanation: "gaps", source: .inventoryMatch(trigger))
    let analysis = QuoteAnalysisBuilder.build(inventoryMatch: nil, riskAssessment: QuoteRiskAssessment(flags: [flag], checkNotes: []), costRange: nil)
    return analysis.flags.first?.sourceFactPaths ?? []
}

@Test func everyRiskRuleMapsToItsOwnDistinctAnalysisRiskRule() {
    let mapped = Set(
        QuoteRiskRule.allCases.map { rule in
            QuoteAnalysisBuilder.build(
                inventoryMatch: nil,
                riskAssessment: QuoteRiskAssessment(flags: [QuoteRiskFlag(rule: rule, severity: .medium, explanation: "x", source: .quoteFact("total"))], checkNotes: []),
                costRange: nil,
            ).flags[0].rule
        }
    )
    #expect(mapped.count == QuoteRiskRule.allCases.count)
}

@Test func aCheckNoteMapsItsRuleFactPathsAndNote() {
    let note = QuoteRiskCheckNote(rule: .highDeposit, factPaths: ["deposit", "total"], note: "check it")
    let analysis = QuoteAnalysisBuilder.build(inventoryMatch: nil, riskAssessment: QuoteRiskAssessment(flags: [], checkNotes: [note]), costRange: nil)

    let mapped = try! #require(analysis.checkNotes.first)
    #expect(mapped.rule == .highDeposit)
    #expect(mapped.factPaths == ["deposit", "total"])
    #expect(mapped.note == "check it")
}

@Test func aCostRangeMapsLowHighConfidenceAndMethod() {
    let range = QuoteCostRange(low: Money(amountCents: 245_000, currency: "USD"), high: Money(amountCents: 269_500, currency: "USD"), confidence: 0.8, method: "binding_plus_10pct")
    let analysis = QuoteAnalysisBuilder.build(inventoryMatch: nil, riskAssessment: QuoteRiskAssessment(flags: [], checkNotes: []), costRange: range)

    let mapped = try! #require(analysis.costRange)
    #expect(mapped.low == Money(amountCents: 245_000, currency: "USD"))
    #expect(mapped.high == Money(amountCents: 269_500, currency: "USD"))
    #expect(mapped.confidence == 0.8)
    #expect(mapped.method == "binding_plus_10pct")
}

@Test func aNilCostRangeMapsToNil() {
    let analysis = QuoteAnalysisBuilder.build(inventoryMatch: nil, riskAssessment: QuoteRiskAssessment(flags: [], checkNotes: []), costRange: nil)
    #expect(analysis.costRange == nil)
}
