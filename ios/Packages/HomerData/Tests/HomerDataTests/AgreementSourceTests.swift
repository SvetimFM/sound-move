import Foundation
import HomerContracts
import HomerDomain
import PDFKit
import Testing

@testable import HomerData

@Suite struct AgreementSourceTests {
    @Test func selectedFilesAreBoundedBySizeAndCancellable() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("sample.pdf")
        let bytes = document
        try bytes.write(to: url)
        #expect(try await DocumentInbox.readSelection(url) == bytes)
        let handle = try FileHandle(forWritingTo: url)
        try handle.truncate(atOffset: UInt64(DocumentInbox.maxFileSizeBytes + 1))
        try handle.close()
        await #expect(throws: DocumentTextExtractor.ExtractionError.tooLong) {
            _ = try await DocumentInbox.readSelection(url)
        }
        try Data().write(to: url)
        for bad in [url, dir, URL(string: "https://example.invalid/offer.pdf")!] {
            await #expect(throws: CocoaError.self) { _ = try await DocumentInbox.readSelection(bad) }
        }
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            _ = try await DocumentInbox.readSelection(url)
        }
        await #expect(throws: CancellationError.self) { try await cancelled.value }
    }

    private let line = "Total: $5,220.00"
    private var document: Data {
        // A long text-layer agreement with mostly ordinary unrecognized lines.
        // Repeated headings and a similar longer label must not capture the focus.
        var body = "Company: Example Transport\nWA permit: HG000719\n"
        for n in 1...880 { body += "General household conditions. Keep a copy for your records. Section \(n)\n" }
        body += """
            End of service details
            No extra charge for a shuttle.
            Subtotal: $5,220.00
            Total: $5,220.00
            Deposit: $200
            Pickup: June 17–19, 2027
            Delivery: June 22 – July 2, 2027
            Cancel by: June 10, 2027
            Gate code 1324
            """
        return TextPDFRenderer.render(title: "Proposed revision", bodyText: body)
    }
    private func store(_ data: Data, _ h: SeattleTestMove) throws -> UUID {
        let pdf = try #require(PDFDocument(data: data))
        let event = try DocumentCommands.recordDocumentReceived(
            householdId: h.householdID, moveId: h.moveID,
            sha256: DocumentBlobStore.sha256Hex(data), pageCount: pdf.pageCount, byteCount: data.count,
            channel: .fileImport, receivedAt: Date(), context: h.command())
        try h.store.append([event])
        return event.streamId
    }

    @Test func reviewFromAnotherPhoneReopensTheExactPageOrExplainsWhy() async throws {
        let h = try SeattleTestMove(HouseholdStore())
        let data = document
        let doc = try store(data, h)
        let pdf = try #require(PDFDocument(data: data))
        #expect(pdf.pageCount >= 15)
        let earlier = try OfferReading(
            pasted: "Company: Example Transport\nTotal: $4850\nPickup: 6/17/2027\nDelivery: 6/22/2027 to 6/25/2027")
        let old = try h.act(.offer(earlier.terms, kind: .estimate, baseline: nil, document: nil))
        let reading = try await LocalAgreementReview.read(data)
        let terms = reading.terms
        #expect(terms.total?.amountCents == 522000)
        #expect(terms.delivery?.latestOn.description == "2027-07-02")
        let summary = AgreementComparison(from: earlier.terms, to: terms, today: .civil(Date()), reading: reading)
        #expect(summary.priceChangeCents == 37000 && summary.deliveryEndShift == 7)
        let revision = try h.act(
            .offer(terms, kind: .proposed, baseline: old, document: doc, anchors: reading.anchors(for: terms)))
        let fresh = try h.board
        #expect(fresh.agreementSources(for: old).isEmpty)
        let source = try #require(fresh.agreementSources(for: revision)[.total])
        #expect(source.page == pdf.pageCount || source.page == pdf.pageCount - 1)
        #expect(source.current(on: fresh))
        let text = try await AgreementSourceReader.line(source, in: data)
        #expect(text == line)
        let selection = try #require(AgreementSourceReader.uniqueSelection(line, page: source.page, in: pdf))
        #expect(selection.pages.first === pdf.page(at: source.page - 1))
        #expect(selection.string == line)
        #expect(AgreementSourceReader.uniqueSelection(line, page: 1, in: pdf) == nil)
        let other = try SeattleTestMove(HouseholdStore())
        #expect(try !source.current(on: other.board))
        let replica = MoveBoard(move: fresh.move, documents: fresh.documents, events: Array(fresh.entries.reversed()))
        #expect(source.current(on: replica))
        let event = try #require(fresh.entries.first(where: { $0.streamId == revision }))
        let json = String(decoding: try HomerJSON.encoder.encode(event), as: UTF8.self)
        let exposed = try reviewFields(containing: "1324", in: event, references: [h.moveID, doc, old])
        #expect(exposed.isEmpty)
        #expect(!json.contains("shuttle") && !json.contains("General household"))
        #expect(event.provenance.allSatisfy { $0.source.locator?.quote == nil })
        let otherBytes = TextPDFRenderer.render(title: "Unrelated", bodyText: line)
        await #expect(throws: MoveInputError.reference) { try await AgreementSourceReader.line(source, in: otherBytes) }
        #expect(try !h.store.allowsDocumentNetwork(householdID: h.householdID, documentID: doc))
        try h.store.append([
            DocumentCommands.deleteDocument(householdId: h.householdID, documentId: doc, context: h.command())
        ])
        let after = try h.board
        #expect(!source.current(on: after))
        #expect(after.agreementSources(for: revision).isEmpty)
        #expect(after.offers.count == 2 && after.offers.last?.value.terms.total?.amountCents == 522000)
    }

    @Test func correctionsAndReReadGuardAgainstMistakenCitations() async throws {
        let h = try SeattleTestMove(HouseholdStore())
        let data = TextPDFRenderer.render(
            title: "Written terms", bodyText: "Company: Example Transport\nTotal: $5,220.00\nDeposit: $250")
        let doc = try store(data, h)
        let reading = try await LocalAgreementReview.read(data)
        let updated = try OfferReading(pasted: "Company: Example Transport\nTotal: $5,220.01\nDeposit: $250").terms
        let written = try h.act(
            .offer(updated, kind: .estimate, baseline: nil, document: doc, anchors: reading.anchors(for: updated)))
        let manual = try h.act(.offer(updated, kind: .proposed, baseline: written, document: doc))
        let board = try h.board
        #expect(board.agreementSources(for: manual).isEmpty)
        #expect(board.agreementSources(for: written)[.total] == nil)
        #expect(board.agreementSources(for: written)[.deposit] != nil)

        // Model an old synced row that incorrectly tied its revised price
        // to an earlier page and line. Verifying the value must still fail.
        let wrong = try h.act(
            .offer(
                updated, kind: .proposed, baseline: written, document: doc, anchors: reading.anchors(for: reading.terms)
            ))
        let source = try #require(try h.board.agreementSources(for: wrong)[.total])
        #expect(try await AgreementSourceReader.line(source, in: data) == nil)
        #expect(try source.confirm(in: OfferReading(pasted: "Total: $5,220.01")) == nil)
    }

    @Test func theStoredVersionSelectsExactlyOneLineNumberingConvention() throws {
        let home = try SeattleTestMove(HouseholdStore())
        let data = TextPDFRenderer.render(title: "Example", bodyText: "Company: Cedar Example\nTotal: $500")
        let doc = try store(data, home)
        let label = "Pickup: 2028-02-29"
        let sheet = "\n \nCompany: Cedar Example\n" + label
        let original = DocumentText(text: SpanNormalization.joinPages([sheet]), pageCount: 1)
        let read = try OfferReading(pdf: original)
        let id = try home.act(.offer(read.terms, kind: .estimate, baseline: nil, document: doc,
                                     anchors: read.anchors(for: read.terms)))
        let current = try home.board
        let reference = try #require(current.agreementSources(for: id)[.pickup])
        #expect(reference.line == 4)
        #expect(try reference.confirm(in: original) == label)
        let event = try #require(current.entries.first { $0.streamId == id })
        let currentBytes = String(decoding: try HomerJSON.encoder.encode(event), as: UTF8.self)
        func replay(_ version: String, line: Int) throws -> AgreementSource? {
            let changed = currentBytes
                .replacingOccurrences(of: #""taskVersion":"2""#, with: "\"taskVersion\":\"\(version)\"")
                .replacingOccurrences(of: "Pickup · line 4", with: "Pickup · line \(line)")
                .replacingOccurrences(of: "Company · line 3", with: "Company · line 1")
            let older = try HomerJSON.decoder.decode(EventEnvelope.self, from: Data(changed.utf8))
            let rules = older.provenance.filter { $0.extractor.task == "labeled_offer" }
            #expect(rules.count == 2 && rules.allSatisfy { $0.extractor.taskVersion == version })
            let board = MoveBoard(move: current.move, documents: current.documents,
                                  events: current.entries.map { $0.id == event.id ? older : $0 })
            return board.agreementSources(for: id)[.pickup]
        }
        let legacy = try #require(try replay("1", line: 2))
        #expect(legacy.line == 2 && !legacy.current(on: current))
        #expect(try legacy.confirm(in: original) == label)
        #expect(try replay("1", line: 4)?.confirm(in: original) == nil)
        #expect(try replay("2", line: 2)?.confirm(in: original) == nil)
        #expect(try replay("99", line: 4) == nil)
    }

    @Test func samePageRepeatedTextOrSubstringsDoNotHighlight() throws {
        let bytes = TextPDFRenderer.render(
            title: "Table", bodyText: "Subtotal: $5,220.00\n" + line + "\n" + line + "\nOther Total: $5,220.00")
        let pdf = try #require(PDFDocument(data: bytes))
        for value in [line, "total: $5,220.00", "$5,220.00", "Total: $5,220", "", line + "\n" + line] {
            #expect(AgreementSourceReader.uniqueSelection(value, page: 1, in: pdf) == nil)
        }
        #expect(AgreementSourceReader.uniqueSelection("Subtotal: $5,220.00", page: 1, in: pdf) != nil)
        let scan = PDFDocument()
        scan.insert(PDFPage(), at: 0)
        #expect(AgreementSourceReader.uniqueSelection(line, page: 1, in: scan) == nil)
        #expect(AgreementSourceReader.uniqueSelection(line, page: 0, in: scan) == nil)
        #expect(AgreementSourceReader.uniqueSelection(line, page: 2, in: scan) == nil)
    }
}
