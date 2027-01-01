import Foundation
import HomerContracts

/// A location to inspect in the original. The extra line, including
/// anything a person may have written next to the price, stays out of
/// the proposal, model, inbox and provenance.
public struct AgreementPriceIssue: Hashable, Identifiable, Sendable {
    public enum Field: String, Hashable, Sendable {
        case total = "Total"
        case deposit = "Deposit"
    }
    public enum Reason: Hashable, Sendable {
        case conflicting, uncertain, denomination, tooLong, missingPage, visible
    }
    public let field: Field
    public let reason: Reason
    public let page: Int?
    public let line: Int?
    public var id: Field { field }
    public var explanation: String {
        let location: String
        switch (page, line) {
        case (.some(let p), .some(let n)): location = " on page \(p), line \(n)"
        case (.some(let p), _): location = " on page \(p)"
        case (_, .some(let n)): location = " on line \(n)"
        default: location = ""
        }
        let issue: String
        switch reason {
        case .conflicting: issue = "Another amount appears\(location). Check which price applies."
        case .uncertain: issue = "Check the wording\(location) before using this amount."
        case .denomination: issue = "Check the currency\(location). Only enter confirmed US dollars."
        case .tooLong: issue = "Part of this estimate was too long to check\(location). Use the complete original."
        case .missingPage: issue = "Some pages could not be checked. Review every page before entering this amount."
        case .visible: issue = "The visible price could not be confirmed\(location). Check the original."
        }
        return "\(field.rawValue) left open. \(issue)"
    }
}

/// In-memory observations bound to the same extracted local source. Keep
/// locations, calendar windows and exact cents only. The text recognized on the second pass
/// leaves scope after this initializer, even when a booking waits for an
/// optional response. No public accessor can produce a quote from the scan.
public struct AgreementPageScan: Sendable {
    private let source: DocumentText
    private let support: AgreementPrices.Review?
    private let appointments: VisibleSchedule?

    public static func needsReview(_ source: DocumentText) -> Bool {
        guard (1...QuotePageReview.pageLimit).contains(source.pageCount), source.text.utf8.count <= 800_000 else {
            return false
        }
        return source.text.contains("$") || source.text.range(of: "USD", options: .caseInsensitive) != nil
            || VisibleSchedule.mayContainDates(source.text)
    }

    public init(source: DocumentText, recognized: [Int: String]) {
        self.source = source
        if (1...QuotePageReview.pageLimit).contains(source.pageCount),
            source.text.utf8.count <= 800_000,
            SpanNormalization.validatePageSequence(source.text, pageCount: source.pageCount) == nil,
            QuotePageReview.covers(SpanNormalization.splitPages(source.text, preservingEdges: true), ocr: recognized)
        {
            let pages = (1...source.pageCount).map { (Optional($0), recognized[$0] ?? "") }
            support = AgreementPrices.read(pages)
            appointments = VisibleSchedule(pages: pages)
        } else {
            support = nil
            appointments = nil
        }
    }
    fileprivate func verified(for pages: [(Int?, String)]) -> AgreementPrices.Review? {
        matches(pages) ? support : nil
    }
    func schedule(for pages: [(Int?, String)]) -> VisibleSchedule? {
        matches(pages) ? appointments : nil
    }
    private func matches(_ pages: [(Int?, String)]) -> Bool {
        guard support != nil, pages.count == source.pageCount else { return false }
        let original = SpanNormalization.splitPages(source.text, preservingEdges: true)
        return pages.elementsEqual(
            original,
            by: { input, saved in
                input.0 == saved.page && input.1.utf8.elementsEqual(saved.text.utf8)
            })
    }
}

/// Existing callers using the earlier, price-specific name get the same
/// field-by-field checks without starting a second pass.
public typealias AgreementPriceScan = AgreementPageScan

/// Separately inspect the selection before filtering it for labels, message
/// storage or an online request. Evidence may veto a suggestion but cannot
/// invent one. The same comparison runs against the rendered pages if given.
struct AgreementPrices {
    typealias Issue = AgreementPriceIssue
    typealias Field = Issue.Field
    private typealias N = QuoteNumbers
    fileprivate struct Spot: Sendable {
        let page: Int?
        let line: Int?
        func issue(_ field: Field, _ reason: Issue.Reason) -> Issue {
            .init(field: field, reason: reason, page: page, line: line)
        }
    }
    private struct Row {
        let spot: Spot
        let context: PriceContext
    }
    fileprivate struct Claim: Sendable {
        let spot: Spot
        let cents: Int?
    }
    fileprivate struct Review: Sendable {
        var claims: [Field: [Claim]] = [:]
        var stopped: (Spot, Issue.Reason)?
        func conflict(_ field: Field, _ amount: Int, at page: Int?, rendered: Bool) -> Issue? {
            if let (spot, reason) = stopped { return spot.issue(field, reason) }
            let findings = claims[field] ?? []
            for claim in findings where claim.cents != amount {
                if rendered { return Spot(page: claim.spot.page, line: nil).issue(field, .visible) }
                return claim.spot.issue(field, claim.cents == nil ? .uncertain : .conflicting)
            }
            if !findings.contains(where: { $0.spot.page == page && $0.cents == amount }) {
                return Spot(page: page, line: nil).issue(field, rendered ? .visible : .uncertain)
            }
            return nil
        }
    }
    private let original: Review
    private let visible: Review?

    init(_ pages: [(Int?, String)], rendered: AgreementPageScan? = nil) {
        original = Self.read(pages)
        visible = rendered.map {
            $0.verified(for: pages) ?? Review(stopped: (Spot(page: nil, line: nil), .missingPage))
        }
    }
    func issue(_ field: Field, expected: Money, page: Int? = nil) -> Issue? {
        original.conflict(field, expected.amountCents, at: page, rendered: false)
            ?? visible?.conflict(field, expected.amountCents, at: page, rendered: true)
    }
    fileprivate static func read(_ pages: [(Int?, String)]) -> Review {
        var rows: [Row] = []
        var count = 0
        for (page, text) in pages {
            for (offset, raw) in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated()
            {
                let spot = Spot(page: page, line: offset + 1)
                count += 1
                guard count <= 5000 else { return .init(stopped: (spot, .tooLong)) }
                let s = N.compact(String(raw)).lowercased()
                if s.isEmpty { continue }
                let price = PriceContext(s)
                if price.isExcessive { return .init(stopped: (spot, .tooLong)) }
                if price.isForeign { return .init(stopped: (spot, .denomination)) }
                rows.append(.init(spot: spot, context: price))
            }
        }
        var result = Review()
        func nearby(_ i: Int) -> String { rows.indices.contains(i) ? rows[i].context.shadow : "" }
        for (i, row) in rows.enumerated() {
            let evidence = row.context.evidence(prior: nearby(i - 1), next: nearby(i + 1), after: nearby(i + 2))
            guard evidence != .inactive else { continue }
            for field in row.context.fields {
                let value = evidence == .possible ? row.context.simpleAmount(field) : nil
                result.claims[field, default: []].append(.init(spot: row.spot, cents: value))
            }
        }
        return result
    }
}
