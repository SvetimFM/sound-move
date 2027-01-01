import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct QuoteNumberTests {
    struct Examples: Decodable {
        struct Entry: Decodable {
            let text: String
            let cents: Int?
        }
        struct Measurement: Decodable {
            let text: String
            let pounds: Double?
            let feet: Double?
        }
        struct Mention: Decodable {
            let text: String
            let cents: Int
            let expected: Bool
        }
        struct Witness: Decodable {
            enum Field: String, Decodable { case total, deposit, line, weight, volume }
            let field: Field
            let row: String
            let value: Double
            let label: String?
            let page: Int?
            let pages: [String]?
            let ocr: [String]?
            let currency: String?
            let expected: Bool
            let visible: Bool?

            var path: String {
                switch field {
                case .line: "lineItems[0]"
                case .weight: "estimatedWeightLb"
                case .volume: "estimatedVolumeCuFt"
                default: field.rawValue
                }
            }
            var extraction: QuoteExtraction {
                let source = Span(page: page ?? 1, quote: row)
                let price = Money(amountCents: Int(value), currency: currency ?? "USD")
                let amount = SourcedMoney(value: price, span: source)
                let item = QuoteLineItem(description: label ?? "", amount: price, span: source)
                let quantity = SourcedNumber(value: value, span: source)
                return quoteNumbersFixture(
                    total: field == .total ? amount : nil, deposit: field == .deposit ? amount : nil,
                    items: field == .line ? [item] : [], weight: field == .weight ? quantity : nil,
                    volume: field == .volume ? quantity : nil)
            }
            func present(in quote: QuoteExtraction) -> Bool {
                switch field {
                case .line: !quote.lineItems.isEmpty
                case .total: quote.total != nil
                case .deposit: quote.deposit != nil
                case .weight: quote.estimatedWeightLb != nil
                case .volume: quote.estimatedVolumeCuFt != nil
                }
            }
        }
        let entries: [Entry]
        let measures: [Measurement]
        let mentions: [Mention]
        let citations: [Witness]
    }

    private func examples() throws -> Examples {
        try VectorFixtures.decode(Examples.self, fromVector: "quote-numbers.json")
    }

    @Test func entireInputsAndSignedTokens() throws {
        let data = try examples()
        #expect(data.entries.count + data.measures.count + data.mentions.count >= 202)
        for (i, v) in data.entries.enumerated() {
            #expect(QuoteNumbers.inputMoney(v.text, signed: true)?.amountCents == v.cents, "Line \(i)")
            let unsigned = v.cents.flatMap { $0 >= 0 ? $0 : nil }
            #expect(QuoteNumbers.inputMoney(v.text)?.amountCents == unsigned, "Scalar \(i)")
        }
        for (i, v) in data.measures.enumerated() {
            #expect(QuoteNumbers.inputMeasurement(v.text, pounds: true) == v.pounds, "Weight \(i)")
            #expect(QuoteNumbers.inputMeasurement(v.text, pounds: false) == v.feet, "Volume \(i)")
        }
        for (i, v) in data.mentions.enumerated() {
            #expect(ValueQuoteMatch.quoteContainsAmountCents(v.text, v.cents) == v.expected, "Token \(i)")
        }
    }

    @Test func aCitedValueNeedsItsRoleOnTheWholePrintedAndRenderedRow() throws {
        let data = try examples()
        #expect(data.citations.count >= 228)
        for (i, v) in data.citations.enumerated() {
            let pages = v.pages ?? [v.row]
            let source = SpanNormalization.joinPages(pages)
            let text = v.extraction
            let check = QuoteSpanVerification.checkSpans(text, sourceText: source).first { $0.factPath == v.path }
            #expect(check?.verified == v.expected, "Text \(i), \(v.field)")
            let ocr = Dictionary(
                uniqueKeysWithValues: (v.ocr ?? pages).enumerated().map { ($0.offset + 1, $0.element) })
            let decision = CommitPolicy.decideQuoteExtraction(
                documentId: UUID(), extraction: text, sourceText: source, ocrPageText: ocr)
            let rendered = decision.verificationReport.spans.first { $0.factPath == v.path }
            let expected = v.visible ?? v.expected
            #expect(rendered?.verified == expected, "Page \(i), \(v.field)")
            #expect(v.present(in: decision.event.extraction) == expected, "Committed \(i), \(v.field)")
            if !expected {
                #expect(
                    decision.reviewItems.contains(where: {
                        $0.factPath == v.path || (v.field == .line && $0.factPath.hasPrefix("lineItems["))
                    }), "Missing review \(i)")
            }
        }
    }

    @Test func doNotConsumeOnePrintedChargeTwice() {
        let total = quotePrice(40000, "Total $400")
        let fuel = quoteCharge("Fuel", 20000, "Fuel $200")
        let boxes = quoteCharge("Boxes", 20000, "Boxes $200")
        let page = "Fuel $200\nBoxes $200\nTotal $400"
        let inputs = [fuel, boxes]
        for duplicated in [true, false] {
            let quote = quoteNumbersFixture(total: total, items: duplicated ? [fuel, fuel] : inputs)
            let check = CommitPolicy.decideQuoteExtraction(
                documentId: UUID(), extraction: quote, sourceText: SpanNormalization.joinPages([page]),
                ocrPageText: [1: page])
            #expect(check.event.extraction.lineItems == (duplicated ? [] : inputs))
            #expect(check.verificationReport.arithmetic.isEmpty == duplicated)
        }
        let quote = quoteNumbersFixture(total: total, items: inputs)
        let repeated = "[[page 1]]\n\(page)\n[[page 1]]\n\(page)"
        let check = QuoteSpanVerification.checkSpans(quote, sourceText: repeated)
        #expect(check.filter { $0.verified }.isEmpty)
    }

    @Test func reviewTextPreservesAllSignsAndUnsupportedCurrencyCodes() {
        for cents in [-999999999, -2055, -1, 0, 29, 10000, 999999999] {
            let value = Money(amountCents: cents, currency: "USD")
            let text = CommitPolicy.formatMoney(value)
            #expect(QuoteNumbers.inputMoney(text, signed: true) == value)
        }
        for code in ["CAD", "EUR", "MXN", "JPY"] {
            let bad = CommitPolicy.formatMoney(.init(amountCents: 250000, currency: code))
            #expect(bad.contains(code))
            #expect(QuoteNumbers.inputMoney(bad, signed: true) == nil)
        }
        let huge = quoteNumbersFixture(volume: .init(value: Double.greatestFiniteMagnitude, span: nil))
        let value = CommitPolicy.displayValue(forFactPath: "estimatedVolumeCuFt", in: huge)
        #expect(QuoteNumbers.inputMeasurement(value, pounds: false) == nil)
    }

    @Test func arithmeticHandlesCreditsAndOmitsUnusableValues() throws {
        let parts = [quoteCharge("Base", 500000, "Base: $5,000"), quoteCharge("Credit", -30000, "Credit: ($300)")]
        for difference in [-101, -100, -1, 0, 1, 100, 101] {
            let quote = quoteNumbersFixture(total: quotePrice(470000 + difference), items: parts)
            let check = try #require(QuoteVerification.checkArithmetic(quote).first)
            #expect(check.expectedCents == 470000)
            #expect(check.passed == (abs(difference) <= 100))
        }
        let total = quotePrice(470000)
        for bad in [Int.max, Int.min, 1_000_000_000, -1_000_000_000] {
            let badLine = quoteCharge("Bad", bad, "Bad $20")
            let badQuote = quoteNumbersFixture(total: quotePrice(bad), items: parts)
            #expect(QuoteVerification.checkArithmetic(badQuote).isEmpty)
            #expect(
                QuoteVerification.checkArithmetic(quoteNumbersFixture(total: total, items: parts + [badLine])).isEmpty)
        }
        let mixed = quoteCharge("Base", 470000, "Base: $4700", "CAD")
        #expect(QuoteVerification.checkArithmetic(quoteNumbersFixture(total: total, items: [mixed])).isEmpty)
        #expect(QuoteVerification.checkArithmetic(quoteNumbersFixture(total: quotePrice(-1), items: parts)).isEmpty)
        #expect(
            QuoteVerification.checkArithmetic(
                quoteNumbersFixture(total: quotePrice(470000, "Total $4700", "EUR"), items: parts)
            ).isEmpty)
        let many = (0...500).map { index in quoteCharge("Fee \(index)", 999_999_999, "Fee \(index) $9,999,999.99") }
        #expect(QuoteVerification.checkArithmetic(quoteNumbersFixture(total: total, items: many)).isEmpty)
        let largest = quoteNumbersFixture(total: total, items: Array(many.prefix(500)))
        #expect(QuoteVerification.checkArithmetic(largest).first?.expectedCents == 499_999_999_500)
        for value in [Double.nan, .infinity, -.infinity, .greatestFiniteMagnitude, 0, -20, 10_000_000, 1.0005] {
            #expect(!QuoteNumbers.validShipment(value))
        }
    }
}

func quoteNumbersFixture(
    total: SourcedMoney? = nil, deposit: SourcedMoney? = nil, items: [QuoteLineItem] = [], weight: SourcedNumber? = nil,
    volume: SourcedNumber? = nil
) -> QuoteExtraction {
    let sample = makeQuote(totalCents: nil)
    return QuoteExtraction(
        vendor: sample.vendor, quoteType: sample.quoteType, total: total, lineItems: items,
        includedServices: [], excludedServices: [], inventory: [], basis: sample.basis, estimatedWeightLb: weight,
        estimatedVolumeCuFt: volume,
        valuation: sample.valuation, pickupWindow: nil, deliveryWindow: nil, deposit: deposit, cancellationTerms: nil)
}

func quotePrice(_ cents: Int, _ text: String? = nil, _ currency: String = "USD") -> SourcedMoney {
    SourcedMoney(value: Money(amountCents: cents, currency: currency), span: text.map { span($0) })
}

func quoteCharge(_ name: String, _ cents: Int, _ text: String, _ currency: String = "USD") -> QuoteLineItem {
    QuoteLineItem(description: name, amount: Money(amountCents: cents, currency: currency), span: span(text))
}
