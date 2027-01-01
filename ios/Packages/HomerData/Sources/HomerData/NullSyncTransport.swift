import Foundation
import HomerContracts

/// A transport for when there's no reason to even try CloudKit: the app was built without the
/// `HOMER_CLOUDKIT_ENTITLED` compile-time condition (unsigned builds - `pnpm ios:build`, CI, the
/// simulator run - override it to empty; see `ios/project.yml` and the app's
/// `AppEnvironment.makeSyncer`), or `CloudKitSyncTransport`'s own init failed. Constructing a
/// `CKContainer` without a matching container entitlement can trap rather than fail gracefully,
/// so the app must rule that out *before* touching CloudKit (at compile time), not catch it
/// after.
///
/// Always reports `.iCloudOff`; `upload`/`downloadNewEnvelopes` are no-ops. This is what makes
/// "the app must work fully offline and show the iCloud off state rather than failing"
/// (docs/briefs/phase-1a-household-log-and-sync.md) true for every unsigned build.
public struct NullSyncTransport: SyncTransport {
    public init() {}

    public var availability: TransportAvailability { .iCloudOff }

    public var pendingRecordIssue: TransportAvailability? { nil }

    public var currentAccountID: String? { nil }

    public func upload(_ envelopes: [EventEnvelope]) async throws -> [EventEnvelope] { [] }

    public func downloadNewEnvelopes() async throws -> [EventEnvelope] { [] }

    public func deleteEvents(ids: [UUID]) async throws -> DeletionOutcome { .confirmed }

    public func queueBlobUpload(_ upload: BlobUpload) async throws -> BlobUploadOutcome { .unavailable }

    public func downloadBlob(captureId: UUID) async throws -> Data? { nil }

    public func queueBlobDeletion(captureId: UUID) async throws -> DeletionOutcome { .confirmed }

    public func queueHouseholdKeyUpload(_ upload: HouseholdKeyUpload) async throws {}

    public func downloadHouseholdKey(householdId: UUID) async throws -> Data? { nil }

    public func queueDocumentBlobUpload(_ upload: DocumentBlobUpload) async throws -> BlobUploadOutcome { .unavailable }

    public func downloadDocumentBlob(documentId: UUID) async throws -> Data? { nil }

    public func queueDocumentBlobDeletion(documentId: UUID) async throws -> DeletionOutcome { .confirmed }
}
