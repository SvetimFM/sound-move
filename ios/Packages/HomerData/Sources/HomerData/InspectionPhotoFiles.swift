import Foundation
import HomerContracts
import HomerDomain

// File providers and stored evidence belong to the move. In-memory
// camera processing does not need access to a provider or a store.
extension InspectionPhoto {
    static func fromProvider(_ url: URL) throws -> Data {
        try Task.checkCancellation()
        do {
            return try SharedQueue.CheckedFile(url, cap: inputLimit, provider: true).contents()
        } catch ShareError.limit { throw PhotoReviewError.tooLarge }
        catch { throw PhotoReviewError.unreadable }
    }

    /// Use the picker's file inside the provider callback. Return
    /// a display copy only, with no evidence or attachment reference.
    @concurrent public static func forCounting(_ url: URL) async throws -> Self {
        try Task.checkCancellation()
        return try await forCounting(fromProvider(url))
    }
}

extension PrintedPage {
    @concurrent public static func fromPicker(_ url: URL) async throws -> Self {
        try Task.checkCancellation()
        let data: Data
        do {
            let file = try SharedQueue.CheckedFile(url, cap: InspectionPhoto.inputLimit, provider: true)
            data = try file.contents()
        } catch ShareError.limit { throw PrintedListIssue.size }
        catch { throw PrintedListIssue.image }
        return try await prepare(data)
    }
}

extension PaperScan {
    @concurrent public static func fromPicker(_ url: URL) async throws -> Page {
        try Task.checkCancellation()
        let source: Data
        do {
            let file = try SharedQueue.CheckedFile(url, cap: inputLimit, provider: true)
            source = try file.contents()
        } catch ShareError.limit { throw Failure.tooLarge }
        catch { throw Failure.unreadable }
        return try await prepare(source)
    }
}

/// One temporary selection. A caller cannot pair a different image with a
/// previously reviewed ID. Saving remains a separate action in ConditionEdit.
public struct ConditionDraftPhoto: Sendable {
    public let source: InspectionSource
    public let captureSource: CaptureAddedSource
    public let display: InspectionPhoto
    public let rawImageData: Data

    private init(_ bytes: Data, source: CaptureAddedSource) throws {
        guard source == .camera || source == .photoLibrary else { throw PhotoReviewError.unreadable }
        self.source = .unsaved(selection: UUID(), source: source)
        captureSource = source
        display = try InspectionPhoto(bytes)
        rawImageData = bytes
    }

    @concurrent public static func prepare(_ bytes: Data, source: CaptureAddedSource) async throws -> Self {
        try await PhotoDesk.shared.run { try Self(bytes, source: source) }
    }

    /// Called during the file provider's representation callback so the
    /// provider file can immediately go out of scope.
    @concurrent public static func fromPicker(_ url: URL) async throws -> Self {
        try Task.checkCancellation()
        return try await prepare(InspectionPhoto.fromProvider(url), source: .photoLibrary)
    }
}

extension CaptureBlobStore {
    @concurrent public func thumbnailForGrid(_ capture: CaptureProjection) async throws -> InspectionPhoto {
        try Task.checkCancellation()
        guard let bytes = try reviewedImage(capture) else { throw PhotoReviewError.local }
        return try await PhotoDesk.shared.run { try InspectionPhoto.forGrid(bytes) }
    }

    /// Thumbnails in the claim and history views share the reviewer's
    /// size bounds, identity, orientation and cancellation behavior.
    @concurrent public func previewForReview(_ capture: CaptureProjection) async throws -> InspectionPhoto {
        try Task.checkCancellation()
        guard let bytes = try reviewedImage(capture) else { throw PhotoReviewError.local }
        return try await PhotoDesk.shared.run { try InspectionPhoto(bytes) }
    }
}
