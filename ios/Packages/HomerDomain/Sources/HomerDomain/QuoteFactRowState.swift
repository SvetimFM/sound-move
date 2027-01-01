import Foundation
import HomerContracts

/// One quote-card fact row's displayed value and review state. Fix round 1's structural lead
/// decision: findings 1-5 survived 575 green tests because this logic lived, duplicated and
/// subtly inconsistently, in `QuoteCardView` (the untested app target) - the valuation row never
/// consulted `confirmedFacts` at all, and `vendor.role`/`quoteType` fell back to the committed
/// extraction's own (possibly forced-to-`.unknown`) value instead of the model's unverified
/// suggestion. Every fact row on the quote card, valuation included, computes both its displayed
/// text and whether it still needs review from the same three inputs here, so the rule lives in
/// one tested place.
public enum QuoteFactRowState {
    public struct Row: Hashable, Sendable {
        /// The confirmed/corrected text, if the user has given one; else the committed
        /// extraction's own rendering (`CommitPolicy.displayValue`), if that's a real value; else
        /// the model's unverified suggestion, if it has one; else empty.
        public let displayValue: String
        /// `true` only when this fact path is an actual review item - `reviewCandidate` is
        /// non-nil and unverified, which covers both a plain unverified fact and one
        /// `CommitPolicy`'s asymmetric policy always forces to review regardless of verification -
        /// *and* the user hasn't confirmed or corrected it yet. A fact the model never asserted at
        /// all has no `reviewCandidate` (`CommitPolicy.decideQuoteExtraction` never makes one for
        /// it) and so never needs review here either.
        public let needsReview: Bool

        public init(displayValue: String, needsReview: Bool) {
            self.displayValue = displayValue
            self.needsReview = needsReview
        }
    }

    /// - Parameters:
    ///   - extraction: The committed `QuoteExtraction` (`DocumentProjection.quoteExtraction`).
    ///   - reviewCandidate: `factPath`'s own candidate from the `extract_quote` Proposal, if it
    ///     has one (`Proposal.candidates.first { $0.factPath == factPath }`).
    ///   - confirmedFacts: `DocumentProjection.confirmedFacts`.
    public static func compute(
        factPath: String, extraction: QuoteExtraction, reviewCandidate: Proposal.Candidate?, confirmedFacts: [String: String],
    ) -> Row {
        // The old scalar path has no page audit or typed edits. A date
        // requires QuoteSchedule to be shown as supported.
        if QuoteStop(rawValue: factPath) != nil {
            let present = reviewCandidate != nil || confirmedFacts[factPath] != nil
                || !CommitPolicy.displayValue(forFactPath: factPath, in: extraction).isEmpty
            return .init(displayValue: present ? "Check the original date" : "", needsReview: present)
        }
        let confirmedValue = confirmedFacts[factPath]
        let isReviewItem = reviewCandidate?.verified == false
        let original = CommitPolicy.displayValue(forFactPath: factPath, in: extraction)
        if factPath == "valuation" {
            if let confirmedValue {
                let checked = CommitPolicy.normalizedCorrection(factPath: factPath, input: confirmedValue)
                return Row(displayValue: checked ?? "", needsReview: checked == nil)
            }
            let suggestion = isRealValue(original) ? original : reviewCandidate?.displayValue
            return Row(displayValue: suggestion ?? "", needsReview: true)
        }
        if CommitPolicy.scalarFigures.contains(factPath) {
            if let confirmedValue {
                let valid = CommitPolicy.normalizedCorrection(factPath: factPath, input: confirmedValue)
                return Row(displayValue: valid ?? "", needsReview: valid == nil)
            }
            if !original.isEmpty && !CommitPolicy.verifiedFactPaths(in: extraction).contains(factPath) {
                return Row(displayValue: original, needsReview: true)
            }
        }
        let displayValue = confirmedValue ?? (isRealValue(original) ? original : reviewCandidate?.displayValue) ?? ""
        return Row(displayValue: displayValue, needsReview: isReviewItem && confirmedValue == nil)
    }

    /// `CommitPolicy.displayValue` renders a non-nullable categorical fact's committed `.unknown`
    /// value (every forced-review or genuinely-unverified categorical fact, once downgraded) as
    /// the literal text "unknown" rather than an empty string, unlike every nullable field (which
    /// renders `nil` as `""`). Both mean the same thing here - "nothing real committed yet, fall
    /// back to the model's own unverified suggestion" - so both count as not a real value.
    private static func isRealValue(_ text: String) -> Bool {
        !text.isEmpty && text != "unknown"
    }

    // MARK: - Line items (deliverable 1: "the quote card lists line items with the same
    // QuoteFactRowState treatment as scalar facts")

    /// One line item's row - the array counterpart of `Row` above. A plain `Row` can't represent
    /// a line item: its `factPath` isn't known to the caller ahead of time (there's one row per
    /// *array entry*, not one row per fixed field name), and a review candidate's `quote`/`page`
    /// are what tap-to-source actually has to show once an unverified item is dropped from the
    /// committed extraction entirely (see `Proposal.Candidate`'s own doc comment).
    public struct LineItemRow: Hashable, Sendable, Identifiable {
        public var id: String { factPath }
        public let factPath: String
        public let displayValue: String
        public let needsReview: Bool
        public let quote: String?
        public let page: Int?

        public init(factPath: String, displayValue: String, needsReview: Bool, quote: String?, page: Int?) {
            self.factPath = factPath
            self.displayValue = displayValue
            self.needsReview = needsReview
            self.quote = quote
            self.page = page
        }
    }

    /// Every line item row the user should see, in two blocks: the committed (already-verified)
    /// line items first, in `extraction`'s own order, then every unverified one still pending
    /// review - or already confirmed/corrected - in the order `lineItemCandidates` lists them.
    /// (The two blocks can't be interleaved in the document's own original order: an unverified
    /// item is dropped from the committed array entirely before this ever runs, so its original
    /// position among the verified ones is gone by the time there's a `QuoteExtraction` to ask.)
    /// An item the user marked "Not on this quote" (`CommitPolicy.lineItemExcludedValue`) is
    /// dropped from the result - there is nothing left to show a row for.
    ///
    /// - Parameters:
    ///   - extraction: The committed `QuoteExtraction` (or, to show what a confirmation/
    ///     correction actually changed, `EffectiveQuoteExtraction.extraction` - either way, only
    ///     its own `lineItems` matters here).
    ///   - lineItemCandidates: `extract_quote`'s own Proposal, filtered to the line-item
    ///     candidates (`Proposal.candidates.filter { $0.factPath.hasPrefix("lineItems[") }`).
    ///   - confirmedFacts: `DocumentProjection.confirmedFacts`.
    public static func lineItemRows(extraction: QuoteExtraction, lineItemCandidates: [Proposal.Candidate], confirmedFacts: [String: String]) -> [LineItemRow] {
        let committedRows = extraction.lineItems.enumerated().map { index, item in
            LineItemRow(
                factPath: "lineItems[\(index)]", displayValue: "\(item.description): \(CommitPolicy.formatMoney(item.amount))",
                needsReview: !QuoteNumbers.supported(item.amount, signed: true), quote: item.span?.quote, page: item.span?.page,
            )
        }
        let reviewRows = lineItemCandidates.compactMap { candidate -> LineItemRow? in
            guard let resolved = confirmedFacts[candidate.factPath] else {
                return LineItemRow(factPath: candidate.factPath, displayValue: candidate.displayValue, needsReview: true, quote: candidate.quote, page: candidate.page)
            }
            guard resolved != CommitPolicy.lineItemExcludedValue else { return nil }
            let valid = CommitPolicy.normalizedCorrection(factPath: candidate.factPath, input: resolved)
            return LineItemRow(factPath: candidate.factPath, displayValue: valid ?? "", needsReview: valid == nil, quote: candidate.quote, page: candidate.page)
        }
        return committedRows + reviewRows
    }
}
