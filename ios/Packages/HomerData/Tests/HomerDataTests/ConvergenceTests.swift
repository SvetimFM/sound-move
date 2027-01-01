import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

/// Two simulated devices, each with its own `HouseholdStore` and its own `InMemorySyncTransport`
/// onto one shared `InMemoryCloud`, make concurrent (offline) edits and then sync. Both must end
/// up with identical projections - the point of (hlc, deviceId, id) ordering plus "replay in
/// that order" reducers requiring no central server
/// (docs/briefs/phase-1a-household-log-and-sync.md deliverable 2's exit criterion).
@Test func twoDevicesConvergeAfterConcurrentEditsAndSync() async throws {
    let cloud = InMemoryCloud()
    let storeA = try HouseholdStore()
    let storeB = try HouseholdStore()
    let transportA = InMemorySyncTransport(cloud: cloud)
    let transportB = InMemorySyncTransport(cloud: cloud)
    let syncerA = HouseholdSyncer(store: storeA, transport: transportA, keyStore: InMemoryHouseholdKeyStore(), blobStore: try makeTestBlobStore(), documentBlobStore: try makeTestDocumentBlobStore())
    let syncerB = HouseholdSyncer(store: storeB, transport: transportB, keyStore: InMemoryHouseholdKeyStore(), blobStore: try makeTestBlobStore(), documentBlobStore: try makeTestDocumentBlobStore())

    let deviceA = UUID()
    let deviceB = UUID()
    let household = try Commands.createHousehold(
        context: CommandContext(deviceId: deviceA, hlc: HLC(millis: 1, counter: 0)))
    try storeA.append(household)
    let householdId = household[0].householdId
    let origin = UUID()
    let destination = UUID()

    // Device A creates the move and syncs it, and device B syncs to learn about it - you can't
    // conflict over editing a move your device has never heard of. `createMove` derives the new
    // moveId itself (deterministically, from the command id) rather than taking one as input.
    let created = try Commands.createMove(
        householdId: householdId, originHomeId: origin, destinationHomeId: destination,
        dateWindow: nil, captureIntent: .scanHome,
        context: CommandContext(deviceId: deviceA, hlc: HLC(millis: 1000, counter: 0)),
    )
    try storeA.append(created)
    guard case .moveCreated(let createdPayload) = created[0].event else {
        Issue.record("expected moveCreated")
        return
    }
    let moveId = createdPayload.moveId
    try await syncerA.syncOnce()
    try await syncerB.syncOnce()
    #expect(try storeB.move(id: moveId) != nil)

    // Now both devices go offline from each other and change the date window - a genuine
    // conflict. Device B's edit has the later hlc, so it should win once everyone has synced.
    let changeFromA = try Commands.changeDateWindow(
        householdId: householdId, moveId: moveId,
        dateWindow: DateWindow(
            earliestOn: CalendarDate(year: 2026, month: 11, day: 10),
            latestOn: CalendarDate(year: 2026, month: 11, day: 10),
            flexibility: .exact,
        ),
        reason: "A's guess",
        context: CommandContext(deviceId: deviceA, hlc: HLC(millis: 2000, counter: 0)),
    )
    try storeA.append(changeFromA)

    let changeFromB = try Commands.changeDateWindow(
        householdId: householdId, moveId: moveId,
        dateWindow: DateWindow(
            earliestOn: CalendarDate(year: 2026, month: 11, day: 20),
            latestOn: CalendarDate(year: 2026, month: 11, day: 20),
            flexibility: .exact,
        ),
        reason: "B's confirmation",
        context: CommandContext(deviceId: deviceB, hlc: HLC(millis: 3000, counter: 0)),
    )
    try storeB.append(changeFromB)

    // Before syncing, the two devices disagree.
    #expect(try storeA.move(id: moveId)?.dateWindow?.earliestOn.day == 10)
    #expect(try storeB.move(id: moveId)?.dateWindow?.earliestOn.day == 20)

    // Sync A, then B, then A again (so A picks up what B uploaded) - an arbitrary number of
    // passes; real usage polls or responds to push notifications, but the end state must not
    // depend on exactly how many times each side happened to sync, only on reaching quiescence.
    try await syncerA.syncOnce()
    try await syncerB.syncOnce()
    try await syncerA.syncOnce()
    try await syncerB.syncOnce()

    let finalA = try storeA.move(id: moveId)
    let finalB = try storeB.move(id: moveId)

    #expect(finalA == finalB)
    #expect(finalA?.dateWindow?.earliestOn.day == 20)  // deviceB's hlc (3000) is the greatest

    // Both devices hold exactly the same set of events for the move, too - not just the same
    // projection by coincidence.
    let eventsA = try storeA.envelopes(streamId: moveId).map(\.id)
    let eventsB = try storeB.envelopes(streamId: moveId).map(\.id)
    #expect(Set(eventsA) == Set(eventsB))
    #expect(eventsA.count == 3)
}

@Test func threeDevicesConvergeOnAHouseholdAndItsHomes() async throws {
    let cloud = InMemoryCloud()
    var stores: [HouseholdStore] = []
    for _ in 0..<3 { stores.append(try HouseholdStore()) }
    let syncers = try stores.map {
        HouseholdSyncer(store: $0, transport: InMemorySyncTransport(cloud: cloud), keyStore: InMemoryHouseholdKeyStore(), blobStore: try makeTestBlobStore(), documentBlobStore: try makeTestDocumentBlobStore())
    }

    let devices = (0..<3).map { _ in UUID() }
    let household = try Commands.createHousehold(
        context: CommandContext(deviceId: devices[0], hlc: HLC(millis: 1, counter: 0)))
    let householdId = household[0].householdId
    for store in stores { try store.append(household) }
    let addresses = (0..<3).map { i in
        Address(
            line1: "\(i) Main St", line2: nil, city: "Springfield", region: "OR",
            postalCode: "97403", country: "US", latitude: nil, longitude: nil,
        )
    }

    // Each device adds a different home while offline from the other two.
    for i in 0..<3 {
        let envelopes = try Commands.addHome(
            householdId: householdId, address: addresses[i], kind: .house,
            context: CommandContext(deviceId: devices[i], hlc: HLC(millis: Int64(1000 * (i + 1)), counter: 0)),
        )
        try stores[i].append(envelopes)
    }

    // A few rounds of everyone syncing is enough for three devices to fully exchange everything.
    for _ in 0..<3 {
        for syncer in syncers { try await syncer.syncOnce() }
    }

    let homeSets = try stores.map { Set(try $0.homes().map(\.address)) }
    #expect(homeSets[0] == homeSets[1])
    #expect(homeSets[1] == homeSets[2])
    #expect(homeSets[0].count == 3)
}
