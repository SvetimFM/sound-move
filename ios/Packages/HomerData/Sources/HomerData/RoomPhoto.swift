import Foundation
import HomerContracts
import HomerDomain
import Observation

/// Only this reduced, re-encoded record can leave the review. The picker
/// URL and original bytes are not retained, even while the sheet is open.
public struct RoomPhotoDraft: Identifiable, Sendable {
    public let id = UUID()
    public let source: CaptureAddedSource
    public let preview: InspectionPhoto
    let encoded: CaptureImagePipeline.ProcessedImage

    private init(_ data: Data, source: CaptureAddedSource) throws {
        let file = try InspectionPhoto.checkedSource(data)
        try Task.checkCancellation()
        var image = try CaptureImagePipeline.process(file)
        // Some codecs can encode an image but cannot render it here.
        // Try a fresh JPEG from the source before offering any save.
        var ready = try? InspectionPhoto(image.imageData)
        if ready == nil && image.mediaType == .heic {
            try Task.checkCancellation()
            image = try CaptureImagePipeline.process(file, preferHEIC: false)
            ready = try? InspectionPhoto(image.imageData)
        }
        guard let ready, !image.imageData.isEmpty, image.imageData.count <= DocumentInbox.maxFileSizeBytes else {
            throw PhotoReviewError.unreadable
        }
        self.source = source
        self.encoded = image
        self.preview = ready
        try Task.checkCancellation()
    }

    @concurrent public static func fromPicker(_ url: URL) async throws -> Self {
        let data = try InspectionPhoto.fromProvider(url)
        return try await PhotoDesk.shared.run { try Self(data, source: .photoLibrary) }
    }

    @concurrent public static func fromCamera(_ data: Data) async throws -> Self {
        try Task.checkCancellation()
        return try await PhotoDesk.shared.run { try Self(data, source: .camera) }
    }
}

public enum RoomPhotoIssue: Error, Equatable, Sendable, LocalizedError {
    case duplicate, unreadable, large, save

    public var errorDescription: String? {
        switch self {
        case .duplicate: "An identical copy is already listed in this room. Check Room photos before adding another."
        case .unreadable: "Couldn’t open that picture. Try a downloaded JPEG or PNG, or count by hand in Quick picks."
        case .large: "That picture is too large. Choose a smaller copy or take a new photo."
        case .save: "Couldn’t save this photo. Check device storage and household sync before trying again."
        }
    }

    public static func reading(_ error: Error) -> Self {
        (error as? PhotoReviewError) == .tooLarge ? .large : .unreadable
    }
}

/// The only save request carries the exact photo and an unchanged room
/// snapshot. A late provider or shutter callback cannot replace a review.
@MainActor @Observable public final class RoomPhotoSession: Identifiable {
    public enum Input: Hashable { case library, camera }
    public enum Phase: Hashable { case empty, reading(UUID, Input), review(UUID), saving(UUID), closed }

    nonisolated public let id = UUID()
    public let basis: WalkthroughRoom
    public private(set) var phase = Phase.empty
    public private(set) var draft: RoomPhotoDraft?
    public private(set) var notice: String?

    public init(in basis: WalkthroughRoom) { self.basis = basis }

    public func begin(_ input: Input) -> UUID? {
        guard phase == .empty else { return nil }
        notice = nil
        let reading = UUID()
        phase = .reading(reading, input)
        return reading
    }

    public func receive(_ result: Result<RoomPhotoDraft, RoomPhotoIssue>, for reading: UUID) {
        guard case .reading(let request, let input) = phase, request == reading else { return }
        switch result {
        case .success(let photo):
            guard photo.source == (input == .library ? .photoLibrary : .camera) else {
                phase = .empty
                notice = RoomPhotoIssue.unreadable.localizedDescription
                return
            }
            draft = photo
            phase = .review(photo.id)
        case .failure(let issue):
            phase = .empty
            notice = issue.localizedDescription
        }
    }

    public func reset(_ request: UUID) {
        switch phase {
        case .reading(let id, _) where id == request, .review(let id) where id == request:
            phase = .empty
            draft = nil
            notice = nil
        default: break
        }
    }

    public func requestSave(_ id: UUID, owner: UUID?) throws -> RoomPhotoDraft {
        guard phase == .review(id), let draft, draft.id == id, owner == basis.room.householdId else {
            throw GuidedIssue.changed
        }
        notice = nil
        phase = .saving(id)
        return draft
    }

    public func failed(_ id: UUID, error: Error) {
        guard phase == .saving(id) else { return }
        phase = .review(id)
        notice = (error as? GuidedIssue)?.localizedDescription
            ?? (error as? RoomPhotoIssue)?.localizedDescription
            ?? RoomPhotoIssue.save.localizedDescription
    }

    public func close() {
        notice = nil
        draft = nil
        phase = .closed
    }
}
