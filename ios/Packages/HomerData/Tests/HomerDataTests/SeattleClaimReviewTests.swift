import CoreGraphics
import CryptoKit
import Foundation
import HomerContracts
import HomerDomain
import ImageIO
import PDFKit
import Testing
@testable import HomerData

@Suite struct SeattleClaimReviewTests {
    private func cash(_ cents: Int) -> Money { .init(amountCents: cents, currency: "USD") }

    private func setup() throws -> (SeattleTestMove, UUID) {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Bookcase\nPrivate family album")
        let id = try #require(try h.board.items.first { $0.label == "Bookcase" }?.id)
        try h.act(.condition(id, .item, .loaded, detail: "Shelf intact", capture: nil))
        let report = try h.act(.condition(id, .item, .damaged, detail: "Corner split", capture: nil))
        return (h, report)
    }

    private func document(_ bytes: Data, in h: SeattleTestMove) throws -> UUID {
        let pdf = try #require(PDFDocument(data: bytes))
        let event = try DocumentCommands.recordDocumentReceived(householdId: h.householdID, moveId: h.moveID,
            sha256: DocumentBlobStore.sha256Hex(bytes), pageCount: pdf.pageCount, byteCount: bytes.count, channel: .fileImport,
            receivedAt: Date(), context: h.command())
        try h.store.append([event])
        return event.streamId
    }

    @Test func reviewedAmountsRemainDistinctAndAreOptIn() throws {
        let (h, report) = try setup()
        let board = try h.board
        let issue = try #require(board.openIncidents.first)
        var edit = IssueRevision(issue, in: board)
        edit.remedy = "Repair the corner"
        edit.amount = "120.01"
        edit.declared = "150"
        edit.replacement = "411.32"
        edit.repair = "105.35"
        try h.store.saveIssue(edit, context: h.command())
        #expect(throws: IssueEditError.stale) { try h.store.saveIssue(edit, context: h.command()) }
        let saved = try h.board
        let values = try #require(saved.lossValues[report])
        #expect(saved.issues[report]?.value.amount == cash(12001))
        #expect(values.value.declaredValue == cash(15000))
        #expect(values.value.replacementCost == cash(41132))
        #expect(values.value.repairEstimate == cash(10535))
        let review = try ClaimReview(board: saved, incidentID: report)
        var selection = ClaimSelection()
        let initial = try review.selected(selection)
        #expect(initial.records.isEmpty && initial.photos.isEmpty && initial.pages.isEmpty)
        #expect(initial.text.contains("$120.01"))
        #expect(initial.text.contains("Cloud receipt unavailable"))
        #expect(initial.text.contains("Pickup photo unavailable"))
        #expect(!initial.text.contains("411.32"))
        #expect(!initial.text.contains("Corner split"))
        #expect(!initial.text.contains("Private family"))
        selection.records = [values.id, report]
        let updated = try review.selected(selection)
        #expect(updated.text.contains("Corner split"))
        #expect(!updated.text.contains("Shelf intact"))
        #expect(updated.text.contains("Replacement estimate · $411.32"))
        #expect(updated.text.contains("Repair estimate · $105.35"))
        #expect(updated.text.contains("Declared value · $150.00"))
        #expect(updated.text.contains("Requested amount · $120.01"))
        #expect(updated.pdfText.contains("No photos or document pages attached."))
        #expect(updated.records.map(\.id) == [report, values.id])
        let replay = try HouseholdStore()
        try replay.append(Array(h.store.pendingEnvelopes().reversed()))
        let other = try #require(try replay.moveBoard(id: h.moveID))
        #expect(try ClaimReview(board: other, incidentID: report).selected(selection) == updated)
    }

    @Test func erasureRemovesAllVersionsAndBlocksAStaleDraft() throws {
        let (h, report) = try setup()
        let old = try h.act(.lossValues(report, declared: nil, replacement: cash(12_300), repair: nil))
        let newest = try h.act(.lossValues(report, declared: nil, replacement: cash(16_500), repair: cash(9_900)))
        let saved = try h.board
        let issue = try #require(saved.openIncidents.first)
        var edit = IssueRevision(issue, in: saved)
        edit.replacement = ""
        edit.repair = ""
        #expect(edit.clearing)
        #expect(throws: IssueEditError.eraseConfirmation) { try h.store.saveIssue(edit, context: h.command()) }
        #expect(try h.board.issues[report] == nil)
        edit.erasePreviousValues = true
        try h.store.saveIssue(edit, context: h.command())
        let after = try h.board
        #expect(after.lossValues[report] == nil)
        #expect(!after.entries.contains { $0.streamId == old || $0.streamId == newest })
        var selection = ClaimSelection()
        selection.records = [newest]
        #expect(throws: ClaimReviewError.stale) { try ClaimReview(board: after, incidentID: report).selected(selection) }
        #expect(try h.store.envelopes(streamId: old).count == 1)
        guard case .subjectDeleted? = try h.store.envelopes(streamId: newest).first?.event else {
            Issue.record("The earlier loss amounts remained readable.")
            return
        }
    }

    @Test func aNewObservationInvalidatesEarlierNotesAndOpenForms() throws {
        let (h, report) = try setup()
        let board = try h.board
        let issue = try #require(board.openIncidents.first)
        let edit = IssueRevision(issue, in: board)
        let line = try #require(board.items.first { $0.label == "Bookcase" })
        try h.act(.condition(line.id, .item, .damaged, detail: "Upper corner split", capture: nil))
        #expect(throws: IssueEditError.stale) { try h.store.saveIssue(edit, context: h.command()) }
        var selected = ClaimSelection()
        selected.records = [report]
        #expect(throws: ClaimReviewError.stale) { try ClaimReview(board: h.board, incidentID: report).selected(selected) }
        #expect(try h.board.openIncidents.first?.id == report)
        try h.act(.condition(line.id, .item, .received, detail: nil, capture: nil))
        #expect(throws: ClaimReviewError.stale) { try ClaimReview(board: h.board, incidentID: report) }
    }

    @Test func selectIndividualPaymentsAndCorrespondenceForTheRightOffer() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let terms = try OfferReading(pasted: "Company: Sample Movers\nRole: Carrier\nTotal: $1,200.55\nTerms: Private cargo note")
        let offer = try h.act(.offer(terms.terms, kind: .agreed, baseline: nil, document: nil))
        try h.act(.plan(.professional, .household, .cost, offer: offer))
        let payment = try h.act(.money(.payment, cash(85_000), reason: "Private card note"))
        try h.act(.money(.refund, cash(1_000), reason: "Private refund note"))
        let other = try h.act(.money(.payment, cash(7_102), reason: "Storage", link: .specified(nil)))
        let request = try h.act(.money(.extraRequested, cash(90_000), reason: "Shuttle"))
        let note = try h.act(.journal(.correspondence, "Requested the tariff by email", capture: nil))
        try h.act(.journal(.crew, "Private truck tag", capture: nil))
        #expect(throws: MoveInputError.reference) { try h.act(.lossValues(request, declared: cash(125), replacement: nil, repair: nil)) }
        let review = try ClaimReview(board: h.board, incidentID: request)
        var choice = ClaimSelection()
        choice.records = [payment, note]
        let copy = try review.selected(choice)
        #expect(copy.text.contains("Requested the tariff"))
        #expect(copy.text.contains("$850.00"))
        #expect(!copy.text.contains("Private"))
        #expect(!copy.text.contains("Shuttle"))
        #expect(!copy.text.contains("$10.00"))
        #expect(!copy.text.contains("$71.02"))
        choice.records.insert(other)
        #expect(throws: ClaimReviewError.stale) { try review.selected(choice) }
        choice.records = [note]
        try h.act(.delete(note))
        #expect(throws: ClaimReviewError.stale) { try ClaimReview(board: h.board, incidentID: request).selected(choice) }
    }

    private func paper() throws -> Data {
        let book = PDFDocument()
        for (i, title) in ["Hidden invoice", "Selected receipt", "Access code: 9384"].enumerated() {
            let data = NSMutableData()
            var rect = CGRect(x: 0, y: 0, width: 612, height: 792)
            let consumer = try #require(CGDataConsumer(data: data))
            let context = try #require(CGContext(consumer: consumer, mediaBox: &rect, nil))
            context.beginPDFPage(nil)
            context.setFillColor(red: i == 0 ? 1 : 0, green: i == 1 ? 1 : 0, blue: i == 2 ? 1 : 0, alpha: 1)
            context.fill(rect)
            let heading = try #require(PDFDocument(data: TextPDFRenderer.render(title: title, bodyText: "Private backing text")))
            let text = try #require(heading.page(at: 0))
            text.draw(with: .mediaBox, to: context)
            context.endPDFPage()
            context.closePDF()
            let sheet = try #require(PDFDocument(data: data as Data))
            let page = try #require(sheet.page(at: 0))
            if i == 1 { page.rotation = 90 }
            book.insert(page, at: i)
        }
        book.documentAttributes = [PDFDocumentAttribute.titleAttribute: "Sensitive source metadata"]
        return try #require(book.dataRepresentation())
    }

    private func greenCenter(_ page: PDFPage) throws -> Bool {
        try greenLevel(page) > 215
    }

    private func greenLevel(_ page: PDFPage) throws -> Int {
        var bytes = [UInt8](repeating: 0, count: 4)
        try bytes.withUnsafeMutableBytes { raw in
            let context = try #require(CGContext(data: raw.baseAddress, width: 1, height: 1, bitsPerComponent: 8,
                bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.translateBy(x: -306, y: -337)
            page.draw(with: .mediaBox, to: context)
        }
        #expect(bytes[0] < 30 && bytes[2] < 30 && bytes[3] > 240)
        return Int(bytes[1])
    }

    @Test func onlySelectedPagePixelsCrossTheExportBoundary() throws {
        let (h, report) = try setup()
        let bytes = try paper()
        let original = try #require(PDFDocument(data: bytes))
        #expect(original.string?.contains("Selected receipt") == true)
        #expect(original.string?.contains("Hidden invoice") == true)
        let id = try document(bytes, in: h)
        let review = try ClaimReview(board: h.board, incidentID: report)
        let doc = try #require(review.papers.first)
        var choice = ClaimSelection()
        let selected = ClaimPage(paper: doc, number: 2)
        choice.pages = [selected]
        let plan = try review.selected(choice)
        #expect(!plan.text.contains("Selected receipt"))
        #expect(plan.pdfText.contains("page 2 of 3"))
        #expect(plan.pdfText.contains(DocumentBlobStore.sha256Hex(bytes)))
        let preview = try ClaimPacket.preview(selected, bytes: bytes)
        let sheet = try #require(PDFDocument(data: preview))
        #expect(sheet.pageCount == 1)
        let visiblePage = try #require(sheet.page(at: 0))
        #expect(try greenCenter(visiblePage))
        var reads = [UUID]()
        let exported = try ClaimPacket.render(plan, photo: { _ in Issue.record("Unexpected photo access"); return nil },
                                               document: { reads.append($0); return bytes })
        #expect(reads == [id])
        let pdf = try #require(PDFDocument(data: exported))
        #expect(pdf.pageCount >= 2)
        let exportPage = try #require(pdf.page(at: pdf.pageCount - 1))
        #expect(try greenCenter(exportPage))
        #expect(pdf.string?.contains("Selected receipt") == false)
        #expect(pdf.string?.contains("Private backing text") == false)
        #expect(pdf.string?.contains("Hidden invoice") == false)
        #expect(pdf.string?.contains("9384") == false)
        #expect(pdf.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String != "Sensitive source metadata")
        let first = try #require(pdf.page(at: pdf.pageCount - 1))
        #expect(first.annotations.isEmpty)
        #expect(first.string?.contains("Document page") == true)
    }

    private func jpegWithLocation(_ green: CGFloat) throws -> Data {
        let bytes = NSMutableData()
        let context = try #require(CGContext(data: nil, width: 200, height: 300, bitsPerComponent: 8, bytesPerRow: 0,
                                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(red: 0, green: green, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 200, height: 300))
        let image = try #require(context.makeImage())
        let writer = try #require(CGImageDestinationCreateWithData(bytes, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(writer, image, [
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 47.1, kCGImagePropertyGPSLatitudeRef: "N"],
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFArtist: "Secret photographer"]
        ] as CFDictionary)
        guard CGImageDestinationFinalize(writer) else { throw MoveInputError.invalid }
        return bytes as Data
    }

    @Test func allThreeObservationsCanBeIncludedAfterIndividualSelection() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("6 x Chair")
        let id = try #require(try h.board.items.first?.id)
        var images = [UUID: Data]()
        func photo(_ point: CustodyPoint, _ green: CGFloat) throws -> UUID {
            let raw = try jpegWithLocation(green)
            let file = try h.capture(raw, point: point)
            images[file] = raw
            return file
        }
        let before = try photo(.pickup, 0)
        try h.act(.condition(id, .item, .beforeLoading, detail: "Private note", capture: before))
        let load = try photo(.pickup, 0.5)
        try h.act(.condition(id, .item, .loaded, detail: nil, capture: load))
        try h.act(.stage(.delivery))
        let after = try photo(.delivery, 1)
        let report = try h.act(.condition(id, .item, .countedDelivery, detail: nil, capture: after,
                                          tally: .init(expected: 6, present: 4, damaged: 1, missing: 1)))
        let review = try ClaimReview(board: h.board, incidentID: report)
        let none = try review.selected(.init())
        #expect(none.photos.isEmpty && none.records.isEmpty)
        let text = try ClaimPacket.render(none, photo: { _ in Issue.record("No files requested"); return nil }, document: { _ in nil })
        // Attachment captions can repaginate the introduction. Compare the
        // exact cover text for each selection, then test each image's pixels.
        func intro(_ plan: ClaimCopy) throws -> Int {
            let bytes = TextPDFRenderer.render(title: "", bodyText: ClassERedaction.redactClassE(plan.pdfText))
            return try #require(PDFDocument(data: bytes)?.pageCount)
        }
        #expect(try PDFDocument(data: text)?.pageCount == intro(none))
        var selection = ClaimSelection()
        selection.photos = Set(images.keys)
        let copy = try review.selected(selection)
        #expect(copy.photos.map(\.id) == [before, load, after])
        #expect(copy.text.contains("2 affected") && !copy.text.contains("Private note"))
        let full = try ClaimPacket.render(copy, photo: { images[$0] }, document: { _ in nil })
        let packet = try #require(PDFDocument(data: full))
        let first = try intro(copy)
        #expect(packet.pageCount == first + 3)
        let colors = try (0...2).map { offset in
            let page = try #require(packet.page(at: first + offset))
            return try greenLevel(page)
        }
        #expect(colors[0] < 30 && (75...180).contains(colors[1]) && colors[2] > 220)
        #expect(!String(decoding: full, as: UTF8.self).contains("Secret photographer"))
        images.removeValue(forKey: load)
        #expect(throws: ClaimReviewError.unreadable) {
            try ClaimPacket.render(copy, photo: { images[$0] }, document: { _ in nil })
        }
        selection.photos.remove(load)
        let fewer = try review.selected(selection)
        let two = try ClaimPacket.render(fewer, photo: { images[$0] }, document: { _ in nil })
        let rest = try #require(PDFDocument(data: two))
        let start = try intro(fewer)
        #expect(rest.pageCount == start + 2)
        #expect(try greenLevel(#require(rest.page(at: start))) < 30)
        #expect(try greenLevel(#require(rest.page(at: start + 1))) > 220)
    }

    @Test func photographingPaperWorksBeforeAddingInventoryAndStripsFileMetadata() async throws {
        let h = try SeattleTestMove(HouseholdStore())
        let raw = try jpegWithLocation(1)
        let first = try await PaperScan.prepare(raw)
        let second = try await PaperScan.prepare(jpegWithLocation(0))
        let original = try #require(CGImageSourceCreateWithData(raw as CFData, nil))
        let props = try #require(CGImageSourceCopyPropertiesAtIndex(original, 0, nil) as? [CFString: Any])
        #expect(props[kCGImagePropertyGPSDictionary] != nil)
        let cleaned = try #require(CGImageSourceCreateWithData(first.image as CFData, nil))
        let result = try #require(CGImageSourceCopyPropertiesAtIndex(cleaned, 0, nil) as? [CFString: Any])
        #expect(result[kCGImagePropertyGPSDictionary] == nil)
        let information = result[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        #expect(information?[kCGImagePropertyTIFFArtist] == nil)
        var draft = PaperScan()
        await #expect(throws: PaperScan.Failure.empty) { try await draft.pdf() }
        await #expect(throws: PaperScan.Failure.unreadable) { try await PaperScan.prepare(Data("bad".utf8)) }
        try draft.add(second)
        try draft.add(first)
        try draft.add(first)
        draft.moveEarlier(first.id)
        draft.rotate(first.id)
        #expect(draft.pages.count == 2)
        #expect(draft.pages.first?.quarterTurns == 1)
        let copy = try await draft.pdf()
        let pdf = try #require(PDFDocument(data: copy))
        let page = try #require(pdf.page(at: 0))
        #expect(try greenCenter(page))
        #expect(pdf.pageCount == 2)
        #expect(!String(decoding: copy, as: UTF8.self).contains("Secret photographer"))
        #expect(try h.board.documents.isEmpty)
        #expect(try PaperScan.pageCount(copy) == 2)
        let saved = try DocumentCommands.recordDocumentReceived(householdId: h.householdID, moveId: h.moveID,
            sha256: DocumentBlobStore.sha256Hex(copy), pageCount: 2, byteCount: copy.count, channel: .paperCopy,
            receivedAt: Date(), context: h.command())
        let doc = saved.streamId
        let wrong = try DocumentCommands.recordUserClassification(householdId: h.householdID, documentId: UUID(), kind: .receipt, context: h.command())
        #expect(throws: MoveInputError.reference) { try h.store.appendLocalMedia(saved, related: [wrong]) }
        #expect(try h.board.documents.isEmpty)
        let tag = try DocumentCommands.recordUserClassification(householdId: h.householdID, documentId: doc, kind: .receipt, context: h.command())
        try h.store.appendLocalMedia(saved, related: [tag])
        let ready = try h.board
        #expect(ready.items.isEmpty && ready.captures.isEmpty)
        #expect(ready.documents.first?.channel == .paperCopy && ready.documents.first?.kind == .receipt)
        #expect(try !h.store.allowsDocumentNetwork(householdID: h.householdID, documentID: doc))
        draft.remove(first.id)
        #expect(draft.pages.first?.id == second.id)
    }

    @Test func missingChangedOrOverbroadSourcesStopTheEntireCopy() throws {
        let (h, report) = try setup()
        let data = try paper()
        let id = try document(data, in: h)
        let current = try ClaimReview(board: h.board, incidentID: report)
        let doc = try #require(current.papers.first)
        var choice = ClaimSelection()
        choice.pages = [.init(paper: doc, number: 1)]
        let plan = try current.selected(choice)
        #expect(throws: ClaimReviewError.unreadable) { try ClaimPacket.render(plan, photo: { _ in nil }, document: { _ in nil }) }
        #expect(throws: ClaimReviewError.changed) { try ClaimPacket.render(plan, photo: { _ in nil }, document: { _ in Data("other".utf8) }) }
        #expect(throws: ClaimReviewError.privateContent) { try ClaimPacket.preview(.init(paper: doc, number: 3), bytes: data) }
        choice.pages = [.init(paper: doc, number: 4)]
        #expect(throws: ClaimReviewError.invalidPage) { try current.selected(choice) }
        choice.pages = Set((1...13).map { ClaimPage(paper: doc, number: $0) })
        #expect(throws: ClaimReviewError.tooLong) { try current.selected(choice) }
        choice.pages = [.init(paper: doc, number: 2)]
        try h.store.append([DocumentCommands.deleteDocument(householdId: h.householdID, documentId: id, context: h.command())])
        #expect(throws: ClaimReviewError.stale) { try ClaimReview(board: h.board, incidentID: report).selected(choice) }
        #expect(try ClaimReview(board: h.board, incidentID: report).papers.isEmpty)
    }
}

extension SeattleClaimReviewTests {
    private func letter(_ board: MoveBoard? = nil, spanish: Bool = false) -> LossLetter {
        var draft = LossLetter(in: board, spanish: spanish, practice: true, day: .init(year: 2028, month: 2, day: 29))
        draft.service = .washington
        draft.to = "Fictional North Carrier"
        draft.from = "Rosa Muñoz"
        draft.reference = "M-75/A"
        return draft
    }
    private func accepted(_ letter: LossLetter, board: MoveBoard? = nil) throws -> LossCopy {
        let first = try letter.review(in: board)
        var check = LossConsent(first)
        check.intent = true
        check.privateCopy = true
        return try check.approved(letter, in: board)
    }
    private func exportTest(_ data: Data, name: String) throws {
        if let dir = ProcessInfo.processInfo.environment["HOMER_TEST_LETTERS"] {
            let file = URL(fileURLWithPath: dir, isDirectory: true).appendingPathComponent(name + ".pdf")
            try data.write(to: file, options: .atomic)
        }
    }
    @Test func exportedByteLimitAppliesToEachFinishedPageAndTheFinalDocument() throws {
        try LossPacket.check(40_000_000)
        #expect(throws: ClaimReviewError.tooLong) { try LossPacket.check(40_000_001) }

        var painted = [Int]()
        var measured = [Int]()
        do {
            _ = try LetterPaper.document([1, 2, 3], checkSize: { size in
                measured.append(size)
                if measured.count == 2 { throw ClaimReviewError.tooLong }
            }) { sheet, page, _ in
                painted.append(page)
                sheet.label("Synthetic page", 48, 60, 12)
            }
            Issue.record("Returned a partial packet")
        } catch ClaimReviewError.tooLong {}
        #expect(painted == [1, 2] && measured.count == 2)
        measured.removeAll()
        let bytes = try LetterPaper.document([1, 2], checkSize: { measured.append($0) }) { sheet, _, _ in
            sheet.label("No original documents", 48, 60, 12)
        }
        #expect(measured.count == 3 && measured.last == bytes.count)
        #expect(PDFDocument(data: bytes)?.pageCount == 2)
    }

    @Test func cancelledPacketCannotProduceAFile() async throws {
        var draft = letter()
        var line = try draft.begin()
        line.piece = "Desk lamp"
        line.missing = "1"
        line.money = "24.80"
        try draft.keep(line)
        let copy = try accepted(draft)
        let child = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await LossPacket.letter(copy)
        }
        await #expect(throws: CancellationError.self) { try await child.value }
        let again = try await LossPacket.letter(copy)
        #expect(PDFDocument(data: again)?.pageCount == 1)
    }

    @Test(arguments: [true, false]) func longClaimLetterPagination(spanish: Bool) async throws {
        var draft = letter(spanish: spanish)
        let desc = String(repeating: "La superficie quedó rayada al llegar. ", count: 6)
        for k in 1...100 {
            var row = try draft.begin()
            row.piece = "Wooden chair \(k) · " + String(repeating: "p", count: 78)
            row.missing = "2"
            row.damaged = "1"
            row.detail = desc
            row.money = "42.13"
            try draft.keep(row)
        }
        let approved = try accepted(draft)
        let bytes = try await LossPacket.letter(approved)
        try exportTest(bytes, name: spanish ? "claim-many-es" : "claim-many-en")
        let result = try #require(PDFDocument(data: bytes))
        #expect(result.pageCount > 10 && result.pageCount < 80)
        var startCount = 0
        for i in 0..<result.pageCount {
            let page = try #require(result.page(at: i))
            let text = try #require(page.string)
            #expect(page.annotations.isEmpty)
            #expect(page.bounds(for: .mediaBox).size == CGSize(width: 612, height: 792))
            let starts = text.components(separatedBy: "Wooden chair ").count - 1
            let prices = text.components(separatedBy: "$42.13").count - 1
            #expect(starts == prices)
            startCount += starts
            #expect(text.contains(draft.words[.pageName] + " \(i+1) / \(result.pageCount)"))
            #expect(text.contains(draft.words[.practice]))
            if i == 0 {
                #expect(text.contains("Rosa Muñoz"))
                #expect(text.contains("2028-02-29"))
            }
            if i == result.pageCount - 1 {
                #expect(text.contains("$4,213.00 USD"))
                #expect(text.contains(draft.words[.total]))
            }
        }
        #expect(startCount == 100)
    }

    // Scan all bytes for the four-digit practice code. This writer also
    // repeats a generated document ID as two 32-digit hex strings. A match
    // inside those two fields alone says nothing about the unselected page.
    // Only recognize the exact final trailer observed from this renderer.
    // Any other format, mismatched ID, extra match or bad offset fails.
    private func containsPracticeCode(_ data: Data) -> Bool {
        let code = "9384"
        for encoding in [String.Encoding.utf16BigEndian, .utf16LittleEndian] {
            if let bytes = code.data(using: encoding), data.range(of: bytes) != nil { return true }
        }
        let marker = Data(code.utf8)
        guard data.range(of: marker) != nil else { return false }
        let tail = Data("\ntrailer\n".utf8)
        let pattern = #"\A<< /Size [0-9]+ /Root [0-9]+ 0 R /Info [0-9]+ 0 R /ID \[ <([a-f0-9]{32})>\n<(\1)> \] >>\nstartxref\n([0-9]+)\n%%EOF\n\z"#
        guard let trailer = data.range(of: tail, options: .backwards),
            data.endIndex - trailer.upperBound < 256,
            let text = String(data: data[trailer.upperBound...], encoding: .ascii),
            let regex = try? NSRegularExpression(pattern: pattern),
            let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
            let offset = Range(match.range(at: 3), in: text).flatMap({ Int(text[$0]) }),
            offset >= 0, offset < trailer.lowerBound - data.startIndex,
            data.dropFirst(offset).starts(with: "xref\n".utf8)
        else { return true }

        var inspected = data
        for n in [1, 2] {
            let start = trailer.upperBound + match.range(at: n).location
            inspected.resetBytes(in: start..<(start + 32))
        }
        return inspected.range(of: marker) != nil
    }

    @Test func aDocumentIDCanContainThePracticeCodeButTheLetterCannot() throws {
        let id = "ab4440e5a21dbafe89be9384e475f822"
        // Build the tail independently of the OS writer. The same code
        // can occur in the body or in a second, non-trailer ID.
        func sample(_ body: Data = Data(), second: String? = nil, offset: Int? = nil) -> Data {
            var bytes = Data("%PDF-1.7\n".utf8) + body
            let xref = offset ?? bytes.count
            bytes.append(Data("xref\n0 1\n0000000000 65535 f \ntrailer\n".utf8))
            let fields = "<< /Size 29 /Root 23 0 R /Info 28 0 R /ID [ <\(id)>\n<\(second ?? id)> ] >>\n"
            bytes.append(Data((fields + "startxref\n\(xref)\n%%EOF\n").utf8))
            return bytes
        }
        let sampleID = sample()
        #expect(sampleID.range(of: Data("9384".utf8)) != nil)
        #expect(!containsPracticeCode(sampleID))
        #expect(containsPracticeCode(sample(Data("9384".utf8))))
        #expect(containsPracticeCode(sample(sampleID)))
        #expect(containsPracticeCode(sample(second: String(repeating: "c", count: 32))))
        #expect(containsPracticeCode(sample(offset: 0)))
        #expect(containsPracticeCode(sampleID + Data("9384".utf8)))
        #expect(containsPracticeCode(Data("9384".utf8)))
        for encoding in [String.Encoding.utf16BigEndian, .utf16LittleEndian] {
            let word = try #require("9384".data(using: encoding))
            #expect(containsPracticeCode(sample(word)))
        }
    }

    @Test func attachmentPrivacyInAReviewedLetter() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("6 x Chair\nSpare curtain")
        let id = try #require(try h.board.items.first { $0.label == "Chair" }?.id)
        let a = try jpegWithLocation(0)
        let z = try jpegWithLocation(1)
        let before = try h.capture(a, point: .pickup)
        let after = try h.capture(z, point: .delivery)
        try h.act(.condition(id, .item, .beforeLoading, detail: "Internal family note", capture: before))
        try h.act(.stage(.pickup))
        try h.act(.condition(id, .item, .loaded, detail: nil, capture: nil))
        try h.act(.stage(.delivery))
        let report = try h.act(
            .condition(
                id, .item, .countedDelivery, detail: "Do not publish", capture: after,
                tally: .init(expected: 6, present: 3, damaged: 1, missing: 2)))
        try h.act(.money(.extraRequested, cash(25000), reason: "Lift fee"))
        let bytes = try paper()
        let paperID = try document(bytes, in: h)
        let board = try h.board
        var draft = letter(board, spanish: true)
        var row = try draft.begin(report)
        row.piece = "Juego de sillas"
        row.detail = "Pata delantera rota"
        row.money = "142.17"
        try draft.keep(row)
        let none = try accepted(draft, board: board)
        let first = try LossPacket.render(
            none,
            photo: { _ in
                Issue.record("Unrequested photo")
                return nil
            },
            document: { _ in
                Issue.record("Unrequested page")
                return nil
            })
        #expect(PDFDocument(data: first)?.pageCount == 1)
        let paper = try #require(draft.choices.papers.first)
        draft.evidence.photos = [after, before]
        draft.evidence.pages = [.init(paper: paper, number: 2)]
        let copy = try accepted(draft, board: board)
        var files = [UUID]()
        let out = try LossPacket.render(
            copy,
            photo: { id in
                files.append(id)
                return id == before ? a : z
            },
            document: { id in
                files.append(id)
                return bytes
            })
        #expect(files == [before, after, paperID])
        try exportTest(out, name: "claim-evidence")
        let pdf = try #require(PDFDocument(data: out))
        #expect(pdf.pageCount == 4)
        let output = try #require(pdf.string)
        #expect(output.contains("Juego de sillas"))
        #expect(output.contains("142.17 USD"))
        #expect(output.contains("Bien 1 · Antes de la carga") && output.contains("Bien 1 · Al entregar"))
        #expect(output.contains("Documento 1") && output.contains("Página 2 / 3"))
        for term in [
            "Hidden invoice", "Selected receipt", "Private backing text", "Secret photographer", "9384",
            "Internal family", "Do not publish", "Spare curtain", "Kitchen", "Lift fee", "250.00", "Bellevue",
            "Seattle", "SHA-256", paper.sourceSHA256, h.moveID.uuidString,
        ] {
            #expect(!output.contains(term), "No \(term) in the letter PDF")
            if term == "9384" {
                #expect(!containsPracticeCode(out))
            } else {
                #expect(out.range(of: Data(term.utf8)) == nil, "Unexpected raw term in the practice letter")
            }
        }
        for privateValue in ["Exif", "Sensitive source metadata", "GPSLatitude", "Secret photographer"] {
            #expect(out.range(of: Data(privateValue.utf8)) == nil)
        }
        #expect(pdf.documentAttributes?[PDFDocumentAttribute.titleAttribute] == nil)
        for i in 0..<4 {
            let page = try #require(pdf.page(at: i))
            #expect(page.annotations.isEmpty)
            #expect(page.string?.contains("Página \(i+1) / 4") == true)
            if i == 1 { #expect(try greenLevel(page) < 35) }
            if i > 1 { #expect(try greenCenter(page)) }
        }
        #expect(throws: ClaimReviewError.unreadable) {
            try LossPacket.render(copy, photo: { _ in nil }, document: { _ in bytes })
        }
        #expect(throws: ClaimReviewError.changed) {
            try LossPacket.render(copy, photo: { _ in z }, document: { _ in bytes })
        }
        let images = [before: a, after: z]
        #expect(throws: ClaimReviewError.changed) {
            try LossPacket.render(copy, photo: { images[$0] }, document: { _ in first })
        }
        #expect(throws: ClaimReviewError.unreadable) {
            try LossPacket.render(copy, photo: { images[$0] }, document: { _ in nil })
        }
        draft.evidence.pages = [.init(paper: paper, number: 3)]
        let blocked = try accepted(draft, board: board)
        #expect(throws: ClaimReviewError.privateContent) {
            try LossPacket.render(blocked, photo: { images[$0] }, document: { _ in bytes })
        }
        draft.evidence = .init()
        #expect(try accepted(draft, board: h.board) == none)
        #expect(try h.board.entries.map(\.id) == board.entries.map(\.id))
        #expect(try h.board.issues[report] == nil)
        let previous = try draft.review(in: board)
        var check = LossConsent(previous)
        check.intent = true
        check.privateCopy = true
        try h.act(.condition(id, .item, .received, detail: nil, capture: nil))
        #expect(throws: LossProblem(.stale)) { try check.approved(draft, in: h.board) }
        #expect(try h.board.openIncidents.count == 1)
    }
}

extension SeattleClaimReviewTests {
    @Test func encryptedAttachmentsMustStillBePresentWhenSharing() async throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Bookcase")
        let id = try #require(try h.board.items.first?.id)
        let jpeg = try jpegWithLocation(1)
        let paper = try paper()
        let photoID = try h.capture(jpeg, point: .delivery)
        let paperID = try document(paper, in: h)
        let report = try h.act(.condition(id, .item, .damaged, detail: nil, capture: photoID))
        let draftBoard = try #require(try h.store.helperBoard(id: h.moveID, household: h.householdID))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let keys = InMemoryHouseholdKeyStore()
        try keys.store(SymmetricKey(size: .bits256), householdId: h.householdID)
        let captures = try CaptureBlobStore(directory: root.appendingPathComponent("pictures"), keyStore: keys)
        let documents = try DocumentBlobStore(directory: root.appendingPathComponent("papers"), keyStore: keys)
        var draft = letter(draftBoard)
        var item = try draft.begin(report)
        item.piece = "Bookcase"
        item.detail = "Cracked shelf"
        item.money = "8.05"
        try draft.keep(item)
        let sheet = try #require(draft.choices.papers.first)
        let page = ClaimPage(paper: sheet, number: 2)
        draft.evidence.photos = [photoID]
        draft.evidence.pages = [page]
        let copy = try accepted(draft, board: draftBoard)
        await #expect(throws: ClaimReviewError.stale) { try await LossPacket.letter(copy) }
        await #expect(throws: ClaimReviewError.unreadable) {
            try await LossPacket.prepare(copy, captures: captures, documents: documents)
        }
        try captures.encryptAndSave(plaintext: jpeg, householdId: h.householdID, captureId: photoID)
        try documents.encryptAndSave(plaintext: paper, householdId: h.householdID, documentId: paperID)
        let alone = try await LossPacket.page(page, owner: h.householdID, documents: documents, spanish: true)
        let source = try #require(PDFDocument(data: alone))
        #expect(source.pageCount == 1 && source.string?.contains("Página 2 / 3") == true)
        #expect(try greenCenter(#require(source.page(at: 0))))
        let pdf = try await LossPacket.prepare(copy, captures: captures, documents: documents)
        #expect(PDFDocument(data: pdf)?.pageCount == 3)
        try await LossPacket.verify(copy, captures: captures, documents: documents)
        try documents.encryptAndSave(plaintext: alone, householdId: h.householdID, documentId: paperID)
        await #expect(throws: DocumentBlobStore.Error.hashMismatch) {
            try await LossPacket.verify(copy, captures: captures, documents: documents)
        }
        await #expect(throws: ClaimReviewError.unreadable) {
            try await LossPacket.prepare(copy, captures: captures, documents: documents)
        }
        try documents.encryptAndSave(plaintext: paper, householdId: h.householdID, documentId: paperID)
        try captures.encryptAndSave(plaintext: try jpegWithLocation(0), householdId: h.householdID, captureId: photoID)
        await #expect(throws: ClaimReviewError.unreadable) {
            try await LossPacket.verify(copy, captures: captures, documents: documents)
        }
        try captures.removeAllLocalFiles()
        await #expect(throws: ClaimReviewError.unreadable) {
            try await LossPacket.verify(copy, captures: captures, documents: documents)
        }
        draft.evidence.photos = []
        let reduced = try accepted(draft, board: h.board)
        let ready = try await LossPacket.prepare(reduced, captures: captures, documents: documents)
        #expect(PDFDocument(data: ready)?.pageCount == 2)
        #expect(try h.store.helperBoard(id: h.moveID, household: UUID()) == nil)
        #expect(try h.board.issues[report] == nil)
        #expect(try h.board.entries.map(\.id) == draftBoard.entries.map(\.id))
    }

    @Test func unavailableCopyPermissionPreventsAVisualExhibit() throws {
        let (h, report) = try setup()
        var rect = CGRect(x: 0, y: 0, width: 612, height: 792)
        let out = NSMutableData()
        let consumer = try #require(CGDataConsumer(data: out))
        let policy =
            [
                kCGPDFContextOwnerPassword as String: "sample printing policy",
                kCGPDFContextAllowsCopying as String: false,
            ] as [String: Any]
        let cg = try #require(CGContext(consumer: consumer, mediaBox: &rect, policy as CFDictionary))
        cg.beginPDFPage(nil)
        cg.fill(rect)
        cg.endPDFPage()
        cg.closePDF()
        let source = out as Data
        let original = try #require(PDFDocument(data: source))
        #expect(original.pageCount == 1 && !original.allowsCopying)
        _ = try document(source, in: h)
        let board = try h.board
        var draft = letter(board)
        var row = try draft.begin(report)
        row.piece = "Bookcase"
        row.detail = "Shelf cracked"
        row.money = "4.05"
        try draft.keep(row)
        let doc = try #require(draft.choices.papers.first)
        draft.evidence.pages = [.init(paper: doc, number: 1)]
        let copy = try accepted(draft, board: board)
        #expect(throws: ClaimReviewError.invalidPage) {
            try LossPacket.render(copy, photo: { _ in nil }, document: { _ in source })
        }
        draft.evidence = .init()
        let letter = try accepted(draft, board: board)
        #expect(try !LossPacket.render(letter, photo: { _ in nil }, document: { _ in nil }).isEmpty)
    }
}
