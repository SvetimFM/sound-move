import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct QuotePageReviewTests {
    private let first = """
        Cedar Sample Transport
        Estimated weight: 4,850 lb
        Estimated volume: 350 cu ft
        Moving service: $5,000.00
        Credit: packing: -$300.00
        Fuel: $150.00
        Total: $4,850.00
        Deposit: $0.00
        Inventory:
        4 x Chairs
        """
    private let second = "Terms and conditions"
    private let paths: Set<String> = [
        "total", "deposit", "estimatedWeightLb", "estimatedVolumeCuFt",
        "lineItems[0]", "lineItems[1]", "lineItems[2]", "inventory[0]",
    ]
    private var proposed: QuoteExtraction {
        func row(_ text: String) -> Span { .init(page: 1, quote: text) }
        func price(_ amount: Int) -> Money { .init(amountCents: amount, currency: "USD") }
        return .init(
            vendor: .init(
                name: .init(value: "Cedar Sample Transport", span: row("Cedar Sample Transport")),
                usdot: nil, mcNumber: nil, role: .init(value: .unknown, span: nil)),
            quoteType: .init(value: .unknown, span: nil),
            total: .init(value: price(485000), span: row("Total: $4,850.00")),
            lineItems: [
                .init(description: "Moving service", amount: price(500000), span: row("Moving service: $5,000.00")),
                .init(description: "Credit: packing", amount: price(-30000), span: row("Credit: packing: -$300.00")),
                .init(description: "Fuel", amount: price(15000), span: row("Fuel: $150.00")),
            ],
            includedServices: [], excludedServices: [],
            inventory: [.init(description: "Chairs", quantity: 4, span: row("4 x Chairs"))],
            basis: .init(value: .unknown, span: nil),
            estimatedWeightLb: .init(value: 4850, span: row("Estimated weight: 4,850 lb")),
            estimatedVolumeCuFt: .init(value: 350, span: row("Estimated volume: 350 cu ft")),
            valuation: .init(value: .unknown, span: nil), pickupWindow: nil, deliveryWindow: nil,
            deposit: .init(value: price(0), span: row("Deposit: $0.00")), cancellationTerms: nil)
    }
    private func accepted(_ ocr: [Int: String]?, source: String? = nil) -> Set<String> {
        let checks = QuoteSpanVerification.checkSpans(
            proposed, sourceText: source ?? SpanNormalization.joinPages([first, second]), ocrPageText: ocr)
        return Set(checks.filter(\.verified).map(\.factPath))
    }

    @Test func everyProposedAmountAndCountNeedsAllImagesEvenWhenEveryCitationIsOnTheFirst() throws {
        let full = paths.union(["vendor.name"])
        #expect(accepted(nil) == full)
        #expect(accepted([1: first, 2: second]) == full)
        let partials = [
            [1: first], [1: first, 2: ""], [1: first, 2: "\n— \u{200B}"], [1: first, 3: second],
            [1: first, 2: second, 3: "Another attachment"], [1: first, 0: "Zero"],
        ]
        for seen in partials {
            #expect(accepted(seen) == ["vendor.name"])
            let decision = CommitPolicy.decideQuoteExtraction(
                documentId: UUID(), extraction: proposed, sourceText: SpanNormalization.joinPages([first, second]),
                ocrPageText: seen)
            let quote = decision.event.extraction
            #expect(quote.vendor.name?.value == "Cedar Sample Transport")
            #expect(quote.total == nil && quote.deposit == nil && quote.lineItems.isEmpty && quote.inventory.isEmpty)
            #expect(quote.estimatedWeightLb == nil && quote.estimatedVolumeCuFt == nil)
            #expect(decision.figures?.lines == [0, 1, 2])
            #expect(decision.figures?.review.complete == false)
            #expect(decision.inventoryRowsChecked == 1)
            #expect(decision.arithmeticInconsistency == nil)
            #expect(decision.reviewItems.first { $0.factPath == "total" }?.reason?.contains("every page") == true)
        }
        #expect(accepted([2: second]).isEmpty)
        for text in [
            "[[page 1]]\n\(first)\n[[page 1]]\n\(second)",
            "[[page 1]]\n\(first)\n[[page 3]]\n\(second)",
            "[[page 2]]\n\(second)\n[[page 1]]\n\(first)",
        ] {
            let matched = accepted([1: first, 2: second], source: text)
            #expect(matched.isDisjoint(with: paths))
        }
    }
    @Test func visibleAddendumChangesOnlyClaimsItCanContradict() {
        let full = paths.union(["vendor.name"])
        let examples: [(String, Set<String>)] = [
            ("Grand total: $5,850.00", ["total"]),
            ("Revised total:\n$5,850.00", ["total"]),
            ("Deposit:\n$350", ["deposit"]),
            ("Estimated volume:\n400", ["estimatedVolumeCuFt"]),
            ("Fuel:\n$150", ["lineItems[2]"]),
            ("FUEL $150", ["lineItems[2]"]),
            ("Deposit: $500.00", ["deposit"]),
            ("Estimated weight: 6,500 lb", ["estimatedWeightLb"]),
            ("Estimated volume: 400 cu ft", ["estimatedVolumeCuFt"]),
            ("Fuel: $150.00", ["lineItems[2]"]),
            ("Inventory:\n4 x Chairs", ["inventory[0]"]),
            ("Inventory:\n6 x Chairs", ["inventory[0]"]),
            ("Inventory:\n6 x Bookcases", []),
            ("All amounts in CAD", ["total", "deposit", "lineItems[0]", "lineItems[1]", "lineItems[2]"]),
        ]
        for (detail, held) in examples {
            #expect(accepted([1: first, 2: detail]) == full.subtracting(held), "\(detail)")
        }
        for wrong in ["Credit: packing: $300.00", "Credit: packing:\n-$300.00", "Credit: packing: -\n$300.00"] {
            let page = first.replacingOccurrences(of: "Credit: packing: -$300.00", with: wrong)
            #expect(!accepted([1: page, 2: second]).contains("lineItems[1]"))
        }
    }
    @Test func orderPrioritizesTheRightEvidenceAndDoesNotScanLongAttachments() {
        func fact(_ name: String, on page: Int, known: Bool = true) -> FactSpanCheck {
            .init(factPath: name, page: page, quote: nil, verified: known, reason: nil)
        }
        let company = fact("vendor.name", on: 3)
        for name in paths {
            let field = fact(name, on: 4)
            #expect(QuotePageReview.order([field], pageCount: 4) == [4, 1, 2, 3])
            #expect(QuotePageReview.order([field, company, field], pageCount: 4) == [3, 4, 1, 2])
            #expect(QuotePageReview.order([field, company], pageCount: 25) == [3])
            #expect(QuotePageReview.order([field], pageCount: 1000).isEmpty)
        }
        #expect(QuotePageReview.order([company], pageCount: 4) == [3])
        let checks = [fact("deposit", on: 2, known: false), fact("total", on: 0), fact("total", on: 5)]
        #expect(QuotePageReview.order(checks, pageCount: 4).isEmpty)
        #expect(QuotePageReview.order([company], pageCount: Int.max).isEmpty)
        #expect(QuotePageReview.order([company], pageCount: 0).isEmpty)
        let many = (1...25).map { fact("includedServices[\($0)]", on: $0) }
        #expect(QuotePageReview.order(many, pageCount: 25) == Array(1...24))
    }
    @Test func pageAndTextCeilingsApplyToAllReaders() {
        let a = SpanNormalization.PageSlice(page: 1, text: first)
        let b = SpanNormalization.PageSlice(page: 2, text: second)
        let max = QuotePageReview.textLimit - first.utf16.count
        let text = String(repeating: "x", count: max)
        #expect(QuotePageReview.covers([a, b], ocr: [1: first, 2: text]))
        #expect(!QuotePageReview.covers([a, b], ocr: [1: first, 2: text + "1"]))
        #expect(!QuotePageReview.covers([b, a], ocr: [1: first, 2: second]))
        let limit = QuotePageReview.pageLimit
        for n in [limit, limit + 1] {
            let pages = [first] + Array(repeating: second, count: n - 1)
            let observed = Dictionary(uniqueKeysWithValues: pages.enumerated().map { ($0.offset + 1, $0.element) })
            let fields = accepted(observed, source: SpanNormalization.joinPages(pages))
            #expect(fields.intersection(paths) == (n == limit ? paths : []))
        }
    }
    @Test func markersCanBeParsedOnlyWithTheMatchingPageCountAndVersion() throws {
        let id = UUID()
        let run = UUID()
        let reading = UUID()
        let full = try #require(QuotePageReview(count: 2, complete: true))
        func rule(_ review: QuotePageReview?) -> Provenance {
            QuoteFigureAudit.marker(document: id, run: run, count: 3, lines: [], fields: [], review: review)
        }
        func verified(_ record: Provenance, _ count: Int) -> QuoteFigureAudit? {
            QuoteFigureAudit.parse(record, document: id, run: run, reading: reading, quote: proposed, pageCount: count)
        }
        #expect(verified(rule(full), 2)?.covers(2) == true)
        #expect(verified(rule(full), 1) == nil)
        #expect(verified(rule(full), 3) == nil)
        #expect(verified(rule(nil), 1)?.covers(1) == true)
        #expect(verified(rule(nil), 2)?.covers(2) == false)
        #expect(QuotePageReview("PDF 025 checked") == nil && QuotePageReview("PDF 25 checked") == nil)
        #expect(QuotePageReview("PDF 40 partial")?.complete == false)
        #expect(QuotePageReview("PDF 2 unknown") == nil && QuotePageReview("PDF 0 partial") == nil)
    }
}
