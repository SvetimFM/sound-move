import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct ScheduleCitationTests {
    private typealias Check = CommitPolicy.QuoteExtractionDecision
    private struct Example: Decodable {
        let title: String, field: String, quote: String, page: Int
        let earliestOn: CalendarDate, latestOn: CalendarDate, flexibility: String
        let pages: [String], accepted: Bool
        var window: DateWindow {
            .init(earliestOn: earliestOn, latestOn: latestOn, flexibility: flexibility == "exact" ? .exact : .flexible)
        }
        var claim: SourcedDateWindow { .init(value: window, span: .init(page: page, quote: quote)) }
    }
    let pickup = "Pickup date: 2028-02-29"
    let delivery = "Delivery: 2028-03-07"
    let unrelated = "Company: Alder Example\nTotal: $800"
    private func day(_ time: Int) -> CalendarDate {
        time == 0 ? CalendarDate(year: 2028, month: 2, day: 29) : CalendarDate(year: 2028, month: 3, day: time)
    }
    private func claim(_ dayNumber: Int, _ text: String, _ page: Int = 1) -> SourcedDateWindow {
        let d = day(dayNumber)
        return .init(
            value: .init(earliestOn: d, latestOn: d, flexibility: .exact), span: .init(page: page, quote: text))
    }
    private func quote(_ first: SourcedDateWindow?, _ last: SourcedDateWindow?, price: Bool = false) -> QuoteExtraction
    {
        .init(
            vendor: .init(
                name: .init(value: "Alder Example", span: .init(page: 1, quote: "Alder Example")),
                usdot: nil, mcNumber: nil, role: .init(value: .unknown, span: nil)),
            quoteType: .init(value: .unknown, span: nil),
            total: price
                ? .init(value: .init(amountCents: 80000, currency: "USD"), span: .init(page: 1, quote: "Total: $800"))
                : nil,
            lineItems: [], includedServices: [], excludedServices: [], inventory: [],
            basis: .init(value: .unknown, span: nil),
            estimatedWeightLb: nil, estimatedVolumeCuFt: nil, valuation: .init(value: .unknown, span: nil),
            pickupWindow: first, deliveryWindow: last, deposit: nil, cancellationTerms: nil)
    }
    private func decision(_ output: QuoteExtraction, _ pages: [String], _ images: [Int: String]? = nil) -> Check {
        CommitPolicy.decideQuoteExtraction(
            documentId: UUID(), extraction: output,
            sourceText: SpanNormalization.joinPages(pages), ocrPageText: images)
    }

    @Test func visibleAndTextReadersCheckAllLabeledCases() throws {
        let cases = try VectorFixtures.decode([Example].self, fromVector: "appointment-citations.json")
        #expect(cases.count == 217 && cases.filter(\.accepted).count == 37)
        for item in cases {
            let isPickup = item.field == "pickupWindow"
            let output = quote(isPickup ? item.claim : nil, isPickup ? nil : item.claim)
            let rendered = Dictionary(uniqueKeysWithValues: item.pages.enumerated().map { ($0.offset + 1, $0.element) })
            let checks = QuoteSpanVerification.checkSpans(output, sourceText: SpanNormalization.joinPages(item.pages))
            #expect(checks.first { $0.factPath == item.field }?.verified == item.accepted, "\(item.title)")
            let review = decision(output, item.pages, rendered)
            let verified = review.verificationReport.spans.first { $0.factPath == item.field }
            let result = review.event.extraction
            #expect(verified?.verified == item.accepted, "\(item.title)")
            #expect((result.pickupWindow != nil || result.deliveryWindow != nil) == item.accepted, "\(item.title)")
            #expect(review.reviewItems.contains { $0.factPath == item.field } != item.accepted, "\(item.title)")
            if !item.accepted { #expect(verified?.reason?.contains("479055") == false) }
        }
    }

    @Test func readBeyondTheCitedWordsWithoutCopyingTheCorrection() throws {
        var count = 0
        var readings = 0
        for row in try ContextExample.all() where row.scope == "agreement" || row.scope == "move" {
            let output = quote(
                row.fields.contains("pickup") ? claim(0, pickup) : nil,
                row.fields.contains("delivery") ? claim(7, delivery) : nil)
            let result = decision(output, [row.body], [1: row.body])
            for name in ["pickup", "delivery"] where row.fields.contains(name) {
                let expected = !row.blocked.contains(name)
                let accepted =
                    (name == "pickup" ? result.event.extraction.pickupWindow : result.event.extraction.deliveryWindow)
                #expect((accepted != nil) == expected, "\(name) \(row.body)")
                count += 1
            }
            readings += 1
            #expect(!result.reviewItems.contains { $0.quote?.contains("479055") == true })
        }
        #expect(readings >= 293 && count >= 584)
    }
    @Test func onlyACompleteScanCanSupportTheOriginalSource() throws {
        let elements = quote(claim(0, pickup), claim(7, delivery), price: true)
        let text = [unrelated + "\n" + pickup + "\n" + delivery, "Loading conditions"]
        let current = [1: text[0], 2: text[1]]
        let good = decision(elements, text, current)
        #expect(good.event.extraction.pickupWindow == elements.pickupWindow)
        #expect(good.event.extraction.deliveryWindow == elements.deliveryWindow)
        #expect(good.event.extraction.total?.value.amountCents == 80000)
        let onlyPickup = quote(claim(0, pickup, 2), nil)
        let request = decision(onlyPickup, ["Terms", pickup, "Client copy"])
        #expect(request.event.extraction.pickupWindow == nil)
        #expect(request.reviewItems.contains { $0.factPath == "pickupWindow" })
        let spans = QuoteSpanVerification.checkSpans(
            onlyPickup, sourceText: SpanNormalization.joinPages(["Terms", pickup, "Client copy"]))
        #expect(QuotePageReview.order(spans, pageCount: 3) == [2, 1, 3])
        #expect(QuotePageReview.order(spans, pageCount: 25).isEmpty)
        for incomplete in [[:], [1: text[0]], [1: text[0], 2: ""], [1: text[0], 2: text[1], 3: "Extra"]] {
            let result = decision(elements, text, incomplete)
            #expect(result.event.extraction.pickupWindow == nil && result.event.extraction.deliveryWindow == nil)
            #expect(
                result.reviewItems.contains {
                    $0.factPath == "pickupWindow" && $0.reason?.contains("every page") == true
                })
        }
        let canceled = decision(elements, text, [1: text[0], 2: "Recogida cancelada. Gate code 479055"])
        #expect(canceled.event.extraction.pickupWindow == nil && canceled.event.extraction.deliveryWindow != nil)
        #expect(canceled.event.extraction.total?.value.amountCents == 80000)
        #expect(canceled.event.extraction.vendor.name?.value == "Alder Example")
        let check = try #require(canceled.reviewItems.first { $0.factPath == "pickupWindow" })
        #expect(check.quote == pickup && check.page == 1 && !check.verified)
        for page in [
            "Old " + text[0].replacingOccurrences(of: pickup, with: "Previous " + pickup),
            text[0].replacingOccurrences(of: pickup, with: pickup + " or March 1"),
            text[0] + "\n" + pickup.replacingOccurrences(of: "02-29", with: "03-01"),
        ] {
            let challenged = decision(elements, text, [1: page, 2: text[1]])
            #expect(challenged.event.extraction.pickupWindow == nil)
        }
    }

    @Test func theLimitIncludesTheLastPageAndEveryNonemptyRow() {
        let q = quote(claim(0, pickup), nil)
        for count in [24, 25] {
            let all = [pickup] + Array(repeating: "Terms", count: count - 1)
            let images = Dictionary(uniqueKeysWithValues: all.enumerated().map { ($0.offset + 1, $0.element) })
            let checked = decision(q, all, images)
            #expect((checked.event.extraction.pickupWindow != nil) == (count == 24))
        }
        for tail in [
            String(repeating: "x", count: 4096), String(repeating: "x\n", count: 16_383),
            Array(repeating: pickup, count: 4).joined(separator: "\n"),
        ] {
            let result = decision(q, [pickup, tail], [1: pickup, 2: tail])
            #expect(result.event.extraction.pickupWindow != nil)
        }
        let tooMany = Array(repeating: pickup, count: 5).joined(separator: "\n")
        #expect(decision(q, [pickup, tooMany], [1: pickup, 2: tooMany]).event.extraction.pickupWindow == nil)
        let privateText = "Gate code 479055. Pickup date: 2028-02-29"
        let wrong = decision(quote(claim(0, privateText), nil), [privateText], [1: privateText])
        #expect(wrong.event.extraction.pickupWindow == nil)
        #expect(!wrong.reviewItems.contains { $0.quote?.contains("479055") == true })
        #expect(!wrong.verificationReport.spans.contains { $0.quote?.contains("479055") == true })
    }

    @Test func firstMarkerMustCoverAllInput() {
        let good = "[[page 1]]\r\n" + pickup + "\r\n\r\n[[page 2]]\r\nOther"
        let draft = quote(claim(0, pickup), nil)
        for (text, accepted) in [(good, true), ("Pickup canceled\n" + good, false)] {
            #expect((SpanNormalization.validatePageSequence(text, pageCount: 2) == nil) == accepted)
            let checks = QuoteSpanVerification.checkSpans(draft, sourceText: text)
            #expect(checks.first { $0.factPath == "pickupWindow" }?.verified == accepted)
        }
    }

    @Test func anUnsupportedWindowCannotValidateAnImpossibleTrip() {
        let arrival = "Delivery: 2028-02-29"
        let after = "Pickup date: 2028-03-07"
        let backwards = decision(
            quote(claim(7, after), claim(0, arrival)), [arrival + "\n" + after], [1: arrival + "\n" + after])
        #expect(backwards.event.extraction.pickupWindow == nil && backwards.event.extraction.deliveryWindow == nil)
        let touching = decision(
            quote(claim(0, pickup), claim(0, arrival)), [arrival + "\n" + pickup], [1: arrival + "\n" + pickup])
        #expect(touching.event.extraction.pickupWindow != nil && touching.event.extraction.deliveryWindow != nil)
        let draft = quote(claim(0, pickup), nil)
        for clause in [String(repeating: "a", count: 4097), String(repeating: "x\n", count: 16_385)] {
            #expect(decision(draft, [pickup, clause], [1: pickup, 2: clause]).event.extraction.pickupWindow == nil)
        }
        for line in [
            "Pickup canceled\n[[page 1]]\n" + pickup, "plain text\n" + pickup,
            "[[page 1]]\n" + pickup + "\n[[page 1]]\nOther", "[[page 2]]\n" + pickup,
        ] {
            let checks = QuoteSpanVerification.checkSpans(draft, sourceText: line)
            #expect(checks.first { $0.factPath == "pickupWindow" }?.verified == false)
        }
    }
}
