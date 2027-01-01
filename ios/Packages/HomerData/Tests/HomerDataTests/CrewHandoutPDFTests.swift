import CoreGraphics
import CoreImage.CIFilterBuiltins
import Foundation
import HomerContracts
import HomerDomain
import PDFKit
import Testing

@testable import HomerData

@Suite struct CrewHandoutPDFTests {
    let move = MoveProjection(
        id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(), dateWindow: nil,
        captureIntent: nil)
    let room = UUID(), boxID = UUID(), second = UUID()
    func board(items: Int = 1, cartons: Int = 1, custom: String = "Blackberry nook") -> MoveBoard {
        let owner = move.householdId
        let home = move.originHomeId
        let names: [RoomProjection] = [
            .init(id: room, householdId: owner, homeId: home, name: custom, kind: .bedroom),
            .init(id: second, householdId: owner, homeId: home, name: "Family’s room", kind: .bedroom),
        ]
        var loose = [ItemProjection]()
        var boxes = [BoxProjection]()
        for index in 0..<items {
            let note = String(repeating: "Keep both rails level. ", count: 5) + "Endnote \(index+1)X"
            let id = index % 2 == 0 ? room : second
            loose.append(
                .init(
                    id: UUID(), householdId: owner, homeId: home, roomId: id, label: "Maple table \(index+1)X",
                    category: .furniture,
                    quantity: 1, quantityIsEstimate: false,
                    volumeRange: .init(lowCuFt: 2, highCuFt: 6, confidence: 0.78, method: "category_prior"),
                    weightRange: .init(lowLb: 40, highLb: Double(index + 60), confidence: 0.68, method: "manual"),
                    dimensionRange: nil, fragile: index % 2 == 0, disassemblyNotes: note, disposition: .move))
        }
        for index in 0..<cartons {
            boxes.append(
                .init(
                    id: index == 0 ? boxID : UUID(), householdId: owner, homeId: home, roomId: room,
                    number: 9910 + index, contentsSummary: "Private linens", fragile: index % 2 == 0,
                    captureIds: [UUID()], itemIds: []))
        }
        let address = Address(
            line1: "123 NE Fiction Way", line2: "Unit 4", city: "Seattle", region: "WA", postalCode: "98103",
            country: "US", latitude: nil, longitude: nil)
        let destination = HomeProjection(id: move.destinationHomeId, householdId: owner, address: address, kind: nil)
        return .init(move: move, homes: [destination], rooms: names, items: loose, boxes: boxes)
    }

    func keep(_ data: Data, _ name: String) throws {
        // Only fabricated examples in an explicitly selected test directory.
        if let dir = ProcessInfo.processInfo.environment["HOMER_TEST_BRIEFING"] {
            try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".pdf"))
        }
    }

    @Test func bothCopiesAgreeWithTheirReviewAndExposeOnlyTheChosenDetails() async throws {
        let current = board()
        let draft = CrewList(current)
        var opts = CrewChoices()
        opts.includeNames = true
        opts.includeNotes = true
        opts.includeDestination = true
        opts.includeRooms = true
        opts.spanish = true
        let basic = draft.copy()
        let selected = draft.copy(opts)
        async let one = CrewHandoutPDF.prepare(basic)
        async let two = CrewHandoutPDF.prepare(selected)
        let pair = try await [one, two]
        for (hand, bytes) in zip([basic, selected], pair) {
            let file = try #require(PDFDocument(data: bytes))
            try keep(bytes, hand.spanish ? "helper-es" : "helper-en")
            #expect(file.pageCount == 1)
            let page = try #require(file.page(at: 0))
            let read = try #require(page.string)
            for line in hand.sections.flatMap(\.rows) { #expect(read.contains(line.title)) }
            for line in [hand.title, hand.summary] { #expect(read.contains(line)) }
            for word in ["Blackberry nook", "Maple table", "Endnote", "123 NE Fiction Way", "Seattle"] {
                #expect(read.contains(word) == hand.spanish, "\(word)")
            }
            for word in ["Unit 4", "Private linens", room.uuidString, move.id.uuidString, boxID.uuidString] {
                #expect(!read.contains(word))
                #expect(!String(describing: file.documentAttributes).contains(word))
            }
            #expect(read.components(separatedBy: hand.title).count == 2)
        }
        let empty = CrewList(board(items: 0, cartons: 0)).copy()
        #expect(throws: InventoryCopyError.empty) { try CrewHandoutPDF.render(empty) }
    }

    @Test func longHandoutKeepsEachTaskAndItsGroupTogether() throws {
        let draft = CrewList(board(items: 31, cartons: 60))
        var opts = CrewChoices()
        opts.includeNames = true
        opts.includeNotes = true
        opts.includeRooms = true
        let hand = draft.copy(opts)
        let data = try CrewHandoutPDF.render(hand)
        try keep(data, "long-handout")
        let pdf = try #require(PDFDocument(data: data))
        #expect(pdf.pageCount >= 5)
        var pages = [String]()
        for n in 0..<pdf.pageCount {
            let p = try #require(pdf.page(at: n))
            let text = try #require(p.string)
            let rect = p.bounds(for: .mediaBox)
            #expect(rect.size == CGSize(width: 612, height: 792))
            #expect(p.annotations.isEmpty)
            #expect(text.contains("Page \(n+1) of \(pdf.pageCount)"))
            #expect(text.contains("For planning only"))
            #expect(text.contains("Maple table") || text.contains(". Box "))
            #expect(text.contains("Blackberry nook · ") || text.contains("Family’s room · "))
            if text.contains(". Box ") { #expect(text.contains("60 boxes")) }
            if text.contains("60 boxes") && !text.contains("Maple table") { #expect(text.contains(". Box ")) }
            for line in p.selection(for: rect)?.selectionsByLine() ?? [] {
                let b = line.bounds(for: p)
                #expect(b.minX > 35 && b.maxX < 577 && b.minY > 31 && b.maxY < 763)
            }
            pages.append(text)
        }
        for i in 1...31 {
            let present = pages.filter { $0.contains("Maple table \(i)X") }
            #expect(present.count == 1)
            #expect(present.first?.contains("Endnote \(i)X") == true)
        }
        for i in 9910...9969 {
            let mark = ". Box \(i)"
            #expect(pages.joined(separator: "\n").components(separatedBy: mark).count == 2)
        }
    }

    /// Compare the center of every printed module with a new barcode
    /// generated from the expected reference. Reversed or cropped QR codes,
    /// substituted IDs and a missing image must all fail this test.
    @Test func printedLabelMatchesTheOpaqueBoxReferenceAtPrinterResolution() async throws {
        let board = board(custom: String(repeating: "Private", count: 60))
        if let dir = ProcessInfo.processInfo.environment["HOMER_TEST_BRIEFING"] {
            let reference = URL(fileURLWithPath: dir).appendingPathComponent("expected.txt")
            try BoxQRCode.encode(boxId: boxID).write(to: reference, atomically: true, encoding: .utf8)
        }
        for spanish in [false, true] {
            let content = try #require(BoxLabelContent.reviewed(on: board, id: boxID, spanish: spanish))
            let data = try await BoxLabelPDF.prepare(content)
            try keep(data, spanish ? "carton-es" : "carton-en")
            let file = try #require(PDFDocument(data: data))
            #expect(file.pageCount == 1)
            let p = try #require(file.page(at: 0))
            let text = try #require(p.string)
            #expect(p.bounds(for: .mediaBox).size == CGSize(width: 288, height: 432))
            #expect(text.contains(content.roomName))
            #expect(text.contains(content.numberLabel))
            #expect(text.contains(spanish ? "FRÁGIL" : "FRAGILE"))
            #expect(!text.contains("Private"))
            #expect(!text.contains(boxID.uuidString.lowercased()))
            #expect(!String(describing: file.documentAttributes).contains("Private"))
            let expected = CIFilter.qrCodeGenerator()
            expected.message = Data(BoxQRCode.encode(boxId: boxID).utf8)
            expected.correctionLevel = "M"
            // Older systems leave a generated image's own cgImage empty, so draw it.
            let code = try #require(expected.outputImage)
            let source = try #require(CIContext().createCGImage(code, from: code.extent))
            let page = try #require(DocumentTextExtractor.rasterize(p, scale: 2))
            func read(_ image: CGImage) throws -> [UInt8] {
                let w = image.width
                let h = image.height
                let ctx = try #require(
                    CGContext(
                        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
                let data = try #require(ctx.data)
                return Array(UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: w * h * 4))
            }
            let modules = try read(source)
            let print = try read(page)
            let w = source.width
            let dots = 2 * (204 / w)
            let top = page.height - 2 * 36 - dots * w
            let left = 288 - dots * w / 2
            var mismatches = 0
            var filled = 0
            for row in 0..<w {
                for col in 0..<w {
                    let x = left + col * dots + dots / 2
                    let y = top + row * dots + dots / 2
                    let bit = modules[(row * w + col) * 4] < 128
                    if bit { filled += 1 }
                    if bit != (print[(y * page.width + x) * 4] < 128) { mismatches += 1 }
                }
            }
            #expect(filled > 100)
            #expect(mismatches == 0)
        }
    }
}
