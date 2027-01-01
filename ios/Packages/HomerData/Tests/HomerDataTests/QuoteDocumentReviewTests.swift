import CoreGraphics
import Foundation
import HomerContracts
import HomerDomain
import PDFKit
import Testing

@testable import HomerData

@Suite struct QuoteDocumentReviewTests {
    @Test func boundedPassLeavesOutMissingOversizedOrUnavailableImagesWithoutClipping() async throws {
        typealias Review = QuoteDocumentReview
        var order: [Int] = []
        func run(_ pages: [Int], _ budget: Duration = Review.scanBudget) async throws -> [Int: String] {
            try await Review.scan(pages, budget: budget, check: {}) { n -> Int? in
                order.append(n)
                return n == 2 ? nil : n
            } read: { n, limit in
                #expect(limit <= .seconds(20) && limit > .zero)
                switch n {
                case 1: return "Header"
                case 3: throw MoveInputError.invalid
                case 4: return "Fourth page"
                case 5: return String(repeating: "T", count: QuotePageReview.textLimit)
                default: return "Final"
                }
            }
        }
        for impossible in [[0], [1001], [2, 2], Array(1...25)] {
            let skipped = try await run(impossible)
            #expect(skipped.isEmpty && order.isEmpty)
        }
        let late = try await run([1], .zero)
        #expect(late.isEmpty && order.isEmpty)
        let text = try await run([4, 1, 2, 3, 5, 6])
        #expect(order == [4, 1, 2, 3, 5])
        #expect(text == [1: "Header", 4: "Fourth page"])
        order = []
        let exact = try await run([5, 6])
        #expect(order == [5] && exact[5]?.count == QuotePageReview.textLimit)
    }

    @Test func stalledRecognitionCannotStartAnotherPageOrReturnLateText() async throws {
        var order: [Int] = []
        let answer = try await QuoteDocumentReview.scan([1, 2], budget: .milliseconds(125), check: {}) { n -> Int? in
            order.append(n)
            return n
        } read: { _, timeout in
            #expect(timeout <= .milliseconds(125))
            try await Task.sleep(for: .seconds(1))
            return "Too late"
        }
        #expect(answer.isEmpty && !order.contains(2))
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await QuoteDocumentReview.scan([1], check: {}) { n -> Int? in
                Issue.record("Cancelled page reached rasterization")
                return n
            } read: { _, _ in
                "Should not run"
            }
        }
        await #expect(throws: CancellationError.self) { _ = try await cancelled.value }
    }

    #if DEBUG
    private struct Sample {
        let move: SeattleTestMove
        let id: UUID
        let pdf: Data
        let permit: OnlinePermit
        var store: HouseholdStore { move.store }

        init(_ pdf: Data) throws {
            let move = try SeattleTestMove(HouseholdStore())
            let received = try DocumentCommands.recordDocumentReceived(
                householdId: move.householdID, moveId: move.moveID, sha256: DocumentBlobStore.sha256Hex(pdf),
                pageCount: 2, byteCount: pdf.count, channel: .fileImport, receivedAt: Date(), context: move.command())
            let id = received.streamId
            let classified = try #require(
                try DocumentCommands.commitClassification(
                    householdId: move.householdID, documentId: id,
                    decision: CommitPolicy.decideClassification(documentId: id, kind: .quote, confidence: 1),
                    proposalId: UUID(), task: "classify_document", taskVersion: "1", model: "practice", runId: UUID(),
                    context: move.command()))
            try move.store.append([received, classified])
            try move.store.setDocumentNetwork(true, householdID: move.householdID, documentID: id)
            self.move = move
            self.id = id
            self.pdf = pdf
            permit = try move.store.authorizeOnline(
                .quote(document: id), householdID: move.householdID, moveID: move.moveID)
        }

        func records(_ decision: CommitPolicy.QuoteExtractionDecision) throws -> (Proposal, EventEnvelope) {
            let proposal = Proposal(
                id: UUID(), householdId: move.householdID, documentId: id, moveId: move.moveID,
                task: "extract_quote", model: "practice", runId: UUID(), candidates: decision.reviewItems,
                arithmeticInconsistency: decision.arithmeticInconsistency, status: decision.proposalStatus,
                createdAt: Date())
            let reading = try DocumentCommands.commitQuoteExtraction(
                householdId: move.householdID, documentId: id, decision: decision, proposalId: proposal.id,
                task: proposal.task,
                taskVersion: "8", model: proposal.model, runId: proposal.runId, context: move.command())
            return (proposal, reading)
        }

        var text: DocumentText { .init(text: SpanNormalization.joinPages(TwoPageQuote.pages), pageCount: 2) }
        func decision(_ rendered: [Int: String]) -> CommitPolicy.QuoteExtractionDecision {
            CommitPolicy.decideQuoteExtraction(
                documentId: id, extraction: TwoPageQuote.proposal, sourceText: text.text, ocrPageText: rendered)
        }
        func saved() throws -> CurrentQuote {
            try #require(try store.moveBoard(id: move.moveID)?.currentQuote(id, now: Date()))
        }
    }

    private static func secondImage(_ data: Data) throws -> Data {
        let file = try #require(PDFDocument(data: data))
        let page = try #require(file.page(at: 1))
        let picture = try #require(DocumentTextExtractor.rasterize(page, scale: 2))
        let pixels = try #require(picture.dataProvider?.data)
        return pixels as Data
    }

    private static let pickup = "Pickup date: 2028-02-29"
    private static let delivery = "Delivery: 2028-03-07"
    private static let stopRows = pickup + "\n" + delivery
    private static let revision = "Recogida cancelada."
    private static func stopClaim(_ day: CalendarDate, _ label: String) -> SourcedDateWindow {
        .init(value: .init(earliestOn: day, latestOn: day, flexibility: .exact), span: .init(page: 1, quote: label))
    }
    private static var datesOnly: QuoteExtraction {
        .init(
            vendor: .init(name: nil, usdot: nil, mcNumber: nil, role: .init(value: .unknown, span: nil)),
            quoteType: .init(value: .unknown, span: nil), total: nil, lineItems: [], includedServices: [],
            excludedServices: [], inventory: [],
            basis: .init(value: .unknown, span: nil), estimatedWeightLb: nil, estimatedVolumeCuFt: nil,
            valuation: .init(value: .unknown, span: nil),
            pickupWindow: stopClaim(.init(year: 2028, month: 2, day: 29), pickup),
            deliveryWindow: stopClaim(.init(year: 2028, month: 3, day: 7), delivery), deposit: nil,
            cancellationTerms: nil)
    }

    @Test func twoPrintedWindowsRehearsalWorksEvenWhenNoNetworkOrDateSuggestionRemains() async throws {
        let s = try Sample(TwoPageQuote.datePDF())
        let source = try await DocumentTextExtractor.extractDocumentText(fromPDFData: s.pdf)
        #expect(source.text.contains(TwoPageQuote.company) && source.text.contains("2028-02-29"))
        #expect(source.text.contains("2028-03-04"))
        // The changed date is only in a picture. Text recognition may read it, selectable text can't.
        let second = try #require(PDFDocument(data: s.pdf)?.page(at: 1)?.string)
        #expect(second.contains("Change to pickup") && !second.contains("2028-03-01"))
        let plain = try TwoPageQuote.pdf(
            includeRevision: false, heading: "Change to pickup",
            first: TwoPageQuote.datePage)
        #expect(try Self.secondImage(s.pdf) != Self.secondImage(plain))
        let result = CommitPolicy.decideQuoteExtraction(
            documentId: s.id, extraction: TwoPageQuote.proposal,
            sourceText: source.text, ocrPageText: [:])
        let (proposal, reading) = try s.records(result)
        try s.store.saveQuoteReading(proposal, reading: reading, using: s.permit)
        try s.store.setDocumentNetwork(false, householdID: s.move.householdID, documentID: s.id)
        let local = try s.store.quoteReview(s.id)
        #expect(local.schedule.pickup.state == .absent && local.schedule.delivery.state == .absent)
        #expect(local.document.quoteExtraction?.vendor.name == nil)
        #expect(throws: MoveInputError.reference) {
            try SeattleDemo.offlineDates(document: s.id, sample: plain, store: s.store, context: s.move.command)
        }
        #expect(try s.store.quoteReview(s.id) == local)
        try SeattleDemo.offlineDates(document: s.id, sample: s.pdf, store: s.store, context: s.move.command)
        let disputed = try s.store.quoteReview(s.id)
        #expect(disputed.schedule.pickup.state == .conflict && disputed.schedule.pickup.markedPages == [1, 2])
        #expect(disputed.schedule.pickup.chosenPages.isEmpty)
        #expect(disputed.schedule.pickup.alternatives.map(\.id) == ["2028-02-29", "2028-03-01"])
        #expect(disputed.schedule.delivery.label == "2028-03-04")
        let remote = try HouseholdStore()
        try remote.append(Array(s.store.allEnvelopes(householdId: s.move.householdID).reversed()))
        let review = try remote.quoteReview(s.id)
        #expect(review.schedule == disputed.schedule && review.proposal == nil)
        #expect(try remote.onlineSettings().documents.isEmpty)
        let choice = try #require(review.schedule.pickup.alternatives.last?.window)
        var form = QuoteScheduleForm()
        form[.pickup].use(choice)
        #expect(form[.pickup].page == nil)
        form[.pickup].attach(2)
        let preview = try form.preview(in: review)
        #expect(preview.pickup == choice && !preview.changes(.delivery))
        try remote.saveQuoteReview(review, edit: .schedule(form.edit()), context: s.move.command())
        let saved = try remote.quoteReview(s.id)
        #expect(saved.schedule.pickup.state == .recorded && saved.schedule.pickup.chosenPages == [2])
        #expect(saved.schedule.pickup.source == nil && saved.schedule.delivery == disputed.schedule.delivery)
        #expect(MoveTerms.from(saved.document)?.pickup == choice)
        #expect(MoveTerms.from(saved.document)?.vendor.isEmpty == true)
        #expect(try remote.onlineSettings().documents.isEmpty)
    }

    @Test func datesAloneRequireLookingAtTheUncitedImage() async throws {
        let s = try Sample(TwoPageQuote.pdf(first: Self.stopRows, imageLine: Self.revision))
        let plain = try TwoPageQuote.pdf(includeRevision: false, first: Self.stopRows)
        let source = try await DocumentTextExtractor.extractDocumentText(fromPDFData: s.pdf)
        let control = try await DocumentTextExtractor.extractDocumentText(fromPDFData: plain)
        #expect(source == control && source.text.contains(Self.pickup) && !source.text.contains(Self.revision))
        let second = try Self.secondImage(s.pdf)
        #expect(try second != Self.secondImage(plain))
        let preliminary = QuoteSpanVerification.checkSpans(Self.datesOnly, sourceText: source.text)
        #expect(preliminary.filter { $0.factPath.hasSuffix("Window") && $0.verified }.count == 2)
        #expect(QuotePageReview.order(preliminary, pageCount: 2) == [1, 2])
        let footer = "Gate code 479055. Alternate pickup March 2."
        let checked = try await QuoteDocumentReview.check(
            documentID: s.id, extraction: Self.datesOnly, source: source, pdf: s.pdf, permit: s.permit
        ) { n, image, _ in
            let pixels = try #require(image.dataProvider?.data)
            let revised = (pixels as Data) == second
            #expect((n == 2) == revised)
            return revised ? TwoPageQuote.note + "\n" + Self.revision + "\n" + footer : Self.stopRows
        }
        #expect(
            checked.event.extraction.pickupWindow == nil
                && checked.event.extraction.deliveryWindow == Self.datesOnly.deliveryWindow)
        #expect(checked.reviewItems.contains { $0.factPath == "pickupWindow" })
        let (proposal, reading) = try s.records(checked)
        try s.store.saveQuoteReading(proposal, reading: reading, using: s.permit)
        let local = try s.store.quoteReview(s.id)
        #expect(local.document.quoteExtraction?.pickupWindow == nil)
        #expect(local.document.quoteExtraction?.deliveryWindow != nil)
        #expect(local.document.figureAudit?.review?.complete == true)
        let recorded = String(decoding: try HomerJSON.encoder.encode(reading), as: UTF8.self)
        let review = String(decoding: try HomerJSON.encoder.encode(proposal), as: UTF8.self)
        for token in [Self.revision, "479055", "March 2"] {
            #expect(!recorded.contains(token) && !review.contains(token))
        }
        #expect(!recorded.contains("2028-02-29"))
        let remote = try HouseholdStore()
        try remote.append(s.store.allEnvelopes(householdId: s.move.householdID).reversed())
        let reopened = try remote.quoteReview(s.id)
        #expect(reopened.proposal == nil && reopened.document.figureAudit == local.document.figureAudit)
        #expect(reopened.document.quoteExtraction == local.document.quoteExtraction)
        for copy in [local, reopened] {
            let draft = try #require(MoveTerms.from(copy.document))
            #expect(draft.pickup == nil && draft.delivery == Self.datesOnly.deliveryWindow?.value)
            #expect(copy.schedule.pickup.state == .held && copy.schedule.pickup.needsReview)
            #expect(copy.schedule.delivery.state == .supported && !copy.schedule.delivery.needsReview)
            #expect(copy.document.reviewedExtraction?.verifiedFactPaths.contains("pickupWindow") == false)
        }
        let suggestion = try #require(local.proposal?.candidates.first { $0.factPath == "pickupWindow" })
        #expect(throws: MoveInputError.reference) { try local.event(.confirm(suggestion), context: s.move.command()) }
        #expect(throws: MoveInputError.reference) {
            try local.event(.correct(suggestion, "Tomorrow"), context: s.move.command())
        }
        #expect(throws: OnlineAccessError.changed) {
            try remote.authorizeOnline(.quote(document: s.id), householdID: s.move.householdID, moveID: s.move.moveID)
        }
        let change = QuoteEdit.schedule(.init(pickup: .omit))
        try s.store.saveQuoteReview(local, edit: change, context: s.move.command())
        let edited = try s.store.quoteReview(s.id)
        #expect(edited.proposal?.status == .edited)
        #expect(edited.schedule.pickup.state == .omitted && edited.schedule.delivery == local.schedule.delivery)
        #expect(edited.schedule.pickup.source == local.schedule.pickup.source)
        try remote.saveQuoteReview(reopened, edit: change, context: s.move.command())
        let omitted = try remote.quoteReview(s.id)
        #expect(omitted.schedule.pickup.state == .omitted && omitted.proposal == nil)
        #expect(try remote.onlineSettings().documents.isEmpty)
    }

    @Test func datesLoseSupportOnAReadingGapAndRevocationStopsThePass() async throws {
        let s = try Sample(TwoPageQuote.pdf(includeRevision: false, first: Self.stopRows))
        let source = try await DocumentTextExtractor.extractDocumentText(fromPDFData: s.pdf)
        for tail in [TwoPageQuote.note, ""] {
            let result = try await QuoteDocumentReview.check(
                documentID: s.id, extraction: Self.datesOnly, source: source, pdf: s.pdf, permit: s.permit
            ) { n, _, _ in
                n == 2 ? tail : Self.stopRows
            }
            #expect((result.event.extraction.pickupWindow != nil) == !tail.isEmpty)
            #expect((result.event.extraction.deliveryWindow != nil) == !tail.isEmpty)
        }
        let store = s.store
        let id = s.id
        let household = s.move.householdID
        await #expect(throws: OnlineAccessError.changed) {
            _ = try await QuoteDocumentReview.check(
                documentID: id, extraction: Self.datesOnly, source: source, pdf: s.pdf, permit: s.permit
            ) { n, _, _ in
                #expect(n == 1)
                try store.setDocumentNetwork(false, householdID: household, documentID: id)
                return Self.stopRows
            }
        }
        await #expect(throws: OnlineAccessError.changed) {
            _ = try await QuoteDocumentReview.check(
                documentID: id, extraction: Self.datesOnly, source: source, pdf: s.pdf, permit: s.permit
            ) { _, _, _ in
                Issue.record("A withdrawn permission cannot start another scan.")
                return Self.stopRows
            }
        }
        #expect(
            try store.proposal(documentId: id, task: "extract_quote") == nil
                && store.document(id: id)?.quoteExtraction == nil)
    }

    @Test func imageAddendumIsDrawnEvenWhenThereIsNoProposedFactOnThatPage() async throws {
        let s = try Sample(TwoPageQuote.pdf())
        let blank = try TwoPageQuote.pdf(includeRevision: false)
        let actual = try await DocumentTextExtractor.extractDocumentText(fromPDFData: s.pdf)
        let control = try await DocumentTextExtractor.extractDocumentText(fromPDFData: blank)
        #expect(actual == control && actual.pageCount == 2)
        #expect(actual.text.contains(TwoPageQuote.company) && actual.text.contains(TwoPageQuote.total))
        #expect(actual.text.contains(TwoPageQuote.note) && !actual.text.contains("5,850"))
        let changed = try Self.secondImage(s.pdf)
        #expect(try changed != Self.secondImage(blank))
        let textOnly = CommitPolicy.decideQuoteExtraction(
            documentId: s.id, extraction: TwoPageQuote.proposal, sourceText: actual.text)
        #expect(textOnly.event.extraction.total?.value.amountCents == 485000)
        // Only the recognition is substituted. Verify the pixels of the
        // page passed to the recognizer, independently of its dictionary key.
        let privateLine = "Test footer 64092815"
        let result = try await QuoteDocumentReview.check(
            documentID: s.id, extraction: TwoPageQuote.proposal,
            source: actual, pdf: s.pdf, permit: s.permit
        ) { n, picture, _ in
            let bits = try #require(picture.dataProvider?.data)
            let revised = (bits as Data) == changed
            #expect((n == 2) == revised)
            return revised
                ? [TwoPageQuote.note, TwoPageQuote.changed, privateLine].joined(separator: "\n") : TwoPageQuote.pages[0]
        }
        #expect(result.event.extraction.vendor.name?.value == TwoPageQuote.company)
        #expect(result.event.extraction.total == nil)
        let (suggestion, event) = try s.records(result)
        try s.store.saveQuoteReading(suggestion, reading: event, using: s.permit)
        let read = try s.store.quoteReview(s.id)
        #expect(read.document.figureAudit?.review?.complete == true && read.document.figureAudit?.review?.count == 2)
        #expect(read.figures.figure("total")?.needsReview == true)
        #expect(read.figures.pageReviewNotice == nil && read.proposal?.id == suggestion.id)
        #expect(try s.saved().analysis.costRange == nil)
        let logged = String(decoding: try HomerJSON.encoder.encode(event), as: UTF8.self)
        let local = String(decoding: try HomerJSON.encoder.encode(suggestion), as: UTF8.self)
        for record in [logged, local] {
            #expect(!record.contains(privateLine) && !record.contains("5,850"))
        }
        let copy = try HouseholdStore()
        try copy.append(s.store.allEnvelopes(householdId: s.move.householdID).reversed())
        let remote = try copy.quoteReview(s.id)
        #expect(remote.proposal == nil && remote.document.figureAudit == read.document.figureAudit)
        #expect(remote.figures.figure("total")?.needsReview == true)
        try copy.saveQuoteReview(remote, edit: .figure(path: "total", value: "5850"), context: s.move.command())
        try s.store.append(copy.envelopes(streamId: s.id))
        #expect(try s.saved().analysis.costRange?.low.amountCents == 585000)
    }

    @Test func interruptedCheckCannotAuthorizeRenderingFurtherPagesOrStoreTheResult() async throws {
        let s = try Sample(TwoPageQuote.pdf())
        let store = s.store
        let household = s.move.householdID
        let id = s.id
        await #expect(throws: OnlineAccessError.changed) {
            _ = try await QuoteDocumentReview.check(
                documentID: id, extraction: TwoPageQuote.proposal, source: s.text, pdf: s.pdf, permit: s.permit
            ) { n, _, _ in
                #expect(n == 1)
                try store.setDocumentNetwork(false, householdID: household, documentID: id)
                return TwoPageQuote.pages[0]
            }
        }
        let (local, reading) = try s.records(s.decision([1: TwoPageQuote.pages[0], 2: TwoPageQuote.note]))
        try store.setDocumentNetwork(true, householdID: household, documentID: id)
        #expect(throws: OnlineAccessError.changed) {
            try store.saveQuoteReading(local, reading: reading, using: s.permit)
        }
        #expect(
            try store.proposal(documentId: id, task: local.task) == nil
                && store.document(id: id)?.quoteExtraction == nil)
    }

    @Test func partialScanReplaysAsReviewAndAnotherDeviceWinsTheSaveRace() throws {
        let s = try Sample(TwoPageQuote.pdf())
        let (complete, late) = try s.records(s.decision([1: TwoPageQuote.pages[0], 2: TwoPageQuote.note]))
        let (local, first) = try s.records(s.decision([1: TwoPageQuote.pages[0]]))
        #expect(throws: OnlineAccessError.changed) {
            try s.store.saveQuoteReading(complete, reading: first, using: s.permit)
        }
        try s.store.saveQuoteReading(local, reading: first, using: s.permit)
        #expect(throws: OnlineAccessError.changed) {
            try s.store.saveQuoteReading(complete, reading: late, using: s.permit)
        }
        #expect(try s.store.proposal(documentId: s.id, task: local.task)?.id == local.id)
        let current = try s.store.quoteReview(s.id)
        #expect(current.document.figureAudit?.review?.complete == false)
        #expect(current.figures.pageReviewNotice?.contains("every page") == true)
        #expect(current.figures.figure("total")?.needsReview == true)
        #expect(try s.saved().analysis.costRange == nil)
        try s.store.saveQuoteReview(current, edit: .figure(path: "total", value: "4850"), context: s.move.command())
        #expect(try s.saved().analysis.costRange?.low.amountCents == 485000)
        let accepted = try s.store.quoteReview(s.id)
        #expect(accepted.figures.pageReviewNotice == nil)
        try s.store.saveQuoteReview(accepted, edit: .figure(path: "total", value: nil), context: s.move.command())
        #expect(try s.saved().analysis.costRange == nil)
    }

    @Test func noCheckCanUseAnotherDocumentOrInventAnImageForDamagedInput() async throws {
        let s = try Sample(Data("Damaged input".utf8))
        let fallback = try await QuoteDocumentReview.check(
            documentID: s.id, extraction: TwoPageQuote.proposal,
            source: s.text, pdf: s.pdf, permit: s.permit
        ) { _, _, _ in
            Issue.record("There was no page to render")
            return ""
        }
        #expect(fallback.event.extraction.total == nil && fallback.event.extraction.vendor.name == nil)
        for (id, pdf) in [(UUID(), s.pdf), (s.id, try TwoPageQuote.pdf())] {
            await #expect(throws: OnlineAccessError.changed) {
                _ = try await QuoteDocumentReview.check(
                    documentID: id, extraction: TwoPageQuote.proposal, source: s.text, pdf: pdf, permit: s.permit)
            }
        }
    }
    #endif
}
