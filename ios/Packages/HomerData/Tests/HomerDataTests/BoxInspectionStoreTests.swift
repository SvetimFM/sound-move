import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct BoxInspectionStoreTests {
    private func carton(_ h: SeattleTestMove, _ number: Int, _ ids: [UUID]) throws -> UUID {
        let (box, add) = try BoxCommands.addBox(
            householdId: h.householdID,
            homeId: h.board.move.originHomeId, roomId: h.roomID, number: number,
            contentsSummary: "Small things", fragile: true, captureIds: [], itemIds: ids, context: h.command())
        try h.store.append([add])
        return box
    }

    @Test func aReceiptForTheCartonAndEarlierActionsIsNotAnAmendment() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("6 x Mugs\nScoop")
        let ids = try h.board.items.map(\.id)
        let box = try carton(h, 19, ids)
        let terms = try OfferReading(pasted: "Company: Fictional Carrier\nTotal: $409.12\nPickup: 4/24/2027").terms
        let offer = try h.act(.offer(terms, kind: .agreed, baseline: nil, document: nil))
        try h.act(.plan(.professional, .household, .cost, offer: offer))
        try h.act(.stage(.pickup))
        try h.act(.condition(ids[0], .item, .beforeLoading, detail: "Counted by hand", capture: nil))
        let load = try BoxInspection(h.board, boxID: box)
        try h.store.saveInspection(load, checked: Set(ids), context: h.command())
        try h.act(.stage(.delivery))
        try h.act(.condition(box, .box, .received, detail: "Seal intact", capture: nil))
        let prior = try h.board
        let check = try BoxInspection(prior, boxID: box)
        let now = Date(timeIntervalSince1970: 1_900_000_200)
        try h.store.append(h.store.pendingEnvelopes().reversed().map { $0.withRecordedAt(now) })
        let received = try h.board
        #expect(received.observations.count == 4 && received.observations.allSatisfy { $0.recordedAt == now })
        #expect(received.selected?.recordedAt == now)
        try h.store.saveInspection(check, checked: Set(ids), context: h.command())
        let after = try h.board
        #expect(after.observations.count == 6)
        #expect(after.observations.dropLast(2).map(\.recordedAt) == received.observations.map(\.recordedAt))
        #expect(after.boxes == received.boxes)
        #expect(after.settledRooms.first?.pieces == 7)
    }

    @Test func reviewingAnotherStageAndReturningSupersedesTheEarlierSelection() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Bread board")
        let item = try #require(try h.board.items.first?.id)
        let box = try carton(h, 53, [item])
        try h.act(.stage(.delivery))
        let pending = try BoxInspection(h.board, boxID: box)
        try h.act(.stage(.closed))
        try h.act(.stage(.delivery))
        #expect(throws: InspectionError.stale) {
            try h.store.saveInspection(pending, checked: [item], context: h.command())
        }
        #expect(try h.board.observations.isEmpty)
    }

    @Test func reselectingTheSameOfferNeedsANewInspection() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Can opener")
        let item = try #require(try h.board.items.first?.id)
        let box = try carton(h, 53, [item])
        let terms = try OfferReading(pasted: "Company: Fictional Carrier\nTotal: $309.12\nPickup: 4/24/2027").terms
        let offer = try h.act(.offer(terms, kind: .agreed, baseline: nil, document: nil))
        try h.act(.plan(.professional, .household, .cost, offer: offer))
        try h.act(.stage(.pickup))
        let pending = try BoxInspection(h.board, boxID: box)
        try h.act(.plan(.professional, .household, .cost, offer: nil))
        try h.act(.plan(.professional, .household, .cost, offer: offer))
        #expect(throws: InspectionError.stale) {
            try h.store.saveInspection(pending, checked: [item], context: h.command())
        }
        #expect(try h.board.observations.isEmpty)
    }

    @Test func movingStickerReassignmentStopsEarlierChecks() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Lamp")
        let item = try #require(try h.board.items.first?.id)
        let box = try carton(h, 9, [item])
        try h.act(.stage(.delivery))
        let check = try BoxInspection(h.board, boxID: box)
        let index = try StickerIndex(h.board)
        let row = try #require(index.lines.first { $0.id.id == item })
        var review = StickerReview(row, index: index)
        review.text = "C-0008"
        review.checked = true
        try h.act(.stickers(review))
        #expect(throws: InspectionError.stale) {
            try h.store.saveInspection(check, checked: [item], context: h.command())
        }
        #expect(try h.board.observations.isEmpty)
    }

    @Test func aRepeatedKeyCannotDivideASelectionBetweenTwoCartons() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Blue dish\nWhite bowl\nGold plate")
        let ids = try h.board.items.map(\.id)
        let a = try carton(h, 17, [ids[0]])
        let b = try carton(h, 18, [ids[1], ids[2]])
        try h.act(.stage(.delivery))
        let key = h.command()
        let previous = try BoxInspection(h.board, boxID: a)
        try h.store.saveInspection(previous, checked: [ids[0]], context: key)
        let move = try h.board
        let pending = try BoxInspection(move, boxID: b)
        let both = Set(ids.dropFirst())
        #expect(throws: InspectionError.stale) { try h.store.saveInspection(pending, checked: both, context: key) }
        let after = try h.board
        #expect(after.observations.map(\.id) == move.observations.map(\.id))
        #expect(after.observations.map(\.value.subjectId) == [ids[0]])
    }

    @Test func anIgnoredFinalInsertRollsBackTheWholeBatch() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("sample.sqlite").path
        let h = try SeattleTestMove(HouseholdStore(path: path))
        try h.add("Cups\nTray\nSpoon")
        let ids = try h.board.items.map(\.id)
        let box = try carton(h, 15, ids)
        try h.act(.stage(.delivery))
        let queue = try DatabaseQueue(path: path)
        let before = try h.board
        let count = try h.store.eventCount()
        let check = try BoxInspection(before, boxID: box)
        let context = h.command()
        let expected = try check.checked(Set(ids), in: before, context: context)
        let last = try #require(expected.last?.id.uuidString)
        try queue.write { db in
            try db.execute(
                sql: """
                    CREATE TRIGGER ignoreLast BEFORE INSERT ON events WHEN NEW.id = '\(last)'
                    BEGIN SELECT RAISE(IGNORE); END
                    """)
        }
        #expect(throws: InspectionError.stale) {
            try h.store.saveInspection(check, checked: Set(ids), context: context)
        }
        #expect(try h.store.eventCount() == count)
        #expect(try h.board.observations.isEmpty)
        try queue.write { db in try db.execute(sql: "DROP TRIGGER ignoreLast") }
        try h.store.saveInspection(check, checked: Set(ids), context: context)
        let saved = try h.board
        #expect(Set(saved.observations.map(\.id)) == Set(expected.map(\.streamId)))
        #expect(saved.boxes == before.boxes)
    }
}

extension BoxInspectionStoreTests {
    @Test func removedChecksCannotBeResurrectedWithAnEarlierCommand() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Candle\nTray")
        let ids = try h.board.items.map(\.id)
        let box = try carton(h, 12, ids)
        try h.act(.stage(.delivery))
        let original = try BoxInspection(h.board, boxID: box)
        let key = h.command()
        try h.store.saveInspection(original, checked: [ids[1]], context: key)
        let saved = try h.board
        let last = try #require(saved.observations.last)
        #expect(last.value.subjectId == ids[1])
        try h.act(.delete(last.id))
        let remaining = try h.store.eventCount()
        let reopened = try BoxInspection(h.board, boxID: box)
        #expect(reopened.eligible.count == 2)
        #expect(throws: InspectionError.stale) { try h.store.saveInspection(reopened, checked: Set(ids), context: key) }
        #expect(try h.store.eventCount() == remaining)
        #expect(try h.board.observations.isEmpty)
        try h.store.saveInspection(reopened, checked: Set(ids), context: h.command())
        #expect(try h.board.observations.count == 2)
        #expect(throws: InspectionError.stale) {
            try h.store.saveInspection(reopened, checked: Set(ids), context: h.command())
        }
        #expect(try h.board.observations.count == 2)
    }

    @Test func aRemovedHouseholdCannotCompleteAnOldInspection() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Guide")
        let ids = try h.board.items.map(\.id)
        let box = try carton(h, 17, ids)
        let pending = try BoxInspection(h.board, boxID: box)
        try h.store.wipeLocalHouseholdCompletely(
            householdId: h.householdID, captureBlobStore: makeTestBlobStore(),
            documentBlobStore: makeTestDocumentBlobStore(), keyStore: InMemoryHouseholdKeyStore())
        #expect(throws: InspectionError.stale) {
            try h.store.saveInspection(pending, checked: Set(ids), context: h.command())
        }
        #expect(try h.store.allEnvelopes(householdId: h.householdID).isEmpty)
    }

    @Test func recordDamageSeparatelyAndHandleTheRemainingPiecesWhileUnrelatedWorkContinues() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Lamp\n6 x Plates\nChair\nStand")
        let board = try h.board
        let lamp = try #require(board.items.first { $0.label == "Lamp" }?.id)
        let plates = try #require(board.items.first { $0.quantity == 6 }?.id)
        let chair = try #require(board.items.first { $0.label == "Chair" }?.id)
        let stand = try #require(board.items.first { $0.label == "Stand" }?.id)
        let box = try carton(h, 1, [lamp, plates])
        try h.act(.stage(.delivery))
        try h.act(.condition(box, .box, .received, detail: nil, capture: nil))
        let ready = try h.board
        #expect(ready.settledRooms.flatMap(\.items).isEmpty && ready.settledRooms.flatMap(\.boxes).count == 1)
        let outdated = try BoxInspection(ready, boxID: box)
        let light = try #require(Reconciliation(ready).lines.first { $0.id == lamp })
        var damage = ConditionEdit(ConditionReview(light, on: ready))
        damage.select(.damaged)
        damage.detail = "Shade split"
        try h.store.saveObservation(damage, context: h.command())
        #expect(throws: InspectionError.stale) {
            try h.store.saveInspection(outdated, checked: [plates], context: h.command())
        }
        let next = try BoxInspection(h.board, boxID: box)
        #expect(next.eligible.map(\.id) == [plates])
        try h.act(.journal(.crew, "Door held", capture: nil))
        let another = try carton(h, 2, [stand])
        try h.act(.condition(another, .box, .received, detail: nil, capture: nil))
        try h.act(.condition(chair, .item, .received, detail: "Kept outside", capture: nil))
        let before = try h.board
        try h.store.saveInspection(next, checked: [plates], context: h.command())
        let after = try h.board
        #expect(after.boxes == before.boxes)
        #expect(after.observations.count == before.observations.count + 1)
        #expect(after.openIncidents.map(\.id) == before.openIncidents.map(\.id) && after.openIncidents.count == 1)
        #expect(after.observations.first { $0.value.subjectId == lamp }?.value.detail == "Shade split")
        #expect(after.settledRooms.flatMap(\.items).map(\.quantity).reduce(0, +) == 8)
        #expect(after.settledRooms.flatMap(\.boxes).count == 2)
        #expect(after.observations.last?.value.tally?.expected == 6)
        try h.act(.condition(plates, .item, .unchecked, detail: "Need another count", capture: nil))
        #expect(try h.board.settledRooms.flatMap(\.items).map(\.quantity).reduce(0, +) == 2)
        #expect(try BoxInspection(h.board, boxID: box).eligible.isEmpty)
    }

    @Test func hundredsOfKitchenPiecesHaveIndividualEvidenceWithoutExtraCartonOrCustodyScans() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let rows = (1...108).map { n in
            let count = n % 2 == 0 ? "6 x " : ""
            return "\(count)Serving piece \(n)"
        }
        try h.add(rows.joined(separator: "\n"))
        let ids = try h.board.items.map(\.id)
        #expect(ids.count == 108)
        var cartons = [UUID]()
        for n in 0..<3 {
            cartons.append(try carton(h, 1 + n, Array(ids.dropFirst(n * 36).prefix(36))))
        }
        for stage: MoveStageChangedStage in [.pickup, .delivery] {
            try h.act(.stage(stage))
            let start = try h.board
            let next = try cartons.map { try BoxInspection(start, boxID: $0) }
            for check in next {
                let selected = Set(check.eligible.map(\.id))
                #expect(selected.count == 36)
                try h.store.saveInspection(check, checked: selected, context: h.command())
            }
            #expect(try h.board.boxes == start.boxes)
        }
        let result = try h.board
        #expect(result.observations.count == 216)
        #expect(result.settledRooms.flatMap(\.boxes).isEmpty)
        #expect(result.settledRooms.first?.pieces == 378)
        #expect(Reconciliation(result).itemCount.received == 378)
        let trail = try h.store.custodyTrail(move: h.moveID, household: h.householdID)
        #expect(trail.matching == 216)
        let original = try h.store.allEnvelopes(householdId: h.householdID)
        let restored = try HouseholdStore()
        try restored.append(Array(original.reversed()) + original)
        let replay = try #require(try restored.moveBoard(id: h.moveID))
        #expect(replay.observations == result.observations)
        #expect(try restored.custodyTrail(move: h.moveID, household: h.householdID) == trail)
    }
}
