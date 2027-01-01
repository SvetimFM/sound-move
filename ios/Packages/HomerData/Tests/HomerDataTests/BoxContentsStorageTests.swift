import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct BoxContentsStorageTests {
    @discardableResult private func box(
        _ h: SeattleTestMove, _ number: Int, _ items: [UUID], _ label: String? = nil,
        photos: [UUID] = []
    ) throws -> UUID {
        let added = try BoxCommands.addBox(
            householdId: h.householdID, homeId: h.board.move.originHomeId, roomId: h.roomID,
            number: number, contentsSummary: label, fragile: false, captureIds: photos,
            itemIds: items, context: h.command())
        try h.store.appendNative([added.envelope])
        return added.boxId
    }
    private func picture(_ h: SeattleTestMove) throws -> EventEnvelope {
        try Commands.addCapture(
            householdId: h.householdID, homeId: h.board.move.originHomeId, roomId: h.roomID, moveId: h.moveID,
            mediaType: .jpeg, widthPx: 24, heightPx: 24, byteCount: 1200, sha256: String(repeating: "e", count: 64),
            takenAt: Date(), custodyPoint: .other, source: .camera, context: h.command())[0]
    }
    private func draft(_ h: SeattleTestMove, _ carton: UUID, _ selection: Set<UUID>, seal: Bool = false) throws
        -> BoxContentsEdit
    {
        let session = try BoxPackingSession(board: h.board, boxID: carton)
        var choices = session.startReview()
        choices.itemIDs = selection
        choices.sealed = seal
        return BoxContentsEdit(session, choices: choices, reviewedWarnings: true)
    }

    @Test func removingAWholeGroupFromOneCartonPreservesEvidenceAndDoesNotCountIt() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("6 x Mug\nLamp")
        let initial = try h.board
        let mugs = try #require(initial.items.first { $0.quantity == 6 })
        let lamp = try #require(initial.items.first { $0.quantity == 1 })
        let photo = try h.capture(Data([2, 8, 3]), point: .other)
        let a = try box(h, 7, [mugs.id, lamp.id], "6 × Mug, Lamp, Teal tape", photos: [photo])
        let b = try box(h, 7, [mugs.id], "Blue tape")
        try h.act(.stage(.pickup))
        try h.act(.condition(a, .box, .loaded, detail: nil, capture: nil))
        try h.act(.stage(.delivery))
        try h.act(.condition(a, .box, .damaged, detail: "Bent", capture: nil))
        let before = try h.board
        let original = try #require(before.boxes.first { $0.id == a })
        var one = try BoxLinkRemoval(before, boxID: a, itemID: mugs.id)
        #expect(one.proposed == "Lamp, Teal tape")
        one.checked = true
        try h.store.removeBoxLink(one, context: h.command())
        let final = try h.board
        let corrected = try #require(final.boxes.first { $0.id == a })
        #expect(corrected.number == 7 && corrected.itemIds == [lamp.id])
        #expect(corrected.contentsSummary == "Lamp, Teal tape")
        #expect(corrected.captureIds == [photo] && corrected.custodyByPoint == original.custodyByPoint)
        #expect(final.items == before.items && final.boxes.first { $0.id == b } == before.boxes.first { $0.id == b })
        #expect(final.openIncidents.map(\.id) == before.openIncidents.map(\.id))
        #expect(final.issues == before.issues && final.observations == before.observations)
        #expect(final.charges == before.charges && final.releases == before.releases)
        #expect(final.stickers == before.stickers && final.lossValues == before.lossValues)
        let location = BoxFinder(final)
        #expect(location.item(mugs.id)?.links.map(\.id) == [b])
        #expect(location.cargo.itemCount.unchecked == 7 && location.cargo.boxCount.damaged == 1)
        #expect(throws: BoxReviewError.stale) { try h.store.removeBoxLink(one, context: h.command()) }
        let changes = try h.store.envelopes(streamId: a)
        #expect(
            changes.filter {
                if case .boxContentsRecorded = $0.event { return true }
                return false
            }.count == 1)
        var last = try BoxLinkRemoval(final, boxID: b, itemID: mugs.id)
        last.checked = true
        try h.store.removeBoxLink(last, context: h.command())
        let updated = try BoxFinder(h.board)
        #expect(updated.item(mugs.id)?.links.isEmpty == true)
        #expect(updated.box(b)?.note == "Blue tape" && updated.box(b)?.pieces.isEmpty == true)
        #expect(updated.cargo.itemCount.unchecked == 7)
    }

    @Test func twoPeopleRemoveOnlyWhatTheyActuallyCheckedAndCanReplayEitherOrder() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("6 x Mug")
        let mugs = try #require(try h.board.items.first)
        let a = try box(h, 7, [mugs.id], "Small · Mug × 6")
        let b = try box(h, 7, [mugs.id], "Dish pack · Mug × 6")
        let base = try h.store.pendingEnvelopes()
        let other = try HouseholdStore()
        try other.append(base)
        var left = try BoxLinkRemoval(h.board, boxID: a, itemID: mugs.id)
        var right = try BoxLinkRemoval(#require(try other.moveBoard(id: h.moveID)), boxID: b, itemID: mugs.id)
        left.checked = true
        right.checked = true
        try h.store.removeBoxLink(left, context: h.command())
        try other.removeBoxLink(right, context: .init(deviceId: UUID(), hlcGenerator: HLCGenerator()))
        let first = try h.store.pendingEnvelopes()
        let second = try other.pendingEnvelopes()
        try other.append(first)
        try h.store.append(second)
        let third = try HouseholdStore()
        try third.append(Array((second + first).reversed()))
        for store in [h.store, other, third] {
            let final = try #require(try store.moveBoard(id: h.moveID))
            let finder = BoxFinder(final)
            #expect(finder.find("mug", filter: .open).items.map(\.id) == [mugs.id])
            #expect(final.boxes.allSatisfy { $0.itemIds.isEmpty && $0.contentsSummary == nil })
            #expect(finder.cargo.itemCount.total == 6 && finder.cargo.itemCount.unchecked == 6)
        }
    }

    @Test func oneStaleLinkCannotChangeMembershipOrLabels() throws {
        for change in 0..<5 {
            let h = try SeattleTestMove(HouseholdStore())
            try h.add("3 x Bowl")
            let item = try #require(try h.board.items.first)
            let id = try box(h, 4, [item.id], "3 × Bowl")
            var decision = try BoxLinkRemoval(h.board, boxID: id, itemID: item.id)
            decision.checked = true
            switch change {
            case 0: try box(h, 7, [item.id])
            case 1:
                try h.store.append([
                    ItemCommands.correctItem(
                        householdId: h.householdID, itemId: item.id, field: .quantity,
                        value: "5", previousValue: "3", context: h.command())
                ])
            case 2:
                _ = try h.store.correctBox(
                    householdId: h.householdID, boxId: id, field: .contentsSummary,
                    value: "Paper", previousValue: "3 × Bowl", context: h.command())
            case 3: try h.act(.condition(id, .box, .loaded, detail: nil, capture: nil))
            default:
                try h.store.append(
                    ItemCommands.deleteItem(householdId: h.householdID, itemId: item.id, context: h.command()))
            }
            let prior = try h.store.pendingEnvelopes()
            let before = try h.board
            #expect(throws: BoxReviewError.stale) { try h.store.removeBoxLink(decision, context: h.command()) }
            #expect(try h.store.pendingEnvelopes().map(\.id) == prior.map(\.id))
            #expect(try h.board.boxes == before.boxes)
        }
    }

    @Test func photoAndNoPhotoReviewsRespectInterveningHouseholdWork() throws {
        for change in 0..<7 {
            let h = try SeattleTestMove(HouseholdStore())
            try h.add("Bowl")
            let item = try #require(try h.board.items.first)
            let a = try box(h, 3, [])
            let attempt = try draft(h, a, [item.id], seal: true)
            let photo = try picture(h)
            switch change {
            case 0: try box(h, 4, [item.id])
            case 1:
                try h.store.append([
                    ItemCommands.correctItem(
                        householdId: h.householdID, itemId: item.id,
                        field: .label, value: "Serving bowl", previousValue: item.label, context: h.command())
                ])
            case 2: try h.act(.condition(item.id, .item, .withheld, detail: "Keep", capture: nil))
            case 3: try h.act(.stage(.pickup))
            case 4: try box(h, 3, [])
            case 5:
                try h.store.append([
                    ItemCommands.setDisposition(
                        householdId: h.householdID, itemId: item.id,
                        disposition: .donate, context: h.command())
                ])
            default: try h.act(.condition(a, .box, .loaded, detail: nil, capture: nil))
            }
            let before = try h.board
            let prior = try h.store.pendingEnvelopes()
            #expect(throws: BoxReviewError.stale) { try h.store.saveBoxContents(attempt, context: h.command()) }
            #expect(throws: BoxReviewError.stale) {
                try h.store.saveBoxContents(attempt, media: photo, context: h.command())
            }
            #expect(try h.store.pendingEnvelopes().map(\.id) == prior.map(\.id))
            #expect(try h.store.pendingBlobUploads().isEmpty)
            #expect(try !h.store.captureExists(captureId: photo.streamId))
            #expect(try h.board.boxes == before.boxes)
        }
    }

    @Test func cameraAndTypedCorrectionsKeepTheirExactAttachmentsAndDoNotAssumePacking() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Mug\nLamp")
        let items = try h.board.items
        let carton = try box(h, 1, [])
        let selection = try draft(h, carton, [items[0].id])
        let photo = try picture(h)
        try h.store.saveBoxContents(selection, media: photo, context: h.command())
        let first = try #require(try h.store.box(id: carton))
        #expect(first.itemIds == [items[0].id])
        #expect(first.captureIds == [photo.streamId] && first.custodyByPoint.isEmpty)
        #expect(try h.store.pendingBlobUploads().map(\.captureId) == [photo.streamId])
        let more = try draft(h, carton, Set(items.map(\.id)), seal: true)
        try h.store.saveBoxContents(more, context: h.command())
        let next = try #require(try h.store.box(id: carton))
        #expect(next.itemIds.count == 2 && next.captureIds == first.captureIds)
        #expect(next.hasReached(.packed) && !next.hasReached(.loaded))
        let update = try draft(h, carton, [items[1].id])
        try h.store.saveBoxContents(update, context: h.command())
        let end = try #require(try h.store.box(id: carton))
        #expect(end.itemIds == [items[1].id] && end.captureIds == first.captureIds)
        #expect(end.custodyByPoint == next.custodyByPoint && end.contentsSummary == items[1].label)
        #expect(try h.board.observations.isEmpty)
    }

    @Test func lateLabelFailureAlsoRollsBackAnEntirePhotoReview() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let path = root.appendingPathComponent("files.sqlite").path
        let h = try SeattleTestMove(HouseholdStore(path: path))
        try h.add("Mug")
        let mugs = try #require(try h.board.items.first)
        let boxID = try box(h, 1, [])
        let choices = try draft(h, boxID, [mugs.id], seal: true)
        let photo = try picture(h)
        let prior = try h.store.pendingEnvelopes()
        let writer = try DatabaseQueue(path: path)
        try writer.write { db in
            try db.execute(
                sql: """
                    CREATE TRIGGER refuse_label BEFORE INSERT ON events WHEN NEW.type = 'box.corrected'
                    BEGIN SELECT RAISE(ABORT,'test only'); END;
                    """)
        }
        #expect(throws: DatabaseError.self) { try h.store.saveBoxContents(choices, media: photo, context: h.command()) }
        let replica = try HouseholdStore(path: path)
        let unmodified = try #require(try replica.box(id: boxID))
        #expect(unmodified.itemIds.isEmpty && unmodified.captureIds.isEmpty && unmodified.custodyByPoint.isEmpty)
        #expect(try !replica.captureExists(captureId: photo.streamId))
        #expect(try replica.pendingBlobUploads().isEmpty)
        #expect(try replica.pendingEnvelopes().map(\.id) == prior.map(\.id))
        try writer.write { db in try db.execute(sql: "DROP TRIGGER refuse_label") }
        try replica.saveBoxContents(choices, media: photo, context: h.command())
        #expect(try replica.box(id: boxID)?.captureIds == [photo.streamId])
        #expect(try replica.pendingBlobUploads().count == 1)
    }

    @Test func correctingALegacyNoteDoesNotEchoItsCredential() throws {
        for single in [true, false] {
            let h = try SeattleTestMove(HouseholdStore())
            try h.add("Lamp")
            let piece = try #require(try h.board.items.first)
            let id = UUID()
            let command = h.command()
            let (actor, origin) = EventEnvelopeBuilder.userActionProvenance(context: command)
            let legacy = BoxAdded(
                type: "box.added", boxId: id, number: 12, homeId: try h.board.move.originHomeId,
                roomId: h.roomID, contentsSummary: "Lamp, gate code: 1298", fragile: false, captureIds: [],
                itemIds: [piece.id])
            let event = try EventEnvelopeBuilder.makeEnvelope(
                index: 0, householdId: h.householdID,
                streamType: .box, streamId: id, event: .boxAdded(legacy), actor: actor,
                provenance: origin, proposalId: nil, context: command)
            try h.store.append([event])
            let state = try h.board
            #expect(state.boxes.first?.contentsSummary == legacy.contentsSummary)
            if single {
                var correction = try BoxLinkRemoval(state, boxID: id, itemID: piece.id)
                correction.checked = true
                #expect(throws: MoveInputError.access) { try h.store.removeBoxLink(correction, context: h.command()) }
                correction.proposed = "Green tape"
                correction.checked = true
                try h.store.removeBoxLink(correction, context: h.command())
            } else {
                let session = try BoxPackingSession(board: state, boxID: id)
                var choices = session.startReview()
                choices.itemIDs = [piece.id]
                choices.extra = ""
                let edit = BoxContentsEdit(session, choices: choices, reviewedWarnings: true)
                try h.store.saveBoxContents(edit, context: h.command())
            }
            let updated = try #require(try h.store.box(id: id))
            #expect(updated.contentsSummary == (single ? "Green tape" : "Lamp"))
            let saved = try h.store.envelopes(streamId: id).filter { $0.id != event.id }
            // The whole review also marks this carton fragile
            // because the selected lamp is fragile.
            #expect(updated.fragile == !single)
            #expect(saved.count == (single ? 2 : 3))
            var corrections = [BoxCorrectedField]()
            for update in saved {
                let encoded = try HomerJSON.encoder.encode(update)
                #expect(!String(decoding: encoded, as: UTF8.self).contains("gate code: 1298"))
                if case .boxCorrected(let note) = update.event {
                    corrections.append(note.field)
                    if note.field == .contentsSummary {
                        #expect(note.previousValue == nil)
                    } else {
                        #expect(note.field == .fragile && note.previousValue == "false" && note.value == "true")
                    }
                }
            }
            #expect(corrections.filter { $0 == .contentsSummary }.count == 1)
            #expect(corrections.filter { $0 == .fragile }.count == (single ? 0 : 1))
        }
    }

    @Test func itemErasureBeforeOrAfterAnUnlinkCannotLeaveTheNameOnABox() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Private bowl\nJug")
        let bowl = try #require(try h.board.items.first { $0.label == "Private bowl" })
        let item = try #require(try h.board.items.first { $0.label == "Jug" })
        let carton = try box(h, 4, [item.id, bowl.id], "Jug, Private bowl")
        var decision = try BoxLinkRemoval(h.board, boxID: carton, itemID: bowl.id)
        decision.checked = true
        try h.store.removeBoxLink(decision, context: h.command())
        let old = try h.store.pendingEnvelopes()
        let removed = try ItemCommands.deleteItem(householdId: h.householdID, itemId: bowl.id, context: h.command())
        try h.store.append(removed)
        let first = try HouseholdStore()
        try first.append(removed + Array(old.reversed()) + old)
        for db in [first, h.store] {
            let state = try #require(try db.moveBoard(id: h.moveID))
            #expect(BoxFinder(state).find("Private bowl").isEmpty)
            #expect(state.boxes.first?.itemIds == [item.id])
            let log = try db.allEnvelopes(householdId: h.householdID)
            let data = try JSONEncoder().encode(log)
            #expect(!String(decoding: data, as: UTF8.self).contains("Private bowl"))
        }
    }
}
