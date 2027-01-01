import Foundation
import HomerDomain
import Testing

@testable import HomerData

/// `recordedAt` must come from the transport's server clock, not the device's own
/// `occurredAt`/hlc - they can differ a lot (an offline move-day capture is recorded hours
/// later) and `recordedAt` is meant to be an independent witness
/// (docs/architecture/domain-model.md).
@Test func recordedAtComesFromTheTransportsServerTimeNotTheDevice() async throws {
    let serverNow = Date(timeIntervalSince1970: 999_999)
    let cloud = InMemoryCloud(clock: { serverNow })
    let store = try HouseholdStore()
    let transport = InMemorySyncTransport(cloud: cloud)
    let syncer = HouseholdSyncer(store: store, transport: transport, keyStore: InMemoryHouseholdKeyStore(), blobStore: try makeTestBlobStore(), documentBlobStore: try makeTestDocumentBlobStore())

    let deviceOccurredAt = Date(timeIntervalSince1970: 1000)  // deliberately far from serverNow
    let envelopes = try Commands.createHousehold(
        context: CommandContext(deviceId: UUID(), hlc: HLC(millis: 1000, counter: 0), occurredAt: deviceOccurredAt),
    )
    try store.append(envelopes)
    #expect(try store.pendingEnvelopes().count == 1)

    try await syncer.syncOnce()

    let stored = try store.envelopes(streamId: envelopes[0].streamId)
    #expect(stored.count == 1)
    #expect(stored[0].occurredAt == deviceOccurredAt)  // unchanged
    #expect(stored[0].recordedAt == serverNow)  // taken from the transport's clock
    #expect(try store.pendingEnvelopes().isEmpty)
}

/// A record fetched from another device also gets `recordedAt` from the transport, exactly the
/// same way an upload confirmation does - "fetched records are decoded leniently and appended,
/// with recordedAt set from creationDate" (docs/briefs/phase-1a-household-log-and-sync.md).
@Test func recordedAtComesFromTheTransportForADownloadedRecordToo() async throws {
    let serverNow = Date(timeIntervalSince1970: 555_555)
    let cloud = InMemoryCloud(clock: { serverNow })
    let writerStore = try HouseholdStore()
    let writerSyncer = HouseholdSyncer(
        store: writerStore, transport: InMemorySyncTransport(cloud: cloud),
        keyStore: InMemoryHouseholdKeyStore(), blobStore: try makeTestBlobStore(), documentBlobStore: try makeTestDocumentBlobStore(),
    )

    let envelopes = try Commands.createHousehold(context: CommandContext(deviceId: UUID(), hlc: HLC(millis: 1, counter: 0)))
    try writerStore.append(envelopes)
    try await writerSyncer.syncOnce()

    let readerStore = try HouseholdStore()
    let readerSyncer = HouseholdSyncer(
        store: readerStore, transport: InMemorySyncTransport(cloud: cloud),
        keyStore: InMemoryHouseholdKeyStore(), blobStore: try makeTestBlobStore(), documentBlobStore: try makeTestDocumentBlobStore(),
    )
    try await readerSyncer.syncOnce()

    let fetched = try readerStore.envelopes(streamId: envelopes[0].streamId)
    #expect(fetched.count == 1)
    #expect(fetched[0].recordedAt == serverNow)
}
