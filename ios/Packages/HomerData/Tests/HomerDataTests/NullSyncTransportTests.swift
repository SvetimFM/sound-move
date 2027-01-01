import Foundation
import Testing

@testable import HomerData

@Test func nullSyncTransportIsAlwaysUnavailableAndANoOp() async throws {
    let transport = NullSyncTransport()
    #expect(await transport.availability == .iCloudOff)
    #expect(try await transport.upload([]).isEmpty)
    #expect(try await transport.downloadNewEnvelopes().isEmpty)
    #expect(try await transport.downloadBlob(captureId: UUID()) == nil)
    #expect(try await transport.downloadHouseholdKey(householdId: UUID()) == nil)
    if case .unavailable = try await transport.queueBlobUpload(BlobUpload(captureId: UUID(), householdId: UUID(), fileURL: URL(fileURLWithPath: "/dev/null"))) {
        // expected
    } else {
        Issue.record("expected .unavailable")
    }
}

@Test func syncerReportsICloudOffForAnUnavailableTransport() async throws {
    let store = try HouseholdStore()
    let syncer = HouseholdSyncer(
        store: store, transport: NullSyncTransport(),
        keyStore: InMemoryHouseholdKeyStore(), blobStore: try makeTestBlobStore(), documentBlobStore: try makeTestDocumentBlobStore(),
    )
    #expect(await syncer.status == .iCloudOff)
    try await syncer.syncOnce()  // must be a safe no-op, not an error
}
