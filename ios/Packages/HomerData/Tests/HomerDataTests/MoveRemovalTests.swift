import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

private let erasedText = "Fictional juniper"
private let price = Money(amountCents: 240000, currency: "USD")

extension SeattleTestMove {
    fileprivate func reviewMove() throws -> MoveRemoval { try store.reviewMoveRemoval(moveID, in: householdID) }
    fileprivate func extra(_ city: String = "Federal Way") throws -> MoveOpening {
        try .init(
            household: householdID, origin: MoveAddress.locality(city: "Seattle", state: "WA"),
            destination: MoveAddress.locality(city: city, state: "WA"), date: nil,
            start: .extra(price, reason: "Keep this receipt"), context: command())
    }
    fileprivate func receipt() throws -> EventEnvelope {
        try DocumentCommands.recordDocumentReceived(
            householdId: householdID, moveId: moveID,
            sha256: String(repeating: "9", count: 64), pageCount: 1, byteCount: 100,
            channel: .fileImport, receivedAt: Date(), context: command())
    }
    fileprivate func pack(_ label: String, items: [UUID] = []) throws -> UUID {
        let (id, box) = try BoxCommands.addBox(
            householdId: householdID, homeId: board.move.originHomeId,
            roomId: roomID, number: 34, contentsSummary: label, fragile: false, captureIds: [], itemIds: items,
            context: command())
        try store.append([box])
        return id
    }
}

private func isolatedStore() throws -> (URL, String) {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    return (root, root.appendingPathComponent("erasure.sqlite").path)
}

private func assertRetired(_ db: HouseholdStore, _ move: MoveProjection) throws {
    let id = move.id
    let household = move.householdId
    #expect(try db.moveBoard(id: id) == nil)
    #expect(try db.move(id: id) == nil)
    #expect(try db.household()?.id == household)
    let homes = try db.homes().map(\.id)
    for home in [move.originHomeId, move.destinationHomeId] {
        #expect(!homes.contains(home))
        #expect(try db.rooms(homeId: home).isEmpty)
        #expect(try db.items(homeId: home).isEmpty)
        #expect(try db.boxes(homeId: home).isEmpty)
    }
    #expect(try db.documents(moveId: id).isEmpty)
    #expect(try db.allCaptures().filter { $0.moveId == id }.isEmpty)
    let events = try db.allEnvelopes(householdId: household)
    let text = String(decoding: try HomerJSON.encoder.encode(events), as: UTF8.self)
    #expect(!text.contains(erasedText))
    #expect(!text.contains("123 Example Road"))
    let root = try db.envelopes(streamId: id)
    #expect(!root.isEmpty && root.allSatisfy { $0.isRemoval(of: move) })
    #expect(!events.contains { $0.event.boardMoveId == id })
    for event in events { try event.validate() }
}

@Suite struct MoveRemovalTests {
    @Test func reviewDoesNothingAndAChangedFactOrSharedHomeBlocksRemoval() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add(erasedText)
        let before = try h.store.pendingEnvelopes()
        let initial = try h.reviewMove()
        #expect(initial.itemCount == 1 && initial.roomCount == 1)
        #expect(try h.store.pendingEnvelopes() == before)
        let old = try #require(try h.board.destination)
        try h.store.append([
            Commands.setAddress(
                for: old, address: MoveAddress.locality(city: "Renton", state: "WA"),
                context: h.command())
        ])
        let second = try h.reviewMove()
        #expect(initial.itemCount == second.itemCount && initial.roomCount == second.roomCount)
        #expect(throws: MoveErasureError.changed) { try h.store.removeMove(initial, context: h.command()) }
        #expect(try h.board.destination?.address.city == "Renton")
        #expect(throws: MoveErasureError.unavailable) { try h.store.reviewMoveRemoval(h.moveID, in: UUID()) }
        let another = try Commands.createMove(
            householdId: h.householdID,
            originHomeId: second.move.destinationHomeId, destinationHomeId: second.move.originHomeId,
            dateWindow: nil, captureIntent: nil, context: h.command())
        try h.store.append(another)
        #expect(throws: MoveErasureError.sharedHome) { try h.reviewMove() }
        #expect(throws: MoveErasureError.sharedHome) { try h.store.removeMove(second, context: h.command()) }
        try h.store.append([Commands.eraseMove(second.move, context: h.command())])
        #expect(try h.store.moves().count == 2)
        #expect(try h.store.homes().count == 2)
        #expect(try h.board.items.count == 1)
        #expect(try h.store.pendingEventDeletions().isEmpty)
    }

    @Test func unrelatedRouteAndIndependentCopiedPossessionsSurvive() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Blue chair\n" + erasedText)
        let chair = try #require(try h.board.items.first { $0.label == "Blue chair" })
        try h.act(.stage(.delivery))
        try h.act(.condition(chair.id, .item, .received, detail: nil, capture: nil))
        try h.act(.money(.extraRequested, price, reason: erasedText))
        try h.act(.stage(.closed))
        var draft = try h.store.reviewNextMove(from: h.moveID)
        draft.draft.selected = [chair.id]
        let second = try h.store.openNextMove(
            draft, origin: MoveAddress.locality(city: "Bellevue", state: "WA"),
            destination: MoveAddress.locality(city: "Kent", state: "WA"), when: nil, context: h.command())
        let third = try h.extra()
        try h.store.saveOpening(third)
        let review = try h.reviewMove()
        let copy = try #require(try h.store.moveBoard(id: second))
        #expect(copy.items.map(\.label) == ["Blue chair"])
        #expect(copy.items[0].id != chair.id)
        let old = try h.store.pendingEnvelopes()
        try h.store.removeMove(review, context: h.command())
        try h.store.append(old.reversed())
        try assertRetired(h.store, review.move)
        let after = try #require(try h.store.moveBoard(id: second))
        #expect(copy.items == after.items && copy.move == after.move && copy.rooms == after.rooms)
        let independent = try #require(try h.store.moveBoard(id: third.id))
        #expect(independent.charges.first?.value.amount == price)
        #expect(independent.charges.first?.value.reason == "Keep this receipt")
        #expect(try h.store.homes().count == 4)
        #expect(try h.store.moves().count == 2)
    }

    @Test func rollbackAndReopenRemoveOnlyTheReviewedHouseholdContents() throws {
        let (base, path) = try isolatedStore()
        defer { try? FileManager.default.removeItem(at: base) }
        let h = try SeattleTestMove(HouseholdStore(path: path))
        let db = h.store
        try h.add(erasedText + "\nBook")
        let first = try #require(try h.board.items.first)
        let box = try h.pack(erasedText, items: [first.id])
        let capture = try h.capture(Data([1, 2]), point: .survey)
        try db.insertPendingBlobUpload(captureId: capture, householdId: h.householdID, byteCount: 2)
        try db.append([
            ItemCommands.recordObservation(
                householdId: h.householdID, captureId: capture,
                itemIds: [first.id], custodyPoint: .survey, takenAt: Date(), context: h.command())
        ])
        let doc = try h.receipt()
        try db.appendLocalMedia(doc)
        try db.setDocumentNetwork(true, householdID: h.householdID, documentID: doc.streamId)
        try db.beginProcessingAttempt(documentId: doc.streamId, householdId: h.householdID)
        let proposal = Proposal(
            id: UUID(), householdId: h.householdID, documentId: doc.streamId, moveId: h.moveID,
            task: "classify_document", model: "fixture", runId: UUID(), candidates: [], arithmeticInconsistency: nil,
            status: .pending, createdAt: Date())
        try db.saveProposal(proposal)
        let batch = try InventoryProposal(
            id: UUID(), householdId: h.householdID, homeId: h.board.move.originHomeId,
            roomId: h.roomID, task: "inventory_from_capture", model: "fixture", runId: UUID(), roomNotes: erasedText,
            images: [.init(index: 0, captureId: capture, takenAt: Date())], candidates: [], createdAt: Date())
        try db.saveInventoryProposal(batch)
        try db.setPhoneReminders(.init(timeline: true), for: h.moveID, household: h.householdID, expected: .init())
        try h.act(.journal(.note, erasedText, capture: capture))
        try h.act(.stage(.delivery))
        try h.act(.condition(box, .box, .missing, detail: erasedText, capture: nil))
        let review = try h.reviewMove()
        #expect(review.roomCount == 1 && review.itemCount == 2 && review.boxCount == 1)
        #expect(review.documentCount == 1 && review.captureCount == 1 && review.suggestions == 2)
        #expect(review.hasReminders && review.issues == 1)
        let original = try db.pendingEnvelopes()
        let probe = try DatabaseQueue(path: path)
        try probe.write { db in
            try db.execute(
                sql: """
                    CREATE TRIGGER locked BEFORE DELETE ON moves
                    BEGIN SELECT RAISE(ABORT, 'Last write stopped'); END
                    """)
        }
        #expect(throws: DatabaseError.self) { try db.removeMove(review, context: h.command()) }
        #expect(try h.reviewMove() == review)
        #expect(try db.pendingEnvelopes() == original)
        #expect(try db.pendingEventDeletions().isEmpty)
        #expect(try db.pendingDocumentBlobUploads().count == 1)
        #expect(try db.pendingBlobUploads().count == 1)
        try probe.write { db in try db.execute(sql: "DROP TRIGGER locked") }
        try db.removeMove(review, context: h.command())
        let reopened = try HouseholdStore(path: path)
        try assertRetired(reopened, review.move)
        let owed = try Set(reopened.pendingEventDeletions().map(\.eventId))
        let removed = Set(
            original.filter {
                if case .householdCreated = $0.event { return false }
                return true
            }.map(\.id))
        #expect(owed == removed)
        #expect(try reopened.readyEventDeletions().isEmpty)
        #expect(try reopened.pendingBlobDeletions() == [capture])
        #expect(try reopened.pendingDocumentBlobDeletions() == [doc.streamId])
        #expect(try reopened.observationsRecorded(householdId: h.householdID).isEmpty)
        #expect(throws: MoveInputError.reference) { try reopened.saveInventoryProposal(batch) }
        try reopened.saveProposal(proposal)
        try reopened.insertPendingBlobUpload(captureId: capture, householdId: h.householdID, byteCount: 2)
        try reopened.insertPendingDocumentBlobUpload(
            documentId: doc.streamId, householdId: h.householdID, byteCount: 100)
        #expect(throws: MoveInputError.reference) {
            try reopened.beginProcessingAttempt(documentId: doc.streamId, householdId: h.householdID)
        }
        #expect(try reopened.pendingBlobUploads().isEmpty)
        #expect(try reopened.pendingDocumentBlobUploads().isEmpty)
        let tables = [
            "homes", "rooms", "moves", "boxes", "captures", "items", "documents", "proposals",
            "document_processing_attempts", "documentNetworkPermission", "phoneReminders", "inventory_proposals",
        ]
        let empty = try probe.read { db in
            try tables.map { try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM \($0)") ?? -1 }
        }
        #expect(empty.allSatisfy { $0 == 0 })
        let fresh = try h.extra("Tacoma")
        try reopened.saveOpening(fresh)
        #expect(try reopened.moves().map(\.id) == [fresh.id])
    }
}

extension MoveRemovalTests {
    @Test func markerBeforeOrAfterAnOfflineMoveRejectsNewChildrenAndOrphanCorrections() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let base = try h.store.pendingEnvelopes()
        let move = try h.board.move
        let root = try Commands.eraseMove(move, context: h.command())
        let before = Set(base.map(\.id))
        let oldHome = try #require(try h.board.origin)
        let address = Address(
            line1: erasedText, line2: nil, city: "Seattle", region: "WA", postalCode: "",
            country: "US", latitude: nil, longitude: nil)
        try h.store.append([Commands.setAddress(for: oldHome, address: address, context: h.command())])
        try h.store.append(
            Commands.addRoom(
                householdId: move.householdId, homeId: move.destinationHomeId,
                name: erasedText, kind: .kitchen, context: h.command()))
        try h.add("Old table")
        let item = try #require(try h.board.items.first)
        let change = try ItemCommands.correctItem(
            householdId: h.householdID, itemId: item.id, field: .label,
            value: erasedText, previousValue: item.label, context: h.command())
        try h.store.append([change])
        let photo = try h.capture(Data([2, 3]), point: .survey)
        try h.store.append([
            ItemCommands.recordObservation(
                householdId: h.householdID, captureId: photo, itemIds: [item.id],
                custodyPoint: .survey, takenAt: Date(), context: h.command())
        ])
        let package = try h.pack("Old label")
        _ = try h.store.correctBox(
            householdId: h.householdID, boxId: package, field: .contentsSummary,
            value: erasedText, previousValue: "Old label", context: h.command())
        let pdf = try h.receipt()
        try h.store.append([pdf])
        try h.act(.money(.extraRequested, price, reason: erasedText))
        try h.act(.journal(.note, erasedText, capture: photo))
        let late = try h.store.pendingEnvelopes().filter { !before.contains($0.id) }
        var markers: Set<UUID>?
        for batches in [
            [base, late, [root]],
            [base, [root], Array(late.reversed())],
            [[root], Array(late.reversed()), Array(base.reversed())],
            [[change, root], late, base],
        ] {
            let db = try HouseholdStore()
            for part in batches { try db.append(part) }
            try assertRetired(db, move)
            let content = try db.pendingEnvelopes()
            let removed = try Set(db.pendingEventDeletions().map(\.eventId))
            #expect(removed.isSuperset(of: late.map(\.id)))
            let subjects = content.filter { $0.erasingMoveID == move.id }
            #expect(Set(subjects.map(\.streamId)) == [photo, item.id, package, pdf.streamId])
            let keys = Set(subjects.map(\.id))
            if let previous = markers { #expect(keys == previous) } else { markers = keys }
            try db.append([root] + base + late)
            #expect(try db.pendingEnvelopes() == content)
            let fresh = try HouseholdStore()
            try fresh.append(content.reversed())
            try fresh.append([change])
            try assertRetired(fresh, move)
            #expect(try fresh.item(id: item.id) == nil)
        }
    }

    @Test func wrongHouseholdWrongHomeAndMisplacedMemberCannotAuthorizeErasure() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let old = try h.board.move
        try h.add("Blue chair")
        let item = try #require(try h.board.items.first)
        let more = try h.extra()
        try h.store.saveOpening(more)
        let other = try #require(try h.store.move(id: more.id))
        let all = try h.store.pendingEnvelopes()
        let created = try #require(all.first { $0.streamId == item.id })
        for triple in [
            (UUID(), old.originHomeId, old.destinationHomeId),
            (old.householdId, old.originHomeId, other.destinationHomeId),
            (old.householdId, old.destinationHomeId, old.originHomeId),
            (old.householdId, UUID(), UUID()),
        ] {
            let fake = MoveProjection(
                id: old.id, householdId: triple.0, originHomeId: triple.1,
                destinationHomeId: triple.2, dateWindow: nil, captureIntent: nil)
            try h.store.append([Commands.eraseMove(fake, context: h.command())])
        }
        let wrong = MoveProjection(
            id: other.id, householdId: h.householdID, originHomeId: old.originHomeId,
            destinationHomeId: other.destinationHomeId, dateWindow: nil, captureIntent: nil)
        let wrongMember = try Commands.eraseMove(wrong, context: h.command()).memberTombstone(for: created)
        try h.store.append([wrongMember])
        #expect(try h.store.pendingEnvelopes() == all)
        #expect(try h.store.item(id: item.id) == item)
        #expect(try h.store.pendingEventDeletions().isEmpty)
    }

    #if DEBUG
    @Test func aLargeHouseholdDoesNotNeedATombstoneWithItsEntireInventory() throws {
        let db = try HouseholdStore()
        let clock = HLCGenerator()
        let device = UUID()
        func context() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
        try db.append(Commands.createHousehold(context: context()))
        let id = try SeattleDemo.seed(.large, store: db, today: .init(year: 2027, month: 6, day: 17), context: context)
        let household = try #require(try db.household()?.id)
        let b = try #require(try db.moveBoard(id: id))
        #expect(Reconciliation(b).itemCount.total == 247)
        let initial = try db.pendingEnvelopes()
        let review = try db.reviewMoveRemoval(id, in: household)
        #expect(review.boxCount == 21 && review.itemCount == 205 && review.pieceCount == 247)
        try db.removeMove(review, context: context())
        try assertRetired(db, b.move)
        let remaining = try db.pendingEnvelopes()
        let marker = try #require(remaining.first { $0.moveErasure != nil })
        #expect(try HomerJSON.encoder.encode(marker).count < 2000)
        #expect(
            remaining.allSatisfy {
                if case .householdCreated = $0.event { return true }
                return $0.erasingMoveID == id || $0.moveErasure != nil
            })
        let replica = try HouseholdStore()
        try replica.append(initial.reversed())
        try replica.append(remaining.reversed())
        try replica.append(initial)
        try assertRetired(replica, b.move)
        #expect(try Set(replica.pendingEnvelopes().map(\.id)) == Set(remaining.map(\.id)))
    }
    #endif
}

private struct MoveReplica: Sendable {
    let store: HouseholdStore
    let transport: InMemorySyncTransport
    let files: CaptureBlobStore
    let pdfs: DocumentBlobStore
    let sync: HouseholdSyncer
    let keys: InMemoryHouseholdKeyStore

    init(_ db: HouseholdStore, _ cloud: InMemoryCloud, _ dir: URL) throws {
        store = db
        transport = InMemorySyncTransport(cloud: cloud)
        keys = InMemoryHouseholdKeyStore()
        files = try CaptureBlobStore(directory: dir.appendingPathComponent("photo"), keyStore: keys)
        pdfs = try DocumentBlobStore(directory: dir.appendingPathComponent("pdf"), keyStore: keys)
        sync = HouseholdSyncer(
            store: db, transport: transport, keyStore: keys, blobStore: files, documentBlobStore: pdfs)
    }
}

extension MoveRemovalTests {
    @Test func interruptedOfflineErasurePurgesFilesAndRetriesOnlyConfirmedCloudDeletes() async throws {
        let (root, path) = try isolatedStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let cloud = InMemoryCloud()
        let h = try SeattleTestMove(HouseholdStore(path: path))
        let first = try MoveReplica(h.store, cloud, root.appendingPathComponent("first"))
        let second = try MoveReplica(HouseholdStore(), cloud, root.appendingPathComponent("other"))
        let photo = try h.capture(Data([7, 8]), point: .survey)
        let paper = Data(repeating: 8, count: 100)
        let pdf = try DocumentCommands.recordDocumentReceived(householdId: h.householdID, moveId: h.moveID,
            sha256: DocumentBlobStore.sha256Hex(paper), pageCount: 1, byteCount: paper.count, channel: .fileImport,
            receivedAt: Date(), context: h.command())
        try h.store.appendLocalMedia(pdf)
        try h.store.insertPendingBlobUpload(captureId: photo, householdId: h.householdID, byteCount: 2)
        _ = try first.keys.keyCreatingIfNeeded(householdId: h.householdID)
        try first.files.encryptAndSave(plaintext: Data([7, 8]), householdId: h.householdID, captureId: photo)
        try first.pdfs.encryptAndSave(plaintext: paper, householdId: h.householdID, documentId: pdf.streamId)
        let charge = try h.act(.money(.extraRequested, price, reason: erasedText))
        let chargeEvent = try #require(try h.store.envelopes(streamId: charge).first)
        try await first.sync.syncOnce()
        try await second.sync.syncOnce()
        #expect(second.files.hasLocalFile(captureId: photo) && second.pdfs.hasLocalFile(documentId: pdf.streamId))
        let reviewed = try h.reviewMove()
        try h.store.removeMove(reviewed, context: h.command())
        // Interrupt after SQLite committed, while ciphertext files still exist.
        #expect(first.files.hasLocalFile(captureId: photo) && first.pdfs.hasLocalFile(documentId: pdf.streamId))
        let next = try MoveReplica(HouseholdStore(path: path), cloud, root.appendingPathComponent("first"))
        next.transport.simulateAvailability(.iCloudOff)
        try await next.sync.syncOnce()
        #expect(!next.files.hasLocalFile(captureId: photo) && !next.pdfs.hasLocalFile(documentId: pdf.streamId))
        #expect(try next.store.pendingBlobDeletions() == [photo])
        #expect(try next.store.pendingDocumentBlobDeletions() == [pdf.streamId])
        #expect(try await next.transport.downloadBlob(captureId: photo) != nil)
        let marker = try #require(try next.store.pendingEnvelopes().first { $0.moveErasure != nil })
        cloud.simulateRecordFailure(id: marker.id, .nonTransient)
        next.transport.simulateAvailability(.available)
        try await next.sync.syncOnce()
        let stillThere = try await InMemorySyncTransport(cloud: cloud).downloadNewEnvelopes()
        #expect(stillThere.contains { $0.id == chargeEvent.id })
        #expect(try !next.store.pendingEventDeletions().isEmpty)
        #expect(await next.sync.status != .synced)
        cloud.simulateRecordFailure(id: marker.id, nil)
        cloud.simulateDeletionNeverConfirms(id: chargeEvent.id)
        try await next.sync.syncOnce()
        #expect(try next.store.pendingEventDeletions().map(\.eventId) == [chargeEvent.id])
        #expect(await next.sync.status == .syncing)
        try await second.sync.syncOnce()
        try assertRetired(second.store, reviewed.move)
        #expect(!second.files.hasLocalFile(captureId: photo) && !second.pdfs.hasLocalFile(documentId: pdf.streamId))
        #expect(try await next.transport.downloadBlob(captureId: photo) == nil)
        #expect(try await next.transport.downloadDocumentBlob(documentId: pdf.streamId) == nil)
        cloud.simulateDeletionNeverConfirms(id: chargeEvent.id, false)
        try await second.sync.syncOnce()
        try await next.sync.syncOnce()
        #expect(await next.sync.status == .synced)
        #expect(await second.sync.status == .synced)
        let last = try await InMemorySyncTransport(cloud: cloud).downloadNewEnvelopes()
        #expect(last.count == 4)
        let third = try HouseholdStore()
        try third.append(last.reversed())
        try assertRetired(third, reviewed.move)
        try next.sync.consumeBlobCiphertext(captureId: photo, ciphertext: Data(repeating: 2, count: 30))
        try next.sync.consumeDocumentBlobCiphertext(documentId: pdf.streamId, ciphertext: Data(repeating: 2, count: 80))
        #expect(!next.files.hasLocalFile(captureId: photo) && !next.pdfs.hasLocalFile(documentId: pdf.streamId))
    }

    @Test func disconnectedReplicaCreatesAnEntireNewSubjectThenLearnsTheMoveWasErased() async throws {
        let (root, _) = try isolatedStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let cloud = InMemoryCloud()
        let h = try SeattleTestMove(HouseholdStore())
        let first = try MoveReplica(h.store, cloud, root.appendingPathComponent("first"))
        let second = try MoveReplica(HouseholdStore(), cloud, root.appendingPathComponent("other"))
        try await first.sync.syncOnce()
        try await second.sync.syncOnce()
        let move = try h.board.move
        let copy = try #require(try second.store.moveBoard(id: h.moveID))
        second.transport.simulateAvailability(.iCloudOff)
        try h.store.removeMove(h.reviewMove(), context: h.command())
        try await first.sync.syncOnce()
        let batch = try copy.addList(
            InventoryLine.parse(erasedText), roomID: h.roomID,
            acceptDuplicates: false, context: h.command())
        try second.store.append(batch)
        try second.store.append([copy.record(.journal(.note, erasedText, capture: nil), context: h.command())])
        second.transport.simulateAvailability(.available)
        try await second.sync.syncOnce()
        try assertRetired(second.store, move)
        for _ in 0..<3 {
            try await first.sync.syncOnce()
            try await second.sync.syncOnce()
        }
        try assertRetired(first.store, move)
        #expect(await first.sync.status == .synced)
        #expect(await second.sync.status == .synced)
        let records = try await InMemorySyncTransport(cloud: cloud).downloadNewEnvelopes()
        #expect(records.filter { $0.erasingMoveID == move.id }.count == 1)
        let recovered = try HouseholdStore()
        try recovered.append(records.reversed())
        try assertRetired(recovered, move)
    }
}

extension MoveRemovalTests {
    @Test func aSuggestionWithNoDocumentCannotOutliveItsMove() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let review = try h.reviewMove()
        let stray = Proposal(
            id: UUID(), householdId: h.householdID, documentId: UUID(), moveId: h.moveID,
            task: "classify_document", model: "fixture", runId: UUID(),
            candidates: [
                .init(factPath: "kind", displayValue: erasedText, verified: false, reason: nil)
            ], arithmeticInconsistency: nil, status: .pending, createdAt: Date())
        try h.store.saveProposal(stray)
        #expect(throws: MoveErasureError.changed) { try h.store.removeMove(review, context: h.command()) }
        let fresh = try h.reviewMove()
        #expect(fresh.suggestions == 1 && fresh.documentCount == 0)
        try h.store.removeMove(fresh, context: h.command())
        #expect(try h.store.proposal(documentId: stray.documentId, task: stray.task) == nil)
        try h.store.saveProposal(stray)
        #expect(try h.store.proposal(documentId: stray.documentId, task: stray.task) == nil)
    }

    @Test func oldAndNewDeletedPhotosDropObservationTimesWithoutTouchingSurvivingLinks() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let old = try h.capture(Data([1, 2]), point: .survey)
        let live = try h.capture(Data([3, 4]), point: .survey)
        let item = UUID()
        let household = h.householdID
        func observation(_ photo: UUID) throws -> EventEnvelope {
            try ItemCommands.recordObservation(
                householdId: household, captureId: photo, itemIds: [item],
                custodyPoint: .survey, takenAt: Date(), context: h.command())
        }
        let first = try observation(old)
        let later = try observation(old)
        let keep = try observation(live)
        let gone = try Commands.deleteCapture(householdId: household, captureId: old, context: h.command())
        let (root, path) = try isolatedStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let past = try DatabaseQueue(path: path)
        try Migrations.migrator().migrate(past, upTo: "v21_phoneReminders")
        try past.write { db in
            for event in [first, keep] + gone { try EventRow(envelope: event).insert(db) }
        }
        let migrated = try HouseholdStore(path: path)
        for store in [migrated, h.store] {
            try store.append([first, keep] + gone + [later])
            let remaining = try store.observationsRecorded(householdId: household)
            #expect(remaining.map(\.id) == [keep.id])
            #expect(try store.envelopes(streamId: old).map(\.id) == gone.map(\.id))
            #expect(try Set(store.pendingEventDeletions().map(\.eventId)).isSuperset(of: [first.id, later.id]))
        }
        let removal = try h.reviewMove()
        try h.store.removeMove(removal, context: h.command())
        try h.store.append([first, later, keep])
        #expect(try h.store.observationsRecorded(householdId: household).isEmpty)
    }
}

extension MoveRemovalTests {
    @Test func eraseInvalidatesAnEventAndMediaAlreadyWaitingForACloudRetry() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let doc = try h.receipt()
        let owner = h.householdID
        try h.store.appendLocalMedia(doc)
        let photo = try h.capture(Data([1, 2]), point: .survey)
        try h.store.insertPendingBlobUpload(captureId: photo, householdId: owner, byteCount: 2)
        let id = try #require(try h.store.envelopes(streamId: photo).first?.id)
        #expect(try h.store.eventForUpload(id, in: owner)?.streamId == photo)
        // Capture sub-millisecond times in the command, then compare exactly
        // the full millisecond-resolution envelope a replica can receive.
        let linked = try CustodyEvidence.preparing(
            doc, in: CustodyScope(household: owner, move: h.moveID), after: nil)
        #expect(linked.custodyLink?.position == 1)
        let expected = try HomerJSON.decoder.decode(EventEnvelope.self, from: HomerJSON.encoder.encode(linked))
        let waiting = try #require(try h.store.eventForUpload(doc.id, in: owner))
        #expect(waiting == expected)
        #expect(try h.store.canUploadDocument(doc.streamId, in: owner))
        #expect(try h.store.canUploadPhoto(photo, in: owner))
        #expect(try h.store.eventForUpload(id, in: UUID()) == nil)
        #expect(try !h.store.canUploadDocument(doc.streamId, in: UUID()))
        #expect(try !h.store.canUploadPhoto(photo, in: UUID()))
        try h.store.removeMove(h.reviewMove(), context: h.command())
        #expect(try h.store.eventForUpload(id, in: owner) == nil)
        #expect(try h.store.eventForUpload(doc.id, in: owner) == nil)
        #expect(try !h.store.canUploadDocument(doc.streamId, in: owner))
        #expect(try !h.store.canUploadPhoto(photo, in: owner))
        let root = try #require(try h.store.pendingEnvelopes().first { $0.moveErasure != nil })
        #expect(try h.store.eventForUpload(root.id, in: owner)?.moveErasure?.moveId == h.moveID)
        try h.store.append([root.withRecordedAt(Date())])
        #expect(try h.store.eventForUpload(root.id, in: owner) == nil)
    }

    @Test func largeOutboxKeepsOnlyUnconfirmedIDsAndDisregardsUnrelatedAcknowledgements() async throws {
        let (root, path) = try isolatedStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let db = try HouseholdStore(path: path)
        let probe = try DatabaseQueue(path: path)
        let ids = (0..<251).map { _ in UUID() }
        let hold = UUID()
        let other = UUID()
        try await probe.write { connection in
            for (i, id) in (ids + [hold]).enumerated() {
                try PendingEventDeletionRow(
                    eventId: id.uuidString, subjectId: other.uuidString,
                    createdAt: Date(timeIntervalSince1970: TimeInterval(i)),
                    afterMarkerId: id == hold ? other.uuidString : nil
                ).insert(connection)
            }
        }
        var batches: [[UUID]] = []
        try await HouseholdSyncer.drainEventDeletions(from: db) { group in
            batches.append(group)
            // A delayed answer for the second group must not grant the
            // first group authority to clear it before it has been sent.
            if batches.count == 1 { return Set(group + [hold, ids[100]]) }
            return Set(group).subtracting([ids[100]])
        }
        #expect(batches.map(\.count) == [100, 100, 51])
        #expect(batches.flatMap { $0 } == ids)
        let fresh = try HouseholdStore(path: path)
        #expect(try fresh.readyEventDeletions() == [ids[100]])
        #expect(try Set(fresh.pendingEventDeletions().map(\.eventId)) == [hold, ids[100]])
        try await HouseholdSyncer.drainEventDeletions(from: fresh) { _ in throw MoveErasureError.unavailable }
        #expect(try fresh.readyEventDeletions() == [ids[100]])
        try await HouseholdSyncer.drainEventDeletions(from: fresh) { Set($0) }
        #expect(try fresh.pendingEventDeletions().map(\.eventId) == [hold])
    }
}
