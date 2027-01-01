import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// The saved summary and local suggestions come from one immutable
/// selection. The reservation survives a crash until both have committed.
struct RoomSurveyWrite: Sendable {
    let basis: WalkthroughRoom
    let media: GuidedMedia
    let summary: RoomPlanSummary
    let proposal: InventoryProposal

    init(_ draft: RoomSurvey, in basis: WalkthroughRoom, files: CaptureBlobStore, context: CommandContext) throws {
        guard let chosen = draft.chosenSummary else { throw GuidedIssue.selection }
        self.basis = basis
        summary = chosen
        do {
            media = try files.prepareRoomSurvey(chosen, in: basis, context: context)
        } catch CaptureBlobStore.Error.householdKeyUnavailable {
            throw GuidedIssue.missingKey
        } catch is HouseholdKeyConflict {
            throw GuidedIssue.keyConflict
        }
        proposal = try draft.proposal(
            source: media.id, room: basis.room, move: basis.moveID, existing: basis.items,
            photos: RoomPlanAvailability.photoCaptures(from: Array(basis.captures)).count,
            createdAt: context.occurredAt)
    }

    func save(files: CaptureBlobStore, db: Database) throws {
        try media.insertSurvey(in: basis, source: .roomplanScan, db: db)
        guard try ItemCleanup.canSave(proposal, db: db) else { throw GuidedIssue.changed }
        try InventoryProposalRow(proposal: proposal).insert(db)
        let after = try WalkthroughRoom(room: basis.room, moveID: basis.moveID, db: db)
        let review = try after.stored(proposal.id)
        guard after.items == basis.items, review.proposal.roomPlanCaptureId == media.id,
            review.lines.count == summary.objects.count,
            review.lines.allSatisfy({ $0.complete && $0.candidate.sourceCaptureId == media.id })
        else { throw GuidedIssue.measurement }
        try Task.checkCancellation()
        try GuidedFile(media).publish(media, files: files, db: db, measurement: summary)
        try Task.checkCancellation()
    }
}
