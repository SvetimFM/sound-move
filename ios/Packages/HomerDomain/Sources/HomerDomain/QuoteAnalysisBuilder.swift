import Foundation
import HomerContracts

/// Maps this phase's pure analysis results (`QuoteInventoryMatcher`, `QuoteRiskAssessor`,
/// `QuoteCostEstimator`) onto `QuoteAnalysis`, the generated, serializable shape `quote.analyzed`
/// commits (docs/briefs/phase-1d-wiring.md deliverable 2). Deliberately a mapping function, not a
/// second domain type of its own: `QuoteAnalysis` (HomerContracts, from `schemas/common/
/// QuoteAnalysis.schema.json`) already conforms to `Hashable`, so comparing a freshly-computed one
/// against the last committed one is exactly `==` - no custom equality to maintain.
public enum QuoteAnalysisBuilder {
    /// - Parameters:
    ///   - inventoryMatch: `nil` when the household has no items yet ("no inventory yet" - the
    ///     UI says "Scan your home to compare"); maps to `QuoteAnalysis.inventoryComparison ==
    ///     nil`, distinct from a non-nil comparison that simply found no gaps.
    ///   - riskAssessment: Every flag and check note the risk rules produced.
    ///   - costRange: `nil` when the quote states no total at all (`QuoteCostEstimator.
    ///     realisticCostRange` already returns `nil` in that case).
    public static func build(
        inventoryMatch: InventoryMatchResult?, riskAssessment: QuoteRiskAssessment, costRange: QuoteCostRange?,
    ) -> QuoteAnalysis {
        QuoteAnalysis(
            inventoryComparison: inventoryMatch.map(mapInventoryComparison),
            flags: riskAssessment.flags.map(mapFlag),
            checkNotes: riskAssessment.checkNotes.map(mapCheckNote),
            costRange: costRange.map(mapCostRange),
        )
    }

    private static func mapInventoryComparison(_ match: InventoryMatchResult) -> QuoteAnalysisInventoryComparison {
        QuoteAnalysisInventoryComparison(
            matched: match.matched.map(mapInventoryCount),
            missing: match.missing.map(mapInventoryCount),
            extra: match.extra.map { QuoteAnalysisExtraItem(description: $0.description, quantity: $0.quantity) },
            quotedBoxCount: match.boxes.quotedCount,
            estimatedBoxCount: match.boxes.estimatedCount,
        )
    }

    private static func mapInventoryCount(_ item: MatchedInventoryItem) -> QuoteAnalysisInventoryCount {
        QuoteAnalysisInventoryCount(label: item.label, category: item.category, householdQuantity: item.householdQuantity, quotedQuantity: item.quotedQuantity)
    }

    private static func mapInventoryCount(_ item: MissingInventoryItem) -> QuoteAnalysisInventoryCount {
        QuoteAnalysisInventoryCount(label: item.label, category: item.category, householdQuantity: item.householdQuantity, quotedQuantity: item.quotedQuantity)
    }

    private static func mapFlag(_ flag: QuoteRiskFlag) -> QuoteAnalysisFlag {
        QuoteAnalysisFlag(rule: mapRule(flag.rule), severity: mapSeverity(flag.severity), explanation: flag.explanation, sourceFactPaths: sourceFactPaths(for: flag.source))
    }

    private static func mapCheckNote(_ note: QuoteRiskCheckNote) -> QuoteAnalysisCheckNote {
        QuoteAnalysisCheckNote(rule: mapRule(note.rule), factPaths: note.factPaths, note: note.note)
    }

    private static func mapCostRange(_ range: QuoteCostRange) -> QuoteAnalysisCostRange {
        QuoteAnalysisCostRange(low: range.low, high: range.high, confidence: range.confidence, method: range.method)
    }

    private static func mapRule(_ rule: QuoteRiskRule) -> QuoteAnalysisRiskRule {
        switch rule {
        case .vendorNotAuthorizedOrOutOfService: .vendorNotAuthorizedOrOutOfService
        case .brokerOnly: .brokerOnly
        case .nonbindingQuote: .nonbindingQuote
        case .releasedValueProtection: .releasedValueProtection
        case .inventoryGaps: .inventoryGaps
        case .highDeposit: .highDeposit
        case .lineItemsDontAddUp: .lineItemsDontAddUp
        case .noTotalStated: .noTotalStated
        case .identifierMismatch: .identifierMismatch
        }
    }

    private static func mapSeverity(_ severity: QuoteRiskSeverity) -> QuoteAnalysisFlagSeverity {
        switch severity {
        case .critical: .critical
        case .high: .high
        case .medium: .medium
        }
    }

    /// Flattens `QuoteRiskSource` to the fact-path list the UI routes "tap to source" from, and
    /// `QuoteAnalysisReverseMapper.riskSource` reconstructs from: a quote fact path as-is, a
    /// vendor-registration field prefixed with "vendorRegistration." (so the UI/reverse mapper can
    /// tell the two apart without a second field), and an "inventoryMatch."-prefixed marker for
    /// which side(s) of the inventory comparison fired (one or two entries - never zero: losing
    /// the trigger here would leave `AttentionCardBuilder.inventoryGapsActions` unable to pick the
    /// right "Questions to ask this mover" actions once this round-trips through a committed
    /// event). The UI itself only ever treats the first two kinds as tappable to a real source
    /// sheet; an "inventoryMatch." marker routes to the "Differences from your inventory" section
    /// instead - there is no single fact to point to.
    private static func sourceFactPaths(for source: QuoteRiskSource) -> [String] {
        switch source {
        case .quoteFact(let factPath): [factPath]
        case .vendorRegistration(let field): ["vendorRegistration.\(field)"]
        case .inventoryMatch(let trigger):
            switch trigger {
            case .missingItems: ["inventoryMatch.missingItems"]
            case .boxShortfall: ["inventoryMatch.boxShortfall"]
            case .both: ["inventoryMatch.missingItems", "inventoryMatch.boxShortfall"]
            }
        }
    }
}
