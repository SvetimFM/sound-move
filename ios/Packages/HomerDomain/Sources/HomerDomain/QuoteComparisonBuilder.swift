import Foundation
import HomerContracts

/// Phase 2a (docs/briefs/phase-2a-compare-quotes.md): "With two or more quotes, the user sees them
/// side by side, evaluated for *this* move." Everything one column needs already exists per quote
/// (`EffectiveQuoteExtraction`/`QuoteFactRowState`'s own fact rows, `quote.analyzed`'s risk flags/
/// cost range/inventory comparison, `vendor.verified`'s FMCSA registration) - this phase aggregates
/// and presents it, deliberately adding no new AI task.

/// Use QuoteShipment.comparisonInput for live documents. It pairs a
/// fresh analysis with exactly the reading and decisions used to build it.
public struct QuoteComparisonInput: Hashable, Sendable {
    public let documentId: UUID
    /// `nil` when `quote.extracted` hasn't committed yet at all - every row reads "Still reading"
    /// (brief: "'Still reading': no analysis yet").
    public let extraction: QuoteExtraction?
    /// `DocumentProjection.confirmedFacts` - the user's own confirm/correct decisions, overlaid the
    /// same way `QuoteFactRowState`/`EffectiveQuoteExtraction` already do.
    public let confirmedFacts: [String: String]
    /// The `extract_quote` proposal's candidates (`Proposal.candidates`), so a forced-review fact
    /// that's genuinely span-verified but not yet confirmed (a binding quote type, full-value
    /// coverage, a carrier role - `CommitPolicy.isFavorableValueRequiringForcedReview`) still shows
    /// its real suggested value with a "Check this" state, instead of reading as "Not stated"
    /// (the same reason `QuoteCardView.reviewCandidate(for:)` exists). Empty when there's no
    /// pending proposal (every fact already committed or confirmed, or none ever existed).
    public let reviewCandidates: [Proposal.Candidate]
    /// Set once `vendor.verified` commits (docs/briefs/phase-1d-wiring.md deliverable 1); `nil`
    /// before the FMCSA lookup has landed. Trusted, ungated by any fact's own verification
    /// (`QuoteRiskSource.vendorRegistration`'s own doc comment).
    public let vendorRegistration: VendorRegistration?
    /// Only a current analysis for this exact set of facts belongs here.
    public let analysis: QuoteAnalysis?

    public init(
        documentId: UUID, extraction: QuoteExtraction?, confirmedFacts: [String: String],
        reviewCandidates: [Proposal.Candidate], vendorRegistration: VendorRegistration?, analysis: QuoteAnalysis?,
    ) {
        self.documentId = documentId
        self.extraction = extraction
        self.confirmedFacts = confirmedFacts
        self.reviewCandidates = reviewCandidates
        self.vendorRegistration = vendorRegistration
        self.analysis = analysis
    }
}

/// The state of one comparison cell's value (brief: "The state of each value... Never a blank
/// cell, never a fabricated value"). `verified`/`checkThis` always carry a real, non-empty
/// `QuoteComparisonCell.value`; `notStated`/`stillReading` always carry an empty one - the view
/// shows that state's own fixed label text instead (plain presentation, not a decision, so it
/// stays out of this enum and out of HomerDomain).
public enum QuoteComparisonCellState: Hashable, Sendable {
    /// Span-verified, or confirmed/corrected by the user - both count the same way here, exactly
    /// as `EffectiveQuoteExtraction.verifiedFactPaths` already treats a confirmation as a form of
    /// verification in its own right.
    case verified
    /// A real value exists (committed or model-suggested) but hasn't verified or been confirmed.
    case checkThis
    /// The quote states nothing here at all - no committed value and no model suggestion either.
    case notStated
    /// The quote (or its analysis) hasn't finished processing yet.
    case stillReading
}

/// What tapping a cell opens (brief: "Tapping a cell opens its source... or explains a derived
/// value"). `factPath` round-trips straight into the existing `QuoteSourceSheetView` the quote
/// card already uses; `derived` is for a value this phase computes itself (a cost range, an
/// inventory-match percentage, a risk level, an FMCSA-resolved role) with no single quote fact to
/// cite - there, the explanation names the method and the inputs instead.
public enum QuoteComparisonCellDetail: Hashable, Sendable {
    case factPath(String)
    case derived(explanation: String)
    case none
}

public struct QuoteComparisonCell: Hashable, Sendable {
    public let value: String
    public let state: QuoteComparisonCellState
    public let detail: QuoteComparisonCellDetail
    /// Brief: "Highlight the riskiest values: broker, nonbinding, an expected final far above the
    /// quote, a low match" - never a "best" badge (invariant 9), and never set on every cell of a
    /// column (there is no overall per-quote verdict here, only these four specific triggers).
    public let isEmphasized: Bool

    public init(value: String, state: QuoteComparisonCellState, detail: QuoteComparisonCellDetail, isEmphasized: Bool = false) {
        self.value = value
        self.state = state
        self.detail = detail
        self.isEmphasized = isEmphasized
    }

    static let stillReading = QuoteComparisonCell(value: "", state: .stillReading, detail: .none)
    static let notStated = QuoteComparisonCell(value: "", state: .notStated, detail: .none)
}

/// One row the comparison screen shows, in the brief's own order (`CaseIterable`'s declaration
/// order). `label` is the row's fixed left-column heading - plain presentation copy, kept here so
/// the table and the stacked-card layout (brief: "a trivial size-class switch") show the exact same
/// wording from one source.
public enum QuoteComparisonRowKind: String, CaseIterable, Hashable, Sendable {
    case mover
    case quotedTotal
    case expectedFinal
    case custody
    case quoteType
    case inventoryMatch
    case valuation
    case risk

    public var label: String {
        switch self {
        case .mover: "Mover"
        case .quotedTotal: "Quote"
        case .expectedFinal: "Planning scenario"
        case .custody: "Company role"
        case .quoteType: "Quote type"
        case .inventoryMatch: "Inventory match"
        case .valuation: "Valuation"
        case .risk: "Risk"
        }
    }
}

/// One quote's column. `cells` always has exactly one entry per `QuoteComparisonRowKind` -
/// `cell(for:)` is the only accessor, so a caller never has to handle a missing row.
public struct QuoteComparisonColumn: Identifiable, Hashable, Sendable {
    public var id: UUID { documentId }
    public let documentId: UUID
    private let cells: [QuoteComparisonRowKind: QuoteComparisonCell]
    /// Rounded half up for display only. Ordering and emphasis preserve
    /// half cents. Quotes lacking a usable range sort last.
    public let expectedFinalMidpointCents: Int?

    public init(documentId: UUID, cells: [QuoteComparisonRowKind: QuoteComparisonCell], expectedFinalMidpointCents: Int?) {
        self.documentId = documentId
        self.cells = cells
        self.expectedFinalMidpointCents = expectedFinalMidpointCents
    }

    public func cell(for row: QuoteComparisonRowKind) -> QuoteComparisonCell {
        cells[row] ?? .notStated
    }
}

public struct QuoteComparison: Hashable, Sendable {
    public let columns: [QuoteComparisonColumn]

    public init(columns: [QuoteComparisonColumn]) {
        self.columns = columns
    }
}

/// Builds the comparison table (docs/briefs/phase-2a-compare-quotes.md deliverable 1): "a pure
/// function from the move's quotes to a comparison model. Each quote gets a column, and each row
/// has a value, a state and a source." No model call, no event, no side effect - every input is
/// already-committed state or an already-pending proposal; this only aggregates and labels it.
public enum QuoteComparisonBuilder {
    /// A cost-range midpoint more than this far above the quote's own stated total counts as "far
    /// above the quote" for emphasis (brief: "an expected final far above the quote"). 15%: enough
    /// that it's not just the ordinary binding/not-to-exceed/volume-ratio slack every range already
    /// carries (`QuoteCostEstimator`'s own fractions top out at 10%), but well short of the
    /// volumeless-nonbinding ceiling (30%) - a quote whose range is *only* wide because there's no
    /// volume estimate to narrow it shouldn't automatically read as alarming.
    private static let emphasisPercent = 115
    public static let expectedFinalFarAboveQuoteThreshold = Double(emphasisPercent) / 100

    /// An inventory match below this ratio counts as "a low match" for emphasis (brief: "a low
    /// match"). Chosen below the box-shortfall threshold `BoxCountComparison.
    /// isShortfallOverThreshold` already uses (25% short, i.e. 75% covered) so the two stay
    /// consistent: a quote that would trip the risk assessor's own box-shortfall rule also reads
    /// as a low match here.
    public static let lowInventoryMatchThreshold = 0.75

    /// - Parameter quotes: One entry per quote on this move, in no particular order - `build`
    ///   orders the result itself.
    public static func build(quotes: [QuoteComparisonInput]) -> QuoteComparison {
        let columns = quotes.map(buildColumn)
        let ordered =
            columns.enumerated()
                .sorted { lhs, rhs in
                    let lhsKey = lhs.element.order
                    let rhsKey = rhs.element.order
                    guard lhsKey == rhsKey else { return lhsKey < rhsKey }
                    // Stable tiebreak: two quotes with the same midpoint (or both still nil) keep
                    // their original relative order rather than depending on sort-algorithm
                    // happenstance.
                    return lhs.offset < rhs.offset
                }
                .map { $0.element.column }
        return QuoteComparison(columns: ordered)
    }

    private static func buildColumn(_ input: QuoteComparisonInput) -> (column: QuoteComparisonColumn, order: Int) {
        guard let extraction = input.extraction else {
            let stillReading = Dictionary(uniqueKeysWithValues: QuoteComparisonRowKind.allCases.map { ($0, QuoteComparisonCell.stillReading) })
            return (QuoteComparisonColumn(documentId: input.documentId, cells: stillReading, expectedFinalMidpointCents: nil), Int.max)
        }

        let price = factRow(factPath: "total", extraction: extraction, input: input)
        let removed = price.displayValue == CommitPolicy.lineItemExcludedValue
        let typed = removed ? nil : QuoteNumbers.inputMoney(price.displayValue)
        let held = price.needsReview || (!removed && !price.displayValue.isEmpty && typed == nil)
        let priceCell: QuoteComparisonCell = if held {
            .init(value: price.displayValue.isEmpty ? "Check total" : price.displayValue,
                state: .checkThis, detail: .factPath("total"))
        } else if removed {
            .notStated
        } else {
            cell(from: price, detail: .factPath("total"))
        }
        // Direct callers can also pass a fresh edit beside an old analysis.
        // Show the correction but never sort on the old amount.
        let quotedTotalCents = !held && typed == extraction.total?.value ? typed?.amountCents : nil
        let (expectedFinal, halfCents) = expectedFinalCell(analysis: input.analysis, quotedTotalCents: quotedTotalCents)

        let cells: [QuoteComparisonRowKind: QuoteComparisonCell] = [
            .mover: factCell(factPath: "vendor.name", extraction: extraction, input: input),
            .quotedTotal: priceCell,
            .expectedFinal: expectedFinal,
            .custody: custodyCell(extraction: extraction, input: input),
            .quoteType: quoteTypeCell(extraction: extraction, input: input),
            .inventoryMatch: inventoryMatchCell(analysis: input.analysis),
            .valuation: valuationCell(extraction: extraction, input: input),
            .risk: riskCell(analysis: input.analysis),
        ]
        let column = QuoteComparisonColumn(documentId: input.documentId, cells: cells,
            expectedFinalMidpointCents: halfCents.map { ($0 + 1) / 2 })
        return (column, halfCents ?? Int.max)
    }

    // MARK: - Plain fact rows (mover, quoted total) - straight off `QuoteFactRowState`

    private static func factCell(factPath: String, extraction: QuoteExtraction, input: QuoteComparisonInput) -> QuoteComparisonCell {
        let row = factRow(factPath: factPath, extraction: extraction, input: input)
        return cell(from: row, detail: .factPath(factPath))
    }

    private static func factRow(factPath: String, extraction: QuoteExtraction, input: QuoteComparisonInput) -> QuoteFactRowState.Row {
        let candidate = input.reviewCandidates.first { $0.factPath == factPath }
        return QuoteFactRowState.compute(factPath: factPath, extraction: extraction, reviewCandidate: candidate, confirmedFacts: input.confirmedFacts)
    }

    private static func cell(from row: QuoteFactRowState.Row, detail: QuoteComparisonCellDetail, isEmphasized: Bool = false) -> QuoteComparisonCell {
        guard !row.displayValue.isEmpty else { return .notStated }
        return QuoteComparisonCell(value: row.displayValue, state: row.needsReview ? .checkThis : .verified, detail: detail, isEmphasized: isEmphasized)
    }

    // MARK: - Quote type (binding / not-to-exceed / nonbinding / unknown)

    private static func quoteTypeCell(extraction: QuoteExtraction, input: QuoteComparisonInput) -> QuoteComparisonCell {
        let row = factRow(factPath: "quoteType", extraction: extraction, input: input)
        guard !row.displayValue.isEmpty else { return .notStated }
        let type = QuoteType(rawValue: row.displayValue)
        return QuoteComparisonCell(
            value: quoteTypeLabel(type), state: row.needsReview ? .checkThis : .verified, detail: .factPath("quoteType"),
            isEmphasized: type == .nonbinding,
        )
    }

    private static func quoteTypeLabel(_ type: QuoteType) -> String {
        switch type {
        case .binding: "Binding"
        case .bindingNotToExceed: "Not-to-exceed"
        case .nonbinding: "Nonbinding"
        case .hourly: "Hourly"
        default: "Unknown"
        }
    }

    // MARK: - Valuation (released value / full value)

    private static func valuationCell(extraction: QuoteExtraction, input: QuoteComparisonInput) -> QuoteComparisonCell {
        let row = factRow(factPath: "valuation", extraction: extraction, input: input)
        guard !row.displayValue.isEmpty else {
            return .init(value: "Check the choice", state: .checkThis, detail: .factPath("valuation"))
        }
        let valuation = ValuationType(rawValue: row.displayValue)
        return QuoteComparisonCell(
            value: valuationLabel(valuation), state: row.needsReview ? .checkThis : .verified, detail: .factPath("valuation"),
        )
    }

    private static func valuationLabel(_ valuation: ValuationType) -> String {
        switch valuation {
        case .releasedValue: "Released Value Protection"
        case .fullValue: "Full Value Protection"
        case .other: "Other valuation"
        default: "Unknown"
        }
    }

    // MARK: - Who has your stuff (carrier / broker / unknown)

    /// Keep the job-specific role and the dated authority record distinct.
    /// The caller supplies only registrations matched to this quote and route.
    private static func custodyCell(extraction: QuoteExtraction, input: QuoteComparisonInput) -> QuoteComparisonCell {
        let row = factRow(factPath: "vendor.role", extraction: extraction, input: input)
        let stated = row.needsReview ? nil : recognizedVendorRole(row.displayValue)
        if let registration = input.vendorRegistration {
            let actual = EffectiveQuoteExtraction.compute(
                extraction: extraction, confirmedFacts: input.confirmedFacts, baseVerifiedFactPaths: [])
            let role = QuoteAnalysisWiring.resolveVendorRole(quote: actual.extraction, registration: registration)
            let listed: VendorRole? = switch role {
            case .carrier: .carrier
            case .broker: .broker
            case .staysReviewItem: nil
            }
            if let listed {
                let label = listed == .broker ? "Broker" : "Carrier"
                let conflict = stated != nil && stated != listed
                let actual = conflict ? "The role on the quote differs from this listing. " : ""
                return .init(
                    value: conflict ? "Roles differ" : label,
                    state: conflict ? .checkThis : .verified,
                    detail: .derived(explanation:
                        "FMCSA lookup · \(registration.savedDate). USDOT #\(registration.usdot) had a \(label.lowercased()) listing. "
                        + actual + "Check current household goods authorization and confirm who will transport this shipment."),
                    isEmphasized: conflict || listed == .broker)
            }
        }
        guard let stated else {
            return QuoteComparisonCell(value: "Unknown", state: .checkThis, detail: .factPath("vendor.role"))
        }
        return QuoteComparisonCell(
            value: stated == .carrier ? "Carrier" : "Broker", state: .verified, detail: .factPath("vendor.role"), isEmphasized: stated == .broker,
        )
    }

    private static func recognizedVendorRole(_ raw: String) -> VendorRole? {
        switch VendorRole(rawValue: raw) {
        case .carrier: .carrier
        case .broker: .broker
        default: nil
        }
    }

    // MARK: - Our expected final (QuoteCostRange)

    private static func expectedFinalCell(analysis: QuoteAnalysis?, quotedTotalCents: Int?) -> (cell: QuoteComparisonCell, halfCents: Int?) {
        guard let analysis else { return (.stillReading, nil) }
        guard let quotedTotalCents, quotedTotalCents > 0, let costRange = analysis.costRange,
            costRange.low.currency == "USD", costRange.high.currency == "USD",
            (0...1).contains(costRange.confidence),
            costRange.low.amountCents >= 0, costRange.high.amountCents < 1_500_000_000,
            costRange.low.amountCents < costRange.high.amountCents else { return (.notStated, nil) }
        let halfCents = costRange.low.amountCents + costRange.high.amountCents
        let value = "\(CommitPolicy.formatMoney(costRange.low)) \u{2013} \(CommitPolicy.formatMoney(costRange.high))"
        let farAbove = halfCents * 100 > quotedTotalCents * 2 * emphasisPercent
        let cell = QuoteComparisonCell(
            value: value, state: .verified, detail: .derived(explanation: QuoteCostEstimator.planningExplanation(costRange)),
            isEmphasized: farAbove,
        )
        return (cell, halfCents)
    }

    // MARK: - Inventory match

    /// Brief: "define it once and state the method on screen. One option: matched volume over
    /// inventory volume, or matched items over inventory items when volumes are missing." The
    /// committed `QuoteAnalysisInventoryComparison` never carries volumes (`QuoteAnalysisBuilder`'s
    /// own mapping only keeps label/category/quantity) - so this phase always uses the brief's own
    /// fallback: matched quantity (household concepts the quote covers, plus however many of the
    /// household's own estimated boxes the quote's box count actually covers) over every quantity
    /// the household has (matched + missing concepts, plus the household's own estimated box
    /// count). Never a made-up number: "No inventory yet" whenever there's nothing to divide by,
    /// either because the household has no inventory at all (`inventoryComparison == nil`) or -
    /// defensively - because every quantity involved happens to be zero.
    private static func inventoryMatchCell(analysis: QuoteAnalysis?) -> QuoteComparisonCell {
        guard let analysis else { return .stillReading }
        let pending = analysis.checkNotes.filter { note in
            note.rule == .inventoryGaps && (note.factPaths.isEmpty
                || note.factPaths.contains { $0 != "estimatedWeightLb" && $0 != "estimatedVolumeCuFt" })
        }.map(\.note).joined(separator: " ")
        guard let comparison = analysis.inventoryComparison else {
            if !pending.isEmpty { return .init(value: "Check counts", state: .checkThis, detail: .derived(explanation: pending)) }
            return QuoteComparisonCell(value: "No inventory yet", state: .notStated, detail: .none)
        }

        guard comparison.withinComparisonLimits else {
            return .init(value: "Check counts", state: .checkThis,
                detail: .derived(explanation: "Check the itemized inventory. Some counts are outside the comparison limits."))
        }
        let matchedQuantity = comparison.matched.reduce(0) { $0 + $1.householdQuantity }
        let missingQuantity = comparison.missing.reduce(0) { $0 + $1.householdQuantity }
        let matchedBoxes = min(comparison.quotedBoxCount, comparison.estimatedBoxCount)
        let partial = comparison.missing.reduce(0) { $0 + min($1.quotedQuantity, $1.householdQuantity) }
        let numerator = matchedQuantity + partial + matchedBoxes
        let denominator = matchedQuantity + missingQuantity + comparison.estimatedBoxCount
        guard denominator > 0 else {
            return QuoteComparisonCell(value: "No inventory yet", state: .notStated, detail: .none)
        }

        if !pending.isEmpty || (numerator == 0 && !comparison.differences.isEmpty && comparison.quotedBoxCount == 0 && !comparison.extra.isEmpty) {
            let detail = pending.isEmpty ? "No item names with a positive count paired up. Check the written list and totals." : pending
            return .init(value: "Check counts", state: .checkThis, detail: .derived(explanation: detail), isEmphasized: true)
        }
        let ratio = Double(numerator) / Double(denominator)
        let percent = min(numerator < denominator ? 99 : 100, Int((ratio * 100).rounded()))
        let detail = "\(numerator) of \(denominator) units on your list have matching names and quantities in the rows read. Only explicit counts up to the number planned contribute. Boxes count once. Common plurals can match. Confirm inclusions and exclusions with the mover."
        let extra = comparison.differences.isEmpty ? "" : " " + comparison.heading + "."
        return QuoteComparisonCell(
            value: "\(percent)% match", state: comparison.differences.isEmpty ? .verified : .checkThis,
            detail: .derived(explanation: detail + extra),
            isEmphasized: ratio < lowInventoryMatchThreshold || !comparison.differences.isEmpty
        )
    }

    // The cell names the strongest known level. Its detail must retain
    // each separate concern, even when another one sets the level.
    private static func riskCell(analysis: QuoteAnalysis?) -> QuoteComparisonCell {
        guard let analysis else { return .stillReading }
        var high: [String] = []
        var medium: [String] = []
        var unrated: [String] = []
        for flag in analysis.flags {
            switch flag.severity {
            case .critical, .high: high.append(flag.explanation)
            case .medium: medium.append(flag.explanation)
            case .unrecognized: unrated.append(flag.explanation)
            }
        }
        let needsReview = !unrated.isEmpty || !analysis.checkNotes.isEmpty
        let label: String
        var paragraphs: [String] = []
        if !high.isEmpty {
            label = "High"
            paragraphs.append("Why the risk level is High")
            paragraphs += high
            if !medium.isEmpty { paragraphs.append("Other warnings on this quote") }
        } else if !medium.isEmpty {
            label = "Medium"
            paragraphs.append("Why the risk level is Medium")
        } else {
            label = needsReview ? "Review" : "No flags"
            if !needsReview {
                paragraphs.append("No risk flags came up in this quote. Check the company independently and confirm who will carry your things.")
            }
        }
        paragraphs += medium
        if !unrated.isEmpty {
            paragraphs.append(unrated.count == 1
                ? "Check this warning separately. Homer can’t tell how serious it is."
                : "Check these warnings separately. Homer can’t tell how serious they are.")
            paragraphs += unrated
        }
        if !analysis.checkNotes.isEmpty {
            paragraphs.append("Questions to check before deciding")
            paragraphs += analysis.checkNotes.map(\.note)
        }
        return QuoteComparisonCell(
            value: label, state: needsReview ? .checkThis : .verified,
            detail: .derived(explanation: paragraphs.joined(separator: "\n\n")))
    }
}
