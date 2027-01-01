import Foundation
import HomerContracts
import HomerDomain
import PDFKit
import Testing

@testable import HomerData

#if DEBUG
@Suite struct SchedulePageTests {
    private let cover = """
        Company: Cedar Example
        Pickup date: 2028-02-29
        Delivery: 2028-03-07
        Return date: 2028-03-10
        """
    private let revised = "Recogida cancelada."
    private let second = "Read all service conditions before confirming"
    private func pixels(_ pdf: Data, page: Int) throws -> Data {
        let file = try #require(PDFDocument(data: pdf))
        let sheet = try #require(file.page(at: page - 1))
        let image = try #require(DocumentTextExtractor.rasterize(sheet, scale: 2))
        return try #require(image.dataProvider?.data) as Data
    }

    @Test func aDateOnlyAgreementChecksEveryPageAndWaitsForTheResident() async throws {
        let fm = FileManager.default
        let directory = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: directory) }
        let file = directory.appendingPathComponent("practice.sqlite")
        let home = try SeattleTestMove(HouseholdStore(path: file.path))
        let changed = try TwoPageQuote.pdf(heading: second, first: cover, imageLine: revised)
        let control = try TwoPageQuote.pdf(includeRevision: false, heading: second, first: cover)
        let text = try await LocalAgreementReview.source(changed)
        let other = try await LocalAgreementReview.source(control)
        #expect(text == other && text.pageCount == 2)
        #expect(!text.text.contains(revised) && !text.text.contains("$"))
        let stamped = try pixels(changed, page: 2)
        #expect(try stamped != pixels(control, page: 2))
        #expect(try pixels(changed, page: 1) == pixels(control, page: 1))
        let digest = DocumentBlobStore.sha256Hex(changed)
        let received = try DocumentCommands.recordDocumentReceived(
            householdId: home.householdID, moveId: home.moveID,
            sha256: digest, pageCount: text.pageCount, byteCount: changed.count,
            channel: .fileImport, receivedAt: Date(), context: home.command())
        try home.store.append([received])
        let before = try home.board
        let initial = try home.store.pendingEnvelopes().map(\.id)
        let message = second + "\n" + revised + "\nGate code 479055"
        let recognizePage: QuoteDocumentReview.Recognizer = { [cover] page, image, _ in
            guard page == 2 else { return cover }
            let bytes = try #require(image.dataProvider?.data)
            #expect(bytes as Data == stamped)
            return message
        }
        let reading = try await LocalAgreementReview.read(changed, expectedSHA256: digest, recognize: recognizePage)
        #expect(reading.terms.pickup == nil && reading.terms.delivery?.earliestOn.description == "2028-03-07")
        let issue = try #require(reading.dateIssues.first)
        #expect(issue.field == .pickup && issue.check == .image(2) && issue.other == nil)
        #expect(reading.unresolved == [.pickup])
        #expect(!issue.explanation.contains("479055") && !issue.explanation.contains("line"))
        let rental = try await BookingReview.prepare(changed, expectedSHA256: digest, recognize: recognizePage)
        #expect(rental.local.terms.startWindow == nil && rental.local.terms.endWindow != nil)
        #expect(rental.local.dateIssues.first?.check == .image(2))
        let selected = try #require(rental.available)
        #expect(!selected.documentText.text.contains(revised) && !selected.documentText.text.contains("479055"))
        let partial = try await LocalAgreementReview.read(changed, expectedSHA256: digest) { [cover] page, _, _ in
            if page == 1 { return cover }
            throw DocumentTextExtractor.ExtractionError.unreadablePDF
        }
        #expect(partial.terms.pickup == nil && partial.terms.delivery == nil)
        #expect(partial.dateIssues.map(\.check) == [.incomplete, .incomplete])
        let cancelling = Task {
            try await LocalAgreementReview.read(changed, expectedSHA256: digest) { [cover] page, _, _ in
                if page == 1 { return cover }
                throw CancellationError()
            }
        }
        await #expect(throws: CancellationError.self) { _ = try await cancelling.value }
        #expect(try home.store.pendingEnvelopes().map(\.id) == initial)
        let afterReview = try home.board
        #expect(afterReview.offers.isEmpty && afterReview.reservations.isEmpty)
        #expect(try !home.store.allowsDocumentNetwork(householdID: home.householdID, documentID: received.streamId))
        let typed = try OfferReading(pasted: cover.replacingOccurrences(of: "2028-02-29", with: "2028-03-02"))
        let original = try OfferReading(pasted: cover)
        for manual in [typed.terms, original.terms] {
            #expect(!reading.anchors(for: manual).contains { $0.field == .pickup })
        }
        let chosen = typed.terms
        let revisedOffer = try home.act(
            .offer(
                chosen, kind: .estimate, baseline: nil, document: received.streamId,
                anchors: reading.anchors(for: chosen)))
        let reopened = try HouseholdStore(path: file.path)
        let board = try #require(try reopened.moveBoard(id: home.moveID))
        #expect(board.offers.last?.value.terms.pickup?.earliestOn.description == "2028-03-02")
        #expect(board.pickup == before.pickup && board.delivery == before.delivery)
        let sources = board.agreementSources(for: revisedOffer)
        #expect(sources[.pickup] == nil)
        let delivered = try #require(sources[.delivery])
        #expect(try await AgreementSourceReader.line(delivered, in: changed) == "Delivery: 2028-03-07")
        let stored = try #require(board.entries.first { $0.streamId == revisedOffer })
        let json = String(decoding: try HomerJSON.encoder.encode(stored), as: UTF8.self)
        for omitted in [revised, "479055", "2028-02-29"] { #expect(!json.contains(omitted)) }
        let cited = stored.provenance.filter { $0.extractor.task == "labeled_offer" }
        #expect(cited.count == 2 && cited.allSatisfy { $0.extractor.taskVersion == "2" })
        let entered = stored.provenance.filter { $0.extractor.kind == .human }
        #expect(entered.count == 1 && entered.first?.extractor.taskVersion == nil)
    }

    @Test func anOrdinaryNonScheduleAttachmentDoesNotLaunchRecognition() async throws {
        let data = TextPDFRenderer.render(
            title: "Inventory", bodyText: "Company: Cascade Example\nEquipment: 15 foot truck\nPickup city: Auburn")
        let check = try await LocalAgreementReview.read(data, expectedSHA256: DocumentBlobStore.sha256Hex(data)) {
            _, _, _ in
            Issue.record("Unexpected page recognition for a non-schedule attachment")
            return ""
        }
        #expect(check.terms.vendor == "Cascade Example" && check.dateIssues.isEmpty)
    }
}
#endif
