import CryptoKit
import Foundation
import HomerContracts

/// Deterministic rules that decide `auto_commit`, `needs_review` or `reject` for a Proposal
/// (docs/glossary.md: Commit policy; docs/architecture/domain-model.md "Proposals and the commit
/// policy"). This is v1, covering the two tasks this phase has: `classify_document` and
/// `extract_quote`.
///
/// **Starting policy** (docs/architecture/domain-model.md): nothing that changes money, dates,
/// obligations, custody or claims auto-commits without a verified span.
public enum CommitPolicy {
    /// Classification auto-commits at this confidence or above (docs/briefs/
    /// phase-1b-ios-quote-flow.md). Below it, the Proposal stays `pending`.
    public static let classificationAutoCommitThreshold = 0.9

    public struct ClassificationDecision {
        /// Non-nil only when `kind == .quote` *and* `confidence >= classificationAutoCommitThreshold`
        /// (docs/briefs/testflight-review-flows.md deliverable 2, "low-confidence classification":
        /// "it is processed when it is a quote with sufficient confidence - otherwise it needs a
        /// question"). A confident call on a kind this phase doesn't process (a bill of lading,
        /// say) stays unclassified here too, on purpose: committing `document.classified` for it
        /// and *separately* asking "What is this document?" would tell the user two different
        /// things about the same document, and there is nothing this phase can actually do with a
        /// non-quote kind yet besides store it - the user's own answer (`DocumentCommands.
        /// recordUserClassification`) is what actually classifies it, with `user` provenance.
        public let event: DocumentClassified?
        /// `.committed` exactly when `event` is non-nil; `.pending` - "needs a question" - every
        /// other time, whether that's genuinely low confidence or a confident non-quote kind.
        public let proposalStatus: Proposal.Status
    }

    public static func decideClassification(documentId: UUID, kind: DocumentKind, confidence: Double) -> ClassificationDecision {
        guard kind == .quote, confidence >= classificationAutoCommitThreshold else {
            return ClassificationDecision(event: nil, proposalStatus: .pending)
        }
        return ClassificationDecision(
            event: DocumentClassified(type: "document.classified", documentId: documentId, kind: kind, confidence: confidence),
            proposalStatus: .committed,
        )
    }

    public struct QuoteExtractionDecision: Sendable {
        /// Verified facts only (categorical facts downgraded to `.unknown` rather than null,
        /// since they're non-nullable in `QuoteExtraction` - see `QuoteExtracted.schema.json`).
        public let event: QuoteExtracted
        /// Unverified scalar/optional facts, for the "Check this" review UI, plus one candidate
        /// per unverified *line item* (docs/briefs/testflight-review-flows.md deliverable 1) -
        /// tagged with its own stable, content-derived factPath (`lineItemFactPaths`), not the
        /// plain positional one `QuoteSpanVerification.checkSpans` itself uses, so confirming or
        /// correcting it still lands on the right item after a later re-extraction. Unverified
        /// `includedServices`/`excludedServices`/`inventory` entries are still dropped from
        /// `event` with no confirm/correct flow at all - editing those arrays is out of this
        /// brief's scope.
        public let reviewItems: [Proposal.Candidate]
        /// Non-nil when the line items don't add up to the stated total within tolerance.
        public let arithmeticInconsistency: ArithmeticCheck?
        public let verificationReport: VerificationReport
        /// Includes failed rows. A nil value means this run had no rendered-page pass.
        let pageReview: QuotePageReview?
        let inventoryRowsChecked: Int?
        let figures: QuoteFigureAudit.Decisions?

        /// `.committed` when there is at least one verified, non-categorical fact or the
        /// categorical facts all verified; `.pending` when every fact needed review. Either way
        /// `event` is still produced (possibly almost entirely `.unknown`/null) so the document
        /// always has *something* to show while review items are worked through.
        public var proposalStatus: Proposal.Status {
            reviewItems.isEmpty ? .committed : .pending
        }
    }

    /// `ocrPageText` (fix round 1 item A2, default `nil`): see `QuoteSpanVerification.checkSpans`'s
    /// own doc comment - `nil` skips the OCR gate (every call site in this phase except
    /// `AppEnvironment`'s real pipeline, and every existing test, uses the default).
    public static func decideQuoteExtraction(
        documentId: UUID, extraction: QuoteExtraction, sourceText: String, ocrPageText: [Int: String]? = nil,
    ) -> QuoteExtractionDecision {
        let report = ScheduleCitation.forCommit(
            QuoteVerification.buildReport(extraction, sourceText: sourceText, ocrPageText: ocrPageText),
            imagesAvailable: ocrPageText != nil)
        let checksByPath = Dictionary(uniqueKeysWithValues: report.spans.map { ($0.factPath, $0) })

        let committed = downgradeUnverifiedFacts(extraction, checksByPath: checksByPath)

        let reviewItems = report.spans
            .filter { check in
                !isArrayFactPath(check.factPath) && hasAssertedValue(forFactPath: check.factPath, in: extraction)
                    && (!check.verified || requiresConfirmation(factPath: check.factPath, in: extraction))
            }
            .map { check in
                let forcedReview = requiresConfirmation(factPath: check.factPath, in: extraction)
                return Proposal.Candidate(
                    factPath: check.factPath,
                    displayValue: displayValue(forFactPath: check.factPath, in: extraction),
                    verified: check.verified && !forcedReview,
                    reason: forcedReview && check.verified ? "this term always needs your confirmation before it's final" : check.reason,
                    quote: check.quote, page: check.page,
                )
            }

        let review = QuotePageReview(pages: SpanNormalization.splitPages(sourceText, preservingEdges:true),ocr:ocrPageText)
        return QuoteExtractionDecision(
            event: QuoteExtracted(type: "quote.extracted", documentId: documentId, extraction: committed),
            reviewItems: reviewItems + lineItemReviewCandidates(extraction: extraction, checksByPath: checksByPath),
            arithmeticInconsistency: report.arithmetic.first { !$0.passed },
            verificationReport: report,
            pageReview:review,
            inventoryRowsChecked: review == nil ? nil : extraction.inventory.count,
            figures: review.flatMap { .init(proposal: extraction, checks: checksByPath,review:$0) },
        )
    }

    /// Deliverable 1 ("unverified quote line items"): a review candidate for every line item
    /// whose span didn't verify - `downgradeUnverifiedFacts` drops it from the committed event
    /// entirely, so without this it would be neither trusted nor reviewable. Keyed by plain
    /// `"lineItems[<i>]"` (`QuoteSpanVerification.checkSpans`'s own factPath) to find the right
    /// check, but tagged with its *stable* factPath (`lineItemFactPaths`) so the review item
    /// survives a later re-extraction even if items reorder. Carries the model's own cited
    /// `quote`/`page` regardless of verification - the committed extraction's own span is gone
    /// for a dropped item, so this is the only place that citation can still come from.
    private static func lineItemReviewCandidates(extraction: QuoteExtraction, checksByPath: [String: FactSpanCheck]) -> [Proposal.Candidate] {
        let stablePaths = lineItemFactPaths(for: extraction.lineItems)
        return zip(extraction.lineItems.indices, stablePaths).compactMap { index, stablePath -> Proposal.Candidate? in
            guard let check = checksByPath["lineItems[\(index)]"], !check.verified else { return nil }
            let item = extraction.lineItems[index]
            return Proposal.Candidate(
                factPath: stablePath, displayValue: "\(item.description): \(formatMoney(item.amount))",
                verified: false, reason: check.reason, quote: check.quote, page: check.page,
            )
        }
    }

    // MARK: - Stable line item fact paths (survive re-extraction)

    /// A value a line item's `quote.fact_corrected` carries to mean "this line isn't on the
    /// quote at all" (deliverable 1's "Not on this quote" action) - a correction, reusing the
    /// existing event rather than adding a new one: the user is saying the model's suggested line
    /// item is wrong, same as any other correction, just to "doesn't exist" instead of to a
    /// different value. `EffectiveQuoteExtraction` recognizes this exact text and drops the item
    /// from the effective array instead of adding it.
    public static let lineItemExcludedValue = "Not on this quote"

    /// A stable identifier for one line item that survives a later re-extraction reordering or
    /// inserting items around it (brief: "stable per-item fact paths... so a re-extraction
    /// doesn't move confirmations to the wrong item. You decide the scheme and say why."):
    /// `"lineItems[<n>]#<hash>"`, where `<hash>` is a short digest of the item's own content
    /// (description + amount) and `<n>` is which occurrence of that *exact* content this is
    /// within the array - not the item's absolute array index. Two extractions that put the same
    /// content in a different order, or insert an unrelated item between others, still assign the
    /// same path to each occurrence of the same content, because `<n>` only counts other
    /// equal-content items *before* this one, which is unaffected by what moved around it
    /// elsewhere in the array. Only a real change to an item's own wording or amount changes its
    /// path - correctly: a correction's `previousValue` should then show what the model actually
    /// said about *this* text, not a stale confirmation for wording that's no longer there. Two
    /// extractions that genuinely reorder *duplicate*-content items relative to each other (two
    /// identical "$25 packing supplies" lines swapping places) are the one case this can't tell
    /// apart - accepted as out of scope: there is no reliable way to match genuinely
    /// indistinguishable line items by content alone, and reviewing one duplicate's confirmation
    /// landing on the other identical one has no visible effect anyway.
    public static func lineItemFactPaths(for lineItems: [QuoteLineItem]) -> [String] {
        var occurrencesSeen: [String: Int] = [:]
        return lineItems.map { item in
            let hash = lineItemContentHash(item)
            let occurrence = occurrencesSeen[hash, default: 0]
            occurrencesSeen[hash] = occurrence + 1
            return "lineItems[\(occurrence)]#\(hash)"
        }
    }

    /// Not `private`: `EffectiveQuoteExtraction` (fix round 1 finding 3, testflight-review-
    /// flows.md's PR) also hashes a line item's content with this, to skip an overlay entry
    /// whose content already appears in a freshly re-extracted, committed `lineItems` array -
    /// the same hash this function already uses for the stable fact-path scheme, so "the same
    /// line item" means the same thing in both places.
    static func lineItemContentHash(_ item: QuoteLineItem) -> String {
        let content = "\(item.description)|\(item.amount.amountCents)|\(item.amount.currency)"
        let digest = SHA256.hash(data: Data(content.utf8))
        return digest.prefix(4).map { String(format: "%02x", $0) }.joined()
    }

    private static func isArrayFactPath(_ factPath: String) -> Bool {
        factPath.hasSuffix("]") && factPath.contains("[")
    }

    /// A keyword match can locate a term but cannot establish which valuation
    /// option someone accepted. Always review both kinds, binding prices,
    /// stated carrier status and any free-text cancellation terms.
    private static func requiresConfirmation(factPath: String, in extraction: QuoteExtraction) -> Bool {
        switch factPath {
        case "quoteType":
            return extraction.quoteType.value == .binding || extraction.quoteType.value == .bindingNotToExceed
        case "valuation":
            return extraction.valuation.value != .unknown
        case "vendor.role":
            return extraction.vendor.role.value == .carrier
        case "cancellationTerms":
            return extraction.cancellationTerms != nil
        default:
            return false
        }
    }

    /// Whether the model actually asserted a value for this fact path at all, as opposed to the
    /// document simply not stating it. A null optional fact (no span, because there is no value
    /// to ground) is not an ungrounded claim and must never become a "Check this" review item -
    /// only a value the model *did* assert but couldn't verify belongs there. Non-nullable
    /// categorical facts (vendor.role, quoteType, basis, valuation) always count as asserted.
    private static func hasAssertedValue(forFactPath factPath: String, in extraction: QuoteExtraction) -> Bool {
        switch factPath {
        case "vendor.name": return extraction.vendor.name != nil
        case "vendor.usdot": return extraction.vendor.usdot != nil
        case "vendor.mcNumber": return extraction.vendor.mcNumber != nil
        case "vendor.role", "quoteType", "basis", "valuation": return true
        case "total": return extraction.total != nil
        case "estimatedWeightLb": return extraction.estimatedWeightLb != nil
        case "estimatedVolumeCuFt": return extraction.estimatedVolumeCuFt != nil
        case "pickupWindow": return extraction.pickupWindow != nil
        case "deliveryWindow": return extraction.deliveryWindow != nil
        case "deposit": return extraction.deposit != nil
        case "cancellationTerms": return extraction.cancellationTerms != nil
        default: return false
        }
    }

    // MARK: - Verified fact paths (for QuoteRiskAssessor / QuoteInventoryMatcher)

    /// Fix round 1 (structural lead decision, supporting item 1): which fact paths in an already-
    /// *committed* `QuoteExtraction` are genuinely verified - everywhere `QuoteAnalysisWiring.
    /// computeAnalysis` needs a `verifiedFactPaths` set to gate its risk rules, but only has the
    /// committed extraction (and, once `EffectiveQuoteExtraction` overlays it, the user's own
    /// confirmations) to work from, not a live `VerificationReport`.
    ///
    /// `downgradeUnverifiedFacts` already nulls (or, for the four non-nullable categorical
    /// fields, sets to `.unknown`) anything that didn't verify when a `QuoteExtraction` commits -
    /// so "this field has a real committed value" and "this field verified" are the same
    /// question for every field except the ones that always require human review.
    /// New valuation proposals are never automatically committed. Treat older
    /// extracted choices separately at display time. Array entries
    /// (`lineItems[i]`/`inventory[i]`/the service arrays) are filtered to verified-only when they
    /// commit, so every index actually present in the committed array is, by construction,
    /// verified.
    public static func verifiedFactPaths(in extraction: QuoteExtraction) -> Set<String> {
        var paths: Set<String> = []
        if extraction.vendor.name != nil { paths.insert("vendor.name") }
        if extraction.vendor.usdot != nil { paths.insert("vendor.usdot") }
        if extraction.vendor.mcNumber != nil { paths.insert("vendor.mcNumber") }
        if extraction.vendor.role.value != .unknown { paths.insert("vendor.role") }
        if extraction.quoteType.value != .unknown { paths.insert("quoteType") }
        if let price = extraction.total, QuoteNumbers.supported(price.value) { paths.insert("total") }
        if extraction.basis.value != .unknown { paths.insert("basis") }
        if let weight = extraction.estimatedWeightLb, QuoteNumbers.validShipment(weight.value) { paths.insert("estimatedWeightLb") }
        if let volume = extraction.estimatedVolumeCuFt, QuoteNumbers.validShipment(volume.value) { paths.insert("estimatedVolumeCuFt") }
        if extraction.valuation.value != .unknown { paths.insert("valuation") }
        if extraction.pickupWindow != nil { paths.insert("pickupWindow") }
        if extraction.deliveryWindow != nil { paths.insert("deliveryWindow") }
        if let due = extraction.deposit, QuoteNumbers.supported(due.value) { paths.insert("deposit") }
        if extraction.cancellationTerms != nil { paths.insert("cancellationTerms") }
        for (index, line) in extraction.lineItems.enumerated() where QuoteNumbers.supported(line.amount, signed: true) { paths.insert("lineItems[\(index)]") }
        for index in extraction.includedServices.indices { paths.insert("includedServices[\(index)]") }
        for index in extraction.excludedServices.indices { paths.insert("excludedServices[\(index)]") }
        for index in extraction.inventory.indices { paths.insert("inventory[\(index)]") }
        return paths
    }

    // MARK: - Downgrading unverified facts

    private static func downgradeUnverifiedFacts(_ extraction: QuoteExtraction, checksByPath: [String: FactSpanCheck]) -> QuoteExtraction {
        // Citation support does not replace a required review.
        func verified(_ factPath: String) -> Bool {
            guard checksByPath[factPath]?.verified ?? false else { return false }
            return !requiresConfirmation(factPath: factPath, in: extraction)
        }

        let vendor = QuoteVendor(
            name: verified("vendor.name") ? extraction.vendor.name : nil,
            usdot: verified("vendor.usdot") ? extraction.vendor.usdot : nil,
            mcNumber: verified("vendor.mcNumber") ? extraction.vendor.mcNumber : nil,
            role: verified("vendor.role") ? extraction.vendor.role : SourcedVendorRole(value: .unknown, span: nil),
        )
        let quoteType = verified("quoteType") ? extraction.quoteType : SourcedQuoteType(value: .unknown, span: nil)
        let basis = verified("basis") ? extraction.basis : SourcedQuoteBasis(value: .unknown, span: nil)
        let valuation = verified("valuation") ? extraction.valuation : SourcedValuationType(value: .unknown, span: nil)

        let lineItems = extraction.lineItems.enumerated()
            .filter { index, _ in verified("lineItems[\(index)]") }
            .map(\.element)
        let includedServices = extraction.includedServices.enumerated()
            .filter { index, _ in verified("includedServices[\(index)]") }
            .map(\.element)
        let excludedServices = extraction.excludedServices.enumerated()
            .filter { index, _ in verified("excludedServices[\(index)]") }
            .map(\.element)
        let inventory = extraction.inventory.enumerated()
            .filter { index, _ in verified("inventory[\(index)]") }
            .map(\.element)

        return QuoteExtraction(
            vendor: vendor,
            quoteType: quoteType,
            total: verified("total") ? extraction.total : nil,
            lineItems: lineItems,
            includedServices: includedServices,
            excludedServices: excludedServices,
            inventory: inventory,
            basis: basis,
            estimatedWeightLb: verified("estimatedWeightLb") ? extraction.estimatedWeightLb : nil,
            estimatedVolumeCuFt: verified("estimatedVolumeCuFt") ? extraction.estimatedVolumeCuFt : nil,
            valuation: valuation,
            pickupWindow: verified("pickupWindow") ? extraction.pickupWindow : nil,
            deliveryWindow: verified("deliveryWindow") ? extraction.deliveryWindow : nil,
            deposit: verified("deposit") ? extraction.deposit : nil,
            cancellationTerms: verified("cancellationTerms") ? extraction.cancellationTerms : nil,
        )
    }

    // MARK: - Display values (review UI, quote.fact_confirmed/corrected's `value`)

    public static func formatMoney(_ money: Money) -> String {
        // A locale's default currency symbol can hide that a source used a
        // different currency. Preserve its code even in unverified suggestions.
        guard money.currency == "USD" else {
            return "\(money.currency) \(Decimal(money.amountCents) / 100)"
        }
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = money.currency
        // Fixed, not the device/test-runner's current locale: the grouping separator, decimal
        // point and symbol placement must be deterministic regardless of where this runs.
        formatter.locale = Locale(identifier: "en_US")
        let decimal = Decimal(money.amountCents) / 100
        return formatter.string(from: decimal as NSDecimalNumber) ?? "\(money.currency) \(decimal)"
    }

    /// A short, human-readable rendering of one fact-bearing field's *current* value in
    /// `extraction` - used both for the review UI's "Check this" rows and as the `value`/
    /// `previousValue` text `quote.fact_confirmed`/`quote.fact_corrected` carry. Array factPaths
    /// (`"lineItems[0]"`) are handled since the review UI may still want to display what the
    /// model saw even though they have no confirm/correct flow (see `decideQuoteExtraction`).
    public static func displayValue(forFactPath factPath: String, in extraction: QuoteExtraction) -> String {
        if let (base, index) = arrayFactPathComponents(factPath) {
            switch base {
            case "lineItems":
                guard extraction.lineItems.indices.contains(index) else { return "" }
                let item = extraction.lineItems[index]
                return "\(item.description): \(formatMoney(item.amount))"
            case "includedServices":
                return extraction.includedServices.indices.contains(index) ? extraction.includedServices[index].description : ""
            case "excludedServices":
                return extraction.excludedServices.indices.contains(index) ? extraction.excludedServices[index].description : ""
            case "inventory":
                guard extraction.inventory.indices.contains(index) else { return "" }
                let item = extraction.inventory[index]
                if let quantity = item.quantity { return "\(quantity) \(item.description)" }
                return item.description
            default:
                return ""
            }
        }

        switch factPath {
        case "vendor.name": return extraction.vendor.name?.value ?? ""
        case "vendor.usdot": return extraction.vendor.usdot?.value ?? ""
        case "vendor.mcNumber": return extraction.vendor.mcNumber?.value ?? ""
        case "vendor.role": return extraction.vendor.role.value.rawValue
        case "quoteType": return extraction.quoteType.value.rawValue
        case "total": return extraction.total.map { formatMoney($0.value) } ?? ""
        case "basis": return extraction.basis.value.rawValue
        case "estimatedWeightLb": return extraction.estimatedWeightLb.map { "\(formatNumber($0.value)) lb" } ?? ""
        case "estimatedVolumeCuFt": return extraction.estimatedVolumeCuFt.map { "\(formatNumber($0.value)) cu ft" } ?? ""
        case "valuation": return extraction.valuation.value.rawValue
        // Human-formatted ("Nov 3 - Nov 5, 2026"), not the raw CalendarDate description
        // ("2026-11-03") - this is the text the quote card, the source sheet's "Confirm" button,
        // and the review candidate's own displayValue all show for a pickup/delivery window.
        case "pickupWindow": return extraction.pickupWindow.map { HumanDateFormatting.humanDateRange(from: $0.value.earliestOn, to: $0.value.latestOn) } ?? ""
        case "deliveryWindow":
            return extraction.deliveryWindow.map { HumanDateFormatting.humanDateRange(from: $0.value.earliestOn, to: $0.value.latestOn) } ?? ""
        case "deposit": return extraction.deposit.map { formatMoney($0.value) } ?? ""
        case "cancellationTerms": return extraction.cancellationTerms?.value ?? ""
        default: return ""
        }
    }

    private static func formatNumber(_ value: Double) -> String {
        Int(exactly: value).map(String.init) ?? String(value)
    }

    private static func arrayFactPathComponents(_ factPath: String) -> (base: String, index: Int)? {
        guard isArrayFactPath(factPath), let openBracket = factPath.firstIndex(of: "[") else { return nil }
        let base = String(factPath[factPath.startIndex..<openBracket])
        let indexString = factPath[factPath.index(after: openBracket)..<factPath.index(before: factPath.endIndex)]
        guard let index = Int(indexString) else { return nil }
        return (base, index)
    }

    // MARK: - Correction validation

    public static let scalarFigures: Set<String> = ["total", "deposit", "estimatedWeightLb", "estimatedVolumeCuFt"]

    public static func isFigure(_ key: String) -> Bool {
        scalarFigures.contains(key) || key.hasPrefix("lineItems[")
    }

    /// Numeric entries are read exactly, with the same reader used on replay.
    /// The explicit removal action is distinct from an omitted or blank value.
    public static func normalizedCorrection(factPath: String, input: String) -> String? {
        guard QuoteStop(rawValue: factPath) == nil else { return nil }
        if isFigure(factPath) {
            if input == lineItemExcludedValue { return input }
            let text = QuoteNumbers.compact(input)
            if factPath == "total" || factPath == "deposit" {
                return QuoteNumbers.inputMoney(input) == nil ? nil : text
            }
            if factPath.hasPrefix("lineItems[") {
                return EffectiveQuoteExtraction.parseLineItem(input) == nil ? nil : text
            }
            return QuoteNumbers.inputMeasurement(input, pounds: factPath == "estimatedWeightLb") == nil ? nil : text
        }
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        switch factPath {
        case "vendor.role":
            return [VendorRole.carrier, .broker].map(\.rawValue).contains(trimmed) ? trimmed : nil
        case "quoteType":
            return [QuoteType.binding, .nonbinding, .bindingNotToExceed, .hourly].map(\.rawValue).contains(trimmed) ? trimmed : nil
        case "valuation":
            return [ValuationType.releasedValue, .fullValue, .other].map(\.rawValue).contains(trimmed) ? trimmed : nil
        default:
            return trimmed
        }
    }
}
