import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct BoxRemovalTests {
    private func carton(_ h: SeattleTestMove, _ number: Int = 4, linked: [UUID] = [], images: [UUID] = []) throws
        -> BoxProjection
    {
        let batch = try BoxCommands.addBox(
            householdId: h.householdID, homeId: h.board.move.originHomeId,
            roomId: h.roomID, number: number, contentsSummary: "Fictional linen \(number)", fragile: false,
            captureIds: images, itemIds: linked, context: h.command())
        try h.store.appendNative([batch.envelope])
        return try #require(try h.store.box(id: batch.boxId))
    }
    private func tag(_ h: SeattleTestMove, _ box: BoxProjection, _ value: String) throws {
        let index = try StickerIndex(h.board)
        let row = try #require(index.lines.first { $0.id.id == box.id })
        var change = StickerReview(row, index: index)
        change.text = value
        change.checked = true
        try h.act(.stickers(change))
    }
    private func scan(_ h: SeattleTestMove, _ box: BoxProjection) throws {
        _ = try h.store.recordBoxCustody(
            householdId: h.householdID, boxId: box.id,
            custodyPoint: .loaded, who: .crew, occurredAt: Date(timeIntervalSince1970: 1_789_000_000),
            context: h.command())
    }
    func review(_ h: SeattleTestMove, _ id: UUID) throws -> BoxRemoval {
        let box = try #require(try h.store.box(id: id))
        return try h.store.reviewBoxRemoval(box, in: h.moveID)
    }
    @Test func sharedNumbersAndLocalOnlyHomeRequireTheSpecificCarton() throws {
        let store = try HouseholdStore()
        let h = try SeattleTestMove(store)
        try store.markHouseholdLocalOnlyUnconfirmed(householdId: h.householdID)
        let first = try carton(h)
        let second = try carton(h)
        let before = try store.pendingEnvelopes()
        let one = try review(h, first.id)
        let two = try review(h, second.id)
        #expect(one.title != two.title)
        #expect(one.moves == 1 && one.room == "Kitchen")
        #expect(one.conflict?.count == 2 && two.conflict?.count == 2)
        #expect(one.local && two.local)
        #expect(try store.pendingEnvelopes() == before)
        #expect(try store.pendingEventDeletions().isEmpty)
        #expect(throws: BoxRemoval.Error.changed) { try store.reviewBoxRemoval(first, in: UUID()) }
        let other = try SeattleTestMove(HouseholdStore())
        #expect(throws: BoxRemoval.Error.changed) { try other.store.reviewBoxRemoval(first, in: other.moveID) }
        #expect(throws: BoxRemoval.Error.changed) { try other.store.removeBox(one, context: other.command()) }
        #expect(!one.canDelete(matched: false))
        #expect(throws: BoxRemoval.Error.confirm) { try store.removeBox(one, context: h.command()) }
        #expect(try store.pendingEnvelopes() == before)
        try store.removeBox(one, matched: true, context: h.command())
        #expect(try h.board.boxes == [second])
        #expect(try store.launchState() == .localOnly(h.householdID))
        #expect(try store.pendingEventDeletions().count == 1)
        let retained = try store.pendingEnvelopes()
        #expect(throws: BoxRemoval.Error.changed) { try store.removeBox(one, context: h.command()) }
        #expect(throws: BoxRemoval.Error.changed) { try store.removeBox(two, context: h.command()) }
        #expect(try store.pendingEnvelopes() == retained)
        #expect(try review(h, second.id).title == "Box 4")
    }

    @Test func reviewRejectsFreshHistoryEvenWhenTheVisibleBoxIsIdentical() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let box = try carton(h)
        func stale(_ update: () throws -> Void) throws {
            let old = try review(h, box.id)
            try update()
            let before = try h.store.pendingEnvelopes()
            let queued = try h.store.pendingEventDeletions().map(\.eventId).sorted()
            #expect(throws: BoxRemoval.Error.changed) { try h.store.removeBox(old, context: h.command()) }
            #expect(try h.store.pendingEnvelopes() == before)
            #expect(try h.store.pendingEventDeletions().map(\.eventId).sorted() == queued)
        }
        try stale {
            _ = try h.store.correctBox(
                householdId: h.householdID, boxId: box.id, field: .number, value: "6", previousValue: "4",
                context: h.command())
        }
        try stale {
            _ = try h.store.correctBox(
                householdId: h.householdID, boxId: box.id, field: .contentsSummary,
                value: "Linen and two cups", previousValue: box.contentsSummary, context: h.command())
        }
        try stale { try tag(h, box, "M-001") }
        try stale { try tag(h, box, "M-002") }
        try stale { try h.act(.condition(box.id, .box, .beforeLoading, detail: "One corner", capture: nil)) }
        try stale {
            let move = try h.board.move
            try h.store.append(
                Commands.createMove(
                    householdId: h.householdID, originHomeId: move.originHomeId,
                    destinationHomeId: move.destinationHomeId, dateWindow: nil, captureIntent: nil, context: h.command()
                ))
        }
        try stale { try h.act(.stage(.pickup)) }
        try stale { try scan(h, box) }
        let before = try review(h, box.id)
        try stale { try scan(h, box) }
        let after = try review(h, box.id)
        #expect(before.box == after.box)
        #expect(before.moves == 2 && after.moves == 2)
        #expect(before.custodyRecords == 1 && after.custodyRecords == 2)
        #expect(after.conditionRecords == 1 && after.stickerRecords == 2)
        #expect(throws: BoxRemoval.Error.changed) { try h.store.reviewBoxRemoval(box, in: h.moveID) }
        try h.store.removeBox(after, context: h.command())
        #expect(try h.board.boxes.isEmpty)
    }

    @Test func onlyReviewedHistoryAndMoverTagsArePurgedEvenWithLateSync() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Pasta bowl")
        let bowl = try #require(try h.board.items.first)
        let image = try h.capture(Data([3, 4]), point: .pickup)
        let one = try carton(h, linked: [bowl.id], images: [image])
        let two = try carton(h, 9)
        try tag(h, one, "BLU-016")
        try tag(h, one, "BLU-017")
        try tag(h, two, "RED-018")
        let before = try h.board
        let crew = CrewList(before)
        try h.act(.condition(one.id, .box, .beforeLoading, detail: "Scratch on right corner", capture: nil))
        try scan(h, one)
        let old = try h.store.pendingEnvelopes()
        let read = try review(h, one.id)
        #expect(read.custodyRecords == 1 && read.conditionRecords == 1 && read.stickerRecords == 2)
        #expect(read.sticker?.codes == ["BLU017"])
        #expect(read.box.itemIds == [bowl.id] && read.box.captureIds == [image])
        let expected = try h.board
        try h.store.removeBox(read, context: h.command())
        let after = try h.board
        #expect(!crew.matches(after))
        #expect(after.boxes == [two] && after.items == [bowl] && after.captures == expected.captures)
        #expect(after.observations == expected.observations && after.observations.count == 1)
        #expect(after.stickers.count == 1 && after.stickers.first?.value.subjectId == two.id)
        let deletion = try #require(try h.store.pendingEnvelopes().first { $0.streamId == one.id })
        guard case .subjectDeleted(let gone) = deletion.event else {
            Issue.record("Original carton remained")
            return
        }
        #expect(gone.subjectId == one.id && gone.subjectType == .box)
        let removed = old.filter { event in
            if case .moveTagsRecorded(let v) = event.event { return v.subject == .box && v.subjectId == one.id }
            return event.streamId == one.id
        }
        #expect(removed.count == 4)
        for order in [old + [deletion], [deletion] + old, [deletion] + Array(old.reversed())] {
            let copy = try HouseholdStore()
            try copy.append(order)
            try copy.append(old)
            let b = try #require(try copy.moveBoard(id: h.moveID))
            #expect(b.boxes == [two] && b.items == [bowl])
            #expect(b.captures == expected.captures && b.observations == expected.observations)
            #expect(b.stickers == after.stickers)
            #expect(BoxFinder(b).scanned(BoxQRCode.encode(boxId: one.id)) == .unknownBox(boxId: one.id))
            let queued = try Set(copy.pendingEventDeletions().map(\.eventId))
            #expect(queued.isSuperset(of: removed.map(\.id)))
            let events = try copy.pendingEnvelopes()
            #expect(Set(removed.map(\.id)).isDisjoint(with: events.map(\.id)))
            let payload = try HomerJSON.encoder.encode(events)
            let text = String(decoding: payload, as: UTF8.self)
            #expect(!text.contains("Fictional linen 4") && !text.contains("BLU01"))
            #expect(text.contains("Fictional linen 9") && text.contains("Scratch on right corner"))
        }
    }

    @Test func aLateDeletionFailureRetainsTheCartonAndItsStickerHistory() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = folder.appendingPathComponent("box.sqlite").path
        let h = try SeattleTestMove(HouseholdStore(path: path))
        let box = try carton(h)
        try tag(h, box, "C-0003")
        try scan(h, box)
        let approval = try review(h, box.id)
        let before = try h.store.pendingEnvelopes()
        let writer = try DatabaseQueue(path: path)
        try writer.write { db in
            try db.execute(
                sql: """
                    CREATE TRIGGER keep_scan BEFORE DELETE ON events WHEN OLD.type = 'box.custody_recorded'
                    BEGIN SELECT RAISE(ABORT,'test full'); END;
                    """)
        }
        #expect(throws: DatabaseError.self) { try h.store.removeBox(approval, context: h.command()) }
        let reopened = try HouseholdStore(path: path)
        #expect(try reopened.pendingEnvelopes() == before)
        #expect(try reopened.pendingEventDeletions().isEmpty)
        #expect(try reopened.reviewBoxRemoval(approval.box, in: h.moveID) == approval)
        try writer.write { db in try db.execute(sql: "DROP TRIGGER keep_scan") }
        try reopened.removeBox(approval, context: h.command())
        #expect(try h.store.box(id: box.id) == nil)
        #expect(try h.board.stickers.isEmpty)
    }

    @Test func anAcknowledgmentAloneLeavesTheReviewCurrent() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let box = try carton(h)
        let decision = try review(h, box.id)
        let stored = try h.store.envelopes(streamId: box.id)
        try h.store.append(stored.map { $0.withRecordedAt(Date()) })
        #expect(try review(h, box.id) == decision)
        try h.store.removeBox(decision, context: h.command())
        #expect(try h.board.boxes.isEmpty)
    }
}
