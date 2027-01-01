import Foundation
import HomerContracts

/// A date is a claim about a particular stop. Neither a matching day on
/// the wrong line nor the year of a different fact establishes the claim.
/// Require a typed range, the complete line and context from all pages.
enum ScheduleCitation {
    static let pickup = "pickupWindow"
    static let delivery = "deliveryWindow"
    static let paths: Set<String> = [pickup, delivery]

    /// Text-only verification orders the pages to inspect. It can never
    /// authorize writing an appointment into the household record.
    static func forCommit(_ report: VerificationReport, imagesAvailable: Bool) -> VerificationReport {
        let spans = report.spans.map { check in
            guard paths.contains(check.factPath) else { return check }
            if imagesAvailable && check.verified { return check }
            let safe = check.quote.flatMap { $0.utf8.count <= 4096 ? ClassERedaction.redactClassE($0) : nil }
            let reason =
                imagesAvailable
                ? check.reason : "Homer couldn’t check every page. Check the full original for this date."
            return FactSpanCheck(
                factPath: check.factPath, page: check.page, quote: safe, verified: false, reason: reason)
        }
        return .init(spans: spans, arithmetic: report.arithmetic, dates: report.dates)
    }

    static func checked(_ output: QuoteExtraction, pages: [SpanNormalization.PageSlice], ocr: [Int: String]?) -> Set<
        String
    > {
        guard output.pickupWindow != nil || output.deliveryWindow != nil,
            QuotePageReview.ordered(pages), pages.reduce(0, { $0 + $1.text.utf8.count }) <= 800_000
        else { return [] }
        guard ocr.map({ QuotePageReview.covers(pages, ocr: $0) }) != false else { return [] }
        let input = pages.map { (Optional($0.page), $0.text) }
        let reported = VisibleSchedule(pages: input)
        let images = ocr.map { review in
            VisibleSchedule(pages: pages.map { (Optional($0.page), review[$0.page] ?? "") })
        }
        var approved = Set<String>()
        func verify(_ suggestion: SourcedDateWindow?, for role: ScheduleConcern.Field, at key: String) {
            guard let suggestion, let span = suggestion.span, (1...pages.count).contains(span.page) else { return }
            let value = suggestion.value
            guard reported.check(role, window: value, page: span.page) == nil,
                images?.check(role, window: value, page: span.page) == nil,
                reported.includes(suggestion, field: role, pageText: pages[span.page - 1].text)
            else { return }
            approved.insert(key)
        }
        verify(output.pickupWindow, for: .pickup, at: pickup)
        verify(output.deliveryWindow, for: .delivery, at: delivery)
        if approved.count == 2, let first = output.pickupWindow?.value.latestOn,
            let second = output.deliveryWindow?.value.earliestOn,
            first.description > second.description
        {
            return []
        }
        return approved
    }
}
