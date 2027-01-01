import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// An immutable review for one item. Its non-public IDs let the store compare
/// this exact set of consequences again inside the deleting transaction.
public struct ItemRemoval: Equatable, Sendable {
    public struct Evidence: Identifiable, Equatable, Sendable {
        public var id: UUID { capture.id }
        public let capture: CaptureProjection
        public let shared: Bool
    }

    public let item: ItemProjection
    public let boxNumbers: [Int]
    public let reports: Int
    public let stickerRecords: Int
    public let separateRecords: Int
    public let privateDetails: Int
    public let issueRecords: Int
    public let comparisons: Int
    public let suggestionBatches: Int
    public let pendingSuggestions: Int
    public let evidence: [Evidence]
    let proposalIDs: Set<UUID>
    private let related: Set<UUID>

    init(expected: ItemProjection, db: Database) throws {
        let household = expected.householdId
        guard let stored = try ItemRow.fetchOne(db, key: expected.id.uuidString)?.toProjection(), stored == expected,
              try HouseholdRow.fetchOne(db)?.toProjection()?.id == household,
              try WipedHouseholdRow.fetchOne(db, key: household.uuidString) == nil
        else { throw MoveInputError.reference }
        item = stored
        let target = stored.id
        let types = ["item.added", "item.corrected", "item.packing_set", "item.disposition_set", "observation.recorded",
                     "box.added", "box.corrected", "box.contents_recorded",
                     "move.tags_recorded", "move.condition_recorded", "move.separate_recorded", "move.home_item_recorded", "move.home_service_recorded",
                     "move.loss_value_recorded", "move.task_changed",
                     "move.issue_updated", "move.journal_recorded", "quote.analyzed"]
        let rows = try EventRow.filter(EventRow.Columns.householdId == household.uuidString)
            .filter(types.contains(EventRow.Columns.type)).fetchAll(db).map { try $0.decodeEnvelope() }

        var linked = Set<UUID>(), shared = Set<UUID>(), proposals = Set<UUID>()
        var tags = Set<UUID>(), personal = Set<UUID>()
        var conditions = Set<UUID>(), details = Set<UUID>(), analyses = Set<UUID>()
        var involved = Set<UUID>(), boxes: [UUID: [EventEnvelope]] = [:]
        var captureUses: [UUID: Set<UUID>] = [:]
        for row in rows {
            if row.streamType == .item, row.streamId == target {
                involved.insert(row.id)
                if let id = row.proposalId { proposals.insert(id) }
            }
            for source in row.provenance where source.source.kind == .capture && row.streamType != .capture {
                if let id = UUID(uuidString: source.source.id) {
                    captureUses[id, default: []].insert(row.streamId)
                    if row.streamType == .item, row.streamId == target { linked.insert(id) }
                }
            }
            switch row.event {
            case .boxAdded, .boxCorrected, .boxContentsRecorded:
                boxes[row.streamId, default: []].append(row)
            case .observationRecorded(let value):
                captureUses[value.captureId, default: []].formUnion(value.itemIds)
                if value.itemIds.contains(target) {
                    linked.insert(value.captureId)
                    involved.insert(row.id)
                }
            case .moveTagsRecorded(let value) where value.subject == .item && value.subjectId == target:
                tags.insert(row.id)
                involved.insert(row.id)
            case .moveSeparateRecorded(let value) where value.subject == .item && value.subjectId == target:
                personal.insert(row.id)
                involved.insert(row.id)
            case .moveConditionRecorded(let value):
                if let id = value.captureId { captureUses[id, default: []].insert(value.subjectId) }
                if value.subject == .item, value.subjectId == target {
                    involved.insert(row.id)
                    conditions.insert(row.streamId)
                    if let id = value.captureId { linked.insert(id) }
                }
            case .moveJournalRecorded(let value):
                if let id = value.captureId { captureUses[id, default: []].insert(row.streamId) }
            case .moveTaskChanged where row.privacyParent?.id == target:
                involved.insert(row.id)
            case .moveHomeServiceRecorded(let value) where value.itemId == target:
                details.insert(row.id)
                involved.insert(row.id)
            case .moveHomeItemRecorded(let value) where value.itemId == target:
                details.insert(row.id)
                involved.insert(row.id)
            case .quoteAnalyzed where ItemCleanup.staleAnalysis(row, removed: [target]):
                involved.insert(row.id)
                analyses.insert(row.streamId)
            default: break
            }
        }
        var issues = Set<UUID>()
        for row in rows where row.privacyParent?.type == .moveEntry {
            if let id = row.privacyParent?.id, conditions.contains(id) {
                involved.insert(row.id)
                issues.insert(row.id)
            }
        }
        var numbers: [Int] = []
        for (id, history) in boxes where ItemCleanup.membership(history).contains(target) {
            involved.formUnion(history.map(\.id))
            if let box = try BoxRow.fetchOne(db, key: id.uuidString)?.toProjection() {
                numbers.append(box.number)
                linked.formUnion(box.captureIds)
                shared.formUnion(box.captureIds)
            }
        }
        var batches = 0, pending = 0
        let local = try InventoryProposalRow.filter(InventoryProposalRow.Columns.householdId == household.uuidString)
            .fetchAll(db).compactMap { $0.toProposal() }
        // An earlier scan may hold another version of the same suggestion.
        // Include its review when it used the very same source image.
        for batch in local {
            for candidate in batch.candidates where candidate.committedItemId == target {
                linked.formUnion(candidate.seenIn.compactMap { batch.capture(forImageIndex: $0.imageIndex)?.captureId })
                if let id = candidate.sourceCaptureId { linked.insert(id) }
            }
        }
        for batch in local {
            if !linked.isDisjoint(with: batch.images.map(\.captureId)) || batch.roomPlanCaptureId.map(linked.contains) == true
                || batch.candidates.contains(where: { $0.sourceCaptureId.map(linked.contains) == true }) {
                proposals.insert(batch.id)
            }
            let candidates = batch.candidates.filter { $0.committedItemId == target }
            guard proposals.contains(batch.id) || !candidates.isEmpty else { continue }
            batches += 1
            proposals.insert(batch.id)
            for candidate in batch.candidates {
                involved.insert(candidate.id)
                if candidate.status == .pending { pending += 1 }
                let images = candidate.seenIn.compactMap { batch.capture(forImageIndex: $0.imageIndex)?.captureId }
                    + [candidate.sourceCaptureId].compactMap { $0 }
                if candidate.committedItemId == target { linked.formUnion(images) }
                else { shared.formUnion(images) }
            }
        }
        for (id, uses) in captureUses where !uses.subtracting([target]).isEmpty { shared.insert(id) }
        let photos = try linked.compactMap { id -> Evidence? in
            guard let capture = try CaptureRow.fetchOne(db, key: id.uuidString)?.toProjection(),
                  capture.householdId == household, capture.homeId == stored.homeId else { return nil }
            return .init(capture: capture, shared: shared.contains(id))
        }
        evidence = photos.sorted { ($0.capture.takenAt, $0.id.uuidString) < ($1.capture.takenAt, $1.id.uuidString) }
        proposalIDs = proposals
        suggestionBatches = batches
        pendingSuggestions = pending
        related = involved
        boxNumbers = numbers.sorted()
        stickerRecords = tags.count
        separateRecords = personal.count
        reports = conditions.count
        issueRecords = issues.count
        privateDetails = details.count
        comparisons = analyses.count
    }
}
