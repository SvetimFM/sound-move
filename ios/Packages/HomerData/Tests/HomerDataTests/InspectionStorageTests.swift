#if DEBUG
import CoreGraphics
import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

private struct HandoffPhotoCase: Sendable {
    let database: HouseholdStore
    let storage: CaptureBlobStore
    let keys: InMemoryHouseholdKeyStore
    let folder: URL
    let move: UUID
    let household: UUID
    let device: UUID
    let clock: HLCGenerator

    init() throws {
        let db = try HouseholdStore()
        let id = UUID()
        let clock = HLCGenerator()
        func context() -> CommandContext { .init(deviceId: id, hlcGenerator: clock) }
        let family = try Commands.createHousehold(context: context())
        try db.append(family)
        let day = CalendarDate(year: 2027, month: 4, day: 26)
        let home = family[0].householdId
        let keys = InMemoryHouseholdKeyStore()
        _ = try keys.keyCreatingIfNeeded(householdId: home)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let storage = try CaptureBlobStore(directory: root, keyStore: keys)
        let move = try SeattleDemo.seed(.comparison, store: db, today: day, context: context)
        try SeattleDemo.addComparisonPhotos(move: move, store: db, storage: storage, context: context)
        self.database = db
        self.storage = storage
        self.keys = keys
        self.folder = root
        self.move = move
        self.household = home
        self.device = id
        self.clock = clock
    }

    func clear() { try? FileManager.default.removeItem(at: folder) }
    func context() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
    var board: MoveBoard { get throws { try #require(try database.moveBoard(id: move)) } }
    var trail: CustodyTrail { get throws { try database.custodyTrail(move: move, household: household) } }
    func pair(_ draft: ConditionDraftPhoto? = nil) throws -> ConditionPair {
        let current = try board
        let line = try #require(Reconciliation(current).lines.first)
        let review = ConditionReview(line, on: current)
        let pairs = ConditionPair.available(for: review, on: current, draft: draft?.source)
        return try #require(pairs.first)
    }
    func read(_ pair: ConditionPair, draft: ConditionDraftPhoto? = nil) async throws -> InspectionImages {
        try await InspectionImages.load(pair, draft: draft, store: database, storage: storage)
    }

    func removePicture(_ id: UUID) throws {
        let events = try Commands.deleteCapture(householdId: household, captureId: id, context: context())
        try database.append(events)
    }
}

@Suite struct InspectionStorageTests {
    @Test func jpegPairIsAReadOnlyChoiceWithAnIndependentCorrection() async throws {
        let h = try HandoffPhotoCase()
        defer { h.clear() }
        let before = try h.trail
        let original = try h.database.pendingEnvelopes()
        let files = try FileManager.default.contentsOfDirectory(atPath: h.folder.path).sorted()
        let pair = try h.pair()
        #expect(pair.earlier == .pickup)
        #expect(pair.review.line.deliveryNote?.value.status == .unchecked)
        let loaded = try await h.read(pair)
        let first = try await loaded.inspect(confirmed: false, store: h.database, storage: h.storage)
        #expect(first == .needsConfirmation)
        let result = try await loaded.inspect(confirmed: true, store: h.database, storage: h.storage)
        #expect(result == .inspect([.topRight]))
        #expect(try FileManager.default.contentsOfDirectory(atPath: h.folder.path).sorted() == files)
        #expect(try h.trail == before && before.matching == before.entries.count)
        #expect(try h.database.pendingEnvelopes() == original)
        #expect(try Reconciliation(h.board).unchecked == 1)
        #expect(try h.board.openIncidents.isEmpty)
        var edit = ConditionEdit(pair.review)
        edit.select(.damaged)
        edit.detail = "Pale mark near the right edge"
        #expect(edit.canKeepDeliveryPhoto && !edit.keepDeliveryPhoto)
        edit.keepDeliveryPhoto = true
        try h.database.saveObservation(edit, context: h.context())
        let after = try h.board
        let claim = try ClaimDraft(board: after, incidentID: #require(after.openIncidents.first).id)
        #expect(claim.evidence.count == 2)
        #expect(!claim.text.contains("Pale mark") && !claim.text.contains("grayscale"))
        #expect(Set(claim.evidence.map(\.id)) == Set(after.captures.map(\.id)))
        #expect(after.captures.count == 2 && after.observations.count == 3)
        #expect(try h.trail.compare(#require(before.reference)) == .different)
        await #expect(throws: PhotoReviewError.stale) { try await h.read(pair) }
    }

    @Test func newReceiptTimesDoNotInterruptEitherPhotoComparison() async throws {
        let h = try HandoffPhotoCase()
        defer { h.clear() }
        let draft = try await ConditionDraftPhoto.prepare(SeattleDemo.tabletop(marked: true), source: .camera)
        let saved = try h.pair()
        let replacement = try h.pair(draft)
        let received = Date(timeIntervalSince1970: 1_900_000_007)
        try h.database.append(h.database.pendingEnvelopes().reversed().map { $0.withRecordedAt(received) })
        let board = try h.board
        #expect(board.observations.allSatisfy { $0.recordedAt == received })
        #expect(board.observations.last != saved.review.line.deliveryNote)
        _ = try await h.read(saved)
        _ = try await h.read(replacement, draft: draft)
        try h.removePicture(#require(saved.review.line.pickupPhotoID))
        await #expect(throws: PhotoReviewError.stale) { try await h.read(saved) }
        await #expect(throws: PhotoReviewError.stale) { try await h.read(replacement, draft: draft) }
    }

    @Test func draftNeedsTheSameSelectionAndCannotSaveOrSubstituteForAFile() async throws {
        let h = try HandoffPhotoCase()
        defer { h.clear() }
        let old = try h.pair()
        try h.removePicture(#require(old.review.line.deliveryPhotoID))
        let baseline = try h.trail
        let bytes = try SeattleDemo.tabletop(marked: true)
        let draft = try await ConditionDraftPhoto.prepare(bytes, source: .camera)
        let next = try await ConditionDraftPhoto.prepare(bytes, source: .camera)
        let pair = try h.pair(draft)
        #expect(pair.second.savedAt == nil && pair.second.sourceLabel.contains("not saved"))
        let withDraft = try await h.read(pair, draft: draft)
        #expect(withDraft.first.image.width == 864 && withDraft.second.image.width == 864)
        await #expect(throws: PhotoReviewError.stale) { try await h.read(old, draft: next) }
        await #expect(throws: PhotoReviewError.stale) { try await h.read(pair, draft: next) }
        await #expect(throws: PhotoReviewError.stale) { try await h.read(pair) }
        #expect(try h.trail == baseline)
        #expect(try h.board.captures.count == 1)
        let stored = h.folder.appendingPathComponent("fixture.jpg")
        try bytes.write(to: stored)
        let picker = try await ConditionDraftPhoto.fromPicker(stored)
        try FileManager.default.removeItem(at: stored)
        #expect(picker.rawImageData == bytes && picker.captureSource == .photoLibrary)
        let unreadable = Data([0, 1, 2])
        await #expect(throws: PhotoReviewError.unreadable) {
            try await ConditionDraftPhoto.prepare(unreadable, source: .photoLibrary)
        }
    }

    @Test func eightOrientationsKeepDisplayAndSuggestedAreaInAgreement() throws {
        let expected: [InspectionArea] = [
            .topRight, .topLeft, .bottomLeft, .bottomRight, .bottomLeft, .bottomRight, .topRight, .topLeft,
        ]
        for tag in 1...8 {
            let first = try InspectionPhoto(SeattleDemo.tabletop(marked: false, orientation: UInt32(tag)))
            let second = try InspectionPhoto(SeattleDemo.tabletop(marked: true, orientation: UInt32(tag)))
            let next = try PhotoInspection.compare(first.samples(), second.samples(), sameViewConfirmed: true)
            let area = expected[tag - 1]
            #expect(next == .inspect([area]), "Orientation \(tag)")
            var focus = InspectionFocus()
            focus.select(area)
            let zoom = second.display(focus)
            #expect(zoom.width == (tag >= 5 ? 216 : 288))
            #expect(zoom.height == (tag >= 5 ? 288 : 216))
            // Check actual displayed pixels independently of sample
            // coordinates. All eight crops must contain the pale patch.
            func lights(_ image: CGImage) throws -> Int {
                let width = image.width
                let height = image.height
                var buffer = [UInt8](repeating: 0, count: width * height)
                try buffer.withUnsafeMutableBytes { data in
                    let ctx = try #require(
                        CGContext(
                            data: data.baseAddress, width: width, height: height, bitsPerComponent: 8,
                            bytesPerRow: width,
                            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
                    ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                }
                return buffer.filter { $0 > 237 }.count
            }
            #expect(try lights(zoom) > lights(first.display(focus)) + 800)
        }
    }

    @Test func fileSwapDeletionAndMissingKeyAllFailClosed() async throws {
        let h = try HandoffPhotoCase()
        defer { h.clear() }
        let pair = try h.pair()
        let loaded = try await h.read(pair)
        let earlier = try #require(pair.review.line.loadingPhotoID)
        let later = try #require(pair.review.line.deliveryPhotoID)
        let saved = try #require(try h.storage.loadCiphertext(captureId: later))
        let other = try #require(try h.storage.loadCiphertext(captureId: earlier))
        try h.storage.saveDownloadedCiphertext(other, captureId: later)
        await #expect(throws: PhotoReviewError.local) { try await h.read(pair) }
        await #expect(throws: PhotoReviewError.stale) {
            try await loaded.inspect(confirmed: true, store: h.database, storage: h.storage)
        }
        try h.storage.purgeLocalFile(captureId: later)
        await #expect(throws: PhotoReviewError.local) { try await h.read(pair) }
        let path = h.storage.fileURL(captureId: later)
        let alternate = h.folder.appendingPathComponent("copy")
        try saved.write(to: alternate)
        try FileManager.default.createSymbolicLink(at: path, withDestinationURL: alternate)
        await #expect(throws: PhotoReviewError.local) { try await h.read(pair) }
        try FileManager.default.removeItem(at: path)
        try h.storage.saveDownloadedCiphertext(saved, captureId: later)
        _ = try await h.read(pair)
        try h.keys.delete(householdId: h.household)
        await #expect(throws: PhotoReviewError.locked) { try await h.read(pair) }
        #expect(try h.keys.loadKey(householdId: h.household) == nil)
        try h.removePicture(earlier)
        await #expect(throws: PhotoReviewError.stale) { try await h.read(pair) }
    }

    @Test @MainActor func closingAndRemoteCorrectionRetireTheSession() async throws {
        let h = try HandoffPhotoCase()
        defer { h.clear() }
        let pair = try h.pair()
        let session = InspectionSession()
        func watch() -> Task<Void, Never> {
            Task { await session.watch(pair, draft: nil, store: h.database, storage: h.storage) }
        }
        func until(_ condition: () -> Bool) async throws {
            let clock = ContinuousClock()
            let deadline = clock.now.advanced(by: .seconds(8))
            while !condition() && clock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
            try #require(condition())
        }
        let first = watch()
        defer { first.cancel() }
        try await until { session.views != nil }
        await session.inspect(store: h.database, storage: h.storage)
        #expect(session.hint == nil)
        session.confirmed = true
        await session.inspect(store: h.database, storage: h.storage)
        #expect(session.hint == .inspect([.topRight]))
        session.confirmed = false
        #expect(session.hint == nil)
        session.focus.select(.topRight)
        session.layout = .later
        session.clear()
        first.cancel()
        await first.value
        #expect(session.layout == .both && session.focus == InspectionFocus() && session.views == nil)
        let second = watch()
        defer { second.cancel() }
        try await until { session.views != nil }
        session.confirmed = true
        let action = MoveAction.condition(pair.review.line.id, .item, .received, detail: nil, capture: nil)
        let remote = CommandContext(
            deviceId: UUID(), hlcGenerator: HLCGenerator(), occurredAt: Date().addingTimeInterval(4))
        try h.database.append([h.board.record(action, context: remote)])
        try await until { session.failure == .stale }
        #expect(session.views == nil && session.hint == nil && !session.confirmed)
        await second.value
    }
}
#endif
