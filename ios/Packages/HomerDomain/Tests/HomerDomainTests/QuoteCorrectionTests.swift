import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct QuoteCorrectionTests {
    let h = UUID(), id = UUID(), run = UUID()
    let context = CommandContext(commandId: UUID(), deviceId: UUID(), hlc: HLC(millis: 1_790_000_000_000, counter: 0))
    let line = "lineItems[0]#bac312da"

    func correct(_ key: String, _ text: String, previous: String? = nil) throws -> EventEnvelope {
        try DocumentCommands.correctQuoteFact(
            householdId: h, documentId: id, factPath: key, correctedValue: text, previousValue: previous,
            task: "extract_quote", model: "sample", runId: run, context: context)
    }
    func confirm(_ key: String, _ text: String) throws -> EventEnvelope {
        try DocumentCommands.confirmQuoteFact(
            householdId: h, documentId: id,
            candidate: .init(factPath: key, displayValue: text, verified: false, reason: "Review"),
            task: "extract_quote", model: "sample", runId: run, context: context)
    }

    @Test func validationAndReadbackUseTheSameCompleteValue() throws {
        let data = try VectorFixtures.decode(QuoteNumberTests.Examples.self, fromVector: "quote-numbers.json")
        for (i, item) in data.entries.enumerated() {
            for path in ["total", "deposit"] {
                let valid = item.cents.map { $0 >= 0 } ?? false
                let accepted = CommitPolicy.normalizedCorrection(factPath: path, input: item.text)
                #expect((accepted != nil) == valid, "\(path) \(i)")
                let saved = try? correct(path, item.text)
                #expect((saved != nil) == valid, "Store \(path) \(i)")
                let confirmation = try? confirm(path, item.text)
                #expect((confirmation != nil) == valid, "Confirm \(path) \(i)")
                let quote = makeQuote(totalCents: 235000, depositCents: 12000)
                let facts = [path: item.text]
                let effective = EffectiveQuoteExtraction.compute(
                    extraction: quote, confirmedFacts: facts, baseVerifiedFactPaths: ["total", "deposit"])
                let value = path == "total" ? effective.extraction.total : effective.extraction.deposit
                #expect(value?.value.amountCents == (valid ? item.cents : nil), "Effective \(path) \(i)")
                #expect(effective.verifiedFactPaths.contains(path) == valid, "Check \(path) \(i)")
                let row = QuoteFactRowState.compute(
                    factPath: path, extraction: quote, reviewCandidate: nil, confirmedFacts: facts)
                #expect(row.needsReview != valid, "Badge \(path) \(i)")
            }
        }
        for (i, item) in data.measures.enumerated() {
            for (path, expected) in [("estimatedWeightLb", item.pounds), ("estimatedVolumeCuFt", item.feet)] {
                let valid = expected != nil
                #expect((try? confirm(path, item.text)) != nil || !valid, "Confirm \(path) \(i)")
                let saved = try? correct(path, item.text)
                #expect((saved != nil) == valid, "Store \(path) \(i)")
                let effective = EffectiveQuoteExtraction.compute(
                    extraction: makeQuote(totalCents: nil, estimatedVolumeCuFt: 125), confirmedFacts: [path: item.text],
                    baseVerifiedFactPaths: [path])
                let reading =
                    path == "estimatedWeightLb"
                    ? effective.extraction.estimatedWeightLb : effective.extraction.estimatedVolumeCuFt
                #expect(reading?.value == expected, "Read \(path) \(i)")
                #expect(effective.verifiedFactPaths.contains(path) == valid, "Checked \(path) \(i)")
            }
        }
    }

    @Test func exactSignedLineCreditsAndAnExplicitRemoval() throws {
        let quote = quoteNumbersFixture(
            total: quotePrice(177950), items: [quoteCharge("Full service", 200000, "Full service: $2,000")])
        let original = CommitPolicy.verifiedFactPaths(in: quote)
        for value in ["-$220.50", "$-220.50", "$ − 220.5", "− $220.50", "($220.50)", "-220.50 USD"] {
            let text = "Credit: packing: \(value)"
            let event = try correct(line, text, previous: "Gate code: 5831")
            try event.validate()
            guard case .quoteFactCorrected(let update) = event.event else {
                Issue.record("Expected an edit")
                return
            }
            #expect(update.previousValue == nil)
            let effective = EffectiveQuoteExtraction.compute(
                extraction: quote, confirmedFacts: [line: update.value], baseVerifiedFactPaths: original)
            let fee = try #require(effective.extraction.lineItems.last)
            #expect(fee.description == "Credit: packing")
            #expect(fee.amount.amountCents == -22050)
            #expect(QuoteVerification.checkArithmetic(effective.extraction).first?.passed == true)
        }
        let removed = EffectiveQuoteExtraction.compute(
            extraction: quote, confirmedFacts: ["total": CommitPolicy.lineItemExcludedValue],
            baseVerifiedFactPaths: original)
        #expect(removed.extraction.total == nil && !removed.verifiedFactPaths.contains("total"))
        #expect(throws: MoveInputError.invalid) { try confirm("total", CommitPolicy.lineItemExcludedValue) }
        for text in [
            "Fuel: $10 or $50", "Fuel: $10: 50", "Freight: 200: 300", "Fuel: CAD 20", "Credit: $20",
            "Gate code: 5831: $20", "Fuel: $125/mi", "Fee: - $150.999", "Refund: +$50", "Fee\nextra: $10", " : $300",
            "Fuel: \(String(repeating:"9",count:300))",
        ] {
            #expect(throws: MoveInputError.invalid) { try correct(line, text) }
            #expect(throws: MoveInputError.invalid) { try confirm(line, text) }
            let effective = EffectiveQuoteExtraction.compute(
                extraction: quote, confirmedFacts: [line: text], baseVerifiedFactPaths: original)
            #expect(effective.extraction.lineItems.isEmpty)
            #expect(!effective.verifiedFactPaths.contains(line))
        }
    }
}
