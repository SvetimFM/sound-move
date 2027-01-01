import Foundation
import HomerContracts

/// Reconstructs HomerDomain's own `QuoteRiskFlag`s from the persisted, serializable
/// `QuoteAnalysisFlag`s a `quote.analyzed` event commits - the inverse of `QuoteAnalysisBuilder`'s
/// forward mapping (docs/briefs/phase-1d-wiring.md deliverable 3: move home's "Needs your
/// attention" cards rank flags across *every* quote in the move, via `AttentionCardBuilder.
/// attentionCards(from:)`, which takes HomerDomain's own `[QuoteRiskFlag]` - not the generated,
/// per-document `QuoteAnalysis.flags` the wiring layer actually has on hand after reading every
/// document back from the store).
///
/// Lenient on read, matching every generated type's own decode behavior (schemas/README.md: "an
/// older app survives data written by a newer one"): a flag whose `rule` this build doesn't
/// recognize - `QuoteAnalysisRiskRule.unrecognized`, possible once this event syncs from a newer
/// app version - is dropped rather than guessed at, since `QuoteRiskRule` has no "unrecognized"
/// member for `AttentionCardBuilder.title(for:)`/`actions(for:)` to handle; an unrecognized
/// *severity* on an otherwise-understood flag defaults to `.medium` instead, since the flag
/// itself is still perfectly meaningful to show.
public enum QuoteAnalysisReverseMapper {
    public static func riskFlags(from flags: [QuoteAnalysisFlag]) -> [QuoteRiskFlag] {
        flags.compactMap { flag in
            guard let rule = mapRule(flag.rule) else { return nil }
            return QuoteRiskFlag(rule: rule, severity: mapSeverity(flag.severity), explanation: flag.explanation, source: riskSource(from: flag.sourceFactPaths))
        }
    }

    /// The same reconstruction as `riskFlags(from:)`, for a `QuoteAnalysis`'s `checkNotes`
    /// (docs/briefs/phase-2c-questions-to-send.md: `MessageDraftBuilder` writes a question
    /// template for a check note exactly as it does for a flag, so it needs HomerDomain's own
    /// `QuoteRiskCheckNote`, not the generated, serializable `QuoteAnalysisCheckNote`). A note
    /// whose `rule` this build doesn't recognize is dropped, the same lenient-on-read choice
    /// `riskFlags(from:)` makes.
    public static func checkNotes(from notes: [QuoteAnalysisCheckNote]) -> [QuoteRiskCheckNote] {
        notes.compactMap { note in
            guard let rule = mapRule(note.rule) else { return nil }
            return QuoteRiskCheckNote(rule: rule, factPaths: note.factPaths, note: note.note)
        }
    }

    /// The inverse of `QuoteAnalysisBuilder`'s own `sourceFactPaths(for:)` - see its doc comment
    /// for the three encodings this reads back: a bare quote fact path, a "vendorRegistration."-
    /// prefixed field name, or one or two "inventoryMatch."-prefixed trigger markers.
    private static func riskSource(from sourceFactPaths: [String]) -> QuoteRiskSource {
        let hasMissing = sourceFactPaths.contains("inventoryMatch.missingItems")
        let hasBoxShortfall = sourceFactPaths.contains("inventoryMatch.boxShortfall")
        if hasMissing || hasBoxShortfall {
            let trigger: InventoryGapsTrigger = hasMissing && hasBoxShortfall ? .both : hasBoxShortfall ? .boxShortfall : .missingItems
            return .inventoryMatch(trigger)
        }
        if let field = sourceFactPaths.first, field.hasPrefix("vendorRegistration.") {
            return .vendorRegistration(String(field.dropFirst("vendorRegistration.".count)))
        }
        return .quoteFact(sourceFactPaths.first ?? "")
    }

    private static func mapRule(_ rule: QuoteAnalysisRiskRule) -> QuoteRiskRule? {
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
        case .unrecognized: nil
        }
    }

    private static func mapSeverity(_ severity: QuoteAnalysisFlagSeverity) -> QuoteRiskSeverity {
        switch severity {
        case .critical: .critical
        case .high: .high
        case .medium: .medium
        case .unrecognized: .medium
        }
    }
}
