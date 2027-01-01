#if DEBUG
import CoreGraphics
import CryptoKit
import Foundation
import GRDB
import HomerContracts
import HomerDomain
import ImageIO
import Testing

@testable import HomerData

private let guidedDay = Date(timeIntervalSince1970: 1_766_000_000)
private typealias Sample = WalkthroughKeyframeBuffer.Keyframe

extension OfflineHouse {
    var roomTestQueue: DatabaseQueue {
        get throws { try DatabaseQueue(path: folder.appendingPathComponent("HouseholdDatabase/household.sqlite").path) }
    }
    var guidedRoom: WalkthroughRoom {
        get throws {
            let place = try #require(
                try store.rooms(homeId: household.board.move.originHomeId)
                    .first { $0.id == household.roomID })
            return try store.walkthroughRoom(place, moveID: move)
        }
    }
    func sample(_ number: Int) throws -> WalkthroughKeyframeBuffer.Keyframe {
        let bytes = NSMutableData()
        let context = try #require(
            CGContext(
                data: nil, width: 200, height: 300, bitsPerComponent: 8,
                bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(red: 0.3, green: 0.6, blue: CGFloat(number) / 10, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 200, height: 300))
        let picture = try #require(context.makeImage())
        let writer = try #require(CGImageDestinationCreateWithData(bytes, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(
            writer, picture,
            [
                kCGImagePropertyGPSDictionary: [
                    kCGImagePropertyGPSLatitude: 47.1, kCGImagePropertyGPSLatitudeRef: "N",
                ],
                kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFArtist: "Fictional household"],
            ] as CFDictionary)
        guard CGImageDestinationFinalize(writer) else { throw GuidedIssue.frame }
        return .init(id: UUID(), jpegData: bytes as Data, takenAt: guidedDay.addingTimeInterval(TimeInterval(number)))
    }
    func guided(
        _ names: [String] = ["Bench", "Lamp", "Cabinet"], firstShared: Bool = false,
        brokenSecond: Bool = false
    ) throws -> GuidedReview {
        let basis = try guidedRoom
        let sharing = WalkthroughRoom.Sharing(itemNames: true)
        var session = try basis.start(sharing, files: files.captures)
        let first = try sample(0)
        let second = brokenSecond ? Sample(id: UUID(), jpegData: Data([1, 2, 3]), takenAt: guidedDay) : try sample(1)
        let memory = [first.id: first, second.id: second]
        for (i, name) in names.enumerated() {
            let frame = i == 0 || firstShared ? first : second
            session = WalkthroughSessionEngine.addFrame(
                session, data: frame.jpegData.base64EncodedString(), keyframeId: frame.id)
            let step = try #require(
                WalkthroughSessionEngine.beginStep(
                    session,
                    now: guidedDay.addingTimeInterval(3.0 * Double(i))))
            let proposed = WalkthroughStep.ProposeItem(
                ref: "proposed-\(i)", label: name, category: .furniture, quantity: 1,
                quantityIsEstimate: false, volume: .init(lowCuFt: 1, highCuFt: 2, confidence: 0.7, method: "sample"),
                weight: .init(lowLb: 3, highLb: 5, confidence: 0.5, method: "sample"), dimensionRange: nil,
                fragile: false, disassemblyNotes: nil, confidence: 0.9, basis: .seen, basisReason: nil,
                frameReference: .init(
                    frameIndex: 0, boundingBox: .init(x: 0.05 * Double(i), y: 0.1, width: 0.2, height: 0.3)),
                refines: nil)
            session = WalkthroughSessionEngine.applyStepResult(
                step.session,
                output: .init(actions: [
                    .proposeItem(proposed),
                    .roomStatus(.init(coverage: .partial, remainingAreas: [], summary: "Private whole room")),
                ]),
                keyframeIdsByFrameIndex: step.request.keyframeIdsByFrameIndex)
        }
        return try basis.review(session: session, sharing: sharing, frames: memory)
    }
    fileprivate func fileNames() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent("CaptureBlobs").path).sorted()
    }
    fileprivate func afterRestart() throws -> HouseholdStorage { try HouseholdStorage(root: folder, keyStore: keys) }
    fileprivate func save(_ review: GuidedReview, _ choice: GuidedInventory.Selection = .batch) async throws
        -> GuidedReview
    {
        try await store.confirmGuided(
            review, choosing: review.inventory.preview(choice),
            files: files.captures, context: household.command())
    }
    func noNewData(_ before: Set<UUID>) throws {
        #expect(try Set(store.pendingEnvelopes().map(\.id)) == before)
        let reload = try afterRestart().store
        #expect(try reload.allInventoryProposals(roomId: household.roomID).isEmpty)
        #expect(try reload.captures(roomId: household.roomID).isEmpty)
        #expect(try reload.items(roomId: household.roomID).isEmpty)
        #expect(try reload.pendingBlobUploads().isEmpty)
        #expect(try fileNames().isEmpty)
    }
}

@Suite struct GuidedSaveTests {
    @Test func rejectEditAndCancelHaveNoSideEffectsAndOnlySelectedInformationSurvives() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let before = try Set(h.store.pendingEnvelopes().map(\.id))
        var draft = try h.guided(["Bench", "Spare chair", "Toy cart", "Toy cart"])
        let ids = draft.inventory.pending.map(\.id)
        try draft.edit(ids[1], label: "Will stay here", category: .furniture, quantity: 3, notes: nil)
        try draft.resolve(ids[2], into: ids[3], as: .same)
        try draft.skip(ids[1])
        try h.noNewData(before)
        let pause = try h.store.onlineSettings()
        _ = try h.store.setOnlinePaused(true, from: pause)
        let after = try await h.save(draft, .single(ids[0], keepPhoto: true))
        #expect(after.inventory.pending.count == 1)
        #expect(after.inventory.saved.count == 1)
        #expect(after.inventory.skippedCount == 2)
        let reload = try h.afterRestart()
        let batches = try reload.store.allInventoryProposals(roomId: h.household.roomID)
        let saved = try #require(batches.first)
        #expect(batches.count == 1 && saved.roomNotes == nil)
        #expect(saved.candidates.map(\.label) == ["Bench"])
        let room = h.household.roomID
        #expect(try reload.store.items(roomId: room).map(\.label) == ["Bench"])
        let metadata = String(decoding: try HomerJSON.encoder.encode(saved), as: UTF8.self)
        let sent = String(decoding: try HomerJSON.encoder.encode(reload.store.pendingEnvelopes()), as: UTF8.self)
        for privateText in [
            "Private whole room", "Spare chair", "Toy cart", "Will stay here", ids[1].uuidString, ids[3].uuidString,
        ] {
            #expect(!metadata.contains(privateText) && !sent.contains(privateText))
        }
        let stills = try reload.store.captures(roomId: room)
        let still = try #require(stills.first)
        #expect(stills.count == 1)
        #expect(still.takenAt == guidedDay)
        #expect(still.custodyPoint == .survey && still.moveId == h.move)
        #expect(try reload.store.pendingBlobUploads().map(\.captureId) == [still.id])
        let clear = try #require(try reload.captures.reviewedImage(still))
        let encrypted = try #require(try reload.captures.loadCiphertext(captureId: still.id))
        #expect(clear != encrypted)
        let source = try #require(CGImageSourceCreateWithData(clear as CFData, nil))
        let tags = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]
        #expect(tags?[kCGImagePropertyGPSDictionary as String] == nil)
        #expect(clear.range(of: Data("Fictional household".utf8)) == nil)
        let observations = try reload.store.observationsRecorded(householdId: h.owner)
        #expect(observations.count == 1)
        #expect(observations.first?.captureId == still.id && observations.first?.takenAt == guidedDay)
        #expect(try h.fileNames() == [still.id.uuidString + ".blob"])
    }

    @Test func onePhotoCanBeUsedTwiceAcrossDecisionsWithoutALateReupload() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let value = try h.guided(["Chair", "Table"], firstShared: true)
        let ids = value.inventory.pending.map(\.id)
        let first = try await h.save(value, .single(ids[0], keepPhoto: true))
        let image = try #require(first.inventory.proposal.images.first)
        let bytes = try #require(try h.files.captures.loadCiphertext(captureId: image.captureId))
        try h.store.markBlobUploaded(captureId: image.captureId)
        let second = try await h.save(first)
        #expect(second.inventory.pending.isEmpty)
        #expect(second.inventory.saved.count == 2)
        #expect(try h.fileNames().count == 1)
        #expect(try h.store.pendingBlobUploads().isEmpty)
        #expect(try h.files.captures.loadCiphertext(captureId: image.captureId) == bytes)
        let rows = try h.store.observationsRecorded(householdId: h.owner)
        #expect(rows.count == 2)
        #expect(rows.allSatisfy { $0.captureId == image.captureId && $0.takenAt == guidedDay })
        #expect(Set(rows.flatMap(\.itemIds)) == Set(second.inventory.saved.compactMap(\.committedItemId)))
        let fresh = try h.afterRestart().store
        #expect(try fresh.captures(roomId: h.household.roomID).count == 1)
        let stored = try #require(try fresh.inventoryProposal(roomId: h.household.roomID))
        #expect(stored.images.count == 1 && stored.candidates.count == 2)
        let boxes = stored.candidates.compactMap { $0.seenIn.first?.boundingBox }
        #expect(boxes.count == 2 && boxes.first != boxes.last)
    }
    @Test func conflictingHouseholdKeysProtectPicturesWithoutLosingManualChoices() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let before = try Set(h.store.pendingEnvelopes().map(\.id))
        let review = try h.guided(["Bookcase"])
        let line = try #require(review.inventory.pending.first)
        let other = InMemoryHouseholdKeyStore()
        #expect(throws: HouseholdKeyConflict.self) {
            try h.keys.store(other.keyCreatingIfNeeded(householdId: h.owner), householdId: h.owner)
        }
        await #expect(throws: GuidedIssue.keyConflict) { try await h.save(review) }
        try h.noNewData(before)
        let saved = try await h.save(review, .single(line.id, keepPhoto: false))
        #expect(saved.inventory.saved.map(\.label) == ["Bookcase"])
        #expect(try h.store.captures(roomId: h.household.roomID).isEmpty)
        #expect(try h.fileNames().isEmpty)
    }

    @Test func oneDamagedInputDoesNotKeepAnEarlierImageOrBlockAManualChoice() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let before = try Set(h.store.pendingEnvelopes().map(\.id))
        let draft = try h.guided(["Chest", "Chest of drawers"], brokenSecond: true)
        await #expect(throws: GuidedIssue.frame) { try await h.save(draft) }
        try h.noNewData(before)
        let id = try #require(draft.inventory.pending.last?.id)
        let next = try await h.save(draft, .single(id, keepPhoto: false))
        #expect(next.inventory.saved.first?.evidenceMissing == true)
        #expect(try h.store.items(roomId: h.household.roomID).map(\.label) == ["Chest of drawers"])
        #expect(try h.store.captures(roomId: h.household.roomID).isEmpty)
        #expect(try h.store.pendingBlobUploads().isEmpty)
        #expect(try h.store.observationsRecorded(householdId: h.owner).isEmpty)
        #expect(try h.fileNames().isEmpty)
    }

    @Test func simulatedDatabaseFailuresKeepTheBatchRetryable() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let before = try Set(h.store.pendingEnvelopes().map(\.id))
        let draft = try h.guided()
        let queue = try h.roomTestQueue
        // The last case fires on the second published encrypted file.
        for stop in [
            "AFTER INSERT ON captures", "AFTER INSERT ON items",
            "AFTER INSERT ON events WHEN NEW.type = 'observation.recorded'",
            "AFTER DELETE ON guidedFiles WHEN (SELECT count(*) FROM guidedFiles) = 0 AND EXISTS (SELECT 1 FROM items)",
        ] {
            try await queue.write { db in
                try db.execute(sql: "CREATE TRIGGER refuse_live \(stop) BEGIN SELECT RAISE(ABORT, 'Stop'); END;")
            }
            await #expect(throws: DatabaseError.self) { try await h.save(draft) }
            try await queue.write { db in try db.execute(sql: "DROP TRIGGER refuse_live") }
            #expect(try h.fileNames().isEmpty)
            #expect(try await queue.read { try GuidedFile.fetchCount($0) } == 0)
            try h.noNewData(before)
        }
        let next = try await h.save(draft)
        #expect(next.inventory.saved.count == 3)
        #expect(try h.fileNames().count == 2)
        #expect(try h.store.pendingBlobUploads().count == 2)
        #expect(try h.store.observationsRecorded(householdId: h.owner).count == 2)
    }

    @Test func launchClearsAnInterruptedPreparationAndLeavesOtherFilesAlone() throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let db = try h.roomTestQueue
        let draft = try h.guided()
        let batch = try h.store.prepareGuided(
            draft, choosing: draft.inventory.preview(.batch),
            files: h.files.captures, context: h.household.command())
        let one = try #require(batch.media.first)
        let two = try #require(batch.media.last)
        let unrelated = UUID()
        let extra = Data("Unrelated ciphertext placeholder".utf8)
        try h.files.captures.saveDownloadedCiphertext(extra, captureId: unrelated)
        try db.write { sql in
            for file in batch.media { try GuidedFile(file).reserve(in: h.files.captures, db: sql) }
        }
        // Model a kill just after the first disk write and an unrelated
        // file occupying the second reserved slot before recovery.
        try h.files.captures.saveDownloadedCiphertext(one.bytes, captureId: one.id)
        try h.files.captures.saveDownloadedCiphertext(extra, captureId: two.id)
        #expect(try db.read { try GuidedFile.fetchCount($0) } == 2)
        let again = try h.afterRestart()
        #expect(try again.captures.loadCiphertext(captureId: one.id) == nil)
        #expect(try again.captures.loadCiphertext(captureId: two.id) == extra)
        #expect(try again.captures.loadCiphertext(captureId: unrelated) == extra)
        #expect(try again.store.captures(roomId: h.household.roomID).isEmpty)
        #expect(try again.store.pendingBlobUploads().isEmpty)
        #expect(try db.read { try GuidedFile.fetchCount($0) } == 0)
    }

    @Test func cleanupInterruptedByAnInaccessiblePathRetriesOnRecovery() throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let db = try h.roomTestQueue
        let draft = try h.guided(["Rocking chair"])
        let batch = try h.store.prepareGuided(
            draft, choosing: draft.inventory.preview(.batch),
            files: h.files.captures, context: h.household.command())
        let file = try #require(batch.media.first)
        try db.write { sql in try GuidedFile(file).reserve(in: h.files.captures, db: sql) }
        let path = h.files.captures.fileURL(captureId: file.id)
        let manager = FileManager.default
        try manager.createDirectory(at: path, withIntermediateDirectories: false)
        #expect(throws: (any Error).self) { try h.store.recoverGuidedFiles(h.files.captures) }
        #expect(try db.read { try GuidedFile.fetchCount($0) } == 1)
        try manager.removeItem(at: path)
        try h.files.captures.saveDownloadedCiphertext(file.bytes, captureId: file.id)
        let again = try h.afterRestart()
        #expect(!again.captures.hasLocalFile(captureId: file.id))
        #expect(try db.read { try GuidedFile.fetchCount($0) } == 0)
    }

    @Test func changesOnAnotherPhoneStopBothFurtherUploadsAndReview() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        try h.household.add("2 x Dining chair")
        let draft = try h.guided(["Lamp", "DINING CHAIR"])
        let scope = draft.basis
        #expect(scope.known.count == 1)
        #expect(scope.known[0].quantity == 2 && scope.known[0].status == .confirmed)
        #expect(scope.known[0].ref == "prior-0")
        #expect(draft.inventory.lines.last?.existing.count == 1)
        let access = try h.store.authorizeOnline(
            .walkthrough(room: scope.room, measurement: nil, basis: scope),
            householdID: h.owner, moveID: h.move)
        try access.check()
        let prepared = try h.store.prepareGuided(
            draft, choosing: draft.inventory.preview(.batch),
            files: h.files.captures, context: h.household.command())
        let mirror = try HouseholdStore()
        try mirror.append(h.store.allEnvelopes(householdId: h.owner))
        let current = try #require(mirror.items(roomId: h.household.roomID).first)
        let device = UUID()
        let clock = HLCGenerator()
        try h.store.append([
            try ItemCommands.correctItem(
                householdId: h.owner, itemId: current.id, field: .label,
                value: "Kitchen chair", previousValue: current.label,
                context: .init(deviceId: device, hlcGenerator: clock))
        ])
        #expect(throws: OnlineAccessError.changed) { try access.check() }
        try h.store.append([
            try ItemCommands.correctItem(
                householdId: h.owner, itemId: current.id, field: .label,
                value: current.label, previousValue: "Kitchen chair",
                context: .init(deviceId: device, hlcGenerator: clock))
        ])
        #expect(try h.guidedRoom.items == scope.items)
        #expect(throws: OnlineAccessError.changed) { try access.check() }
        let queue = try h.roomTestQueue
        #expect(throws: GuidedIssue.changed) { try prepared.save(files: h.files.captures, queue: queue) }
        await #expect(throws: GuidedIssue.changed) { try await h.save(draft) }
        #expect(try h.fileNames().isEmpty)
        #expect(try h.store.pendingBlobUploads().isEmpty)
        #expect(try h.store.items(roomId: h.household.roomID).count == 1)
    }
    @Test func secondSaveFromTheSameReviewCannotAttachAfterDeletionOrRetry() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let review = try h.guided()
        let first = try #require(review.inventory.pending.first?.id)
        let choice = GuidedInventory.Selection.single(first, keepPhoto: true)
        let current = try await h.save(review, choice)
        let initial = try h.fileNames()
        await #expect(throws: GuidedIssue.changed) { try await h.save(review, choice) }
        #expect(try h.fileNames() == initial)
        let batch = try h.store.pendingEnvelopes()
        let deletion = try h.store.reviewMoveRemoval(h.move, in: h.owner)
        try h.store.removeMove(deletion, context: h.household.command())
        try h.store.append(batch.reversed())
        await #expect(throws: GuidedIssue.changed) { try await h.save(current) }
        #expect(try h.store.allInventoryProposals(roomId: h.household.roomID).isEmpty)
        #expect(try h.store.pendingBlobUploads().isEmpty)
        _ = try h.sync.clearRemovedFiles()
        #expect(try h.fileNames().isEmpty)
        #expect(try h.store.items(roomId: h.household.roomID).isEmpty)
    }

    @Test func aSecondCallerCannotRaceTheSameReview() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let draft = try h.guided()
        let successes = await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<3 {
                group.addTask { (try? await h.save(draft)) != nil }
            }
            var count = 0
            for await saved in group where saved { count += 1 }
            return count
        }
        #expect(successes == 1)
        #expect(try h.store.items(roomId: h.household.roomID).count == 3)
        #expect(try h.store.pendingBlobUploads().count == 2)
        #expect(try h.fileNames().count == 2)
        let writer = try h.roomTestQueue
        #expect(try await writer.read { try GuidedFile.fetchCount($0) } == 0)
    }

    @Test func cancellationPreventsImageProcessing() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let draft = try h.guided()
        let before = try Set(h.store.pendingEnvelopes().map(\.id))
        let attempt = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await h.save(draft)
        }
        await #expect(throws: CancellationError.self) { try await attempt.value }
        try h.noNewData(before)
    }

    @Test func aGuidedMeasurementIsLinkedBackToItsOriginalBatch() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let place = try h.guidedRoom.room
        let event = try #require(
            try Commands.addCapture(
                householdId: h.owner, homeId: place.homeId, roomId: place.id,
                moveId: h.move, mediaType: .roomplanSummary, widthPx: nil, heightPx: nil, byteCount: 100,
                sha256: String(repeating: "a", count: 64),
                takenAt: guidedDay, custodyPoint: .survey, source: .roomplanScan, context: h.household.command()
            ).first)
        try h.store.append([event])
        let measured = InventoryProposal.Candidate(
            id: UUID(), label: "Storage", category: .furniture, quantity: 1, quantityIsEstimate: false,
            volume: .init(lowCuFt: 40, highCuFt: 45, confidence: 0.7, method: "roomplan_scan"),
            weight: .init(lowLb: 10, highLb: 100, confidence: 0.3, method: "heuristic"), dimensionRange: nil,
            seenIn: [],
            fragile: false, disassemblyNotes: nil, confidence: 0.8, plausible: true, implausibilityReason: nil,
            duplicateOfCandidateIds: [], status: .pending, committedItemId: nil, origin: .measured,
            sourceCaptureId: event.streamId)
        var pending = measured
        pending.label = "Keep the earlier photo corrections"
        let initial = InventoryProposal(
            id: UUID(), householdId: h.owner, homeId: place.homeId, roomId: place.id, task: "roomplan_scan",
            model: "roomplan", runId: UUID(), roomNotes: "Prior room", images: [], candidates: [pending],
            createdAt: guidedDay, roomPlanCaptureId: event.streamId)
        try h.store.saveInventoryProposal(initial)
        let draft = try h.guided(["Storage"])
        #expect(draft.inventory.pending.count == 2)
        #expect(draft.basis.known.first?.status == .measured)
        #expect(draft.inventory.lines.allSatisfy { !$0.ready })
        let next = try await h.save(draft, .single(measured.id, keepPhoto: true))
        let saved = try #require(next.inventory.saved.first)
        #expect(saved.sourceCaptureId == event.streamId)
        let itemID = try #require(saved.committedItemId)
        let item = try #require(try h.store.item(id: itemID))
        #expect(item.currentVolume?.confidence == 0.7)
        #expect(item.currentWeight == measured.weight)
        #expect(item.currentWeight?.confidence == 0.3)
        #expect(item.currentWeight?.method == "heuristic")
        let latest = try #require(try h.store.allInventoryProposals(roomId: place.id).first { $0.id == initial.id })
        #expect(latest.candidates.first?.status == .confirmed)
        #expect(latest.candidates.first?.committedItemId == saved.committedItemId)
        #expect(latest.roomNotes == "Prior room")
        #expect(try h.guidedRoom.pendingMeasurements.isEmpty)
        #expect(try h.store.pendingBlobUploads().isEmpty)
        #expect(try h.fileNames().isEmpty)
        let second = try h.guided(["Table"])
        let stale = try h.guided(["Chair"])
        let records = try Commands.deleteCapture(
            householdId: h.owner, captureId: event.streamId, context: h.household.command())
        try h.store.append(records)
        await #expect(throws: GuidedIssue.changed) { try await h.save(second) }
        await #expect(throws: GuidedIssue.changed) { try await h.save(stale) }
    }

    @Test func chooseStoredLabelsAndGeometryIndependentlyWithoutSharingTheRoomName() throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let place = try h.guidedRoom.room
        try h.household.add("2 x Dining chair")
        let summary = RoomPlanSummary(
            dimensions: .init(widthFt: 13, lengthFt: 16, wallHeightFt: 9),
            surfaces: [], objects: [])
        let context = h.household.command()
        let photo = DeterministicID.derive(from: context.commandId, index: 0)
        let encoded = try h.files.captures.processAndSaveRoomPlanSummary(
            summary, householdId: h.owner, captureId: photo)
        try h.store.append(
            Commands.addCapture(
                householdId: h.owner, homeId: place.homeId, roomId: place.id,
                moveId: h.move, mediaType: .roomplanSummary, widthPx: nil, heightPx: nil,
                byteCount: encoded.byteCount, sha256: encoded.sha256,
                takenAt: guidedDay, custodyPoint: .survey, source: .roomplanScan, context: context))
        let basis = try h.guidedRoom
        #expect(basis.measured?.id == photo)
        for names in [false, true] {
            for shape in [false, true] {
                let option = WalkthroughRoom.Sharing(itemNames: names, measurement: shape)
                let initial = try basis.start(option, files: h.files.captures)
                #expect(initial.roomLabel == "Room")
                #expect(initial.seededKnownItems.count == (names ? 1 : 0))
                #expect(initial.roomPlanSummary == (shape ? summary : nil))
                let review = try basis.review(session: initial, sharing: option, frames: [:])
                #expect(review.inventory.existing.count == 1)
                #expect(review.inventory.pending.isEmpty)
                #expect(throws: GuidedIssue.changed) {
                    try basis.review(
                        session: initial, sharing: .init(itemNames: !names, measurement: shape), frames: [:])
                }
            }
        }
        try FileManager.default.removeItem(at: h.files.captures.fileURL(captureId: photo))
        #expect(throws: GuidedIssue.measurement) {
            try basis.start(.init(measurement: true), files: h.files.captures)
        }
        #expect(try basis.start(.init(), files: h.files.captures).roomPlanSummary == nil)
    }

    @Test func oldWalkthroughOpensWithoutTemporaryFrameAndCannotStealALivePhoto() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let live = try h.guided(["Spare lamp"])
        let temporary = live.inventory.proposal
        #expect(throws: MoveInputError.reference) { try h.store.saveInventoryProposal(temporary) }
        #expect(throws: MoveInputError.reference) {
            try h.store.saveReview(temporary, replacing: temporary, committing: [])
        }
        let old = InventoryProposal(
            id: UUID(), householdId: h.owner, homeId: temporary.homeId, roomId: temporary.roomId,
            task: "walkthrough_step", model: "historical", runId: UUID(), roomNotes: nil,
            images: [], candidates: temporary.candidates, createdAt: guidedDay)
        let queue = try h.roomTestQueue
        let earlier = try InventoryProposalRow(proposal: old)
        try await queue.write { db in try earlier.insert(db) }
        let loaded = try h.afterRestart()
        let scope = try loaded.store.walkthroughRoom(live.basis.room, moveID: h.move)
        let review = try #require(scope.reviews.first)
        #expect(review.moveId == nil)
        let line = try #require(review.candidates.first)
        #expect(line.evidenceMissing && line.pendingKeyframeId == nil && line.pendingBoundingBox == nil)
        #expect(!InventoryReviewPolicy.isEligibleForConfirmAll(line))
        let stored = try await queue.read { db in
            try InventoryProposalRow.fetchOne(db, key: old.id.uuidString)?.inventoryProposalJSON
        }
        #expect(stored == earlier.inventoryProposalJSON)
        var skip = review
        skip.candidates[0].status = .rejected
        try loaded.store.saveReview(skip, replacing: review, committing: [], in: scope)
        await #expect(throws: GuidedIssue.changed) { try await h.save(live) }
        #expect(try h.fileNames().isEmpty)
        #expect(try h.store.pendingBlobUploads().isEmpty)
        #expect(try h.guidedRoom.reviews.first?.candidates.first?.status == .rejected)
    }

    @Test func anEarlierPhotoReviewRemainsUsableUntilItsSourceDisappears() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let photo = try h.household.capture(Data([1, 2, 3]), point: .survey)
        let draft = try h.guided(["Lamp"])
        let room = draft.basis.room
        let prior = draft.inventory.proposal.resolvingPendingCapture(
            candidateId: draft.inventory.pending[0].id,
            captureId: photo, takenAt: guidedDay)
        let earlier = InventoryProposal(
            id: UUID(), householdId: h.owner, homeId: room.homeId, roomId: room.id,
            task: "inventory_from_capture", model: "fixture", runId: UUID(), roomNotes: "Return to this photograph",
            images: prior.images, candidates: prior.candidates, createdAt: guidedDay)
        try h.store.saveInventoryProposal(earlier)
        let fresh = try h.guided(["LAMP"])
        let done = try await h.save(fresh, .single(fresh.inventory.pending[0].id, keepPhoto: false))
        let after = try h.afterRestart()
        let shelf = try after.store.walkthroughRoom(room, moveID: h.move)
        #expect(shelf.reviews.map(\.id) == [done.inventory.proposal.id, earlier.id])
        #expect(shelf.reviews.first?.moveId == h.move && shelf.reviews.first?.images.isEmpty == true)
        let recovered = try #require(shelf.reviews.last)
        #expect(recovered.roomNotes == earlier.roomNotes)
        #expect(GuidedInventory.reviewLines(recovered, existing: shelf.items).first?.ready == false)
        var updated = recovered
        updated.candidates[0].label = "A different lamp"
        try after.store.saveReview(updated, replacing: recovered, committing: [], in: shelf)
        let next = try h.guidedRoom
        #expect(next.reviews.last?.candidates.first?.label == "A different lamp")
        try after.store.append(
            Commands.deleteCapture(householdId: h.owner, captureId: photo, context: h.household.command()))
        #expect(try h.guidedRoom.reviews.map(\.id) == [done.inventory.proposal.id])
        #expect(throws: GuidedIssue.changed) {
            try after.store.saveReview(updated, replacing: updated, committing: [], in: next)
        }
    }

    @Test func anUnrelatedMoveCannotOfferItsUnillustratedDecisionsHere() throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let room = try h.guidedRoom.room
        let stray = InventoryProposal(
            id: UUID(), householdId: h.owner, homeId: room.homeId, roomId: room.id,
            task: "walkthrough_step", model: "fixture", runId: UUID(), roomNotes: nil, images: [], candidates: [],
            createdAt: guidedDay, moveId: UUID())
        let queue = try h.roomTestQueue
        try queue.write { db in try InventoryProposalRow(proposal: stray).insert(db) }
        let shelf = try h.guidedRoom
        #expect(shelf.reviews.isEmpty)
        #expect(throws: GuidedIssue.changed) {
            try h.store.saveReview(stray, replacing: stray, committing: [], in: shelf)
        }
    }

    @Test func anEditFromAPastReviewCannotReplaceANewerCount() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        let d = try h.guided(["Desk"])
        _ = try await h.save(d, .single(d.inventory.pending[0].id, keepPhoto: false))
        let scope = try h.guidedRoom
        let item = try #require(scope.items.first)
        let batch = try #require(scope.reviews.first)
        func change(_ n: Int) throws -> EventEnvelope {
            try ItemCommands.correctItem(
                householdId: h.owner, itemId: item.id, field: .quantity,
                value: String(n), previousValue: String(item.quantity), context: h.household.command())
        }
        let late = try change(4)
        try h.store.append([change(3)])
        var altered = batch
        altered.candidates[0].quantity = 4
        #expect(throws: GuidedIssue.changed) {
            try h.store.saveReview(altered, replacing: batch, committing: [late], in: scope)
        }
        let other = try h.guidedRoom
        #expect(throws: MoveInputError.reference) {
            try h.store.saveReview(altered, replacing: batch, committing: [late], in: other)
        }
        #expect(try h.guidedRoom.items.first?.quantity == 3)
    }
    @Test func transferringTheReviewDiscardsGuidanceOnlyAndSupersededStills() async {
        let buffer = WalkthroughKeyframeBuffer()
        let first = await buffer.add(jpegData: Data([8]), takenAt: guidedDay)
        _ = await buffer.add(jpegData: Data([3]))
        let selected = await buffer.take(for: [first.id])
        #expect(selected[first.id] == first)
        #expect(selected.count == 1)
        #expect(await buffer.count == 0)
    }
}
#endif
