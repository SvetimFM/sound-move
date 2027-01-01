import Foundation
import HomerContracts

/// A decision on a locally stored photo, measurement or legacy review.
/// All photo indices in this type are scoped to the persisted batch.
public struct StoredInventory: Equatable, Sendable {
    public typealias Candidate = InventoryProposal.Candidate
    public typealias Line = GuidedInventory.Line
    public enum Action: Sendable {
        case confirm([UUID])
        case edit(UUID, label: String, category: ItemCategory, quantity: Int, notes: String?)
        case skip(UUID)
        case combine(UUID, into: UUID, as: GuidedInventory.Resolution)
    }
    public struct Change: Sendable {
        public let original: InventoryProposal
        public let proposal: InventoryProposal
        public let events: [EventEnvelope]
    }
    public let proposal: InventoryProposal
    public let lines: [Line]
    public let changed: Set<UUID>
    public var together: [Line] { Array(lines.lazy.filter(\.ready).prefix(GuidedInventory.batchSize)) }
    public var confirmed: [Candidate] { proposal.candidates.filter { $0.status == .confirmed } }
    public var skipped: Int { proposal.candidates.filter { $0.status == .rejected || $0.status == .mergedAway }.count }

    public init(_ proposal: InventoryProposal, existing: [ItemProjection]) throws {
        guard Set(proposal.candidates.map(\.id)).count == proposal.candidates.count,
            !proposal.candidates.contains(where: { $0.pendingKeyframeId != nil || $0.pendingBoundingBox != nil }),
            existing.allSatisfy({
                $0.householdId == proposal.householdId && $0.roomId == proposal.roomId && $0.homeId == proposal.homeId
            })
        else { throw GuidedIssue.changed }
        self.proposal = proposal
        lines = GuidedInventory.reviewLines(proposal, existing: existing)
        let inventory = Dictionary(grouping: existing, by: \.id)
        changed = Set(
            proposal.candidates.filter { candidate in
                guard candidate.status == .confirmed else { return false }
                guard let id = candidate.committedItemId, let item = inventory[id]?.first else { return true }
                return item.label != candidate.label || item.category != candidate.category
                    || item.quantity != candidate.quantity || item.disassemblyNotes != candidate.disassemblyNotes
            }.map(\.id))
    }

    /// Apply a decision about this specific measurement. The original
    /// proposal continues to own the photo and comparison indices.
    public static func carrying(_ update: Candidate, to previous: Candidate) throws -> Candidate {
        guard update.id == previous.id, previous.status == .pending, previous.origin == .measured,
            update.origin == .measured, update.sourceCaptureId != nil,
            update.sourceCaptureId == previous.sourceCaptureId
        else { throw GuidedIssue.changed }
        var next = update
        next.seenIn = previous.seenIn
        next.duplicateOfCandidateIds = previous.duplicateOfCandidateIds
        return next
    }

    public func choose(_ action: Action, context: CommandContext) throws -> Change {
        var next = proposal
        var events: [EventEnvelope] = []
        func pending(_ id: UUID) throws -> Int {
            guard let index = proposal.index(ofCandidateId: id), proposal.candidates[index].status == .pending else {
                throw GuidedIssue.selection
            }
            return index
        }
        switch action {
        case .skip(let id):
            let index = try pending(id)
            next.candidates[index].status = .rejected
        case .combine(let source, let target, let resolution):
            let i = try pending(source)
            let j = try pending(target)
            guard lines.first(where: { $0.id == source })?.matches.contains(target) == true else {
                throw GuidedIssue.selection
            }
            next.candidates[j] = try InventoryReviewPolicy.decision(
                proposal.candidates[i],
                into: proposal.candidates[j], as: resolution)
            next.candidates[i].status = .mergedAway
        case .edit(let id, let name, let category, let quantity, let notes):
            guard let index = proposal.index(ofCandidateId: id), !changed.contains(id) else {
                throw GuidedIssue.changed
            }
            let prior = proposal.candidates[index]
            var current = prior
            current.label = name.trimmingCharacters(in: .whitespacesAndNewlines)
            current.category = category
            if quantity != prior.quantity && prior.status == .pending { current.quantityIsEstimate = false }
            current.quantity = quantity
            let clean = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
            current.disassemblyNotes = clean?.isEmpty == false ? clean : nil
            try GuidedInventory.validate(current)
            if prior.status == .confirmed, let item = prior.committedItemId {
                func correct(_ field: ItemCorrectedField, _ old: String?, _ new: String?) throws {
                    guard old != new else { return }
                    let change = try ItemCommands.correctItem(
                        householdId: proposal.householdId, itemId: item, field: field,
                        value: new ?? "", previousValue: old, context: context.part(events.count + 1))
                    events.append(change)
                }
                try correct(.label, prior.label, current.label)
                try correct(.category, prior.category.rawValue, current.category.rawValue)
                try correct(.quantity, String(prior.quantity), String(current.quantity))
                try correct(.disassemblyNotes, prior.disassemblyNotes, current.disassemblyNotes)
            } else if prior.status != .pending {
                throw GuidedIssue.selection
            }
            next.candidates[index] = current
        case .confirm(let ids):
            guard !ids.isEmpty, ids.count == 1 || together.map(\.id) == ids else { throw GuidedIssue.selection }
            var observations: [UUID: [UUID]] = [:]
            for id in ids {
                let i = try pending(id)
                let c = proposal.candidates[i]
                try GuidedInventory.validate(c)
                let evidence = InventoryProvenanceBuilder.provenance(for: c, proposal: proposal)
                let (item, event) = try ItemCommands.confirmItem(
                    householdId: proposal.householdId, homeId: proposal.homeId, roomId: proposal.roomId,
                    label: c.label, category: c.category, quantity: c.quantity,
                    quantityIsEstimate: c.quantityIsEstimate,
                    volume: c.reviewedVolume, weight: c.reviewedWeight, dimensionRange: c.reviewedDimensions,
                    fragile: c.fragile, disassemblyNotes: c.disassemblyNotes, modelProvenance: evidence,
                    proposalId: proposal.id, context: context.part(events.count + 1))
                events.append(event)
                next.candidates[i].status = .confirmed
                next.candidates[i].committedItemId = item
                var seen: Set<UUID> = []
                for location in c.seenIn {
                    guard let photo = proposal.capture(forImageIndex: location.imageIndex) else {
                        throw GuidedIssue.frame
                    }
                    if seen.insert(photo.captureId).inserted { observations[photo.captureId, default: []].append(item) }
                }
            }
            for photo in proposal.images {
                guard let saved = observations.removeValue(forKey: photo.captureId) else { continue }
                events.append(
                    try ItemCommands.recordObservation(
                        householdId: proposal.householdId, captureId: photo.captureId, itemIds: saved,
                        custodyPoint: .survey, takenAt: photo.takenAt, context: context.part(events.count + 1)))
            }
        }
        return Change(original: proposal, proposal: next, events: events)
    }
}

extension InventoryProposal {
    public var sourceName: String {
        switch task {
        case "roomplan_scan": "Room measurement"
        case "walkthrough_step": "Guided walkthrough"
        default: "Room photos"
        }
    }
    public var reviewSummary: String {
        let left = candidates.filter { $0.status == .pending }.count
        let kept = candidates.filter { $0.status == .confirmed }.count
        if left == 0 { return kept == 0 ? "Review closed" : "\(kept) saved" }
        return kept == 0 ? "\(left) to review" : "\(left) to review · \(kept) saved"
    }
}
