import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct PriceContextTests {
    let total = "Total: $4,850"
    let deposit = "Deposit: $200"
    private func reference(_ row: String, _ cents: Int, _ page: Int) -> SourcedMoney {
        .init(value: .init(amountCents: cents, currency: "USD"), span: .init(page: page, quote: row))
    }

    @Test func theSameExtraLineInTheOriginalOrInARenderedImageCanWithdrawOnlyTheAffectedField() throws {
        let primary = total + "\n" + deposit
        let cases = try priceCounterexamples()
        for (key, lines) in cases {
            let acceptTotal = key != "both" && key != "total"
            let acceptDeposit = key != "both" && key != "deposit"
            for line in lines {
                for page in [1, 2] {
                    let output = quoteNumbersFixture(
                        total: reference(total, 485000, page), deposit: reference(deposit, 20000, page))
                    let pages = page == 1 ? [primary, line] : [line, primary]
                    let source = SpanNormalization.joinPages(pages)
                    let checks = QuoteSpanVerification.checkSpans(output, sourceText: source)
                    #expect(
                        checks.first { $0.factPath == "total" }?.verified == acceptTotal,
                        "Text total \(key) \(page) \(line)")
                    #expect(
                        checks.first { $0.factPath == "deposit" }?.verified == acceptDeposit,
                        "Text deposit \(key) \(page) \(line)")
                    let neutral = page == 1 ? [primary, "Terms and conditions"] : ["Terms and conditions", primary]
                    let decision = CommitPolicy.decideQuoteExtraction(
                        documentId: UUID(), extraction: output,
                        sourceText: SpanNormalization.joinPages(neutral), ocrPageText: [1: pages[0], 2: pages[1]])
                    let quote = decision.event.extraction
                    #expect((quote.total != nil) == acceptTotal, "Visible total \(key) \(page) \(line)")
                    #expect((quote.deposit != nil) == acceptDeposit, "Visible deposit \(key) \(page) \(line)")
                    #expect(decision.reviewItems.contains { $0.factPath == "total" } == !acceptTotal)
                    #expect(decision.reviewItems.contains { $0.factPath == "deposit" } == !acceptDeposit)
                }
            }
        }
    }
    @Test func aWithdrawalCannotSupplyAServiceOrTurnADiscountIntoASurcharge() throws {
        struct Entry: Decodable {
            let label: String
            let row: String
            let cents: Int
            let expected: Bool
        }
        let rows = try VectorFixtures.decode([Entry].self, fromVector: "price-services.json")
        #expect(rows.count >= 47)
        for row in rows {
            let charge = quoteCharge(row.label, row.cents, row.row)
            let q = quoteNumbersFixture(items: [charge])
            let decision = CommitPolicy.decideQuoteExtraction(
                documentId: UUID(), extraction: q, sourceText: SpanNormalization.joinPages([row.row]),
                ocrPageText: [1: row.row])
            #expect((decision.event.extraction.lineItems == [charge]) == row.expected, "Printed charge \(row.row)")
            #expect(NumericCitation.supportsSaved(charge, pageCount: 1) == row.expected, "Stored charge \(row.row)")
        }
    }
    @Test func aCompetingLineThatShouldNeverBeSentStillMattersToTheDevice() throws {
        let output = quoteNumbersFixture(total: reference(total, 485000, 1), deposit: reference(deposit, 20000, 1))
        let primary = total + "\n" + deposit
        for conflict in ["New price $5,800.00 for 1234 Example Street", "Address: 101 Example Ave. Precio final $5800"]
        {
            let input = DocumentText(text: SpanNormalization.joinPages([primary, conflict]), pageCount: 2)
            let redacted = ClassERedaction.redact(input)
            #expect(!redacted.text.contains("5800") && !redacted.text.contains("5,800"))
            let online = QuoteSpanVerification.checkSpans(output, sourceText: redacted.text)
            #expect(online.contains { $0.factPath == "total" && $0.verified })
            let local = CommitPolicy.decideQuoteExtraction(
                documentId: UUID(), extraction: output, sourceText: input.text,
                ocrPageText: [1: primary, 2: "Page two"])
            #expect(local.event.extraction.total == nil)
            #expect(local.event.extraction.deposit?.value.amountCents == 20000)
            #expect(local.reviewItems.contains { $0.factPath == "total" })
            // Random ids are left out. One of them holding "5800" isn't the price.
            let stored = String(decoding: try HomerJSON.encoder.encode(local.event), as: UTF8.self)
                .replacing(/[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}/, with: "")
            #expect(!stored.contains("Example") && !stored.contains("5800") && !stored.contains("5,800"))
        }
        let version = SpanNormalization.joinPages([primary, "Revised estimate on the attached page"])
        let partial = CommitPolicy.decideQuoteExtraction(documentId: UUID(), extraction: output, sourceText: version)
        #expect(partial.event.extraction.total == nil && partial.event.extraction.deposit != nil)
    }

    @Test func aPossibleRouteStopsTheInboxWithoutPromotingTheLastVisiblePrice() throws {
        let selection = "Company: Example Move\n\(total)\n\(deposit)\nExtra requested: $310\n"
        for boundary in [
            "From: Seattle, WA", "From: Seattle, Washington", "From: Seattle\nTo: Kent",
            "From: Kent\n\nDestination: Salem", "From: Kent → Salem", "De: Kent\nA: Seattle",
            "Fr\u{200b}om: Kent\nTo: Tacoma",
        ] {
            let text = selection + boundary + "\nPrecio total $6,250\nSin depósito\nCompany: Unknown Alternative"
            let shared = try IncomingMessage(sharedText: Data(text.utf8))
            let temp = try shared.temporaryCopy()
            #expect(try IncomingMessage(temporaryCopy: temp) == shared)
            let json = String(decoding: temp, as: UTF8.self)
            for token in ["Kent", "Seattle", "Salem", "6,250", "200", "310", "4,850", "Alternative"] {
                #expect(!json.contains(token), "\(token) in \(boundary)")
            }
            for value in [shared, try IncomingMessage(pasted: text)] {
                #expect(value.stoppedAtEarlierMessage)
                #expect(value.offer?.terms.vendor == "Example Move")
                #expect(value.terms.map(\.line) == [1, 2, 3, 4])
                #expect(value.offer?.terms.deposit == nil && value.offer?.terms.total == nil)
                #expect(value.reservation?.terms.total == nil && value.extra == nil)
            }
        }
        let earlier = try IncomingMessage(
            pasted: selection + "From: Example <someone@example.invalid>\nTo: Pat\nTotal: $6200")
        #expect(earlier.offer?.terms.total?.amountCents == 485000 && earlier.stoppedAtEarlierMessage)
        #expect(earlier.extra?.amount.amountCents == 31000)
    }

    @Test func requirePositiveEvidenceEvenForAClearRepeatAndKeepTheOriginalEquation() throws {
        let priced = "Base: $5,000 + Credit: −$150 = Total: $4,850"
        let repeated = "Precio total: $4,850"
        let hidden = "Precio corregido $5,800"
        func supported(_ row: String, _ second: String) -> Bool {
            let output = quoteNumbersFixture(total: reference(row, 485000, 1))
            let marked = SpanNormalization.joinPages([row, second])
            return QuoteSpanVerification.checkSpans(output, sourceText: marked).contains {
                $0.factPath == "total" && $0.verified
            }
        }
        #expect(supported(priced, repeated))
        #expect(!supported(repeated, priced))
        #expect(!supported(priced, hidden))
        #expect(!supported(priced, String(repeating: "\n", count: 5001) + "Later conditions"))
        #expect(!supported(priced, String(repeating: "x", count: 200001)))
        #expect(!supported(priced, "Total" + String(repeating: " ", count: 20) + String(repeating: "x", count: 300)))
        #expect(!supported(priced.replacingOccurrences(of: "150", with: "149.99"), repeated))
        #expect(!supported(priced.replacingOccurrences(of: "Credit: −$150", with: "Depósito: −$150"), repeated))
    }
}

func priceCounterexamples() throws -> [String: [String]] {
    try VectorFixtures.decode([String: [String]].self, fromVector: "agreement-prices.json").merging(
        VectorFixtures.decode([String: [String]].self, fromVector: "price-context.json"),
        uniquingKeysWith: +)
}
