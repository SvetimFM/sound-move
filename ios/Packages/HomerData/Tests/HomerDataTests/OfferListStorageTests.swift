import Foundation
import HomerContracts
import HomerDomain
import PDFKit
import Testing

@testable import HomerData

@Suite struct OfferListStorageTests {
    private struct Example {
        let m: SeattleTestMove
        let bytes: Data
        let offer: Offer
        let doc: UUID
        let initial: OfferScopeDraft

        init() throws {
            let s = try SeattleTestMove(HouseholdStore())
            m = s
            try s.add("6 x Dining chair\nSectional\nLamp")
            let first = """
                Company: Practice Movers
                Total: $4850
                Inventory:
                4 x Dining chairs
                Gate code 3561
                1 x Loveseat

                """
            let details = (1...140).map { "Check all pages with a representative before choosing. Term \($0)." }.joined(
                separator: "\n")
            let last = """

                Inventory:
                18 boxes
                1 x Lamp
                Excluded items:
                1 x Sectional
                End of the itemized inventory.
                """
            let data = TextPDFRenderer.render(title: "Estimate", bodyText: first + details + last)
            bytes = data
            let pages = try #require(PDFDocument(data: data)?.pageCount)
            #expect(pages >= 2)
            let record = try DocumentCommands.recordDocumentReceived(
                householdId: s.householdID, moveId: s.moveID,
                sha256: DocumentBlobStore.sha256Hex(data), pageCount: pages, byteCount: data.count,
                channel: .fileImport, receivedAt: Date(), context: s.command())
            try s.store.append([record])
            doc = record.streamId
            let terms = try OfferReading(pasted: "Company: Practice Movers\nTotal: $4850").terms
            let id = try s.act(.offer(terms, kind: .estimate, baseline: nil, document: record.streamId))
            let current = try s.board
            let saved = try #require(current.offers.first { $0.id == id })
            offer = saved
            var draft = OfferScopeDraft(current, offer: saved)
            draft.basis = .manual
            draft.planned = "34"
            initial = draft
        }
        func save(_ values: OfferScopeDraft) throws {
            try m.store.saveMoveAction(
                .scope(values), moveID: m.moveID, householdID: m.householdID, context: m.command(), custody: m.command()
            )
        }
    }

    /// Only skip a whole, well-shaped machine value under its own key.
    /// Searching the raw JSON for four digits also matches random IDs,
    /// timestamps, or a checksum that happens to begin with the gate code.
    private func containsGateCode(_ value: Any, key: String = "") -> Bool {
        if let object = value as? [String: Any] {
            return object.contains { $0.key.contains("3561") || containsGateCode($0.value, key: $0.key) }
        }
        if let array = value as? [Any] { return array.contains { containsGateCode($0) } }
        if let text = value as? String {
            if key == "id" || key.hasSuffix("Id") {
                if text.utf8.count == 36, UUID(uuidString: text) != nil { return false }
            }
            if key == "sha256" || key == "previousSha256" {
                if text.utf8.count == 64, text.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) {
                    return false
                }
            }
            if key == "hlc", text.wholeMatch(of: /[0-9]{15}:[0-9]{5}/) != nil { return false }
            if key == "occurredAt" || key == "recordedAt" {
                if text.wholeMatch(of: /[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3}Z/) != nil {
                    return false
                }
            }
        }
        return String(describing: value).contains("3561")
    }

    @Test func checksAllFreeTextAndNumbersEvenWhenIdentifiersContainTheSameDigits() throws {
        let checksum = "3561" + String(repeating: "a", count: 60)
        let identifier = "3561da31-5768-466e-bc56-8c34d636c3e2"
        let metadata = ["sha256": checksum, "id": identifier, "hlc": "001798653561604:00000"]
        #expect(!containsGateCode(metadata))
        for value: Any in ["3561", 3561, "Dial 3561.", "A3561B", checksum, identifier] {
            let envelope: [String: Any] = ["custodyLink": metadata, "event": ["terms": [["note": value]]]]
            let bytes = try JSONSerialization.data(withJSONObject: envelope)
            #expect(try containsGateCode(JSONSerialization.jsonObject(with: bytes)))
        }
        #expect(containsGateCode(["itemId": "3561"]))
        #expect(containsGateCode(["sha256": checksum + " 3561"]))
    }

    @Test func localOriginalOffersPageAndLineWithNoAdditionalCopy() async throws {
        let sample = try Example()
        let m = sample.m
        let start = try m.board
        let total = try m.store.allEnvelopes(householdId: m.householdID).count
        var review = try await LocalAgreementReview.inventory(sample.bytes, draft: sample.initial)
        #expect(review.kind == .pdf)
        #expect(review.summary.open.map(\.label) == ["Sectional"])
        #expect(review.summary.gaps.count == 2)
        #expect(review.summary.same.first?.target.label == "Lamp")
        #expect(review.summary.unused.contains { $0.reason == .hold })
        #expect(!review.rows.contains { $0.text.contains("3561") || $0.text.contains("Term") })
        let pdf = try #require(PDFDocument(data: sample.bytes))
        let chair = try #require(review.rows.first { $0.label == "Dining chairs" })
        let boxes = try #require(review.rows.first { $0.label == "boxes" })
        let page = try #require(boxes.page)
        #expect(page > 1 && chair.page == 1 && chair.line > 0 && boxes.line > 0)
        #expect(AgreementSourceReader.uniqueSelection(boxes.text, page: page, in: pdf)?.string == boxes.text)
        #expect(AgreementSourceReader.uniqueSelection(boxes.text, page: 1, in: pdf) == nil)
        #expect(throws: OfferRowError(.consent)) { try review.applying(to: sample.initial, source: "", board: start) }
        try review.omit(try #require(review.summary.open.first).id)
        review.approved = true
        let draft = try review.applying(to: sample.initial, source: "", board: start)
        #expect(try m.store.allEnvelopes(householdId: m.householdID).count == total)
        try sample.save(draft)
        let after = try m.board
        let result = ScopeReview(after, offer: sample.offer)
        #expect(
            result.differences.count == 2 && result.unchecked == 0 && result.quotedBoxes == 18
                && result.plannedBoxes == 34)
        #expect(after.items == start.items && after.offers == start.offers)
        #expect(try !m.store.allowsDocumentNetwork(householdID: m.householdID, documentID: sample.doc))
        let entry = try #require(after.entries.first { $0.streamId == after.scopes[sample.offer.id]?.id })
        let encoded = try HomerJSON.encoder.encode(entry)
        #expect(try !containsGateCode(JSONSerialization.jsonObject(with: encoded)))
        let raw = String(decoding: encoded, as: UTF8.self)
        for word in ["Loveseat", "Dining chairs", "Sectional", "Kitchen", "Term 2", "Practice Movers"] {
            #expect(!raw.contains(word))
        }
        #expect(throws: MoveInputError.reference) { try sample.save(draft) }
    }

    @Test func exactBytesCancellationAndLateDocumentOrInventoryChanges() async throws {
        let sample = try Example()
        var replacement = sample.bytes
        replacement[3] ^= 1
        let invalid = replacement
        await #expect(throws: MoveInputError.reference) {
            try await LocalAgreementReview.inventory(invalid, draft: sample.initial)
        }
        let bytes = sample.bytes
        let draft = sample.initial
        let stopped = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await LocalAgreementReview.inventory(bytes, draft: draft)
        }
        await #expect(throws: CancellationError.self) { try await stopped.value }
        let m = sample.m
        let text = "4 × Dining chairs\n18 boxes"
        var review = try OfferListReview(text, draft: draft)
        review.approved = true
        let copy = try review.applying(to: draft, source: text, board: m.board)
        try m.store.append([
            DocumentCommands.deleteDocument(householdId: m.householdID, documentId: sample.doc, context: m.command())
        ])
        #expect(throws: MoveInputError.reference) { try sample.save(copy) }
        #expect(throws: OfferRowError(.stale)) { try review.applying(to: draft, source: text, board: m.board) }
        let after = OfferScopeDraft(try m.board, offer: sample.offer)
        try m.add("Desk")
        #expect(throws: MoveInputError.reference) { try sample.save(after) }
        #expect(try m.board.scopes.isEmpty)
    }
}
