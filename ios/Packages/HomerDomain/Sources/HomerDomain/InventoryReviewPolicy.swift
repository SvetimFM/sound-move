import Foundation
import HomerContracts

/// Deterministic review-batch rules for `InventoryProposal` (docs/briefs/
/// phase-1c-inventory-review.md deliverable 2). Nothing here ever auto-commits anything by
/// itself - every rule still needs a user action ("Confirm all" is a batch *user* action, not an
/// automatic one) - per domain-model.md's "Items proposed from captures are always reviewed, in
/// batches".
public enum InventoryReviewPolicy {
    /// "Confirm all covers high-confidence plausible items only" (brief deliverable 2). Chosen to
    /// sit above `CommitPolicy.classificationAutoCommitThreshold` (0.9's neighborhood is reserved
    /// for an automatic commit elsewhere in the app) but still comfortably above a coin flip - a
    /// batch action the user explicitly asked for can afford to be a little more permissive than
    /// a silent auto-commit would be, since every item is still shown, still editable afterward,
    /// and still reversible (nothing here is a `delete`, only a correction).
    public static let confirmAllConfidenceThreshold = 0.75

    /// Whether "Confirm all" should include this candidate: still pending, confident enough,
    /// structurally valid, plausible, not already in the household's inventory from an earlier
    /// run, and not flagged as a likely duplicate of another candidate.
    ///
    /// Fix round 1 item 6 ("Confirm all excludes duplicate-flagged candidates"): a duplicate flag
    /// *does* now exclude a candidate from this batch action - the user resolves the pair first
    /// (merge, or reject/edit one side so it no longer looks like a duplicate), the same way an
    /// implausible or structurally-invalid candidate already had to be handled one at a time.
    /// Previously a duplicate flag alone did not exclude a candidate here, which let "Confirm
    /// all" commit both halves of a flagged pair as two separate items in one tap.
    public static func isEligibleForConfirmAll(_ candidate: InventoryProposal.Candidate) -> Bool {
        candidate.status == .pending && !candidate.sizingChanged && candidate.plausible && candidate.structurallyValid
            && !candidate.alreadyInInventory && candidate.duplicateOfCandidateIds.isEmpty
            && candidate.basis == .seen && !candidate.evidenceMissing && !candidate.quantityIsEstimate
            && (candidate.origin == .measured ? candidate.sourceCaptureId != nil
                : candidate.pendingKeyframeId != nil || !candidate.seenIn.isEmpty)
            && (1...500).contains(candidate.quantity) && candidate.implausibilityReason == nil
            && (confirmAllConfidenceThreshold...1).contains(candidate.confidence)
    }

    /// "The Merge button targets a still-pending duplicate, or hides itself" (fix round 1 item
    /// 6): the first of `candidate`'s flagged duplicates that is *still* `.pending` in
    /// `allCandidates`. A candidate's `duplicateOfCandidateIds` is fixed at proposal-build time,
    /// but the candidate it names may since have been confirmed, rejected or merged away through
    /// some other action - merging into it at that point would either be redundant (already
    /// confirmed) or merge into something that no longer meaningfully exists (rejected/merged
    /// away), so the caller shows no Merge button at all once no pending target remains, rather
    /// than one whose tap would silently no-op (`mergeInventoryCandidates` already guards against
    /// a non-pending target, but a dead button is still a bug the user would see).
    ///
    /// Fix round 1 finding 3 (correctness review): prefers a `.measured` target over a `.model`
    /// one. `AppEnvironment.findItems` appends a RoomPlan-measured duplicate id *after* any
    /// model-flagged ones (`duplicateOfCandidateIds = flags.duplicateOfIndices... + measured...`),
    /// so a candidate flagged as a duplicate of *both* - a model candidate it resembles and a
    /// measured one it's also the match for - used to merge into whichever came first in that
    /// array, which was always the model one. "A measured candidate wins the volume when both
    /// describe one item" (the brief) only holds if merging actually targets the measured
    /// candidate, so this looks at every pending target's own `origin` rather than array order.
    public static func firstPendingDuplicateTarget(for candidate: InventoryProposal.Candidate, in allCandidates: [InventoryProposal.Candidate]) -> UUID? {
        let pendingTargets = candidate.duplicateOfCandidateIds.compactMap { duplicateId in
            allCandidates.first { $0.id == duplicateId && $0.status == .pending }
        }
        if let measuredTarget = pendingTargets.first(where: { $0.origin == .measured }) {
            return measuredTarget.id
        }
        return pendingTargets.first?.id
    }

    public static func matches(_ edit:ItemCorrected,current item:ItemProjection) -> Bool {
        guard edit.itemId == item.id else { return false }
        switch edit.field {
        case .label: return edit.previousValue == item.label
        case .category: return edit.previousValue == item.category.rawValue
        case .quantity: return edit.previousValue == String(item.quantity)
        case .disassemblyNotes: return edit.previousValue == item.disassemblyNotes
        case .unrecognized: return false
        }
    }

    public static func bothCounts(_ a:InventoryProposal.Candidate, _ b:InventoryProposal.Candidate) -> Int? {
        guard a.id != b.id, a.origin == .model, b.origin == .model, a.category == b.category,
              a.basis == .seen, b.basis == .seen, a.status == .pending, b.status == .pending,
              (1...500).contains(a.quantity), (1...500).contains(b.quantity), a.quantity+b.quantity <= 500
        else { return nil }
        return a.quantity+b.quantity
    }

    public static func decision(_ source:InventoryProposal.Candidate, into target:InventoryProposal.Candidate,
                                as action:GuidedInventory.Resolution) throws -> InventoryProposal.Candidate {
        guard source.id != target.id, source.status == .pending, target.status == .pending,
              source.origin != .measured || target.origin == .measured,
              source.pendingKeyframeId == nil, target.pendingKeyframeId == nil
        else { throw GuidedIssue.selection }
        if action == .addCounts {
            guard bothCounts(source,target) != nil else { throw GuidedIssue.count }
            return merge(source, into:target)
        }
        var result = target
        if target.basis == .seen {
            for sighting in source.seenIn where !result.seenIn.contains(sighting) { result.seenIn.append(sighting) }
        }
        return result
    }

    /// Both groups have explicitly been counted. Measurements are always
    /// kept as a single line. UI callers must choose via decision(_:into:as:).
    static func merge(_ source: InventoryProposal.Candidate, into target: InventoryProposal.Candidate) -> InventoryProposal.Candidate {
        var merged = target
        for sighting in source.seenIn where !merged.seenIn.contains(sighting) { merged.seenIn.append(sighting) }
        if let total = bothCounts(source,target) {
            merged.quantity = total
            merged.quantityIsEstimate = true
        }
        return merged
    }
}
