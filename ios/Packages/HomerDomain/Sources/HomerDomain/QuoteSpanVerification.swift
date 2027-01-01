import Foundation
import HomerContracts

/// Re-checks a `QuoteExtraction`'s spans against the app's *own* copy of the source document
/// text - ported from `packages/ai/src/verifiers/spans.ts` (`checkSpans`), so this never merely
/// trusts the gateway's own verification report (docs/architecture/domain-model.md, "Proposals
/// and the commit policy": "spans re-checked against the app's own copy of the source").
///
/// A quote that is technically present on the page is not enough to call a fact verified:
///  - the normalized quote must be a real, specific citation - at least 4 characters and
///    containing a letter or digit;
///  - for a value-bearing fact, a normalized quote over 300 characters is unverified outright;
///  - for money, number, date, identifier and vendor-name facts, the fact's own value must also
///    appear inside the quote (`ValueQuoteMatch`).
public enum QuoteSpanVerification {
    private static let minVerifiableQuoteLength = 4
    private static let maxValueQuoteLength = 300
    // `nonisolated(unsafe)`: a fixed, hand-written pattern used only for read-only matching - see
    // the same note in SpanNormalization.swift.
    nonisolated(unsafe) private static let hasLetterOrDigit = try! Regex(#"[a-zA-Z0-9]"#)

    private enum ValueCheck {
        case money(amountCents: Int)
        case number(value: Double)
        case date(supported: Bool)
        case digits(value: String)
        case text(value: String)
        case categorical(value: String, table: CategoricalKeywordTable)
        /// Fix round 1 item A1: vendor.role always needs review in v1 - a span being genuinely
        /// on the page says nothing about whether the vendor is *registered* as a carrier vs. a
        /// broker, which only a registry lookup (phase 1d's FMCSA verification) can confirm.
        case neverVerified
    }

    /// One categorical value's support rule - mirrors `packages/ai/src/verifiers/value-match.ts`'s
    /// `CategoricalKeywordRule` exactly (field names included) so the two stay easy to compare
    /// side by side.
    public struct CategoricalKeywordRule: Sendable {
        public let keywords: [String]
        public let negatedBy: [String]

        public init(keywords: [String], negatedBy: [String] = []) {
            self.keywords = keywords
            self.negatedBy = negatedBy
        }
    }

    public typealias CategoricalKeywordTable = [String: CategoricalKeywordRule]

    /// Fix round 1 item A1: `quoteType`'s keyword table, with negation guards so the substring
    /// "binding" inside "non-binding"/"nonbinding"/"not binding" never supports the `binding`
    /// value itself. Must agree with `packages/ai/src/verifiers/spans.ts`'s
    /// `QUOTE_TYPE_KEYWORD_TABLE` - `schemas/vectors/categorical-quote-match.json` is the shared
    /// contract.
    public static let quoteTypeKeywordTable: CategoricalKeywordTable = [
        "binding": CategoricalKeywordRule(
            keywords: ["binding"],
            // Fix round 2 item 1 adds "isn't binding"/"isnt binding" - a contraction, not
            // textually "not binding", so the original three phrases alone never caught it.
            negatedBy: ["non-binding", "nonbinding", "not binding", "isn't binding", "isnt binding"],
        ),
        "nonbinding": CategoricalKeywordRule(
            keywords: ["non-binding", "nonbinding", "not binding", "isn't binding", "isnt binding"]
        ),
        "binding_not_to_exceed": CategoricalKeywordRule(keywords: ["not to exceed", "not-to-exceed"]),
        "hourly": CategoricalKeywordRule(keywords: ["hourly", "per hour"]),
    ]

    /// Fix round 1 item A1: `basis`'s keyword table - "same pattern" as `quoteType`. Must agree
    /// with `packages/ai/src/verifiers/spans.ts`'s `QUOTE_BASIS_KEYWORD_TABLE`.
    public static let quoteBasisKeywordTable: CategoricalKeywordTable = [
        "weight": CategoricalKeywordRule(keywords: ["per pound", "per lb", "hundredweight", "cwt", "weight"]),
        "volume": CategoricalKeywordRule(keywords: ["cubic foot", "cubic feet", "cu ft", "cuft", "volume"]),
        "flat_rate": CategoricalKeywordRule(keywords: ["flat rate", "flat-rate", "flat fee", "fixed price"]),
        "hourly": CategoricalKeywordRule(keywords: ["hourly", "per hour", "/hr"]),
    ]

    /// Keyword-only checks here. ValuationCitation also considers surrounding context.
    public static let valuationKeywordTable: CategoricalKeywordTable = [
        "released_value": CategoricalKeywordRule(keywords: ["released value", "release value protection"]),
        "full_value": CategoricalKeywordRule(
            keywords: ["full value"],
            // Fix round 2 item 1: "You declined full value protection" literally contains the
            // keyword phrase "full value" - without this, the model's own citation of that
            // sentence would wrongly support full_value instead of rejecting it.
            negatedBy: ["declined", "decline", "waived", "waive", "no full value"],
        ),
    ]

    /// Fix round 2 item 1: `vendor.role`'s keyword table - the same pattern as `quoteType`/
    /// `basis`/`valuation`, replacing the previous unconditional "vendor.role can never be
    /// verified by keyword" rule. `carrier` is still always review-only in practice
    /// (`CommitPolicy`'s asymmetric commit policy forces it there regardless of this table's own
    /// verdict); `broker` may auto-commit once this table and the usual span/OCR checks pass.
    /// Must agree with `packages/ai/src/verifiers/spans.ts`'s `VENDOR_ROLE_KEYWORD_TABLE`.
    public static let vendorRoleKeywordTable: CategoricalKeywordTable = [
        "carrier": CategoricalKeywordRule(keywords: ["carrier"], negatedBy: ["not a carrier", "non-carrier", "not the carrier"]),
        "broker": CategoricalKeywordRule(keywords: ["broker", "brokers"], negatedBy: ["not a broker", "non-broker"]),
    ]

    // Fix round 2 item 1: whole-word/phrase matching, not plain substring - Swift's `Regex` has
    // no lookbehind, so the leading boundary is captured (`(^|[^A-Za-z0-9_])`) rather than
    // inspected after the fact, the same technique `ClassERedaction` uses and for the same
    // reason (checking it post-hoc on an already-found match risks the exact "reject the whole
    // span" bug fix round 2 item 2 fixed there). Nothing is replaced here, though, so there is
    // nothing to "put back" - the capture only exists to make the engine enforce the boundary.
    private static func escapedForRegex(_ text: String) -> String {
        text.reduce(into: "") { partial, character in
            if "\\^$.|?*+()[]{}".contains(character) { partial.append("\\") }
            partial.append(character)
        }
    }

    private static func containsWholePhrase(_ haystack: String, _ phrase: String) -> Bool {
        guard let pattern = try? Regex("(?:^|[^A-Za-z0-9_])\(escapedForRegex(phrase))(?![A-Za-z0-9_])").ignoresCase()
        else { return false }
        return haystack.contains(pattern)
    }

    /// Mirrors `packages/ai/src/verifiers/value-match.ts`'s `quoteSupportsCategoricalValue`
    /// exactly: a negation guard wins even if a keyword also matches, and a value with no table
    /// entry (an enum member the table doesn't cover, e.g. `other`/`unknown`) is never supported.
    ///
    /// Fix round 2 item 1 ("the negation guard" - now a best-effort layer underneath the
    /// asymmetric commit policy, which is the actual safety net for the values that matter; see
    /// `CommitPolicy`): a negation phrase is checked against `precedingContext` (about the 40
    /// characters of page text immediately before the quote's own start, caller-supplied)
    /// concatenated with `quote` - not either one alone - because a model's cited span can start
    /// *partway through the very word* that negates it: "This is a non-binding estimate" cited
    /// as just "binding estimate" leaves "non-" in `precedingContext` and "binding estimate" in
    /// `quote`, so the whole phrase "non-binding" only appears once the two are joined back into
    /// the contiguous text they actually were on the page. Keywords themselves are still checked
    /// in `quote` alone - only a negation is allowed to reach outside the model's own cited span.
    public static func quoteSupportsCategoricalValue(
        _ quote: String, _ value: String, _ table: CategoricalKeywordTable, precedingContext: String = "",
    ) -> Bool {
        guard let rule = table[value] else { return false }
        let haystack = quote.lowercased()
        let negationHaystack = (precedingContext + quote).lowercased()
        if rule.negatedBy.contains(where: { containsWholePhrase(negationHaystack, $0) }) { return false }
        return rule.keywords.contains { containsWholePhrase(haystack, $0) }
    }

    private static func isTrivialQuote(_ normalizedQuote: String) -> Bool {
        normalizedQuote.count < minVerifiableQuoteLength || !normalizedQuote.contains(hasLetterOrDigit)
    }

    private static func valueAppearsInQuote(_ normalizedQuote: String, pageText: String, check: ValueCheck?) -> Bool {
        guard let check else { return true }
        switch check {
        case .money(let amountCents):
            return ValueQuoteMatch.quoteContainsAmountCents(normalizedQuote, amountCents)
        case .number(let value):
            return ValueQuoteMatch.quoteContainsNumber(normalizedQuote, value)
        case .date(let supported):
            return supported
        case .digits(let value):
            return ValueQuoteMatch.quoteContainsExactDigits(normalizedQuote, value)
        case .text(let value):
            return ValueQuoteMatch.quoteContainsText(normalizedQuote, value)
        case .categorical(let value, let table):
            if value == "released_value" || value == "full_value" {
                return ValuationCitation.supports(quote: normalizedQuote, page: pageText, value: value)
            }
            // Fix round 2 item 1: the ~40 characters of `pageText` immediately before
            // `normalizedQuote`'s own first occurrence - see `quoteSupportsCategoricalValue`'s
            // own doc comment for why a negation just outside the cited span still needs to
            // count. Matches `ClassERedaction`'s own `labelToValueGap` precedent for "about 40
            // characters" as this codebase's shared convention for that distance.
            let precedingContext = precedingPageContext(normalizedQuote, pageText: pageText)
            return quoteSupportsCategoricalValue(normalizedQuote, value, table, precedingContext: precedingContext)
        case .neverVerified:
            // Hook for a future caller with independent confirmation that doesn't come from
            // keyword-matching the quote at all (phase 1d's FMCSA registry lookup, for
            // `vendor.role` - see `vendorRoleConfirmedByRegistry` below). No caller in this phase
            // constructs this case directly any more (`vendor.role` moved to a real `.categorical`
            // check against `vendorRoleKeywordTable` - fix round 2 item 1), but it stays available
            // for a future fact that needs the same "never by keyword alone" rule.
            return false
        }
    }

    private static func precedingPageContext(_ normalizedQuote: String, pageText: String) -> String {
        guard let range = pageText.range(of: normalizedQuote), range.lowerBound > pageText.startIndex else { return "" }
        let start = pageText.index(range.lowerBound, offsetBy: -40, limitedBy: pageText.startIndex) ?? pageText.startIndex
        return String(pageText[start..<range.lowerBound])
    }

    private static func checkOneSpan(
        factPath: String,
        span: Span?,
        normalizedPageText: [Int: String],
        valueCheck: ValueCheck?,
        normalizedOCR: [Int: String]?,
    ) -> FactSpanCheck {
        guard let span else {
            return FactSpanCheck(factPath: factPath, page: nil, quote: nil, verified: false, reason: "no span provided")
        }

        let normalizedQuote = SpanNormalization.normalizeSpanText(span.quote)
        if isTrivialQuote(normalizedQuote) {
            return FactSpanCheck(
                factPath: factPath, page: span.page, quote: span.quote, verified: false,
                reason: "quote is too short, or has no letters or digits, to be a verifiable citation",
            )
        }

        guard let pageText = normalizedPageText[span.page] else {
            return FactSpanCheck(
                factPath: factPath, page: span.page, quote: span.quote, verified: false,
                reason: "page \(span.page) not found in the source document",
            )
        }

        guard pageText.contains(normalizedQuote) else {
            return FactSpanCheck(
                factPath: factPath, page: span.page, quote: span.quote, verified: false,
                reason: "quote not found, whitespace-normalized, on the stated page",
            )
        }

        if valueCheck != nil, normalizedQuote.count > maxValueQuoteLength {
            return FactSpanCheck(
                factPath: factPath, page: span.page, quote: span.quote, verified: false,
                reason: "quote exceeds \(maxValueQuoteLength) normalized characters, too long to verify a value-bearing fact",
            )
        }

        guard valueAppearsInQuote(normalizedQuote, pageText: pageText, check: valueCheck) else {
            return FactSpanCheck(
                factPath: factPath, page: span.page, quote: span.quote, verified: false,
                reason: "the quote does not contain the fact's own stated value",
            )
        }

        // A selectable PDF text layer can disagree with the rendered image.
        // Recognition can also fail. In either case leave the fact for review.
        if let normalizedOCR {
            let ocrText = normalizedOCR[span.page]
            guard let ocrText, ocrText.contains(normalizedQuote) else {
                return FactSpanCheck(
                    factPath: factPath, page: span.page, quote: span.quote, verified: false,
                    reason: "span text not confirmed by Vision OCR of the rendered page (possible hidden or invisible text)",
                )
            }
        }

        return FactSpanCheck(factPath: factPath, page: span.page, quote: span.quote, verified: true, reason: nil)
    }

    /// The cited pages only. Device verification uses QuotePageReview.order
    /// so prices and counts also account for pages without a citation.
    public static func pagesNeedingOCR(_ checks: [FactSpanCheck]) -> Set<Int> {
        Set(checks.filter(\.verified).compactMap(\.page))
    }

    /// One `FactSpanCheck` per fact-bearing field in `output`, in the same order and under the
    /// same `factPath` naming `packages/ai/src/verifiers/spans.ts` uses, so a `VerificationReport`
    /// built here is shaped exactly like the gateway's own. `sourceText` is the `DocumentText.text`
    /// the extraction ran against - the app's own on-device extraction, not whatever text the
    /// gateway says it used.
    ///
    /// `vendorRoleConfirmedByRegistry` (fix round 1 item A1's hook, default `false`): once
    /// phase 1d's FMCSA lookup can independently confirm a vendor's carrier/broker role, a caller
    /// that already has that confirmation passes `true` to fall back to the plain span-presence
    /// check instead of the permanent `.neverVerified` one below - no caller in this phase does.
    ///
    /// Nil is the text-only pass. A non-nil dictionary holds recognition
    /// from the PDF's actual images. A missing page never counts as checked.
    public static func checkSpans(
        _ output: QuoteExtraction, sourceText: String, ocrPageText: [Int: String]? = nil, vendorRoleConfirmedByRegistry: Bool = false,
    ) -> [FactSpanCheck] {
        var normalizedPageText: [Int: String] = [:]
        let pages = SpanNormalization.splitPages(sourceText, preservingEdges: true)
        for slice in pages {
            normalizedPageText[slice.page] = SpanNormalization.normalizeSpanText(slice.text)
        }

        let normalizedOCR = ocrPageText?.mapValues(SpanNormalization.normalizeSpanText)
        let incomplete = ocrPageText.map { !QuotePageReview.covers(pages, ocr: $0) } ?? false
        let needPages = "OCR could not check every page. Compare the original pages before using this figure."
        let numbers = NumericCitation.checked(output, pages: pages, ocr: ocrPageText)
        let schedule = ScheduleCitation.checked(
            output, pages: SpanNormalization.startsAtPageOne(sourceText) ? pages : [], ocr: ocrPageText)
        var checks: [FactSpanCheck] = []
        func add(_ factPath: String, _ span: Span?, _ valueCheck: ValueCheck? = nil) {
            let check = checkOneSpan(
                factPath: factPath, span: span, normalizedPageText: normalizedPageText, valueCheck: valueCheck,
                normalizedOCR: normalizedOCR)
            if case .date(false) = valueCheck {
                let explanation = incomplete
                    ? "Homer couldn’t check every page. Check the full original for this date."
                    : "Check the complete line for this stop, both days, the year and any schedule changes."
                checks.append(FactSpanCheck(
                    factPath: factPath, page: check.page, quote: check.quote, verified: false, reason: explanation))
            } else if check.verified && !numbers.contains(factPath) {
                let hint: String
                switch valueCheck {
                case .money:
                    hint = "Check the complete price line, USD amount, sign and any competing or repeated charges."
                case .number:
                    hint = "Check the complete shipment line and whether it states pounds or cubic feet."
                default:
                    checks.append(check)
                    return
                }
                checks.append(FactSpanCheck(
                    factPath: factPath, page: check.page, quote: check.quote, verified: false, reason: incomplete ? needPages : hint))
            } else {
                checks.append(check)
            }
        }

        add("vendor.name", output.vendor.name?.span, output.vendor.name.map { .text(value: $0.value) })
        add("vendor.usdot", output.vendor.usdot?.span, output.vendor.usdot.map { .digits(value: $0.value) })
        add("vendor.mcNumber", output.vendor.mcNumber?.span, output.vendor.mcNumber.map { .digits(value: $0.value) })
        // Fix round 2 item 1: a real categorical check against `vendorRoleKeywordTable`, not the
        // unconditional `.neverVerified` this used to be - `CommitPolicy`'s asymmetric commit
        // policy is what actually keeps `carrier` review-only regardless of this check's own
        // verdict; `broker` may now auto-commit once this (and the usual span/OCR checks) pass.
        add(
            "vendor.role", output.vendor.role.span,
            vendorRoleConfirmedByRegistry ? nil : .categorical(value: output.vendor.role.value.rawValue, table: vendorRoleKeywordTable),
        )
        add("quoteType", output.quoteType.span, .categorical(value: output.quoteType.value.rawValue, table: quoteTypeKeywordTable))
        add("total", output.total?.span, output.total.map { .money(amountCents: $0.value.amountCents) })
        for (index, item) in output.lineItems.enumerated() {
            add("lineItems[\(index)]", item.span, .money(amountCents: item.amount.amountCents))
        }
        for (index, item) in output.includedServices.enumerated() {
            add("includedServices[\(index)]", item.span, .text(value: item.description))
        }
        for (index, item) in output.excludedServices.enumerated() {
            add("excludedServices[\(index)]", item.span, .text(value: item.description))
        }
        let counts = InventoryCitation.checked(output.inventory, pages: pages, ocr: ocrPageText)
        for (index, item) in output.inventory.enumerated() {
            let check = checkOneSpan(
                factPath: "inventory[\(index)]", span: item.span, normalizedPageText: normalizedPageText,
                valueCheck: .text(value: item.description), normalizedOCR: normalizedOCR)
            if check.verified && !counts[index] {
                checks.append(FactSpanCheck(
                    factPath: check.factPath, page: check.page, quote: check.quote, verified: false,
                    reason: incomplete ? needPages : "check the complete inventory row, quantity and any repeated or excluded items"))
            } else {
                checks.append(check)
            }
        }
        add("basis", output.basis.span, .categorical(value: output.basis.value.rawValue, table: quoteBasisKeywordTable))
        add(
            "estimatedWeightLb", output.estimatedWeightLb?.span,
            output.estimatedWeightLb.map { .number(value: $0.value) },
        )
        add(
            "estimatedVolumeCuFt", output.estimatedVolumeCuFt?.span,
            output.estimatedVolumeCuFt.map { .number(value: $0.value) },
        )
        add("valuation", output.valuation.span, .categorical(value: output.valuation.value.rawValue, table: valuationKeywordTable))
        add(
            "pickupWindow", output.pickupWindow?.span,
            output.pickupWindow.map { _ in .date(supported: schedule.contains(ScheduleCitation.pickup)) },
        )
        add(
            "deliveryWindow", output.deliveryWindow?.span,
            output.deliveryWindow.map { _ in .date(supported: schedule.contains(ScheduleCitation.delivery)) },
        )
        add("deposit", output.deposit?.span, output.deposit.map { .money(amountCents: $0.value.amountCents) })
        add("cancellationTerms", output.cancellationTerms?.span, output.cancellationTerms.map { .text(value: $0.value) })

        return checks
    }
}
