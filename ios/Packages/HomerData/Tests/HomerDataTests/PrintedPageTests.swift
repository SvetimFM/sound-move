#if DEBUG
import CoreGraphics
import CoreText
import Foundation
import HomerContracts
import HomerDomain
import ImageIO
import Testing

@testable import HomerData

private func printedReading(_ image: CGImage) async throws -> [PrintedPage.Detection] {
    [
        .init(reading: .init("2 × Platos", confidence: 1), bounds: CGRect(x: 0.1, y: 0.8, width: 0.5, height: 0.1)),
        .init(reading: .init("Door code 1020", confidence: 1), bounds: CGRect(x: 0.2, y: 0.5, width: 0.6, height: 0.1)),
        .init(reading: .init("5 × Lamps", confidence: 0.5), bounds: CGRect(x: 0.2, y: 0.3, width: 0.4, height: 0.1)),
        .init(reading: .init("3 × Platos", confidence: 1), bounds: CGRect(x: 0, y: 0, width: 1, height: 0.1)),
        .init(reading: .init("1 Mirror", confidence: 1), bounds: .zero),
    ]
}

@Suite struct PrintedPageTests {
    @Test func B2548AndB2549UprightSourceAndBoundedProviderReads() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        for tag: UInt32 in [1, 3, 6, 8] {
            let bytes = try SeattleDemo.tabletop(marked: false, orientation: tag)
            let url = h.folder.appendingPathComponent("page-\(tag).jpeg")
            try bytes.write(to: url)
            let chosen = try await PrintedPage.fromPicker(url)
            let camera = try await PrintedPage.prepare(bytes)
            #expect(chosen.image.width == (tag < 5 ? 864 : 648))
            #expect(chosen.image.height == (tag < 5 ? 648 : 864))
            #expect(chosen.image.width == camera.image.width && chosen.image.height == camera.image.height)
            #expect(try Data(contentsOf: url) == bytes)
            let sheet = try await chosen.read(using: printedReading)
            let top = try #require(sheet.strips[0])
            #expect(abs(top.width - chosen.image.width / 2) <= 6)
            #expect(abs(top.height - chosen.image.height / 10) <= 6)
            #expect(sheet.strips[1] == nil && sheet.strips[4] == nil)
            #expect(sheet.list.rows.map(\.id) == [0, 2, 3, 4])
        }
        let pdf = TextPDFRenderer.render(title: "One page", bodyText: "2 × Desks")
        for bad in [Data(), pdf, Data("not a picture".utf8)] {
            await #expect(throws: PrintedListIssue.image) { try await PrintedPage.prepare(bad) }
        }
        let large = h.folder.appendingPathComponent("large.jpg")
        try Data([1]).write(to: large)
        let handle = try FileHandle(forWritingTo: large)
        try handle.truncate(atOffset: UInt64(InspectionPhoto.inputLimit + 1))
        try handle.close()
        await #expect(throws: PrintedListIssue.size) { try await PrintedPage.fromPicker(large) }
    }

    @Test @MainActor func B2957SplitTableNeedsTheQuantityFromThePaper() async throws {
        let home = try OfflineHouse()
        defer { home.close() }
        let board = try home.household.board
        let before = try Set(home.store.pendingEnvelopes().map(\.id))
        let session = try #require(PrintedListSession(board, owner: home.owner))
        let image = try await PrintedPage.prepare(SeattleDemo.tabletop(marked: false))
        session.receive(.success(image), for: try #require(session.begin()))
        await session.read { _ in
            [
                .init(reading: .init("77 Dining chairs", confidence: 1), bounds: CGRect(x: 0.05, y: 0.7, width: 0.58, height: 0.1)),
                .init(reading: .init("1 × Mirror", confidence: 1), bounds: CGRect(x: 0.05, y: 0.3, width: 0.55, height: 0.1)),
                .init(reading: .init("4", confidence: 1), bounds: CGRect(x: 0.85, y: 0.72, width: 0.05, height: 0.06)),
            ]
        }
        let list = try #require(session.review)
        #expect(list.rows.map(\.label) == ["Dining chairs", "Mirror"] && list.omitted == 1)
        #expect(list.rows.first?.detectedCount == 77 && session.image(for: 2) == nil)
        #expect(session.suggestedCount(list.rows[0]) == nil)
        session.keep(list.rows[0], on: list.page)
        #expect(session.notice == .count && session.review?.pieces == 0)
        try session.edit(list.rows[0], label: "Dining chairs", count: "4", on: list.page)
        session.keep(list.rows[1], on: list.page)
        #expect(try session.finish(board, owner: home.owner) == "4 × Dining chairs\n1 × Mirror")
        try home.noNewData(before)
    }

    @Test @MainActor func B2963TheWideViewShowsBothEndsAndStaysOnThisPage() async throws {
        // Known ink in two columns near the top, and a solid dark band
        // toward the bottom. A vertical flip cannot pass these checks.
        let canvas = try #require(CGContext(data: nil, width: 800, height: 1000, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        canvas.setFillColor(CGColor(gray: 1, alpha: 1))
        canvas.fill(CGRect(x: 0, y: 0, width: 800, height: 1000))
        canvas.setFillColor(CGColor(gray: 0, alpha: 1))
        for start in [80, 720] { canvas.fill(CGRect(x: start, y: 720, width: 40, height: 50)) }
        canvas.fill(CGRect(x: 0, y: 200, width: 800, height: 90))
        let photo = DocumentCameraPicture(try #require(canvas.makeImage()), orientation: .up)
        let image = try await PrintedPage.fromScanner(photo)
        let h = try OfflineHouse()
        defer { h.close() }
        let s = try #require(PrintedListSession(h.household.board, owner: h.owner))
        s.receive(.success(image), for: try #require(s.begin()))
        await s.read { _ in
            [.init(reading: .init("4", confidence: 1), bounds: CGRect(x: 0.9, y: 0.72, width: 0.05, height: 0.05)),
             .init(reading: .init("77 Sillas", confidence: 1), bounds: CGRect(x: 0.1, y: 0.72, width: 0.05, height: 0.05))]
        }
        let list = try #require(s.review)
        let row = try #require(list.rows.first)
        #expect(row.concern == .columns && row.id == 1)
        #expect(s.position(for: row, on: UUID()) == nil)
        let location = try #require(s.position(for: row, on: list.page))
        let short = try #require(s.image(for: row.id))
        let wide = try #require(image.strip(location))
        #expect(short.width < 50 && wide.width == 800 && wide.height < 200)
        var pixels = Array(repeating: UInt8(127), count: wide.width * wide.height)
        try pixels.withUnsafeMutableBytes { buffer in
            let context = try #require(CGContext(data: buffer.baseAddress, width: 800, height: wide.height,
                bitsPerComponent: 8, bytesPerRow: 800, space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue))
            context.draw(wide, in: CGRect(x: 0, y: 0, width: 800, height: wide.height))
        }
        let dark = pixels.indices.filter { pixels[$0] < 40 }.map { $0 % 800 }
        #expect(dark.filter { $0 < 200 }.count == 2000 && dark.filter { $0 >= 600 }.count == 2000)
        #expect(dark.count == 4000)
        #expect(s.review == list && list.lineCount == 0 && s.image(for: 0) == nil)
        s.reset()
        #expect(s.position(for: row, on: list.page) == nil && s.image(for: row.id) == nil && s.page == nil)
    }

    @Test @MainActor func B2964NoCloseUpNeedsAManualQuantityAndNoInventedLocation() async throws {
        let home = try OfflineHouse()
        defer { home.close() }
        let board = try home.household.board
        let s = try #require(PrintedListSession(board, owner: home.owner))
        let image = try await PrintedPage.prepare(SeattleDemo.tabletop(marked: false))
        s.receive(.success(image), for: try #require(s.begin()))
        await s.read { _ in
            [.init(reading: .init("108 Tables", confidence: 1), bounds: .zero)]
        }
        let list = try #require(s.review)
        let row = try #require(list.rows.first)
        #expect(s.position(for: row, on: list.page) == nil && s.image(for: row.id) == nil)
        #expect(row.concern == .noStrip && s.suggestedCount(row) == nil)
        s.keep(row, on: list.page)
        #expect(s.review?.pieces == 0 && s.notice == .count)
        try s.edit(row, label: "Tables", count: "3", on: list.page)
        #expect(try s.finish(board, owner: home.owner) == "3 × Tables")
    }

    @Test func B2551UnreadableAndLateObservations() async throws {
        let page = try await PrintedPage.prepare(SeattleDemo.tabletop(marked: false))
        await #expect(throws: PrintedListIssue.unreadable) { try await page.read { _ in [] } }
        await #expect(throws: PrintedListIssue.unavailable) {
            try await page.read { _ in throw CocoaError(.fileReadUnknown) }
        }
        await #expect(throws: PrintedListIssue.timeout) {
            try await page.read(timeout: .milliseconds(10)) { image in
                try await Task.sleep(for: .milliseconds(80))
                return try await printedReading(image)
            }
        }
        for bounds in [
            CGRect.zero, .infinite, .null, CGRect(x: -1, y: 0, width: 1, height: 1),
            CGRect(x: 0, y: 0, width: 2, height: 1), CGRect(x: 0.5, y: 0.7, width: 0.3, height: 0.4),
        ] {
            let detection = PrintedPage.Detection(reading: .init("Lamp", confidence: 1), bounds: bounds)
            #expect(detection.crop(in: page.image) == nil)
        }
    }

    @Test @MainActor func B2701CancelledCameraCannotCloseANewerPreview() async throws {
        let house = try OfflineHouse()
        defer { house.close() }
        let session = try #require(PrintedListSession(house.household.board, owner: house.owner))
        let first = try #require(session.begin())
        #expect(session.cancelLoading(first) && session.phase == .empty)
        #expect(!session.cancelLoading(first))
        let next = try #require(session.begin())
        #expect(!session.cancelLoading(first))
        let page = try await PrintedPage.prepare(SeattleDemo.tabletop(marked: false))
        session.receive(.success(page), for: next)
        #expect(!session.cancelLoading(next) && session.phase == .preview)
        session.close()
        #expect(!session.cancelLoading(first) && session.phase == .closed)
    }

    @Test @MainActor func B2552AndB2553IgnoreAnOldPickerAndLateReaderAfterBackground() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let session = try #require(PrintedListSession(h.household.board, owner: h.owner))
        let page = try await PrintedPage.prepare(SeattleDemo.tabletop(marked: false))
        let old = try #require(session.begin())
        #expect(session.begin() == nil)
        session.reset()
        let next = try #require(session.begin())
        session.receive(.success(page), for: old)
        #expect(session.page == nil && session.phase == .loading)
        session.receive(.success(page), for: next)
        #expect(session.phase == .preview && session.review == nil)
        let inFlight = Task { @MainActor in
            await session.read { image in
                try await Task.sleep(for: .milliseconds(50))
                return try await printedReading(image)
            }
        }
        for _ in 0..<50 where session.phase != .reading { await Task.yield() }
        #expect(session.phase == .reading)
        session.reset()
        await inFlight.value
        #expect(session.phase == .empty && session.review == nil && session.page == nil)
        let last = try #require(session.begin())
        session.close()
        session.receive(.success(page), for: last)
        #expect(session.phase == .closed && session.begin() == nil && session.page == nil)
    }

    @Test @MainActor func B2552RevalidateTheMoveAtTheOnlyTransfer() async throws {
        let h = try OfflineHouse()
        let different = try OfflineHouse()
        defer { h.close(); different.close() }
        let board = try h.household.board
        #expect(PrintedListSession(board, owner: different.owner) == nil)
        let session = try #require(PrintedListSession(board, owner: h.owner))
        let page = try await PrintedPage.prepare(SeattleDemo.tabletop(marked: false))
        session.receive(.success(page), for: try #require(session.begin()))
        await session.read(using: printedReading)
        let list = try #require(session.review)
        session.keep(list.rows[0], on: list.page)
        #expect(session.current(board, owner: nil) == false)
        #expect(throws: PrintedListIssue.changed) {
            try session.finish(different.household.board, owner: different.owner)
        }
        #expect(session.page == nil && session.review == nil)
        try h.household.act(.stage(.closed))
        #expect(try PrintedListSession(h.household.board, owner: h.owner) == nil)
    }

    @Test @MainActor func B2550AndB2564NoOtherDataUntilOrdinaryListChecksAndCommit() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.store.setOnlinePaused(true, from: h.store.onlineSettings())
        let board = try h.household.board
        let before = try Set(h.store.pendingEnvelopes().map(\.id))
        let session = try #require(PrintedListSession(board, owner: h.owner))
        let page = try await PrintedPage.prepare(SeattleDemo.tabletop(marked: false))
        let token = try #require(session.begin())
        session.receive(.success(page), for: token)
        await session.read(using: printedReading)
        let list = try #require(session.review)
        #expect(session.phase == .choosing && list.checked.isEmpty && list.omitted == 1)
        #expect(session.image(for: 1) == nil && session.image(for: 0) != nil)
        #expect(throws: PrintedListIssue.selection) { try session.finish(board, owner: h.owner) }
        session.keep(list.rows[1], on: list.page)
        #expect(session.notice == .count)
        try session.edit(list.rows[1], label: "Table lamps", count: "2", on: list.page)
        session.keep(list.rows[0], on: list.page)
        session.keep(list.rows[2], on: list.page)
        session.keep(list.rows[3], on: list.page)
        session.remove(list.rows[3], on: list.page)
        let text = try session.finish(board, owner: h.owner)
        #expect(session.phase == .closed && session.image(for: 0) == nil && session.page == nil && session.review == nil)
        #expect(text == "2 × Platos\n2 × Table lamps\n3 × Platos")
        try h.noNewData(before)
        var review = try RoomListReview(RoomList.parse(text, format: .note, room: "Kitchen"), on: board)
        #expect(!review.ready && !review.summary.duplicates.isEmpty)
        #expect(throws: RoomListError(.approval)) { try h.store.saveRoomList(review, context: h.household.command()) }
        review.confirmCounts(true)
        #expect(throws: RoomListError(.duplicate)) { try h.store.saveRoomList(review, context: h.household.command()) }
        try review.include(3, false)
        review.confirmCounts(true)
        #expect(review.ready)
        try h.store.saveRoomList(review, context: h.household.command())
        #expect(throws: RoomListError(.stale)) { try h.store.saveRoomList(review, context: h.household.command()) }
        let next = try HouseholdStorage(root: h.folder, keyStore: h.keys)
        let items = try next.store.items(roomId: h.household.roomID)
        #expect(Set(items.map(\.label)) == ["Platos", "Table lamps"])
        #expect(items.map(\.quantity).sorted() == [2, 2])
        #expect(try next.store.captures(roomId: h.household.roomID).isEmpty)
        #expect(try next.store.allInventoryProposals(roomId: h.household.roomID).isEmpty)
        #expect(try next.store.pendingBlobUploads().isEmpty)
        let output = String(decoding: try HomerJSON.encoder.encode(next.store.pendingEnvelopes()), as: UTF8.self)
        for unwanted in ["Mirror", "Door code", "5 × Lamps", "3 × Platos", "vision_request", "imageData"] {
            #expect(!output.contains(unwanted))
        }
    }

    // Require a real Vision result on an Apple host with its OCR services
    // available. This does not replace the physical two-language test.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["HOMER_VERIFY_VISION"] == "1"))
    func B2568ActualVisionOnOneGeneratedPage() async throws {
        let cg = try #require(CGContext(
            data: nil, width: 1350, height: 800, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        cg.setFillColor(CGColor(gray: 1, alpha: 1))
        cg.fill(CGRect(x: 0, y: 0, width: 1350, height: 800))
        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 76, nil)
        let attributes = [
            NSAttributedString.Key(kCTFontAttributeName as String): font as Any,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1),
        ]
        for (offset, label) in ["2 Chairs", "4 Platos", "3 Lamps"].enumerated() {
            cg.textPosition = CGPoint(x: 70, y: 610 - offset * 170)
            CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: label, attributes: attributes)), cg)
        }
        let bytes = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(bytes, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(cg.makeImage()), nil)
        try #require(CGImageDestinationFinalize(destination))
        let page = try await PrintedPage.prepare(bytes as Data)
        let result = try await page.read()
        let labels = Dictionary(grouping: result.list.rows, by: { $0.label.lowercased() })
        #expect(labels["chairs"]?.first?.detectedCount == 2)
        #expect(labels["platos"]?.first?.detectedCount == 4)
        #expect(labels["lamps"]?.first?.detectedCount == 3)
        #expect(result.list.checked.isEmpty)
    }
}
#endif
