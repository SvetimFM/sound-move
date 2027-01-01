import Foundation

/// A "Needs your attention" card (docs/glossary.md: Card - "A 'needs your attention' item with
/// one to three actions"). `actions` is a static "Questions to ask this mover" list derived from
/// the rule for now; drafting messages to send is Phase 2 (docs/briefs/phase-1d-diff-and-risk.md
/// deliverable 5).
public struct AttentionCard: Hashable, Sendable {
    /// The quote document this card's flag came from (docs/briefs/phase-2c-questions-to-send.md:
    /// "'Questions to send' on... each 'Needs your attention' card that has questions" - the
    /// card needs to know which quote's draft to open). `AttentionCardBuilder.attentionCards`
    /// ranks flags from every quote in the move together, so this is the only thing that still
    /// ties a ranked card back to the document it came from.
    public let documentId: UUID
    public let rule: QuoteRiskRule
    public let severity: QuoteRiskSeverity
    public let title: String
    public let explanation: String
    /// Always one to three entries.
    public let actions: [String]

    public init(documentId: UUID, rule: QuoteRiskRule, severity: QuoteRiskSeverity, title: String, explanation: String, actions: [String]) {
        self.documentId = documentId
        self.rule = rule
        self.severity = severity
        self.title = title
        self.explanation = explanation
        self.actions = actions
    }
}

/// Builds move home's "Needs your attention" cards from risk flags (docs/briefs/
/// phase-1d-diff-and-risk.md deliverable 5). Takes a flat `[QuoteRiskFlag]` rather than one
/// quote's `QuoteRiskAssessment` so the later wiring phase can combine flags from every quote the
/// household has before ranking - move home's cards are not scoped to a single quote.
public enum AttentionCardBuilder {
    /// Brief: "at most 3 cards on move home".
    public static let maxCards = 3

    /// Ranks `critical > high > medium` and keeps at most `maxCards`. Ties within a severity keep
    /// the input order (`sorted` is stable), so passing flags in the risk table's own order - as
    /// `QuoteRiskAssessor.assessQuoteRisk` does - gives a deterministic, reproducible ranking.
    /// Takes `(documentId, flag)` pairs rather than bare flags (docs/briefs/
    /// phase-2c-questions-to-send.md) because this ranks flags across *every* quote in the move
    /// (`MoveHomeAttentionSection`'s own caller flattens every document's flags together) - without
    /// the pairing, a card would have no way back to which quote's "Questions to send" draft it
    /// should open.
    public static func attentionCards(from flaggedDocuments: [(documentId: UUID, flag: QuoteRiskFlag)]) -> [AttentionCard] {
        Array(ranked(flaggedDocuments).prefix(maxCards))
    }

    private static func ranked(_ flaggedDocuments: [(documentId: UUID, flag: QuoteRiskFlag)]) -> [AttentionCard] {
        flaggedDocuments
            .sorted { $0.flag.severity < $1.flag.severity }
            .map { entry in
                AttentionCard(
                    documentId: entry.documentId, rule: entry.flag.rule, severity: entry.flag.severity, title: title(for: entry.flag.rule),
                    explanation: entry.flag.explanation, actions: actions(for: entry.flag),
                )
            }
    }

    private static func title(for rule: QuoteRiskRule) -> String {
        switch rule {
        case .vendorNotAuthorizedOrOutOfService: "Check the operating status"
        case .brokerOnly: "Check who will carry the shipment"
        case .nonbindingQuote: "This is a nonbinding estimate"
        case .releasedValueProtection: "Check the valuation choice"
        case .inventoryGaps: "Differences from your move inventory"
        case .highDeposit: "Deposit is a large share of the total"
        case .lineItemsDontAddUp: "Line items don't add up to the total"
        case .noTotalStated: "No total price stated"
        case .identifierMismatch: "USDOT and MC numbers don't match"
        }
    }

    /// "Questions to ask this mover", one to three per rule (brief deliverable 5). Takes the whole
    /// flag, not just its rule, because `.inventoryGaps` branches on what actually triggered it
    /// (fix round 1, item 4: "card actions match the trigger").
    private static func actions(for flag: QuoteRiskFlag) -> [String] {
        switch flag.rule {
        case .vendorNotAuthorizedOrOutOfService:
            ["Ask why FMCSA shows this status", "Ask for a currently-authorized USDOT or MC number", "Consider another mover"]
        case .brokerOnly:
            ["Ask which carrier will actually move your things", "Ask for that carrier's USDOT number", "Confirm who to call on moving day"]
        case .nonbindingQuote:
            ["Ask what could change the final weight or price", "Ask for a binding or not-to-exceed quote instead"]
        case .releasedValueProtection:
            ["Find the signed valuation choice", "Ask for replacement options and any deductible", "List high-value items separately"]
        case .inventoryGaps:
            inventoryGapsActions(for: flag.source)
        case .highDeposit:
            ["Ask what the deposit is non-refundable for", "Review the cancellation terms"]
        case .lineItemsDontAddUp:
            ["Ask the mover to reconcile the line items and the total"]
        case .noTotalStated:
            ["Ask for a written total or not-to-exceed price"]
        case .identifierMismatch:
            ["Ask the mover to confirm their USDOT and MC numbers match", "Verify both numbers directly on FMCSA's website before booking"]
        }
    }

    // MARK: - Combining with quarantine cards (deliverable 3)

    /// One "Needs your attention" section item: either a quarantine card (a shared file that
    /// never became a document at all) or a risk-flag attention card (a concern about a quote we
    /// DID read). One shared type so `moveHomeCards` can rank and cap them together under the
    /// section's own `maxCards` budget.
    public enum MoveHomeCard: Hashable, Sendable {
        case quarantine(DocumentQuarantineCard)
        case attention(AttentionCard)
    }

    /// Combines quarantine cards and risk-flag attention cards into one ranked, capped list
    /// (brief deliverable 3: "it shows on move home in the existing attention area, alongside
    /// the at most three attention cards. Say how it ranks against them."): a quarantine card
    /// ranks ahead of every risk flag, however severe. Reasoning: a risk flag is a concern about
    /// a quote Homer successfully read; a quarantined import is more basic than that - Homer has
    /// nothing at all to show for that file yet, and the fix (retry or remove) is simpler and
    /// more actionable than any risk flag's. Among themselves, quarantine cards keep `quarantineCards`'
    /// own order (`HouseholdStore.undeliverableImports` returns them oldest-first, matching every
    /// other "first in, first shown" list in this app), and attention cards keep their own
    /// severity ranking exactly as `attentionCards(from:)` already produces it. The combined list
    /// is capped at `maxCards` *total*, not `maxCards` of each - "needs your attention" is one
    /// shared, small budget, not a separate one per card kind.
    public static func moveHomeCards(
        quarantineCards: [DocumentQuarantineCard], flaggedDocuments: [(documentId: UUID, flag: QuoteRiskFlag)],
    ) -> [MoveHomeCard] {
        overview(quarantineCards: quarantineCards, flaggedDocuments: flaggedDocuments).summary
    }

    public struct Overview: Sendable {
        public let summary: [MoveHomeCard]
        public let remaining: [MoveHomeCard]
        public var criticalTitle: String? {
            for case .attention(let item) in remaining where item.severity == .critical { return item.title }
            return nil
        }
        public var moreLabel: String? {
            guard !remaining.isEmpty else { return nil }
            let count = remaining.count
            return count == 1 ? "Review 1 more issue" : "Review \(count) more issues"
        }
    }

    /// Keep the short summary stable. Opening the rest does not require
    /// clearing or dismissing a single warning. Quote issues come first
    /// in that list so an inbox backlog can't obscure urgent decisions.
    public static func overview(
        quarantineCards: [DocumentQuarantineCard], flaggedDocuments: [(documentId: UUID, flag: QuoteRiskFlag)]
    ) -> Overview {
        let warnings = quarantineCards.map(MoveHomeCard.quarantine)
        let questions = ranked(flaggedDocuments).map(MoveHomeCard.attention)
        let summary = Array((warnings + questions).prefix(maxCards))
        let visibleQuestions = max(0, summary.count - warnings.count)
        let remaining = Array(questions.dropFirst(visibleQuestions)) + Array(warnings.dropFirst(summary.count))
        return Overview(summary: summary, remaining: remaining)
    }

    /// Only asks about the side of the inventory comparison that actually fired: re-surveying
    /// missing items doesn't make sense off the back of a pure box-count shortfall, and vice
    /// versa. Falls back to asking about both when the source isn't `.inventoryMatch` at all
    /// (defensive only - every real `.inventoryGaps` flag carries one).
    private static func inventoryGapsActions(for source: QuoteRiskSource) -> [String] {
        let missingItemsAction = "Ask the mover to re-survey the missing items"
        let boxCountAction = "Get the box count confirmed in writing"
        guard case .inventoryMatch(let trigger) = source else { return [missingItemsAction, boxCountAction] }
        switch trigger {
        case .missingItems: return [missingItemsAction]
        case .boxShortfall: return [boxCountAction]
        case .both: return [missingItemsAction, boxCountAction]
        }
    }
}
