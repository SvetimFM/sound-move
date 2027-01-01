import Foundation

/// One check for normal sync and for a change the system may retry later.
/// Check the canonical local path, authenticate the saved bytes, then
/// re-read membership and compare the file stamp before handing it off.
enum UploadCheck: Sendable {
    case photo(BlobUpload)
    case document(DocumentBlobUpload)

    func allows(
        store: HouseholdStore, keys: any HouseholdKeyStoring,
        photos: CaptureBlobStore, papers: DocumentBlobStore
    ) -> Bool {
        let id: UUID
        let household: UUID
        let document: Bool
        let path: URL
        switch self {
        case .photo(let value):
            id = value.captureId
            household = value.householdId
            document = false
            path = photos.fileURL(captureId: id)
            guard path == value.fileURL else { return false }
        case .document(let value):
            id = value.documentId
            household = value.householdId
            document = true
            path = papers.fileURL(documentId: id)
            guard path == value.fileURL else { return false }
        }

        func flag() {
            if document {
                try? store.markDocumentBlobMissingFile(documentId: id)
            } else {
                try? store.markBlobMissingFile(captureId: id)
            }
        }
        do {
            guard !Task.isCancelled, try store.launchState() == .established(household) else { return false }
            guard let descriptor = try store.pendingDescriptor(id, in: household, document: document) else {
                flag()
                return false
            }
            let local = ProtectedBlob(url: path)
            let stamp = local.position
            let result = autoreleasepool { descriptor.check(url: path, keys: keys) }
            guard !Task.isCancelled, result != .changed,
                try store.pendingDescriptor(id, in: household, document: document) == descriptor,
                local.position == stamp
            else { return false }
            guard result == .matches else {
                flag()
                return false
            }
            return true
        } catch {
            // A failed database read grants no permission. Don't infer file
            // loss or prevent another pending change from being attempted.
            return false
        }
    }
}
