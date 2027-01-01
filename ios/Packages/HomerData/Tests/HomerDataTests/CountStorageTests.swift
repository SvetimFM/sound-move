import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct CountStorageTests {
    private func sample(_ store: HouseholdStore) throws -> (SeattleTestMove, UUID) {
        let m = try SeattleTestMove(store)
        try m.add("6 x Chair\nSectional")
        let received = try DocumentCommands.recordDocumentReceived(
            householdId: m.householdID, moveId: m.moveID,
            sha256: String(repeating: "f", count: 64), pageCount: 2, byteCount: 500, channel: .fileImport,
            receivedAt: Date(), context: m.command())
        let id = received.streamId
        let kind = CommitPolicy.decideClassification(documentId: id, kind: .quote, confidence: 1)
        let typed = try #require(
            try DocumentCommands.commitClassification(
                householdId: m.householdID, documentId: id, decision: kind,
                proposalId: UUID(), task: "classify_document", taskVersion: "3", model: "example", runId: UUID(),
                context: m.command()))
        try store.append([received, typed])
        return (m, id)
    }
    private func extraction(_ m: SeattleTestMove, _ id: UUID, ocr: String?, quantity: Int = 4) throws -> EventEnvelope {
        let source = "Inventory:\n4 x Chairs\n1 x Loveseat"
        let items: [QuoteInventoryItem] = [
            .init(description: "Chairs", quantity: quantity, span: .init(page: 2, quote: "4 x Chairs")),
            .init(description: "Loveseat", quantity: 1, span: .init(page: 2, quote: "1 x Loveseat")),
        ]
        let proposed = QuoteExtraction(
            vendor: .init(name: nil, usdot: nil, mcNumber: nil, role: .init(value: .unknown, span: nil)),
            quoteType: .init(value: .unknown, span: nil), total: nil,
            lineItems: [], includedServices: [], excludedServices: [], inventory: items,
            basis: .init(value: .unknown, span: nil), estimatedWeightLb: nil, estimatedVolumeCuFt: nil,
            valuation: .init(value: .unknown, span: nil), pickupWindow: nil, deliveryWindow: nil, deposit: nil,
            cancellationTerms: nil)
        let decision = CommitPolicy.decideQuoteExtraction(
            documentId: id, extraction: proposed,
            sourceText: SpanNormalization.joinPages(["Quote", source]), ocrPageText: ocr.map { [1: "Quote", 2: $0] })
        return try DocumentCommands.commitQuoteExtraction(
            householdId: m.householdID, documentId: id, decision: decision,
            proposalId: UUID(), task: "extract_quote", taskVersion: "6", model: "example", runId: UUID(),
            context: m.command())
    }
    @Test func diskAndReplayRetainTheNumberTriedAndRespondToANewerReading() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let path = base.appendingPathComponent("home.sqlite").path
        let (m, id) = try sample(HouseholdStore(path: path))
        func current(_ store: HouseholdStore) throws -> CurrentQuote {
            try #require(try store.moveBoard(id: m.moveID)?.currentQuote(id, now: Date()))
        }
        let text = "Inventory:\n4 x Chairs\n1 x Loveseat"
        for (ocr, count, rows) in [
            (text as String?, 4, 2), (text, 6, 1), ("6 x Chairs\n1 x Loveseat", 4, 1), ("", 4, 0), (nil, 4, 0),
            (text, 4, 2),
        ] {
            let event = try extraction(m, id, ocr: ocr, quantity: count)
            try event.validate()
            try m.store.append([event])
            let updated = try DocumentCommands.correctQuoteFact(
                householdId: m.householdID, documentId: id, factPath: "vendor.name",
                correctedValue: "Example LLC", previousValue: "Old", task: "extract_quote", model: "example",
                runId: UUID(), context: m.command())
            try m.store.append([updated])
            let all = try m.store.allEnvelopes(householdId: m.householdID)
            let copy = try HouseholdStore()
            try copy.append(all)
            for test in [m.store, try HouseholdStore(path: path), copy] {
                let q = try current(test)
                #expect(q.document.confirmedFacts["vendor.name"] == "Example LLC")
                #expect(q.document.inventoryRowsChecked == (ocr == nil ? nil : 2))
                #expect(q.evidence.rows.count == rows)
                #expect((q.analysis.inventoryComparison != nil) == (rows == 2))
                #expect(q.document.quoteExtraction?.inventory.count == (ocr == nil ? 2 : rows))
                if rows == 2 {
                    #expect(q.evidence.rows[0].current(q.document))
                    #expect(q.analysis.inventoryComparison?.missing.first { $0.label == "Chair" }?.quotedQuantity == 4)
                    #expect(q.analysis.inventoryComparison?.extra.map(\.description) == ["Loveseat"])
                }
            }
        }
    }

    @Test func aForeignOrRepeatedMarkerCannotQualifyALegacyReading() throws {
        let (m, id) = try sample(HouseholdStore())
        let text = "Inventory:\n4 x Chairs\n1 x Loveseat"
        let a = try extraction(m, id, ocr: text)
        let b = try extraction(m, id, ocr: text)
        let first = try #require(a.provenance.first)
        let marker = try #require(a.provenance.last)
        let other = try #require(b.provenance.last)
        for proof in [[first], [first, other], [first, marker, marker], [marker], [marker, first]] {
            let event = try EventEnvelopeBuilder.makeEnvelope(
                index: 0, householdId: m.householdID, streamType: .document,
                streamId: id, event: a.event, actor: a.actor, provenance: proof, proposalId: a.proposalId,
                context: m.command())
            try m.store.append([event])
            let reading = try #require(try m.board.currentQuote(id, now: Date()))
            #expect(reading.document.inventoryRowsChecked == nil && reading.evidence.rows.isEmpty)
            #expect(reading.analysis.inventoryComparison == nil)
        }
    }
}
