import CryptoKit
import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing
@testable import HomerData

private extension SeattleTestMove {
    func observation(_ id: UUID) throws -> ConditionEdit {
        let current = try board
        let line = try #require(Reconciliation(current).lines.first { $0.id == id })
        return ConditionEdit(ConditionReview(line, on: current))
    }

    func photo(_ point: CustodyPoint, bytes: Data = Data([0,1,2])) throws -> EventEnvelope {
        let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        return try Commands.addCapture(householdId: householdID, homeId: board.move.originHomeId,
            roomId: roomID, moveId: moveID, mediaType: .jpeg, widthPx: 10, heightPx: 15, byteCount: bytes.count,
            sha256: digest, takenAt: Date(), custodyPoint: point, source: .photoLibrary, context: command())[0]
    }

    func expectEmptyCapture() throws {
        #expect(try board.captures.isEmpty)
        #expect(try store.pendingBlobUploads().isEmpty)
    }

    func carrier(_ company: String) throws {
        let terms = try OfferReading(pasted: "Company: \(company)\nTotal: $350.00\nPickup: 4/24/2027").terms
        let offer = try act(.offer(terms, kind: .agreed, baseline: nil, document: nil))
        try act(.plan(.professional, .household, .cost, offer: offer))
    }
}

@Suite struct SeattleConditionTests {
    @Test func newLossWinsOverStalePhotoOrQuickReceipt() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Framed print")
        let item = try #require(try h.board.items.first)
        try h.act(.stage(.delivery))
        var edit = try h.observation(item.id)
        #expect(edit.review.quickAction == .received)
        edit.status = .received
        let pending = try h.photo(.delivery)
        let other = try h.act(.condition(item.id, .item, .damaged, detail: "Frame split", capture: nil))
        #expect(throws: CountError.stale) { try h.store.saveObservation(edit, context: h.command()) }
        #expect(throws: CountError.stale) { try h.store.saveObservation(edit, media: pending, context: h.command()) }
        try h.expectEmptyCapture()
        #expect(try h.board.openIncidents.map(\.id) == [other])
        var corrected = try h.observation(item.id)
        #expect(corrected.review.quickAction == nil)
        corrected.select(.received)
        #expect(throws: CountError.correction) { try h.store.saveObservation(corrected, media: pending, context: h.command()) }
        try h.expectEmptyCapture()
        corrected.correctionConfirmed = true
        try h.store.saveObservation(corrected, media: pending, context: h.command())
        let settled = try h.board
        #expect(settled.openIncidents.isEmpty && settled.observations.count == 2)
        #expect(settled.observations.last?.value.captureId == pending.streamId)
        #expect(try h.store.pendingBlobUploads().map(\.captureId) == [pending.streamId])
    }

    @Test func removedSubjectOrChangedPartyAndPhaseInvalidateAPhoto() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Dining table")
        let item = try #require(try h.board.items.first)
        try h.act(.stage(.pickup))
        try h.carrier("Example carrier")
        let first = try h.observation(item.id)
        #expect(first.status == .beforeLoading)
        let pending = try h.photo(.pickup)
        try h.carrier("Different company")
        #expect(throws: CountError.stale) { try h.store.saveObservation(first, media: pending, context: h.command()) }
        let other = try h.observation(item.id)
        let wrong = try h.photo(.delivery)
        #expect(throws: CountError.stale) { try h.store.saveObservation(other, media: wrong, context: h.command()) }
        try h.act(.stage(.transit))
        #expect(throws: CountError.stale) { try h.store.saveObservation(other, media: pending, context: h.command()) }
        try h.act(.stage(.delivery))
        let final = try h.observation(item.id)
        let remove = try h.store.reviewRemoval(of: item)
        try h.store.removeItem(remove, including: [], context: h.command())
        #expect(throws: CountError.stale) { try h.store.saveObservation(final, media: wrong, context: h.command()) }
        try h.expectEmptyCapture()
        #expect(try h.board.observations.isEmpty)
    }

    @Test func photoIsOptionalAndBeforeDoesNotCreateCustody() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("6 x Chair")
        let item = try #require(try h.board.items.first)
        var note = try h.observation(item.id)
        note.select(.beforeLoading)
        #expect(throws: CountError.note) { try h.store.saveObservation(note, context: h.command()) }
        note.detail = "Scuff on one leg"
        try h.store.saveObservation(note, context: h.command())
        try h.expectEmptyCapture()
        let before = try h.photo(.pickup)
        var evidence = try h.observation(item.id)
        evidence.select(.beforeLoading)
        try h.store.saveObservation(evidence, media: before, context: h.command())
        var loaded = try h.observation(item.id)
        #expect(loaded.review.line.beforePhotoID == before.streamId)
        #expect(loaded.review.line.pickupNote == nil && loaded.review.line.pickupUnits == 0)
        loaded.counts.present = "5"
        try h.store.saveObservation(loaded, context: h.command())
        #expect(try Reconciliation(h.board).itemCount.loaded == 5)
        try h.act(.stage(.delivery))
        var arrival = try h.observation(item.id)
        arrival.counts.present = "4"
        arrival.counts.damaged = "1"
        arrival.counts.missing = "1"
        let delivery = try h.photo(.delivery)
        try h.store.saveObservation(arrival, media: delivery, context: h.command())
        let board = try h.board
        let report = try #require(board.openIncidents.first)
        let copy = try ClaimReview(board: board, incidentID: report.id)
        #expect(copy.draft.evidence.map(\.id) == [before.streamId, delivery.streamId])
        #expect(copy.draft.text.contains("2 affected"))
        #expect(copy.records.contains { $0.detail == "Scuff on one leg" })
        #expect(!copy.draft.text.contains("Scuff"))
        let c = Reconciliation(board).itemCount
        #expect(c.loaded == 5 && c.received == 4 && c.damaged == 1 && c.missing == 1 && c.unchecked == 1)
        #expect(board.settledRooms.isEmpty)
        let erase = try h.store.reviewRemoval(of: item)
        #expect(erase.reports == 4 && erase.evidence.count == 2)
        try h.store.removeItem(erase, including: [delivery.streamId], context: h.command())
        #expect(try h.board.observations.isEmpty)
        #expect(try h.board.captures.map(\.id) == [before.streamId])
        #expect(try h.store.pendingBlobDeletions() == [delivery.streamId])
    }

    @Test func lastScanFailureRollsBackReportMediaAndUpload() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let path = root.appendingPathComponent("house.sqlite").path
        let h = try SeattleTestMove(HouseholdStore(path: path))
        let (box, added) = try BoxCommands.addBox(householdId: h.householdID, homeId: h.board.move.originHomeId,
            roomId: h.roomID, number: 9, contentsSummary: nil, fragile: false, captureIds: [], itemIds: [], context: h.command())
        try h.store.append([added])
        try h.act(.stage(.delivery))
        var edit = try h.observation(box)
        edit.status = .damaged
        let pending = try h.photo(.delivery)
        let queue = try DatabaseQueue(path: path)
        try queue.write { db in
            try db.execute(sql: """
                CREATE TRIGGER noScan BEFORE INSERT ON events WHEN NEW.type = 'box.custody_recorded'
                BEGIN SELECT RAISE(ABORT, 'Disk full on final write'); END
                """)
        }
        let count = try h.store.eventCount()
        #expect(throws: DatabaseError.self) { try h.store.saveObservation(edit, media: pending, context: h.command()) }
        #expect(throws: DatabaseError.self) { try h.store.saveObservation(edit, context: h.command()) }
        #expect(try h.store.eventCount() == count)
        try h.expectEmptyCapture()
        #expect(try h.board.openIncidents.isEmpty)
        #expect(try h.board.boxes.first?.hasReached(.delivered) == false)
        try queue.write { db in try db.execute(sql: "DROP TRIGGER noScan") }
        try h.store.saveObservation(edit, media: pending, context: h.command())
        let cold = try HouseholdStore(path: path)
        let saved = try #require(try cold.moveBoard(id: h.moveID))
        #expect(saved.openIncidents.count == 1)
        #expect(saved.captures.map(\.id) == [pending.streamId])
        #expect(saved.boxes.first?.hasReached(.delivered) == true)
        #expect(try cold.pendingBlobUploads().count == 1)
    }

    @Test func deletedOrMismatchedFileNeverDisplaysAsVerifiedEvidence() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let h = try SeattleTestMove(HouseholdStore())
        let bytes = Data([0,1,2])
        let event = try h.photo(.delivery, bytes: bytes)
        try h.store.appendLocalMedia(event)
        let projection = try #require(try h.board.captures.first)
        let keys = InMemoryHouseholdKeyStore()
        try keys.store(SymmetricKey(size: .bits256), householdId: h.householdID)
        let files = try CaptureBlobStore(directory: root, keyStore: keys)
        #expect(try files.reviewedImage(projection) == nil)
        for wrong in [Data([0,1]), Data([2,1,0])] {
            try files.encryptAndSave(plaintext: wrong, householdId: h.householdID, captureId: projection.id)
            #expect(try files.reviewedImage(projection) == nil)
        }
        try files.encryptAndSave(plaintext: bytes, householdId: h.householdID, captureId: projection.id)
        #expect(try files.reviewedImage(projection) == bytes)
        try files.purgeLocalFile(captureId: projection.id)
        #expect(try files.reviewedImage(projection) == nil)
    }
}

extension SeattleConditionTests {
    @Test func reviewSurvivesNewReceiptTimesForTheCarrierAndPreviousCondition() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Print")
        let id = try #require(try h.board.items.first?.id)
        try h.carrier("Fictional Freight")
        try h.act(.stage(.pickup))
        try h.act(.condition(id, .item, .beforeLoading, detail: "Scrape", capture: nil))
        try h.act(.condition(id, .item, .loaded, detail: "Corners intact", capture: nil))
        try h.act(.stage(.delivery))
        let damaged = try h.act(.condition(id, .item, .damaged, detail: "Mark", capture: nil))
        var edit = try h.observation(id)
        edit.detail = "Mark under glass"
        let receipt = Date(timeIntervalSince1970: 1_900_000_200)
        try h.store.append(h.store.pendingEnvelopes().reversed().map { $0.withRecordedAt(receipt) })
        let now = try h.board
        #expect(now.selected?.recordedAt == receipt)
        #expect(now.observations.count == 3 && now.observations.allSatisfy { $0.recordedAt == receipt })
        #expect(now.observations.last != edit.review.line.deliveryNote)
        try edit.review.check(on: now)
        try h.store.saveObservation(edit, context: h.command())
        let board = try h.board
        #expect(board.openIncidents.map(\.id) == [damaged])
        #expect(board.observations.last?.value.detail == "Mark under glass")
        #expect(board.observations.dropLast().map(\.id) == now.observations.map(\.id))
    }

    @Test func refuseToSaveAnObservationBehindThePreviousReport() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Framed print")
        try h.act(.stage(.delivery))
        let id = try #require(try h.board.items.first?.id)
        let previous = try h.act(.condition(id, .item, .received, detail: nil, capture: nil))
        var edit = try h.observation(id)
        edit.status = .damaged
        let baseline = try h.store.eventCount()
        let old = CommandContext(deviceId: UUID(), hlc: .init(millis: 1_600_000_000_000, counter: 4))
        #expect(throws: CountError.timing) { try h.store.saveObservation(edit, context: old) }
        #expect(try h.store.eventCount() == baseline)
        #expect(try h.board.observations.map(\.id) == [previous])
        try h.store.saveObservation(edit, context: h.command())
        #expect(try h.board.openIncidents.count == 1)
    }
}

extension SeattleConditionTests {
    @Test(arguments: ["missing", "unchecked", "withheld"])
    func anExistingScanCannotSilentlyOverrideTheReview(_ action: String) throws {
        let h = try SeattleTestMove(HouseholdStore())
        let (box, created) = try BoxCommands.addBox(
            householdId: h.householdID, homeId: h.board.move.originHomeId, roomId: h.roomID, number: 3,
            contentsSummary: nil, fragile: false, captureIds: [], itemIds: [], context: h.command())
        try h.store.append([created])
        let pickup = action == "withheld"
        try h.act(.stage(pickup ? .pickup : .delivery))
        let scan = try BoxCommands.recordBoxCustody(
            householdId: h.householdID, boxId: box, custodyPoint: pickup ? .loaded : .delivered, who: .me,
            occurredAt: Date().addingTimeInterval(86_400), context: h.command())
        try h.store.append([scan])
        var edit = try h.observation(box)
        edit.select(pickup ? .withheld : (action == "missing" ? .missing : .unchecked))
        let image = try h.photo(pickup ? .pickup : .delivery)
        let count = try h.store.eventCount()
        #expect(throws: CountError.timing) { try h.store.saveObservation(edit, media: image, context: h.command()) }
        #expect(throws: CountError.timing) { try h.store.saveObservation(edit, context: h.command()) }
        #expect(try h.store.eventCount() == count)
        try h.expectEmptyCapture()
        let board = try h.board
        #expect(board.observations.isEmpty)
        if !pickup {
            edit.select(.damaged)
            try h.store.saveObservation(edit, media: image, context: h.command())
            #expect(try Reconciliation(h.board).damaged == 1)
        }
    }

    @Test func noOldCommandOrPhotoCanStandInForANewDecision() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Frame\nPoster")
        try h.act(.stage(.delivery))
        let rows = try h.board.items
        let first = try #require(rows.first)
        let second = try #require(rows.last)
        var edit = try h.observation(first.id)
        edit.select(.received)
        let key = h.command()
        let photo = try h.photo(.delivery)
        try h.store.saveObservation(edit, media: photo, context: key)
        var again = try h.observation(first.id)
        again.select(.missing)
        let otherPhoto = try h.photo(.delivery)
        let count = try h.store.eventCount()
        #expect(throws: CountError.stale) { try h.store.saveObservation(again, media: otherPhoto, context: key) }
        #expect(throws: CountError.stale) { try h.store.saveObservation(again, media: photo, context: h.command()) }
        var other = try h.observation(second.id)
        other.select(.damaged)
        #expect(throws: CountError.stale) { try h.store.saveObservation(other, context: key) }
        #expect(try h.store.eventCount() == count)
        #expect(try h.board.observations.map(\.value.status) == [.received])
        #expect(try h.store.pendingBlobUploads().map(\.captureId) == [photo.streamId])
    }

    @Test func unrelatedRoomWorkLeavesAGroupReviewAndItsRemedyIntact() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("6 x Chair\nLamp")
        try h.act(.stage(.delivery))
        let pieces = try h.board.items
        let chairs = try #require(pieces.first { $0.quantity == 6 })
        let lamp = try #require(pieces.first { $0.quantity == 1 })
        var delivery = try h.observation(chairs.id)
        delivery.counts.present = "3"
        delivery.counts.damaged = "1"
        delivery.counts.missing = "2"
        try h.store.saveObservation(delivery, context: h.command())
        let loss = try #require(try h.board.openIncidents.first?.id)
        try h.act(.issue(loss, .open, remedy: "Ask about repair", amount: nil))
        var current = try h.observation(chairs.id)
        current.counts.present = "4"
        current.detail = "One more chair is here"
        try h.act(.condition(lamp.id, .item, .received, detail: nil, capture: nil))
        _ = try h.capture(Data([4, 5, 6]), point: .delivery)
        try h.act(.journal(.paperwork, "Copy in bag", capture: nil))
        let received = Date(timeIntervalSince1970: 1_900_000_100)
        try h.store.append(h.store.pendingEnvelopes().map { $0.withRecordedAt(received) })
        try h.store.saveObservation(current, context: h.command())
        let board = try h.board
        let load = Reconciliation(board).itemCount
        #expect(load.received == 5 && load.damaged == 1 && load.missing == 2 && load.unchecked == 0)
        #expect(board.openIncidents.map(\.id) == [loss])
        #expect(board.issues[loss]?.value.remedy == "Ask about repair")
        var stale = try h.observation(chairs.id)
        stale.counts.damaged = "0"
        stale.correctionConfirmed = true
        try h.act(.issue(loss, .open, remedy: "A different remedy", amount: nil))
        #expect(throws: CountError.stale) { try h.store.saveObservation(stale, context: h.command()) }
        let updated = try h.observation(chairs.id)
        try h.act(.lossValues(loss, declared: nil, replacement: MoveMoney.parse("39.55"), repair: nil))
        #expect(throws: CountError.stale) { try h.store.saveObservation(updated, context: h.command()) }
    }
}
