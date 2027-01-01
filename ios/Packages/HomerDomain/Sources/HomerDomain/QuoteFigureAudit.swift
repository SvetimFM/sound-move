import Foundation
import HomerContracts

/// The disposition of each proposed price line. Failed amounts, free text
/// and OCR output stay off the household log. This metadata lets a second
/// device distinguish an incomplete breakdown from an itemized quote.
public struct QuoteFigureAudit: Hashable, Sendable, Codable {
    public let reading: UUID
    public let lineCount: Int
    public let pending: [Int]
    public let fields: [String]

    public let review: QuotePageReview?
    public let schedule: QuoteScheduleAudit?
    // Absent from versions 1 and 2, including already projected local
    // rows. An older report can still describe the pages and positions.
    private let priceVersion: Int?
    var checkedForCompetingPrices: Bool { review != nil && (priceVersion == 3 || priceVersion == 4) }

    init(
        reading: UUID, lineCount: Int, pending: [Int], fields: [String], review: QuotePageReview? = nil,
        priceVersion: Int? = nil, schedule: QuoteScheduleAudit? = nil
    ) {
        self.reading = reading
        self.lineCount = lineCount
        self.pending = pending
        self.fields = fields
        self.review = review
        self.priceVersion = priceVersion
        self.schedule = schedule
    }

    func covers(_ pageCount: Int) -> Bool {
        guard let review else { return pageCount == 1 }
        return review.complete && review.count == pageCount && (1...QuotePageReview.pageLimit).contains(pageCount)
    }

    static func marker(
        document: UUID, run: UUID, count: Int, lines: [Int], fields: [String], review: QuotePageReview?,
        prior: Bool = false, schedule: QuoteScheduleAudit? = nil
    )
        -> Provenance
    {
        let indices = lines.map { String($0 + 1) }.joined(separator: ",")
        let labels = fields.joined(separator: ",")
        let section =
            "Price lines · \(count) · review \(indices.isEmpty ? "none" : indices) · check \(labels.isEmpty ? "none" : labels)"
        let detail =
            section + (review.map { " · " + $0.description } ?? "") + (schedule.map { " · " + $0.description } ?? "")
        let version = schedule == nil ? (review == nil ? "1" : (prior ? "2" : "3")) : "4"
        return .init(
            source: .init(
                kind: .document, id: document.uuidString,
                locator: .init(
                    page: nil, section: detail, quote: nil, charStart: nil, charEnd: nil, frameMs: nil,
                    boundingBox: nil)),
            extractor: .init(
                kind: .rule, task: "quote_figures", taskVersion: version, model: nil,
                promptVersion: nil, runId: run),
            confidence: nil)
    }

    struct Decisions: Sendable, Equatable {
        let count: Int
        let lines: [Int]
        let fields: [String]
        let review: QuotePageReview
        let schedule: QuoteScheduleAudit?
        init?(proposal: QuoteExtraction, checks: [String: FactSpanCheck], review: QuotePageReview) {
            self.review = review
            schedule = .init(proposal: proposal, checks: checks)
            let count = proposal.lineItems.count
            guard count <= QuoteVerification.maximumLines else { return nil }
            let lines = proposal.lineItems.indices.filter { checks["lineItems[\($0)]"]?.verified != true }
            let fields = CommitPolicy.scalarFigures.filter {
                switch $0 {
                case "total": return proposal.total != nil
                case "deposit": return proposal.deposit != nil
                case "estimatedVolumeCuFt": return proposal.estimatedVolumeCuFt != nil
                default: return proposal.estimatedWeightLb != nil
                }
            }.filter { checks[$0]?.verified != true }.sorted()
            self.count = count
            self.lines = lines
            self.fields = fields
        }

        func provenance(for document: UUID, run: UUID) -> Provenance {
            QuoteFigureAudit.marker(
                document: document, run: run, count: count, lines: lines, fields: fields, review: review,
                schedule: schedule)
        }
    }

    /// Only a canonical statement by this rule on the same reading can
    /// qualify an amount. Older events remain available for direct review.
    static func parse(
        _ fact: Provenance, document: UUID, run: UUID, reading: UUID, quote: QuoteExtraction, pageCount: Int
    )
        -> QuoteFigureAudit?
    {
        guard let section = fact.source.locator?.section, section.utf8.count < 2400 else { return nil }
        let parts = section.components(separatedBy: " · ")
        guard (4...6).contains(parts.count), let count = Int(parts[1]),
            (0...QuoteVerification.maximumLines).contains(count)
        else {
            return nil
        }
        let indices = parts[2].dropFirst("review ".count).split(separator: ",").compactMap { Int($0) }.filter {
            (1...QuoteVerification.maximumLines).contains($0)
        }.map { $0 - 1 }
        let names = parts[3].dropFirst("check ".count).split(separator: ",").map(String.init).filter {
            CommitPolicy.scalarFigures.contains($0)
        }
        let review: QuotePageReview?
        if parts.count >= 5 {
            guard let record = QuotePageReview(parts[4]), record.count == pageCount else { return nil }
            review = record
        } else {
            review = nil
        }
        let schedule: QuoteScheduleAudit?
        if parts.count == 6 {
            guard fact.extractor.taskVersion == "4", let outcomes = QuoteScheduleAudit(parts[5]),
                outcomes.matches(quote, review: review)
            else { return nil }
            schedule = outcomes
        } else {
            schedule = nil
        }
        let current = fact.extractor.taskVersion == "3" || fact.extractor.taskVersion == "4"
        let audit = QuoteFigureAudit(
            reading: reading, lineCount: count, pending: indices, fields: names, review: review,
            priceVersion: current ? (schedule == nil ? 3 : 4) : nil, schedule: schedule)
        guard audit.isConsistent(with: quote),
            fact
                == marker(
                    document: document, run: run, count: count, lines: indices, fields: names, review: review,
                    prior: !current, schedule: schedule)
        else { return nil }
        return audit
    }

    func checkedSchedule(for document: DocumentProjection) -> QuoteScheduleAudit? {
        guard priceVersion == 4, reading == document.figureHistory.reading, let quote = document.quoteExtraction,
            let schedule, review?.count == document.pageCount, isConsistent(with: quote),
            schedule.matches(quote, review: review)
        else { return nil }
        return schedule
    }

    func isConsistent(with quote: QuoteExtraction) -> Bool {
        (0...QuoteVerification.maximumLines).contains(lineCount)
            && pending == Set(pending).sorted()
            && pending.allSatisfy { (0..<lineCount).contains($0) }
            && quote.lineItems.count == lineCount - pending.count
            && fields == Set(fields).sorted()
            && Set(fields).isSubset(of: CommitPolicy.scalarFigures)
            && fields.allSatisfy { CommitPolicy.displayValue(forFactPath: $0, in: quote).isEmpty }
    }
}
