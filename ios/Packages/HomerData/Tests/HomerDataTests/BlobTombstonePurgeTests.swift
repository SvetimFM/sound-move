import CloudKit
import CryptoKit
import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

/// Fix round 1 item H1 (security review, PR #24): `BlobTombstonePurge.purge` is the one place
/// both `HouseholdSyncer` and `CloudKitSyncTransport` now call to decide which local blob file a
/// tombstone event purges - tested directly here so the two callers can never drift apart again
/// without a test failing.
private func context(deviceId: UUID = UUID(), millis: Int64 = 1) -> CommandContext {
    CommandContext(deviceId: deviceId, hlc: HLC(millis: millis, counter: 0))
}

@Test func blobTombstonePurgeRemovesACapturesLocalFileOnCaptureDeleted() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)
    let blobStore = try makeTestBlobStore(keyStore: keyStore)
    let documentBlobStore = try makeTestDocumentBlobStore(keyStore: keyStore)
    let captureId = UUID()

    try blobStore.encryptAndSave(plaintext: Data([0xFF, 0xD8, 0xFF]), householdId: householdId, captureId: captureId)
    #expect(blobStore.hasLocalFile(captureId: captureId))

    let event = CaptureDeleted(type: "capture.deleted", captureId: captureId)
    let (actor, provenance) = EventEnvelopeBuilder.userActionProvenance(context: context())
    let envelope = try EventEnvelopeBuilder.makeEnvelope(
        index: 0, householdId: householdId, streamType: .capture, streamId: captureId,
        event: .captureDeleted(event), actor: actor, provenance: provenance, proposalId: nil,
        context: context(),
    )

    let store = try HouseholdStore()
    try store.append([envelope])
    try BlobTombstonePurge.purge(for: envelope, in: store, blobStore: blobStore, documentBlobStore: documentBlobStore)
    #expect(!blobStore.hasLocalFile(captureId: captureId))
}

@Test func blobTombstonePurgeRemovesADocumentsLocalFileOnSubjectDeleted() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)
    let blobStore = try makeTestBlobStore(keyStore: keyStore)
    let documentBlobStore = try makeTestDocumentBlobStore(keyStore: keyStore)
    let documentId = UUID()

    try documentBlobStore.encryptAndSave(plaintext: Data("a quote".utf8), householdId: householdId, documentId: documentId)
    #expect(documentBlobStore.hasLocalFile(documentId: documentId))

    let event = SubjectDeleted(type: "subject.deleted", subjectType: .document, subjectId: documentId)
    let (actor, provenance) = EventEnvelopeBuilder.userActionProvenance(context: context())
    let envelope = try EventEnvelopeBuilder.makeEnvelope(
        index: 0, householdId: householdId, streamType: .document, streamId: documentId,
        event: .subjectDeleted(event), actor: actor, provenance: provenance, proposalId: nil,
        context: context(),
    )

    let store = try HouseholdStore()
    try store.append([envelope])
    try BlobTombstonePurge.purge(for: envelope, in: store, blobStore: blobStore, documentBlobStore: documentBlobStore)
    #expect(!documentBlobStore.hasLocalFile(documentId: documentId))
}

@Test func blobTombstonePurgeIsANoOpForAnOrdinaryNonTombstoneEvent() throws {
    let keyStore = InMemoryHouseholdKeyStore()
    let householdId = UUID()
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)
    let blobStore = try makeTestBlobStore(keyStore: keyStore)
    let documentBlobStore = try makeTestDocumentBlobStore(keyStore: keyStore)
    let documentId = UUID()
    try documentBlobStore.encryptAndSave(plaintext: Data("a quote".utf8), householdId: householdId, documentId: documentId)

    let envelope = try DocumentCommands.recordDocumentReceived(
        householdId: householdId, moveId: UUID(), sha256: String(repeating: "a", count: 64), pageCount: 1, byteCount: 10,
        channel: .fileImport, receivedAt: Date(), context: context(),
    )

    let store = try HouseholdStore()
    try store.append([envelope])
    try BlobTombstonePurge.purge(for: envelope, in: store, blobStore: blobStore, documentBlobStore: documentBlobStore)
    #expect(documentBlobStore.hasLocalFile(documentId: documentId))  // untouched - never a tombstone.
}

// --- CloudKitSyncTransport.documentIdForDirectBlobDeletion (H1's second safety net) ---------

@Test func documentIdForDirectBlobDeletionParsesAWellFormedDocumentBlobDeletion() {
    let documentId = UUID()
    let zoneID = CKRecordZone.ID(zoneName: "household-\(UUID().uuidString)", ownerName: CKCurrentUserDefaultName)
    let recordID = CKRecord.ID(recordName: "doc-\(documentId.uuidString)", zoneID: zoneID)

    let result = CloudKitSyncTransport.documentIdForDirectBlobDeletion(
        recordID: recordID, recordType: CloudKitSyncTransport.documentBlobRecordType, zoneID: zoneID,
    )
    #expect(result == documentId)
}

@Test func documentIdForDirectBlobDeletionIgnoresARecordFromAnotherZone() {
    let documentId = UUID()
    let zoneID = CKRecordZone.ID(zoneName: "household-\(UUID().uuidString)", ownerName: CKCurrentUserDefaultName)
    let otherZoneID = CKRecordZone.ID(zoneName: "household-\(UUID().uuidString)", ownerName: CKCurrentUserDefaultName)
    let recordID = CKRecord.ID(recordName: "doc-\(documentId.uuidString)", zoneID: otherZoneID)

    let result = CloudKitSyncTransport.documentIdForDirectBlobDeletion(
        recordID: recordID, recordType: CloudKitSyncTransport.documentBlobRecordType, zoneID: zoneID,
    )
    #expect(result == nil)
}

@Test func documentIdForDirectBlobDeletionIgnoresANonDocumentBlobRecordType() {
    let documentId = UUID()
    let zoneID = CKRecordZone.ID(zoneName: "household-\(UUID().uuidString)", ownerName: CKCurrentUserDefaultName)
    let recordID = CKRecord.ID(recordName: "doc-\(documentId.uuidString)", zoneID: zoneID)

    let result = CloudKitSyncTransport.documentIdForDirectBlobDeletion(
        recordID: recordID, recordType: CloudKitSyncTransport.blobRecordType, zoneID: zoneID,
    )
    #expect(result == nil)
}

@Test func documentIdForDirectBlobDeletionIgnoresAMalformedRecordName() {
    let zoneID = CKRecordZone.ID(zoneName: "household-\(UUID().uuidString)", ownerName: CKCurrentUserDefaultName)
    let recordID = CKRecord.ID(recordName: "not-a-document-blob-record", zoneID: zoneID)

    let result = CloudKitSyncTransport.documentIdForDirectBlobDeletion(
        recordID: recordID, recordType: CloudKitSyncTransport.documentBlobRecordType, zoneID: zoneID,
    )
    #expect(result == nil)
}
