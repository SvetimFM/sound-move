import CoreGraphics
import Foundation
import HomerContracts
import HomerDomain
import Testing
@testable import HomerData

@Suite @MainActor struct ManualPaperTests {
    private func sample(_ house: OfflineHouse) async throws -> (PrintedListSession, PrintedPage) {
        let session = try #require(try PrintedListSession(house.household.board, owner: house.owner))
        let ticket = try #require(session.begin())
        let picture = try #require(CGContext(data: nil, width: 600, height: 800, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        // Four distinct gray corners. Mark the top and bottom of a tall page.
        for (x, y, tone) in [(0,400,0.0), (300,400,0.25), (0,0,0.65), (300,0,1.0)] {
            picture.setFillColor(CGColor(gray: tone, alpha: 1))
            picture.fill(CGRect(x: x, y: y, width: 300, height: 400))
        }
        let pixels = try #require(picture.makeImage())
        let page = try await PrintedPage.fromScanner(DocumentCameraPicture(pixels, orientation: .up))
        session.receive(.success(page), for: ticket)
        return (session, page)
    }

    private func corners(_ image: CGImage) throws -> [UInt8] {
        let tester = try #require(CGContext(data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 8,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        tester.interpolationQuality = .none
        tester.draw(image, in: CGRect(x: 0, y: 0, width: 2, height: 2))
        let data = try #require(tester.data).assumingMemoryBound(to: UInt8.self)
        return [data[0], data[4], data[8], data[12]]
    }

    @Test func B2725B2730B2731RightTurnsAndStripEdges() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let (session, page) = try await sample(h)
        let colors = try corners(page.image)
        #expect(Set(colors).count == 4)
        let top = try #require(page.strip(.init(0)))
        let bottom = try #require(page.strip(.init(100)))
        #expect(try corners(top) == [colors[0], colors[1], colors[0], colors[1]])
        #expect(try corners(bottom) == [colors[2], colors[3], colors[2], colors[3]])
        var expected = colors
        var old = page
        for _ in 0..<4 {
            await session.turn(old.id)
            let fresh = try #require(session.page)
            #expect(session.phase == .preview && fresh.id != old.id)
            #expect(fresh.image.height == old.image.width && fresh.image.width == old.image.height)
            expected = [expected[2], expected[0], expected[3], expected[1]]
            #expect(try corners(fresh.image) == expected)
            #expect(session.beginWriting(old.id) == nil)
            await session.turn(old.id)
            #expect(session.page?.id == fresh.id)
            old = fresh
        }
        #expect(try corners(old.image) == colors)
    }

    @Test func B2726B2727StopTurningKeepsTheCurrentPictureAndAllowsTyping() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let (session, page) = try await sample(h)
        await session.turn(page.id) { image in
            #expect(session.beginWriting(page.id) == nil)
            session.stopWorker()
            let started = try #require(session.beginWriting(page.id))
            #expect(started.previous == nil && started.window.progress == 0)
            return try await image.clockwise()
        }
        #expect(session.phase == .preview && session.page?.id == page.id)
        #expect(session.beginWriting(page.id) == nil)
        let pending = try #require(session.draft)
        await session.turn(page.id)
        #expect(session.page?.id == page.id)
        session.cancelWriting(pending.id)
        #expect(session.review == nil && session.draft == nil)
        await session.turn(page.id) { image in
            session.reset()
            let fresh = try #require(session.begin())
            session.receive(.success(image), for: fresh)
            return try await image.clockwise()
        }
        #expect(session.page?.id == page.id)
        await session.turn(page.id) { image in
            session.close()
            return try await image.clockwise()
        }
        #expect(session.phase == .closed && session.page == nil)
    }

    @Test func B2728B2729TypeAfterAStoppedReadOrAFailedService() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let (session, page) = try await sample(h)
        for issue in [PrintedListIssue.unavailable, .timeout, .busy, .limit, .unreadable] {
            await session.read { _ in throw issue }
            #expect(session.phase == .preview && session.notice == issue)
            let line = try #require(session.beginWriting(page.id))
            #expect(line.previous == nil)
            session.cancelWriting(line.id)
            #expect(session.page?.id == page.id && session.review == nil)
        }
        await session.read { _ in
            try await MainActor.run {
                #expect(session.phase == .reading && session.beginWriting(page.id) == nil)
                session.stopWorker()
                let typed = try #require(session.beginWriting(page.id))
                try session.write(typed, name: "Lámparas", count: "3", window: .init(80))
            }
            return [.init(reading: .init("4 Tables", confidence: 1), bounds: .zero)]
        }
        let list = try #require(session.review)
        #expect(list.rows.isEmpty && session.notice == nil)
        #expect(try list.plainList() == "3 × Lámparas")
        await session.read { _ in
            Issue.record("A typed page must not trigger another read")
            return []
        }
    }

    @Test func B2732B2740B2741B2742PlaceCorrectionsAndExactOnce() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let (session, page) = try await sample(h)
        let first = try #require(session.beginWriting(page.id))
        session.cancelWriting(first.id)
        let next = try #require(session.beginWriting(page.id))
        session.cancelWriting(first.id)
        #expect(throws: PrintedListIssue.changed) {
            try session.write(first, name: "Chair", count: "1", window: .init())
        }
        #expect(session.draft == next && session.phase == .preview)
        #expect(throws: PrintedListIssue.count) {
            try session.write(next, name: "Chair", count: "0", window: .init(34))
        }
        #expect(session.review == nil && session.draft == next)
        try session.write(next, name: "Chairs", count: "2", window: .init(76))
        #expect(throws: PrintedListIssue.changed) {
            try session.write(next, name: "Chairs", count: "2", window: .init(76))
        }
        let list = try #require(session.review)
        let chair = try #require(list.entries.first)
        #expect(session.phase == .choosing && list.pieces == 2)
        let second = try #require(session.beginWriting(page.id))
        #expect(second.window.progress == 76 && second.previous == nil)
        #expect(throws: PrintedListIssue.selection) { try session.finish(h.household.board, owner: h.owner) }
        session.erase(chair, on: list.page)
        #expect(session.review == list)
        try session.write(second, name: "Vases", count: "3", window: .init(100))
        let vase = try #require(session.review?.entries.last)
        let edit = try #require(session.beginWriting(page.id, replacing: chair))
        #expect(edit.previous == chair && edit.window.progress == 76)
        #expect(throws: PrintedListIssue.label) {
            try session.write(edit, name: "Gate code", count: "1", window: .init(12))
        }
        #expect(session.draft == edit && session.review?.entries.first == chair)
        try session.write(edit, name: "Chair", count: "1", window: .init(74))
        let single = try #require(session.review?.entries.first)
        #expect(single.id == chair.id && single.window.progress == 74)
        #expect(session.beginWriting(page.id, replacing: chair) == nil)
        session.erase(chair, on: list.page)
        session.erase(single, on: UUID())
        #expect(session.review?.lineCount == 2)
        session.erase(single, on: list.page)
        session.erase(vase, on: list.page)
        #expect(session.phase == .preview && session.review == nil && session.page?.id == page.id)
    }

    @Test func B2743B2744NoCrossHouseholdEntryAndNoLateRestore() async throws {
        let h = try OfflineHouse(), other = try OfflineHouse()
        defer { h.close(); other.close() }
        let (session, page) = try await sample(h)
        let first = try #require(session.beginWriting(page.id))
        session.reset()
        #expect(throws: PrintedListIssue.changed) {
            try session.write(first, name: "Sillas", count: "2", window: .init())
        }
        let token = try #require(session.begin())
        session.receive(.success(page), for: token)
        let initial = try #require(session.beginWriting(page.id))
        try session.write(initial, name: "Sillas", count: "2", window: .init())
        let another = try #require(session.beginWriting(page.id))
        #expect(throws: PrintedListIssue.changed) {
            try session.finish(other.household.board, owner: other.owner)
        }
        #expect(throws: PrintedListIssue.changed) {
            try session.write(another, name: "Tables", count: "4", window: .init())
        }
        #expect(session.phase == .closed && session.page == nil && session.draft == nil && session.review == nil)
    }

    @Test func B2745NoRecordsBeforeSaveAndNoExtrasOnDisk() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.store.setOnlinePaused(true, from: h.store.onlineSettings())
        let board = try h.household.board
        let before = try Set(h.store.pendingEnvelopes().map(\.id))
        let (session, page) = try await sample(h)
        await session.read { _ in
            [.init(reading: .init("2 Chairs", confidence: 1), bounds: CGRect(x: 0.1, y: 0.8, width: 0.6, height: 0.08)),
             .init(reading: .init("37 Lamps", confidence: 0.1), bounds: .zero),
             .init(reading: .init("Door code 0000", confidence: 1), bounds: .zero)]
        }
        let read = try #require(session.review)
        session.keep(read.rows[0], on: read.page)
        let draft = try #require(session.beginWriting(page.id))
        try session.write(draft, name: "Lámparas", count: "4", window: .init(66))
        let checked = try #require(session.review)
        #expect(checked.lineCount == 2 && checked.pieces == 6 && checked.omitted == 1)
        let text = try session.finish(board, owner: h.owner)
        #expect(text == "2 × Chairs\n4 × Lámparas")
        #expect(session.phase == .closed && session.page == nil && session.draft == nil)
        try h.noNewData(before)
        var review = try RoomListReview(RoomList.parse(text, format: .note, room: "Kitchen"), on: board)
        #expect(throws: RoomListError(.approval)) { try h.store.saveRoomList(review, context: h.household.command()) }
        review.confirmCounts(true)
        try h.store.saveRoomList(review, context: h.household.command())
        let reopened = try HouseholdStorage(root: h.folder, keyStore: h.keys)
        let items = try reopened.store.items(roomId: h.household.roomID)
        #expect(items.count == 2 && Set(items.map(\.label)) == ["Chairs", "Lámparas"])
        #expect(items.map(\.quantity).sorted() == [2,4])
        #expect(try reopened.store.captures(roomId: h.household.roomID).isEmpty)
        #expect(try reopened.store.documents(moveId: h.move).isEmpty)
        #expect(try reopened.store.pendingBlobUploads().isEmpty)
        let envelope = String(decoding: try HomerJSON.encoder.encode(reopened.store.pendingEnvelopes()), as: UTF8.self)
        for unwanted in ["37 Lamps", "Door code", "vision_request", "imageData", page.id.uuidString, draft.id.uuidString] {
            #expect(!envelope.lowercased().contains(unwanted.lowercased()))
        }
    }
}
