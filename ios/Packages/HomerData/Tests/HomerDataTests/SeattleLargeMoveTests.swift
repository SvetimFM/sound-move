#if DEBUG
import Foundation
import HomerContracts
import HomerDomain
import PDFKit
import Testing
@testable import HomerData

@Suite struct SeattleLargeMoveTests {
    private let device = UUID()
    private let clock = HLCGenerator()
    private func command() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }

    private func seeded(_ path: String) throws -> UUID {
        let db = try HouseholdStore(path: path)
        try db.append(Commands.createHousehold(context: command()))
        let id = try SeattleDemo.seed(.large, store: db, today: CalendarDate(year: 2027, month: 6, day: 17), context: command)
        let b = try #require(try db.moveBoard(id: id))
        let damaged = try #require(Reconciliation(b).lines.first { $0.subject == .item && !$0.isGroup && $0.status == .damaged })
        var edit = ConditionEdit(ConditionReview(damaged, on: b))
        edit.detail = "Cracked spine"
        // The other device has not downloaded this photograph.
        let capture = try Commands.addCapture(householdId: b.move.householdId, homeId: b.move.originHomeId,
            roomId: damaged.roomId, moveId: id, mediaType: .jpeg, widthPx: 300, heightPx: 200, byteCount: 100,
            sha256: String(repeating: "1", count: 64), takenAt: Date(),
            custodyPoint: .delivery, source: .photoLibrary, context: command())[0]
        try db.saveObservation(edit, media: capture, context: command())
        try db.saveMoveAction(.stage(.closed), moveID: id, householdID: b.move.householdId,
                              context: command(), custody: command())
        return id
    }

    private func check(_ b: MoveBoard) throws {
        let truck = Reconciliation(b)
        #expect(b.stage == .closed)
        #expect(b.items.count == 205 && b.boxes.count == 21)
        let items = truck.itemCount
        let cartons = truck.boxCount
        #expect(items.total == 247 && items.loaded == 247 && items.received == 242)
        #expect(items.unchecked == 3 && items.missing == 2 && items.damaged == 2)
        #expect(cartons.total == 21 && cartons.loaded == 21 && cartons.received == 20 && cartons.unchecked == 1)
        #expect(truck.pendingGroups.count == 1 && truck.pendingGroups.first?.arrivedUnits == 4)
        #expect(b.openIncidents.count == 3)
        #expect(b.settledRooms.flatMap(\.items).reduce(0) { $0 + $1.quantity } == 238)
        #expect(b.settledRooms.flatMap(\.boxes).count == 20)
        #expect(NextMoveReview(b).lines.reduce(0) { $0 + $1.quantity } == 237)
        guard case .match(_, let row) = StickerIndex(b).lookup("b-003") else { Issue.record("Missing sticker"); return }
        #expect(row.quantity == 6 && row.name == "Dining chair × 6")
        let finder = BoxFinder(b)
        #expect(finder.items.count == 205 && finder.boxes.count == 21)
        #expect(finder.items.filter { $0.links.count == 1 }.count == 201)
        #expect(finder.find("volume").boxes.isEmpty)
        #expect(finder.find("volume").items.count == 201)
        #expect(finder.find("archive volume 158").items.first?.links.count == 1)
        #expect(finder.find("box 01").boxes.first?.pieces.count == 10)
        #expect(finder.find("21").boxes.first?.pieces.count == 1)
        #expect(finder.find("B-003").isEmpty)
        #expect(finder.find("chair", filter: .open).items.map(\.id) == [row.id.id])
        #expect(finder.truck("21", arrival: true, pendingOnly: true).count == 1)
        #expect(finder.truck("volume", arrival: true, pendingOnly: true).count == 2)
        #expect(finder.truck("chair", arrival: true, pendingOnly: true).first?.id == row.id.id)
        #expect(finder.find("", filter: .review).isEmpty)
        let unpack = UnpackingIndex(b)
        let queue = unpack.find().rows
        #expect(queue.count == 5)
        #expect(queue.first?.title == "Box 1" && queue.first?.pendingInside == 1)
        #expect(queue.filter { !$0.carton }.reduce(0) { $0 + $1.unchecked } == 3)
        #expect(unpack.items == items && unpack.boxes == cartons)
        #expect(unpack.find("", filter: .reports).rows.count == 3)
        #expect(unpack.find("", filter: .all).rows.count == 226)
        #expect(unpack.find("B-003", filter: .all).rows.isEmpty)
        #expect(unpack.find("b-003", sticker: true).rows.first?.subjectID == row.id.id)
        #expect(unpack.find("B-03", filter: .all, sticker: true).rows.isEmpty)
        #expect(unpack.find("Caja #0021").rows.count == 1)
        let last = try #require(unpack.find("Box 21").rows.first)
        #expect(last.contents == nil && last.unchecked == 1)
        let first = try #require(unpack.find("box 01").rows.first)
        let inside = try unpack.inspect(first, on: b)
        #expect(inside.eligible.count == 1 && inside.lines.count == 10)
        let target = try #require(unpack.find("volume 158", filter: .all).rows.first)
        #expect(target.links.count == 1 && target.links.first?.received == true)
        #expect(unpack.find("volume 158").showAll)
        for i in 1...201 {
            let q = String(format: "volume %03d", i)
            #expect(unpack.find(q, filter: .all).rows.map(\.title) == ["Archive " + q])
        }
        let damaged = try #require(truck.lines.first { $0.deliveryPhotoID != nil })
        let review = try ClaimReview(board: b, incidentID: #require(damaged.issue?.id))
        var choice = ClaimSelection()
        choice.photos = Set(review.draft.evidence.map(\.id))
        #expect(choice.photos.count == 1)
        let withPhoto = try review.selected(choice)
        #expect(throws: ClaimReviewError.unreadable) {
            try ClaimPacket.render(withPhoto, photo: { _ in nil }, document: { _ in nil })
        }
        let textOnly = try review.selected(.init())
        let pdf = try ClaimPacket.render(textOnly, photo: { _ in nil }, document: { _ in nil })
        #expect(PDFDocument(data: pdf)?.pageCount ?? 0 > 0)
        #expect(!textOnly.text.contains("Cracked spine") && !textOnly.text.contains("B003"))
    }

    @Test func replay247PiecesAcrossTwoStoresAndRecoverOutstandingBelongings() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let path = root.appendingPathComponent("catalog.sqlite").path
        let id = try seeded(path)
        let db = try HouseholdStore(path: path)
        func board() throws -> MoveBoard { try #require(try db.moveBoard(id: id)) }
        let start = try board()
        try check(start)
        let original = try db.pendingEnvelopes()
        let peer = try HouseholdStore()
        try peer.append(Array(original.reversed()))
        try peer.append(original)
        let replayed = try #require(try peer.moveBoard(id: id))
        try check(replayed)
        #expect(start.observations == replayed.observations)
        #expect(start.boxes == replayed.boxes)
        #expect(start.stickers == replayed.stickers)
        #expect(try peer.eventCount() == original.count)
        let cargo = Reconciliation(start)
        let last = try #require(cargo.lines.first { $0.subject == .box && !$0.received })
        let inspection = try BoxInspection(start, boxID: last.id)
        #expect(inspection.eligible.count == 1)
        try db.saveInspection(inspection, checked: Set(inspection.eligible.map(\.id)), context: command())
        let stillUnchecked = try Reconciliation(board())
        #expect(stillUnchecked.boxCount.unchecked == 1 && stillUnchecked.itemCount.unchecked == 2)
        for item in stillUnchecked.lines where !item.received {
            let fresh = try board()
            var edit = ConditionEdit(ConditionReview(item, on: fresh))
            if item.isGroup {
                edit.counts.allPresent()
                #expect(edit.counts.damaged == "1")
            } else { edit.select(.received) }
            edit.correctionConfirmed = true
            try db.saveObservation(edit, context: command())
        }
        let pending = try board()
        #expect(pending.openIncidents.count == 2)
        for incident in pending.openIncidents {
            var answer = IssueRevision(incident, in: pending)
            answer.state = .resolved
            answer.remedy = "Repaired"
            try db.saveIssue(answer, context: command())
        }
        let cold = try #require(try HouseholdStore(path: path).moveBoard(id: id))
        let final = Reconciliation(cold)
        #expect(final.itemCount.received == 247 && final.itemCount.damaged == 2)
        #expect(final.itemCount.missing == 0 && final.itemCount.unchecked == 0)
        #expect(final.boxCount.received == 21 && final.boxCount.unchecked == 0)
        #expect(cold.openIncidents.isEmpty)
        #expect(cold.settledRooms.flatMap(\.items).reduce(0) { $0 + $1.quantity } == 247)
        let next = NextMoveReview(cold)
        #expect(next.lines.reduce(0) { $0 + $1.quantity } == 247)
        #expect(next.lines.filter(\.recheckDamage).count == 2)
        try peer.append(Array(try db.pendingEnvelopes().reversed()))
        let second = try #require(try peer.moveBoard(id: id))
        #expect(second.observations == cold.observations && second.issues == cold.issues)
        #expect(Reconciliation(second).itemCount == final.itemCount)

        // A closed move can keep its proof and produce a separate
        // inventory with the reported damage, even after a repair.
        try db.append(cold.batch(.stage(.closed), context: command(), custody: command()))
        let home = try board()
        var selection = HomeInventoryDraft(home)
        selection.purpose = .personal
        selection.selected = Set(selection.source.lines.map(\.id))
        let copy = try selection.copy(on: home, day: CalendarDate(year: 2027, month: 6, day: 24))
        #expect(copy.pieces == 247 && copy.rows.reduce(0) { $0 + $1.damage } == 2)
        let pdf = try HomeInventoryPDF.render(copy)
        let text = try checkInventoryCopy(pdf, name: "large")
        #expect(text.contains("247 pieces") && text.contains("1 reported damaged"))
        #expect(!text.contains("B003") && !text.contains("Cracked spine") && !text.contains("Repaired"))
        for row in copy.rows { #expect(text.contains(row.label)) }
    }
}
#endif
