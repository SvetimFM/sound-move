import CryptoKit
import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

/// Fix round 1 item D11: a second device joining an existing household must discover it (and
/// its key, once a syncer for that id runs a pass) rather than create a sibling. Tested with the
/// fake transport, as the brief asks - `CloudKitHouseholdDiscovery` itself is exercised only by
/// compiling, the same way the rest of `CloudKitSyncTransport` is.
@Test func discoveryFindsNoHouseholdsInAFreshCloud() async throws {
    let discovery = InMemoryHouseholdDiscovery(cloud: InMemoryCloud())
    #expect(try await discovery.discoverExistingHouseholds().isEmpty)
}

/// A first device creates a household and syncs it; a second device, checking before it has any
/// local data of its own, must find exactly that one household - the "adopt rather than create a
/// sibling" case.
@Test func discoveryFindsTheOneHouseholdAFirstDeviceAlreadyCreated() async throws {
    let cloud = InMemoryCloud()
    let storeA = try HouseholdStore()
    let syncerA = HouseholdSyncer(
        store: storeA, transport: InMemorySyncTransport(cloud: cloud),
        keyStore: InMemoryHouseholdKeyStore(), blobStore: try makeTestBlobStore(), documentBlobStore: try makeTestDocumentBlobStore(),
    )
    let created = try Commands.createHousehold(context: CommandContext(deviceId: UUID(), hlc: HLC(millis: 1, counter: 0)))
    try storeA.append(created)
    try await syncerA.syncOnce()

    let discovery = InMemoryHouseholdDiscovery(cloud: cloud)
    let found = try await discovery.discoverExistingHouseholds()
    #expect(found == [created[0].householdId])
}

/// Two different households both having synced into the same account must both be reported -
/// the "surface it as a state" case the lead's decision defers resolution UI for; this proves
/// discovery itself tells the two apart correctly, which is the part a UI would depend on later.
@Test func discoveryReportsEveryHouseholdWhenMoreThanOneExists() async throws {
    let cloud = InMemoryCloud()
    let storeA = try HouseholdStore()
    let syncerA = HouseholdSyncer(
        store: storeA, transport: InMemorySyncTransport(cloud: cloud),
        keyStore: InMemoryHouseholdKeyStore(), blobStore: try makeTestBlobStore(), documentBlobStore: try makeTestDocumentBlobStore(),
    )
    let storeB = try HouseholdStore()
    let syncerB = HouseholdSyncer(
        store: storeB, transport: InMemorySyncTransport(cloud: cloud),
        keyStore: InMemoryHouseholdKeyStore(), blobStore: try makeTestBlobStore(), documentBlobStore: try makeTestDocumentBlobStore(),
    )

    let createdA = try Commands.createHousehold(context: CommandContext(deviceId: UUID(), hlc: HLC(millis: 1, counter: 0)))
    try storeA.append(createdA)
    try await syncerA.syncOnce()

    let createdB = try Commands.createHousehold(context: CommandContext(deviceId: UUID(), hlc: HLC(millis: 2, counter: 0)))
    try storeB.append(createdB)
    try await syncerB.syncOnce()

    let discovery = InMemoryHouseholdDiscovery(cloud: cloud)
    let found = Set(try await discovery.discoverExistingHouseholds())
    #expect(found == Set([createdA[0].householdId, createdB[0].householdId]))
}

/// Discovering a household id is only half of "adopt it" - the second device also has to fetch
/// its key, the same way any device without one yet does. This is already proven end to end by
/// `secondDeviceReceivesTheBlobBeforeTheKeyThenDecryptsOnceItArrives` and
/// `twoDevicesConvergeOnARoomAndItsCaptureAfterSyncing` in CaptureLifecycleTests.swift: a fresh
/// store/syncer pair, given only the discovered householdId, ends up with the household's full
/// history and key after a sync pass.
@Test func discoveredHouseholdCanBeFullyAdoptedByAFreshDevice() async throws {
    let cloud = InMemoryCloud()
    let keyStoreA = InMemoryHouseholdKeyStore()
    let storeA = try HouseholdStore()
    let syncerA = HouseholdSyncer(
        store: storeA, transport: InMemorySyncTransport(cloud: cloud), keyStore: keyStoreA, blobStore: try makeTestBlobStore(), documentBlobStore: try makeTestDocumentBlobStore(),
    )
    let created = try Commands.createHousehold(context: CommandContext(deviceId: UUID(), hlc: HLC(millis: 1, counter: 0)))
    try storeA.append(created)
    let householdId = created[0].householdId
    try keyStoreA.store(SymmetricKey(size: .bits256), householdId: householdId)
    try await syncerA.syncOnce()

    let discovery = InMemoryHouseholdDiscovery(cloud: cloud)
    let found = try await discovery.discoverExistingHouseholds()
    #expect(found == [householdId])

    // The second device adopts the discovered id directly - exactly what `AppEnvironment` does
    // once discovery returns exactly one id - rather than creating its own household.
    let keyStoreB = InMemoryHouseholdKeyStore()
    let storeB = try HouseholdStore()
    let syncerB = HouseholdSyncer(
        store: storeB, transport: InMemorySyncTransport(cloud: cloud), keyStore: keyStoreB, blobStore: try makeTestBlobStore(), documentBlobStore: try makeTestDocumentBlobStore(),
    )
    try await syncerB.syncOnce()

    #expect(try storeB.household()?.id == householdId)
    #expect(try keyStoreB.loadKey(householdId: householdId) != nil)
}
