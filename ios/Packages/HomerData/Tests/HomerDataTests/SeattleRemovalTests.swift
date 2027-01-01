import CryptoKit
import Foundation
import HomerContracts
import HomerDomain
import Testing
@testable import HomerData

private let secret = "Orchid sampler"

private extension SeattleTestMove {
    func pair() throws -> (ItemProjection, ItemProjection) {
        try add(secret + "\nLamp")
        return (try #require(try board.items.first { $0.label == secret }), try #require(try board.items.first { $0.label == "Lamp" }))
    }

    func box(_ ids: [UUID], number: Int = 3, label: String? = nil, files: [UUID] = []) throws -> UUID {
        let (id, event) = try BoxCommands.addBox(householdId: householdID, homeId: board.move.originHomeId,
            roomId: roomID, number: number, contentsSummary: label ?? secret, fragile: false,
            captureIds: files, itemIds: ids, context: command())
        try store.append([event])
        return id
    }

    func label(_ boxID: UUID, _ value: String) throws -> EventEnvelope {
        try store.correctBox(householdId: householdID, boxId: boxID, field: .contentsSummary, value: value,
                             previousValue: store.box(id: boxID)?.contentsSummary, context: command())
    }
}

private func contents(_ events: [EventEnvelope]) throws -> String {
    String(decoding: try HomerJSON.encoder.encode(events), as: UTF8.self)
}

private func clean(_ store: HouseholdStore, _ item: UUID) throws {
    #expect(try store.item(id: item) == nil)
    let history = try store.envelopes(streamId: item)
    #expect(history.count == 1)
    guard let first = history.first, case .subjectDeleted(let erased) = first.event else {
        Issue.record("Missing deletion")
        return
    }
    #expect(erased.subjectType == .item && erased.subjectId == item)
    #expect(!((try contents(history)).contains(secret)))
    #expect(!(try contents(store.pendingEnvelopes())).contains(secret))
}

@Suite struct SeattleRemovalTests {
    @Test func reviewProtectsClaimsAndKeepsTheUnselectedPhotos() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let (item, lamp) = try h.pair()
        let survey = try h.capture(Data([1, 7]), point: .survey)
        let unrelated = try h.capture(Data([2, 7]), point: .survey)
        let before = try h.capture(Data([3, 7]), point: .pickup)
        let after = try h.capture(Data([4, 7]), point: .delivery)
        let boxFile = try h.capture(Data([5, 7]), point: .other)
        try h.store.append([ItemCommands.recordObservation(householdId: h.householdID, captureId: survey,
            itemIds: [item.id, lamp.id], custodyPoint: .survey, takenAt: Date(), context: h.command())])
        let packed = try h.act(.task(MoveBoard.packedKey(item.id), done: true))
        let carton = try h.box([item.id, lamp.id], files: [boxFile])
        try h.act(.stage(.pickup))
        let seen = try h.act(.condition(item.id, .item, .loaded, detail: secret, capture: before))
        try h.act(.condition(carton, .box, .loaded, detail: nil, capture: nil))
        try h.act(.stage(.delivery))
        let loss = try h.act(.condition(item.id, .item, .damaged, detail: secret, capture: after))
        try h.act(.condition(lamp.id, .item, .received, detail: nil, capture: nil))
        let first = try h.store.reviewRemoval(of: item)
        #expect(first.reports == 2)
        #expect(first.boxNumbers == [3])
        #expect(Set(first.evidence.map(\.id)) == [survey, before, after, boxFile])
        #expect(Set(first.evidence.filter(\.shared).map(\.id)) == [survey, boxFile])
        #expect(throws: MoveInputError.reference) {
            try h.store.removeItem(first, including: [unrelated], context: h.command())
        }
        let claim = try h.act(.issue(loss, .submitted, remedy: secret, amount: nil))
        let price = try h.act(.lossValues(loss, declared: nil, replacement: .init(amountCents: 33000, currency: "USD"), repair: nil))
        let home = try h.act(.homeItem(.init(type: "move.home_item_recorded", moveId: h.moveID, itemId: item.id,
            roomLabel: "Study", manufacturer: nil, model: nil, serial: secret, purchasedOn: nil, paid: nil,
            receipt: nil, warrantyEndsOn: nil, careOn: nil, careNote: nil)))
        #expect(throws: MoveInputError.reference) {
            try h.store.removeItem(first, including: [before, after], context: h.command())
        }
        #expect(try h.store.item(id: item.id) == item)
        #expect(try h.store.captureExists(captureId: after))
        let review = try h.store.reviewRemoval(of: item)
        #expect(review.privateDetails == 1 && review.issueRecords == 2)
        let original = try h.store.pendingEnvelopes()
        try h.store.removeItem(review, including: [after, before], context: h.command())
        let board = try h.board
        #expect(board.items == [lamp] && board.moving == [lamp])
        #expect(board.settledRooms.flatMap(\.items) == [lamp])
        #expect(board.incidents.isEmpty && board.homeRecords.isEmpty && board.issues.isEmpty && board.lossValues.isEmpty)
        #expect(Set(Reconciliation(board).expected.map(\.id)) == [lamp.id, carton])
        #expect(board.boxes.first?.itemIds == [lamp.id] && board.boxes.first?.contentsSummary == nil)
        #expect(board.boxes.first?.hasReached(.loaded) == true)
        #expect(Set(board.captures.map(\.id)) == [unrelated, survey, boxFile])
        #expect(try Set(h.store.pendingBlobDeletions()) == [before, after])
        #expect(try h.store.observationsRecorded(householdId: h.householdID).first?.itemIds == [lamp.id])
        #expect(!board.done.contains(MoveBoard.packedKey(item.id)))
        let streams: Set = [seen, loss, claim, price, home, item.id, before, after, packed]
        let owed = try Set(h.store.pendingEventDeletions().map(\.eventId))
        #expect(original.filter { streams.contains($0.streamId) }.allSatisfy { owed.contains($0.id) })
        for id in [seen, loss, claim, price, home] {
            let events = try h.store.envelopes(streamId: id)
            #expect(events.count == 1)
            try events.first?.validate()
            if case .subjectDeleted(let v) = events.first?.event { #expect(v.subjectType == .moveEntry) }
            else { Issue.record("Private dependent survived") }
        }
        try clean(h.store, item.id)
        try h.store.append(original + original.reversed())
        try clean(h.store, item.id)
        #expect(try h.board.incidents.isEmpty)
        #expect(throws: MoveInputError.reference) { try h.store.removeItem(review, including: [], context: h.command()) }
    }

    @Test func staleEditsTombstoneFirstAndColdStartDoNotRestorePrivateContent() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let (item, lamp) = try h.pair()
        let id = try h.box([item.id, lamp.id])
        _ = try h.label(id, secret + " & lamp")
        let late = try BoxCommands.correctBox(householdId: h.householdID, boxId: id, field: .contentsSummary,
            value: secret, previousValue: nil, context: h.command())
        let privateEdit = try ItemCommands.correctItem(householdId: h.householdID, itemId: item.id,
            field: .label, value: secret + " twice", previousValue: secret, context: h.command())
        let old = try h.store.pendingEnvelopes()
        let erased = try ItemCommands.deleteItem(householdId: h.householdID, itemId: item.id, context: h.command())
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let path = base.appendingPathComponent("test.sqlite").path
        do {
            let replica = try HouseholdStore(path: path)
            try replica.append(erased + old.reversed() + [privateEdit, late] + old)
            try clean(replica, item.id)
            let box = try #require(try replica.box(id: id))
            #expect(box.itemIds == [lamp.id] && box.contentsSummary == nil)
            let ours = try replica.correctBox(householdId: h.householdID, boxId: id, field: .contentsSummary,
                value: "Bedroom lamp", previousValue: nil, context: h.command())
            #expect(InventoryReferences.reviewedAfter.ids(in: ours) == [item.id])
            try replica.append([late] + old)
            #expect(try replica.box(id: id)?.contentsSummary == "Bedroom lamp")
            #expect(try Set(replica.pendingEventDeletions().map(\.eventId)).isSuperset(of: [late.id, privateEdit.id]))
        }
        let restored = try HouseholdStore(path: path)
        try clean(restored, item.id)
        #expect(try restored.box(id: id)?.itemIds == [lamp.id])
        #expect(try restored.box(id: id)?.contentsSummary == "Bedroom lamp")
        let reversed = try HouseholdStore()
        try reversed.append(Array(restored.pendingEnvelopes().reversed()))
        try clean(reversed, item.id)
        #expect(try restored.box(id: id) == reversed.box(id: id))
    }

    @Test func priorBoxMembershipAndLaterRelabelWithNewInventory() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let (item, lamp) = try h.pair()
        let carton = try h.box([lamp.id], label: "Lamp")
        let other = try h.box([], number: 4, label: "Socks")
        func revise(_ ids: [UUID]) throws {
            let current = try #require(try h.store.box(id: carton))
            let record = try EventEnvelopeBuilder.makeEnvelope(index: 0, householdId: h.householdID,
                streamType: .box, streamId: carton,
                event: .boxContentsRecorded(.init(type: "box.contents_recorded", boxId: carton, itemIds: ids, captureId: nil)),
                actor: .init(kind: .user, id: nil, displayName: nil),
                provenance: EventEnvelopeBuilder.userActionProvenance(context: h.command()).1, proposalId: nil, context: h.command())
            try h.store.saveBoxReview([record], expected: current)
        }
        try revise([item.id, lamp.id])
        _ = try h.label(carton, "Lamp & " + secret)
        try revise([lamp.id])
        _ = try h.label(carton, "Only lamp")
        let review = try h.store.reviewRemoval(of: item)
        #expect(review.boxNumbers == [3])
        try h.store.removeItem(review, including: [], context: h.command())
        try clean(h.store, item.id)
        #expect(try h.store.box(id: carton)?.contentsSummary == nil)
        #expect(try h.store.box(id: other)?.contentsSummary == "Socks")
        #expect(throws: MoveInputError.reference) { try revise([item.id]) }
        let session = try BoxPackingSession(board: h.board, boxID: carton)
        var choice = session.startReview()
        choice.itemIDs = [lamp.id]
        let events = try session.confirm(choice, on: h.board, reviewedWarnings: true, context: h.command())
        try h.store.saveBoxReview(events, expected: session.box)
        #expect(try h.store.box(id: carton)?.contentsSummary == "Lamp")
        try h.store.removeItem(h.store.reviewRemoval(of: lamp), including: [], context: h.command())
        #expect(try h.store.box(id: carton)?.contentsSummary == nil)
        #expect(try h.store.box(id: carton)?.itemIds == [])
        #expect(try h.store.box(id: other)?.contentsSummary == "Socks")
        #expect(try !contents(h.store.envelopes(streamId: carton)).contains("Lamp"))
    }
}

extension SeattleRemovalTests {
    @Test func derivedComparisonsArePurgedAndCannotBeReplayedButOriginalQuoteSurvives() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let (item, lamp) = try h.pair()
        let doc = try DocumentCommands.recordDocumentReceived(householdId: h.householdID, moveId: h.moveID,
            sha256: String(repeating: "a", count: 64), pageCount: 1, byteCount: 230, channel: .fileImport,
            receivedAt: Date(), context: h.command())
        try h.store.append([doc])
        func comparison(_ line: ItemProjection, basis: Set<UUID>?) throws -> EventEnvelope {
            let analysis = QuoteAnalysis(inventoryComparison: .init(matched: [],
                missing: [.init(label: line.label, category: line.category, householdQuantity: 1, quotedQuantity: 0)],
                extra: [], quotedBoxCount: 0, estimatedBoxCount: 0), flags: [], checkNotes: [], costRange: nil)
            return try #require(try DocumentCommands.commitQuoteAnalysisIfChanged(householdId: h.householdID,
                documentId: doc.streamId, analysis: analysis, previousAnalysis: nil, inventoryIDs: basis, context: h.command()))
        }
        let pre = try comparison(item, basis: nil)
        let now = try comparison(item, basis: [item.id, lamp.id])
        try h.store.append([pre, now])
        let review = try h.store.reviewRemoval(of: item)
        #expect(review.comparisons == 1)
        try h.store.removeItem(review, including: [], context: h.command())
        #expect(try h.store.document(id: doc.streamId)?.analysis == nil)
        let replacement = try comparison(lamp, basis: [lamp.id])
        try h.store.append([replacement, pre, now, try comparison(item, basis: [item.id])])
        #expect(try h.store.envelopes(streamId: doc.streamId).map(\.id) == [doc.id, replacement.id])
        #expect(try h.store.document(id: doc.streamId)?.analysis?.inventoryComparison?.missing.first?.label == "Lamp")
        try clean(h.store, item.id)
    }

    @Test func discardedSuggestionCannotReturnFromAStaleScreen() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let capture = try h.capture(Data([9, 9]), point: .survey)
        let stamp = Date()
        func proposed(_ name: String) -> InventoryProposal.Candidate {
            .init(id: UUID(), label: name, category: .decor, quantity: 1, quantityIsEstimate: false,
                volume: .init(lowCuFt: 1, highCuFt: 2, confidence: 0.8, method: "fixture"),
                weight: .init(lowLb: 1, highLb: 5, confidence: 0.8, method: "fixture"),
                dimensionRange: nil, seenIn: [.init(imageIndex: 0, boundingBox: nil)], fragile: true, disassemblyNotes: nil,
                confidence: 0.9, plausible: true, implausibilityReason: nil, duplicateOfCandidateIds: [], status: .pending,
                committedItemId: nil)
        }
        let batch = try InventoryProposal(id: UUID(), householdId: h.householdID, homeId: h.board.move.originHomeId,
            roomId: h.roomID, task: "inventory_from_capture", model: "fixture", runId: UUID(), roomNotes: "Contains " + secret,
            images: [.init(index: 0, captureId: capture, takenAt: stamp)], candidates: [proposed(secret), proposed("Picture")],
            createdAt: stamp)
        try h.store.saveInventoryProposal(batch)
        let candidate = batch.candidates[0]
        func confirm() throws -> (InventoryProposal, [EventEnvelope], UUID) {
            let (id, event) = try ItemCommands.confirmItem(householdId: h.householdID, homeId: batch.homeId, roomId: batch.roomId,
                label: candidate.label, category: candidate.category, quantity: 1, quantityIsEstimate: false,
                volume: candidate.volume, weight: candidate.weight, dimensionRange: nil, fragile: true, disassemblyNotes: nil,
                modelProvenance: InventoryProvenanceBuilder.provenance(for: candidate, proposal: batch),
                proposalId: batch.id, context: h.command())
            var updated = batch
            updated.candidates[0].committedItemId = id
            updated.candidates[0].status = .confirmed
            let observation = try ItemCommands.recordObservation(householdId: h.householdID, captureId: capture,
                itemIds: [id], custodyPoint: .survey, takenAt: stamp, context: h.command())
            return (updated, [event, observation], id)
        }
        let (next, events, itemID) = try confirm()
        try h.store.saveReview(next, replacing: batch, committing: events)
        let duplicate = try confirm()
        #expect(throws: MoveInputError.reference) {
            try h.store.saveReview(duplicate.0, replacing: batch, committing: duplicate.1)
        }
        let item = try #require(try h.store.item(id: itemID))
        let review = try h.store.reviewRemoval(of: item)
        #expect(review.pendingSuggestions == 1 && review.suggestionBatches == 1)
        #expect(review.evidence.first?.shared == true)
        try h.store.removeItem(review, including: [], context: h.command())
        #expect(try h.store.allInventoryProposals(roomId: h.roomID).isEmpty)
        #expect(throws: MoveInputError.reference) { try h.store.saveInventoryProposal(batch) }
        #expect(throws: MoveInputError.reference) { try h.store.saveInventoryProposal(next) }
        #expect(throws: MoveInputError.reference) {
            try h.store.saveReview(duplicate.0, replacing: batch, committing: duplicate.1)
        }
        #expect(try h.store.captureExists(captureId: capture))
        #expect(try h.store.observationsRecorded(householdId: h.householdID).isEmpty)
        #expect(try h.board.items.isEmpty)
        try clean(h.store, itemID)
    }

    @Test func aLateDeviceCannotReintroduceClaimsOrLabelsAndCloudDeletesRetry() async throws {
        let cloud = InMemoryCloud()
        let h = try SeattleTestMove(HouseholdStore())
        let store = try HouseholdStore()
        func syncer(_ data: HouseholdStore) throws -> HouseholdSyncer {
            try HouseholdSyncer(store: data, transport: InMemorySyncTransport(cloud: cloud),
                keyStore: InMemoryHouseholdKeyStore(), blobStore: makeTestBlobStore(), documentBlobStore: makeTestDocumentBlobStore())
        }
        let left = try syncer(h.store), right = try syncer(store)
        let (item, lamp) = try h.pair()
        let carton = try h.box([item.id, lamp.id])
        try h.act(.stage(.delivery))
        try await left.syncOnce()
        try await right.syncOnce()
        let stale = try #require(try store.moveBoard(id: h.moveID))
        let itemEvent = try #require(try store.envelopes(streamId: item.id).first)
        cloud.simulateDeletionNeverConfirms(id: itemEvent.id)
        try h.store.removeItem(h.store.reviewRemoval(of: item), including: [], context: h.command())
        try await left.syncOnce()
        #expect(try h.store.pendingEventDeletions().map(\.eventId) == [itemEvent.id])
        #expect(await left.status == .syncing)

        let device = UUID(), clock = HLCGenerator()
        func cmd() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
        let staleLabel = try store.correctBox(householdId: h.householdID, boxId: carton, field: .contentsSummary,
            value: "Fragile " + secret, previousValue: secret, context: cmd())
        let damage = try stale.record(.condition(item.id, .item, .damaged, detail: secret, capture: nil), context: cmd())
        try store.append([damage])
        let second = try #require(try store.moveBoard(id: h.moveID))
        let request = try second.record(.issue(damage.streamId, .open, remedy: secret, amount: nil), context: cmd())
        try store.append([request])
        try await right.syncOnce()
        try await left.syncOnce()
        cloud.simulateDeletionNeverConfirms(id: itemEvent.id, false)
        try await right.syncOnce()
        try await left.syncOnce()
        try await right.syncOnce()
        let fresh = try HouseholdStore()
        try await syncer(fresh).syncOnce()
        for db in [h.store, store, fresh] {
            try clean(db, item.id)
            #expect(try db.box(id: carton)?.contentsSummary == nil)
            #expect(try db.box(id: carton)?.itemIds == [lamp.id])
            #expect(try db.moveBoard(id: h.moveID)?.incidents.isEmpty == true)
            #expect(try db.envelopes(streamId: damage.streamId).count == 1)
            #expect(try db.envelopes(streamId: request.streamId).count == 1)
            #expect(try !contents(db.envelopes(streamId: carton)).contains(secret))
        }
        let remote = try await InMemorySyncTransport(cloud: cloud).downloadNewEnvelopes()
        #expect(!Set(remote.map(\.id)).contains(itemEvent.id))
        #expect(Set(remote.map(\.id)).isDisjoint(with: [damage.id, request.id, staleLabel.id]))
        #expect(try !contents(remote).contains(secret))
    }
}

extension SeattleRemovalTests {
    @Test func surveySelectionIsExactExcludesTruckEvidenceAndExpiresOnRemoval() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let (item, _) = try h.pair()
        let room = try #require(try h.board.rooms.first)
        let photos = try (1...12).map { try h.capture(Data([UInt8($0), 12]), point: .survey) }
        let pickup = try h.capture(Data([92, 12]), point: .pickup)
        let filename = try h.capture(Data([93, 12]), point: .other)
        try h.store.append([ItemCommands.recordObservation(householdId: h.householdID, captureId: photos[2],
            itemIds: [item.id], custodyPoint: .survey, takenAt: Date(), context: h.command())])
        let review = try h.store.scanReview(room: room, moveID: h.moveID)
        #expect(review.photos.count == 12 && review.used.contains(photos[2]))
        #expect(throws: MoveInputError.reference) { try review.choose([], includeMeasurement: false) }
        #expect(throws: MoveInputError.reference) { try review.choose(Set(photos), includeMeasurement: false) }
        #expect(throws: MoveInputError.reference) { try review.choose([photos[0]], includeMeasurement: true) }
        #expect(throws: MoveInputError.reference) { try review.choose([pickup, photos[1]], includeMeasurement: false) }
        #expect(throws: MoveInputError.reference) { try review.choose([filename], includeMeasurement: false) }
        let chosen: Set<UUID> = [photos[1], photos[2]]
        let scan = try review.choose(chosen, includeMeasurement: false)
        #expect(Set(scan.images.map(\.id)) == chosen && scan.measured == nil)
        try h.store.checkScan(scan)
        func proposal(_ scan: InventoryScan) -> InventoryProposal {
            .init(id: UUID(), householdId: h.householdID, homeId: room.homeId, roomId: h.roomID,
                task: "inventory_from_capture", model: "fixture", runId: UUID(), roomNotes: secret,
                images: scan.images.enumerated().map { .init(index: $0.offset, captureId: $0.element.id, takenAt: $0.element.takenAt) },
                candidates: [], createdAt: Date())
        }
        let draft = proposal(scan)
        let different = try review.choose([photos[0]], includeMeasurement: false)
        #expect(throws: MoveInputError.reference) { try h.store.saveScan(different, suggestion: draft) }
        try h.store.saveScan(scan, suggestion: draft)
        let removal = try h.store.reviewRemoval(of: item)
        #expect(removal.suggestionBatches == 1)
        try h.store.removeItem(removal, including: [], context: h.command())
        #expect(try h.store.allInventoryProposals(roomId: room.id).isEmpty)
        #expect(throws: MoveInputError.reference) { try h.store.checkScan(scan) }
        #expect(throws: MoveInputError.reference) { try h.store.saveScan(scan, suggestion: proposal(scan)) }
        let fresh = try h.store.scanReview(room: room, moveID: h.moveID)
        #expect(fresh.sensitive.contains(photos[2]))
        let next = try fresh.choose([photos[0]], includeMeasurement: false)
        try h.store.saveScan(next, suggestion: proposal(next))
        try h.store.append(Commands.deleteCapture(householdId: h.householdID, captureId: photos[0], context: h.command()))
        #expect(throws: MoveInputError.reference) { try h.store.saveScan(next, suggestion: proposal(next)) }
        #expect(throws: MoveInputError.reference) { try h.store.scanReview(room: room, moveID: UUID()) }
    }
}

extension SeattleRemovalTests {
    @Test func aRemovalMustAddressTheRightFileStreamAndHousehold() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let (item, _) = try h.pair()
        let photo = try h.capture(Data([27, 22]), point: .survey)
        let keys = InMemoryHouseholdKeyStore()
        try keys.store(SymmetricKey(size: .bits256), householdId: h.householdID)
        let images = try makeTestBlobStore(keyStore: keys)
        let docs = try makeTestDocumentBlobStore(keyStore: keys)
        try images.encryptAndSave(plaintext: Data([27, 22]), householdId: h.householdID, captureId: photo)
        let (actor, source) = EventEnvelopeBuilder.userActionProvenance(context: h.command())
        let fake = try EventEnvelopeBuilder.makeEnvelope(index: 0, householdId: h.householdID, streamType: .item, streamId: item.id,
            event: .subjectDeleted(.init(type: "subject.deleted", subjectType: .capture, subjectId: photo)),
            actor: actor, provenance: source, proposalId: nil, context: h.command())
        let other = try Commands.deleteCapture(householdId: UUID(), captureId: photo, context: h.command())
        let invalid = try ItemCommands.deleteItem(householdId: UUID(), itemId: item.id, context: h.command())
        let wrong = try ItemCommands.deleteItem(householdId: h.householdID, itemId: photo, context: h.command())
        let all = [fake] + other + invalid + wrong
        try h.store.append(all)
        for envelope in all {
            try BlobTombstonePurge.purge(for: envelope, in: h.store, blobStore: images, documentBlobStore: docs)
        }
        #expect(try h.store.item(id: item.id) == item)
        #expect(try h.store.captureExists(captureId: photo))
        #expect(try h.store.pendingEventDeletions().isEmpty)
        #expect(images.hasLocalFile(captureId: photo))
        let deletion = try Commands.deleteCapture(householdId: h.householdID, captureId: photo, context: h.command())
        try h.store.append(deletion)
        try BlobTombstonePurge.purge(for: deletion[0], in: h.store, blobStore: images, documentBlobStore: docs)
        #expect(!images.hasLocalFile(captureId: photo))
    }
}
