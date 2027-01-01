import Foundation
import Testing

@testable import HomerData

@Test func addedKeyframesAreRetrievableByIdUntilEvicted() async {
    let buffer = WalkthroughKeyframeBuffer(capacity: 2)
    let first = await buffer.add(jpegData: Data("1".utf8))
    let second = await buffer.add(jpegData: Data("2".utf8))

    #expect(await buffer.data(for: first.id) == Data("1".utf8))
    #expect(await buffer.data(for: second.id) == Data("2".utf8))
    #expect(await buffer.count == 2)
}

@Test func addingPastCapacityEvictsTheOldestFirst() async {
    let buffer = WalkthroughKeyframeBuffer(capacity: 2)
    let first = await buffer.add(jpegData: Data("1".utf8))
    _ = await buffer.add(jpegData: Data("2".utf8))
    let third = await buffer.add(jpegData: Data("3".utf8))

    #expect(await buffer.count == 2)
    #expect(await buffer.contains(first.id) == false)
    #expect(await buffer.data(for: third.id) == Data("3".utf8))
}

@Test func dataForAnUnknownIdIsNil() async {
    let buffer = WalkthroughKeyframeBuffer()
    #expect(await buffer.data(for: UUID()) == nil)
}

@Test func capacityIsAtLeastOneEvenIfRequestedLower() async {
    let buffer = WalkthroughKeyframeBuffer(capacity: 0)
    _ = await buffer.add(jpegData: Data("1".utf8))
    _ = await buffer.add(jpegData: Data("2".utf8))
    #expect(await buffer.count == 1)
}

// --- fix round 1 finding 2: never evict a keyframe still referenced by a live item -----------------

@Test func addNeverEvictsAReferencedFrameEvenAsLaterFramesCycleThrough() async {
    let buffer = WalkthroughKeyframeBuffer(capacity: 2, hardCapacity: 10)
    // Mirrors the real caller (`WalkthroughSessionController.ingest`): `referencedIds` is
    // `session.referencedKeyframeIds` *as of each call*, which keeps naming `referenced` every
    // time (its own item is still live) while every other frame here is never referenced at all.
    let referenced = await buffer.add(jpegData: Data("1".utf8))
    _ = await buffer.add(jpegData: Data("2".utf8), referencedIds: [referenced.id])
    _ = await buffer.add(jpegData: Data("3".utf8), referencedIds: [referenced.id])
    _ = await buffer.add(jpegData: Data("4".utf8), referencedIds: [referenced.id])

    // Ordinary eviction (soft `capacity`) cycles the unreferenced frames through, but never
    // touches the one a live item still points to.
    #expect(await buffer.contains(referenced.id) == true)
}

@Test func addGrowsPastSoftCapacityWhenEveryCurrentFrameIsReferenced() async {
    let buffer = WalkthroughKeyframeBuffer(capacity: 2, hardCapacity: 10)
    let first = await buffer.add(jpegData: Data("1".utf8))
    let second = await buffer.add(jpegData: Data("2".utf8), referencedIds: [first.id])
    // Both existing frames are referenced by the time this one arrives - nothing eligible to
    // evict, so the buffer grows past its soft `capacity` rather than drop either.
    let third = await buffer.add(jpegData: Data("3".utf8), referencedIds: [first.id, second.id])

    #expect(await buffer.count == 3)
    #expect(await buffer.contains(first.id) == true)
    #expect(await buffer.contains(second.id) == true)
    #expect(await buffer.contains(third.id) == true)
}

@Test func addStillEvictsTheOldestUnreferencedFrameWhenOthersAreReferenced() async {
    let buffer = WalkthroughKeyframeBuffer(capacity: 2, hardCapacity: 10)
    let referenced = await buffer.add(jpegData: Data("referenced".utf8))
    let unreferenced = await buffer.add(jpegData: Data("unreferenced".utf8), referencedIds: [referenced.id])
    let third = await buffer.add(jpegData: Data("3".utf8), referencedIds: [referenced.id])

    // Over capacity by one, with one unreferenced frame to evict - that one goes, the referenced
    // one and the newest one both stay.
    #expect(await buffer.contains(unreferenced.id) == false)
    #expect(await buffer.contains(referenced.id) == true)
    #expect(await buffer.contains(third.id) == true)
}

@Test func addEvictsEvenAReferencedFrameOnceTheHardCapIsExceeded() async {
    let buffer = WalkthroughKeyframeBuffer(capacity: 1, hardCapacity: 2)
    let first = await buffer.add(jpegData: Data("1".utf8))
    let second = await buffer.add(jpegData: Data("2".utf8), referencedIds: [first.id])
    // Both of these are "referenced" as far as this call is concerned - a third add past the
    // documented hard cap still has to evict the oldest one regardless, to keep memory bounded.
    let third = await buffer.add(jpegData: Data("3".utf8), referencedIds: [first.id, second.id])

    #expect(await buffer.count == 2)
    #expect(await buffer.contains(first.id) == false)
    #expect(await buffer.contains(second.id) == true)
    #expect(await buffer.contains(third.id) == true)
}

@Test func hardCapacityDefaultsToTwiceCapacityAndBoundsEvenAllReferencedGrowth() async {
    let buffer = WalkthroughKeyframeBuffer(capacity: 2)
    var referencedIds: Set<UUID> = []
    for index in 0..<10 {
        let keyframe = await buffer.add(jpegData: Data("\(index)".utf8), referencedIds: referencedIds)
        // Every frame stays referenced from here on - the worst case the hard cap exists for:
        // nothing is ever eligible for ordinary eviction, so the buffer would otherwise grow
        // without bound.
        referencedIds.insert(keyframe.id)
    }
    // Capacity 2 -> hard cap 4 by default: bounded even when every frame is referenced.
    #expect(await buffer.count == 4)
}
