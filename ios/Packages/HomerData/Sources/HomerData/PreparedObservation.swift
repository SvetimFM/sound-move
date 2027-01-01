import Foundation
import HomerContracts
import HomerDomain

/// One immutable check and the exact camera or picker selection reviewed
/// with it. Only the prepared ciphertext and the existing capture event
/// cross into the database writer. Never put source bytes on disk here.
struct PreparedObservation: Sendable {
    let edit: ConditionEdit
    let context: CommandContext
    let media: GuidedMedia

    init(
        _ edit: ConditionEdit, photo: ConditionDraftPhoto, files: CaptureBlobStore,
        context: CommandContext
    ) throws {
        try Task.checkCancellation()
        guard !edit.keepDeliveryPhoto,
            case .unsaved(let selection, let source) = photo.source,
            source == photo.captureSource, [.camera, .photoLibrary].contains(source)
        else { throw CountError.stale }
        self.edit = edit
        self.context = context
        let review = edit.review
        do {
            media = try files.prepareHouseholdPhoto(
                bytes: photo.rawImageData, frameID: selection, timestamp: context.occurredAt,
                household: review.householdID, home: review.originID, room: review.line.roomId,
                move: review.moveID, point: edit.status.point, source: source, context: context.guidedPhoto(0))
        } catch CaptureBlobStore.Error.householdKeyUnavailable {
            throw PhotoReviewError.locked
        } catch is HouseholdKeyConflict {
            throw PhotoReviewError.locked
        } catch {
            throw PhotoReviewError.preparation
        }
        try Task.checkCancellation()
    }
}
