import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

struct StoredInventoryTests {
    private typealias Candidate = InventoryProposal.Candidate
    let owner = UUID(), home = UUID(), room = UUID(), photo = UUID(), measurement = UUID()
    let moment = Date(timeIntervalSince1970: 1_765_123_456)
    private func item(_ name: String, count: Int = 1, measured: Bool = false, duplicates: [UUID] = [], index: Int = 0)
        -> Candidate
    {
        var c = GuidedInventoryTests().candidate(
            name, count: count, measured: measured ? measurement : nil, duplicates: duplicates)
        c.pendingKeyframeId = nil
        c.pendingBoundingBox = nil
        if !measured { c.seenIn = [.init(imageIndex: index, boundingBox: nil)] }
        return c
    }
    private func start(_ entries: [Candidate], existing: [ItemProjection] = []) throws -> StoredInventory {
        try StoredInventory(
            .init(
                id: UUID(), householdId: owner, homeId: home, roomId: room,
                task: "inventory_from_capture", model: "fixture", runId: UUID(), roomNotes: nil,
                images: [
                    .init(index: 0, captureId: photo, takenAt: moment),
                    .init(index: 1, captureId: UUID(), takenAt: moment),
                ],
                candidates: entries, createdAt: moment, totalCapturesInRoom: 4), existing: existing)
    }
    private var context: CommandContext {
        .init(deviceId: UUID(), hlcGenerator: HLCGenerator(), occurredAt: moment.addingTimeInterval(500))
    }

    @Test func anExplicitChoiceIsRequiredForACountChange() throws {
        let a = item("Chair", count: 3, index: 1)
        let b = item("Chair", count: 2)
        let review = try start([a, b])
        #expect(review.together.isEmpty)
        #expect(throws: GuidedIssue.selection) { try review.choose(.confirm([a.id, b.id]), context: context) }
        let same = try review.choose(.combine(a.id, into: b.id, as: .same), context: context)
        #expect(same.events.isEmpty)
        #expect(same.proposal.candidates[0].status == .mergedAway)
        let one = same.proposal.candidates[1]
        #expect(one.quantity == 2 && !one.quantityIsEstimate && !one.sizingChanged)
        #expect(one.seenIn.map(\.imageIndex) == [0, 1])
        let groups = try review.choose(.combine(a.id, into: b.id, as: .addCounts), context: context)
        let five = groups.proposal.candidates[1]
        #expect(five.quantity == 5 && five.quantityIsEstimate && five.sizingChanged)
        #expect(five.reviewedVolume.highCuFt == 0 && five.reviewedWeight.highLb == 0)
        let updated = try StoredInventory(groups.proposal, existing: [])
        #expect(updated.together.isEmpty)
        let saved = try updated.choose(.confirm([b.id]), context: context)
        #expect(saved.events.count == 3)
        #expect(
            saved.events.dropFirst().allSatisfy { entry in
                guard case .observationRecorded(let observation) = entry.event else { return false }
                return observation.takenAt == moment && observation.itemIds == [saved.events[0].streamId]
            })
    }

    @Test func targetKeepsItsOwnMeasurementAndReferences() throws {
        let a = item("RoomPlan shelf", measured: true)
        let b = item("Oak shelving", duplicates: [a.id])
        let review = try start([a, b])
        #expect(review.together.isEmpty)
        #expect(throws: GuidedIssue.selection) {
            try review.choose(.combine(a.id, into: b.id, as: .same), context: context)
        }
        #expect(throws: GuidedIssue.count) {
            try review.choose(.combine(b.id, into: a.id, as: .addCounts), context: context)
        }
        let result = try review.choose(.combine(b.id, into: a.id, as: .same), context: context)
        let keep = result.proposal.candidates[0]
        #expect(keep.sourceCaptureId == measurement && keep.quantity == 1 && keep.volume == a.volume)
        #expect(keep.seenIn == b.seenIn)
        let carried = try StoredInventory.carrying(keep, to: a)
        #expect(carried.seenIn.isEmpty && carried.duplicateOfCandidateIds == a.duplicateOfCandidateIds)
        #expect(throws: GuidedIssue.changed) { try StoredInventory.carrying(keep, to: b) }
    }

    @Test func aDifferentRoomRecordCannotBeFoldedInOrRemoved() throws {
        let chair = item("Chair")
        let desk = item("Desk")
        let batch = try start([chair, desk])
        #expect(throws: GuidedIssue.selection) {
            try batch.choose(.combine(chair.id, into: desk.id, as: .same), context: context)
        }
        #expect(throws: GuidedIssue.selection) { try batch.choose(.skip(UUID()), context: context) }
        let saved = try batch.choose(.confirm([chair.id]), context: context)
        let actual = try #require(ItemProjector.reduce(nil, applying: saved.events[0]))
        let pending = try StoredInventory(saved.proposal, existing: [actual])
        #expect(throws: GuidedIssue.selection) { try pending.choose(.skip(chair.id), context: context) }
        let correction = try pending.choose(
            .edit(chair.id, label: "Writing chair", category: .furniture, quantity: 3, notes: "Wrap back"),
            context: context)
        #expect(correction.events.count == 3)
        for event in correction.events {
            guard case .itemCorrected(let change) = event.event else {
                Issue.record("Expected a correction")
                return
            }
            #expect(InventoryReviewPolicy.matches(change, current: actual))
        }
        let changed = try #require(ItemProjector.reduce(actual, applying: correction.events[0]))
        let old = try StoredInventory(saved.proposal, existing: [changed])
        #expect(old.changed == [chair.id])
        #expect(throws: GuidedIssue.changed) {
            try old.choose(
                .edit(chair.id, label: "Stale", category: .furniture, quantity: 1, notes: nil), context: context)
        }
        let guessed = try start([item(changed.label.uppercased()), desk], existing: [changed])
        #expect(guessed.together.map(\.id) == [desk.id])
    }

    @Test func oneObservationPerPictureAndOnlyForTheApprovedGroup() throws {
        let entries = (1...14).map { item("Print \($0)") }
        let review = try start(entries)
        let selected = review.together.map(\.id)
        #expect(selected.count == 12)
        #expect(throws: GuidedIssue.selection) { try review.choose(.confirm(entries.map(\.id)), context: context) }
        #expect(throws: GuidedIssue.selection) { try review.choose(.confirm(selected.reversed()), context: context) }
        let done = try review.choose(.confirm(selected), context: context)
        #expect(done.events.count == 13 && Set(done.events.map(\.id)).count == 13)
        guard let last = done.events.last, case .observationRecorded(let record) = last.event else {
            Issue.record("No group photo link")
            return
        }
        #expect(record.captureId == photo && record.itemIds == done.events.dropLast().map(\.streamId))
        #expect(done.proposal.candidates.suffix(2).allSatisfy { $0.status == .pending })
    }

    @Test func anOutOfRangeGroupOrPrivateCorrectionLeavesTheEarlierReviewUntouched() throws {
        let a = item("Plates", count: 500)
        let b = item("Plates", count: 1)
        let review = try start([a, b])
        #expect(throws: GuidedIssue.count) {
            try review.choose(.combine(a.id, into: b.id, as: .addCounts), context: context)
        }
        #expect(throws: GuidedIssue.details) {
            try review.choose(
                .edit(a.id, label: "Plates", category: .furniture, quantity: 6, notes: "Access code 1422"),
                context: context)
        }
        #expect(review.proposal.candidates == [a, b])
        let missing = item("Ornament", index: 3)
        let orphan = try start([missing])
        #expect(throws: GuidedIssue.frame) { try orphan.choose(.confirm([missing.id]), context: context) }
    }
}
