import Foundation
import HomerContracts

/// Seeds a fresh `WalkthroughSession`'s `knownItems` from a room's existing `InventoryProposal`
/// (docs/briefs/core-1-guided-walkthrough.md ADR-0009 "what's already known (proposed,
/// confirmed, or measured by RoomPlan)"): a room walked through after an earlier photo-based
/// "Find items" run, or after a RoomPlan scan, already has candidates the model shouldn't be
/// asked to rediscover from scratch.
public enum WalkthroughKnownItemMapper {
    /// One `WalkthroughStep.KnownItem` per still-meaningful candidate in `proposal` - a
    /// `.mergedAway` candidate is dropped (nothing for the model to usefully know about: it was
    /// folded into another candidate already represented here). Each gets a synthetic ref
    /// (`"seed-<candidate id>"`) rather than any ref the model itself has ever chosen, since this
    /// item predates the walkthrough - a later `propose_item` can still `refines` it by that
    /// synthetic ref like any other known ref, which is exactly the point of sending it as
    /// `knownItems` in the first place.
    public static func seededKnownItems(from proposal: InventoryProposal?) -> [WalkthroughStep.KnownItem] {
        guard let proposal else { return [] }
        return proposal.candidates.compactMap { candidate -> WalkthroughStep.KnownItem? in
            guard let status = status(for: candidate) else { return nil }
            return WalkthroughStep.KnownItem(
                ref: seedRef(for: candidate), label: String(candidate.label.prefix(WalkthroughStep.maxKnownItemLabelLength)),
                category: candidate.category, quantity: candidate.quantity, status: status,
            )
        }
    }

    public static func seedRef(for candidate: InventoryProposal.Candidate) -> String {
        "seed-\(candidate.id.uuidString)"
    }

    static func status(for candidate: InventoryProposal.Candidate) -> WalkthroughStep.KnownItemStatus? {
        switch candidate.status {
        case .confirmed: return .confirmed
        case .rejected: return .rejected
        case .pending: return candidate.origin == .measured ? .measured : .proposed
        case .mergedAway: return nil
        }
    }
}
