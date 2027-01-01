import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private func box(roomId: UUID, number: Int = 1, custody: [BoxCustodyPoint: BoxCustodyRecord] = [:]) -> BoxProjection {
    BoxProjection(
        id: UUID(), householdId: UUID(), homeId: UUID(), roomId: roomId, number: number,
        contentsSummary: nil, fragile: false, captureIds: [], itemIds: [], custodyByPoint: custody,
    )
}

private func record(_ who: BoxCustodyRecordedWho = .me) -> BoxCustodyRecord {
    BoxCustodyRecord(occurredAt: Date(), who: who)
}

@Test func unaccountedCountIsZeroForAnEmptyList() {
    #expect(BoxManifest.unaccountedCount([], at: .loaded) == 0)
}

@Test func unaccountedCountCountsBoxesThatHaveNotReachedThePoint() {
    let roomId = UUID()
    let boxes = [
        box(roomId: roomId, custody: [.packed: record(), .loaded: record()]),
        box(roomId: roomId, custody: [.packed: record()]),
        box(roomId: roomId, custody: [.packed: record()]),
    ]
    #expect(BoxManifest.unaccountedCount(boxes, at: .loaded) == 2)
    #expect(BoxManifest.accountedCount(boxes, at: .loaded) == 1)
    #expect(BoxManifest.unaccountedCount(boxes, at: .packed) == 0)
}

@Test func unaccountedCountScopedToOneRoom() {
    let kitchen = UUID()
    let bedroom = UUID()
    let boxes = [
        box(roomId: kitchen, custody: [:]),
        box(roomId: kitchen, custody: [:]),
        box(roomId: bedroom, custody: [.unloaded: record()]),
    ]
    #expect(BoxManifest.unaccountedCount(boxes, roomId: kitchen, at: .unloaded) == 2)
    #expect(BoxManifest.unaccountedCount(boxes, roomId: bedroom, at: .unloaded) == 0)
}

@Test func unaccountedCountsByRoomOnlyListsRoomsWithAtLeastOneUnaccountedBox() {
    let kitchen = UUID()
    let bedroom = UUID()
    let boxes = [
        box(roomId: kitchen, custody: [:]),
        box(roomId: kitchen, custody: [:]),
        box(roomId: bedroom, custody: [.unloaded: record()]),  // fully accounted; must not appear
    ]
    let counts = BoxManifest.unaccountedCountsByRoom(boxes, at: .unloaded)
    #expect(counts[kitchen] == 2)
    #expect(counts[bedroom] == nil)
}

@Test func byRoomGroupsAndOrdersByBoxNumber() {
    let roomId = UUID()
    let boxes = [box(roomId: roomId, number: 3), box(roomId: roomId, number: 1), box(roomId: roomId, number: 2)]
    let grouped = BoxManifest.byRoom(boxes)
    #expect(grouped[roomId]?.map(\.number) == [1, 2, 3])
}

@Test func nextNumberIsOneForNoExistingBoxes() {
    #expect(BoxManifest.nextNumber([]) == 1)
}

@Test func nextNumberIsOnePastTheHighestExistingNumber() {
    let roomId = UUID()
    let boxes = [box(roomId: roomId, number: 1), box(roomId: roomId, number: 5), box(roomId: roomId, number: 3)]
    #expect(BoxManifest.nextNumber(boxes) == 6)
}

// --- duplicateNumberGroups / boxToRenumber (fix round 1 finding 2) -----------------------------

@Test func duplicateNumberGroupsIsEmptyWhenNoNumberRepeats() {
    let roomId = UUID()
    let boxes = [box(roomId: roomId, number: 1), box(roomId: roomId, number: 2), box(roomId: roomId, number: 3)]
    #expect(BoxManifest.duplicateNumberGroups(boxes).isEmpty)
}

@Test func duplicateNumberGroupsIsEmptyForAnEmptyList() {
    #expect(BoxManifest.duplicateNumberGroups([]).isEmpty)
}

/// Two phones packing offline each mint "Box 14" independently (docs/architecture/domain-model.md
/// "Box numbering: offline collisions") - once both sync, this is what surfaces the collision.
@Test func duplicateNumberGroupsFindsBoxesSharingANumber() {
    let roomId = UUID()
    let first = box(roomId: roomId, number: 14)
    let second = box(roomId: roomId, number: 14)
    let unique = box(roomId: roomId, number: 1)
    let groups = BoxManifest.duplicateNumberGroups([first, second, unique])
    #expect(groups.count == 1)
    #expect(groups[0].count == 2)
    #expect(Set(groups[0].map(\.id)) == Set([first.id, second.id]))
}

/// More than one number can collide at once - each becomes its own group, and a box whose number
/// nobody else shares never appears in any group.
@Test func duplicateNumberGroupsFindsEveryIndependentCollision() {
    let roomId = UUID()
    let boxes = [
        box(roomId: roomId, number: 14), box(roomId: roomId, number: 14),
        box(roomId: roomId, number: 7), box(roomId: roomId, number: 7), box(roomId: roomId, number: 7),
        box(roomId: roomId, number: 1),
    ]
    let groups = BoxManifest.duplicateNumberGroups(boxes)
    #expect(groups.count == 2)
    let numbers = Set(groups.map { $0[0].number })
    #expect(numbers == Set([14, 7]))
    #expect(groups.contains { $0.count == 3 })  // the "7" collision
    #expect(groups.contains { $0.count == 2 })  // the "14" collision
}

/// Deterministic: always the group's highest id, so two calls with the same group (the manifest
/// view recomputing after every projection refresh) always pick the same box to renumber.
@Test func boxToRenumberIsDeterministicAcrossRepeatedCalls() {
    let roomId = UUID()
    let group = [box(roomId: roomId, number: 14), box(roomId: roomId, number: 14)]
    let first = BoxManifest.boxToRenumber(inGroup: group)
    let second = BoxManifest.boxToRenumber(inGroup: group)
    #expect(first != nil)
    #expect(first?.id == second?.id)
    #expect(first?.id == group.max { $0.id.uuidString < $1.id.uuidString }?.id)
}

@Test func boxToRenumberIsNilForAGroupWithFewerThanTwoBoxes() {
    #expect(BoxManifest.boxToRenumber(inGroup: []) == nil)
}
