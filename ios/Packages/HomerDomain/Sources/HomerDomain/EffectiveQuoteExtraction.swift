import Foundation
import HomerContracts

/// `quote.fact_confirmed`/`quote.fact_corrected` never change `QuoteExtraction` itself (the
/// household record is append-only - docs/architecture/domain-model.md); `DocumentProjection.
/// confirmedFacts` instead accumulates them as plain display text, keyed by factPath
/// (`Projectors.swift`), and the quote card overlays that text on top of the committed
/// extraction's own value (`QuoteFactRowState`). `QuoteAnalysisWiring.computeAnalysis` needs the
/// *typed* overlay, not just display text, so the risk rules and cost estimator see what the user
/// actually confirmed or corrected - not the possibly-downgraded-to-`.unknown`/`nil` committed
/// value underneath it (`CommitPolicy`'s asymmetric commit policy forces exactly the fields a
/// confirmation most needs to affect - `quoteType`, `valuation`, `vendor.role` - to `.unknown`).
///
/// Fix round 1 (this phase's structural lead decision): previously `AppEnvironment.
/// recomputeQuoteAnalysis` passed the committed `QuoteExtraction` straight to `computeAnalysis`,
/// so a confirmation or correction never changed the analysis at all - confirming a forced-review
/// total never updated the cost range, and correcting `quoteType` to `nonbinding` never added the
/// nonbinding-quote flag, because the risk rules and cost estimator only ever saw the
/// pre-confirmation value.
///
/// This is the inverse of `CommitPolicy.displayValue`: parse each confirmed/corrected fact's
/// display text back into the typed field it overlays. `pickupWindow`/`deliveryWindow` are
/// deliberately not overlaid: neither `QuoteRiskAssessor` nor `QuoteCostEstimator` reads them, so
/// there is nothing for an overlay to change, and parsing a human date range back into two
/// `CalendarDate`s has no reliable inverse worth the risk of silently getting it wrong.
/// `includedServices`/`excludedServices`/`inventory` still have no confirm/correct flow at all and
/// so are never overlaid (editing those arrays is out of scope - docs/briefs/
/// testflight-review-flows.md "Not in scope").
///
/// `lineItems` IS overlaid (testflight-review-flows.md deliverable 1): a confirmed or corrected
/// line item's factPath (`CommitPolicy.lineItemFactPaths`) never matches an index in the
/// *committed* `extraction.lineItems` - that array already dropped every unverified item, which
/// is exactly the item a confirmation/correction is ever for - so the only way to recover one is
/// to parse it back out of its own confirmed/corrected display text (`CommitPolicy.
/// decideQuoteExtraction`'s own `"<description>: <amount>"` rendering) and append it. An
/// exclusion (`CommitPolicy.lineItemExcludedValue`, "Not on this quote") contributes nothing.
public struct EffectiveQuoteExtraction: Hashable, Sendable {
    public let extraction: QuoteExtraction
    /// Verified and explicitly reviewed facts still present in the effective reading.
    public let verifiedFactPaths: Set<String>

    public init(extraction: QuoteExtraction, verifiedFactPaths: Set<String>) {
        self.extraction = extraction
        self.verifiedFactPaths = verifiedFactPaths
    }

    /// `confirmedFacts`: `DocumentProjection.confirmedFacts` - plain display text keyed by
    /// factPath. `baseVerifiedFactPaths`: the span-verified paths before any confirmation
    /// (`AppEnvironment`'s own `Proposal.candidates.filter(\.verified)`, unaffected by this
    /// overlay).
    public static func compute(extraction: QuoteExtraction, confirmedFacts: [String: String], baseVerifiedFactPaths: Set<String>) -> EffectiveQuoteExtraction {
        let vendor = QuoteVendor(
            name: overlaidText("vendor.name", extraction.vendor.name, confirmedFacts),
            usdot: overlaidText("vendor.usdot", extraction.vendor.usdot, confirmedFacts),
            mcNumber: overlaidText("vendor.mcNumber", extraction.vendor.mcNumber, confirmedFacts),
            role: confirmedFacts["vendor.role"].map { SourcedVendorRole(value: VendorRole(rawValue: $0), span: extraction.vendor.role.span) }
                ?? extraction.vendor.role,
        )
        let quoteType =
            confirmedFacts["quoteType"].map { SourcedQuoteType(value: QuoteType(rawValue: $0), span: extraction.quoteType.span) } ?? extraction.quoteType
        let basis = confirmedFacts["basis"].map { SourcedQuoteBasis(value: QuoteBasis(rawValue: $0), span: extraction.basis.span) } ?? extraction.basis
        let valuation =
            confirmedFacts["valuation"].map { SourcedValuationType(value: ValuationType(rawValue: $0), span: extraction.valuation.span) }
                ?? extraction.valuation

        let addedLineItems = overlaidLineItems(confirmedFacts, excluding: extraction.lineItems)
        // Never total a subset after dropping a malformed charge.
        let combined = extraction.lineItems + addedLineItems
        let complete = combined.count <= QuoteVerification.maximumLines
            && combined.allSatisfy { QuoteNumbers.supported($0.amount, signed: true) }
            && !confirmedFacts.contains { path, value in
                path.hasPrefix("lineItems[") && CommitPolicy.normalizedCorrection(factPath: path, input: value) == nil
            }
        let lineItems = complete ? combined : []

        let overlaid = QuoteExtraction(
            vendor: vendor,
            quoteType: quoteType,
            total: overlaidMoney("total", extraction.total, confirmedFacts),
            lineItems: lineItems,
            includedServices: extraction.includedServices,
            excludedServices: extraction.excludedServices,
            inventory: extraction.inventory,
            basis: basis,
            estimatedWeightLb: overlaidNumber("estimatedWeightLb", extraction.estimatedWeightLb, confirmedFacts),
            estimatedVolumeCuFt: overlaidNumber("estimatedVolumeCuFt", extraction.estimatedVolumeCuFt, confirmedFacts),
            valuation: valuation,
            pickupWindow: extraction.pickupWindow,
            deliveryWindow: extraction.deliveryWindow,
            deposit: overlaidMoney("deposit", extraction.deposit, confirmedFacts),
            cancellationTerms: overlaidText("cancellationTerms", extraction.cancellationTerms, confirmedFacts),
        )

        // User-reviewed values are authoritative only if they can be read unambiguously.
        var verifiedFactPaths = baseVerifiedFactPaths.union(confirmedFacts.keys)
        let present = CommitPolicy.verifiedFactPaths(in: overlaid)
        for key in CommitPolicy.scalarFigures where !present.contains(key) {
            verifiedFactPaths.remove(key)
        }
        if complete {
            for index in extraction.lineItems.count..<lineItems.count {
                verifiedFactPaths.insert("lineItems[\(index)]")
            }
        } else {
            verifiedFactPaths = verifiedFactPaths.filter { !$0.hasPrefix("lineItems[") }
        }
        return EffectiveQuoteExtraction(extraction: overlaid, verifiedFactPaths: verifiedFactPaths)
    }

    private static func overlaidText(_ factPath: String, _ original: SourcedText?, _ confirmedFacts: [String: String]) -> SourcedText? {
        guard let text = confirmedFacts[factPath] else { return original }
        return SourcedText(value: text, span: original?.span)
    }

    /// Every confirmed/corrected line item, parsed back from its own display text
    /// (`CommitPolicy.lineItemFactPaths`' stable "lineItems[<n>]#<hash>" keys) - excluding any the
    /// user marked "Not on this quote" (`CommitPolicy.lineItemExcludedValue`), and any whose text
    /// doesn't parse as "<description>: <amount>" at all. `CommitPolicy.normalizedCorrection` now
    /// rejects an unparseable line-item correction before it ever reaches `confirmedFacts` (fix
    /// round 1 finding 2, testflight-review-flows.md's PR), so `parseLineItem` failing here should
    /// no longer happen in practice - this still leaves it out rather than guessing, the same
    /// "can't parse it, so leave it out" choice `overlaidMoney`/`overlaidNumber` make for a
    /// scalar, as defense in depth for `confirmedFacts` written by an older app version.
    ///
    /// `excluding`: the already-*committed* `extraction.lineItems` (fix round 1 finding 3) - an
    /// overlay entry whose content hash already matches one of these is skipped, never appended a
    /// second time. This is the scenario the stable fact-path scheme exists to survive: the user
    /// confirms/corrects a line item that was a review candidate (unverified) on one extraction,
    /// then a *later* re-extraction's span verifies on its own, landing that exact same content
    /// directly in the freshly committed array. The stable factPath the confirmation is keyed by
    /// (`CommitPolicy.lineItemFactPaths`) no longer matches any index in the new committed array -
    /// that is the whole point of the scheme - so without this check the same line would count
    /// twice: once from `extraction.lineItems` itself, once from this overlay appending it again.
    /// Sorted by factPath - not dictionary order, which varies run to run - so `compute`'s result
    /// (and the `quote.analyzed` it feeds) is reproducible across calls with the exact same
    /// `confirmedFacts`, the "deterministic and idempotent" `DocumentCommands.
    /// commitQuoteAnalysisIfChanged` depends on.
    private static func overlaidLineItems(_ confirmedFacts: [String: String], excluding committedLineItems: [QuoteLineItem]) -> [QuoteLineItem] {
        let committedContentHashes = Set(committedLineItems.map(CommitPolicy.lineItemContentHash))
        return confirmedFacts
            .filter { $0.key.hasPrefix("lineItems[") }
            .sorted { $0.key < $1.key }
            .compactMap { _, value -> QuoteLineItem? in
                guard value != CommitPolicy.lineItemExcludedValue else { return nil }
                guard let (description, amount) = parseLineItem(value) else { return nil }
                let item = QuoteLineItem(description: description, amount: amount, span: nil)
                guard !committedContentHashes.contains(CommitPolicy.lineItemContentHash(item)) else { return nil }
                return item
            }
    }

    /// "Packing: $75.00" (`CommitPolicy.decideQuoteExtraction`'s own rendering for a line item
    /// review candidate) or a looser user-typed correction in the same "<description>: <amount>"
    /// shape - splits on the *last* colon so a description that itself contains one (an item
    /// labeled "Stair carry: 2nd floor", say) still parses correctly. `nil` when there is no
    /// colon, no text before it, or the trailing text isn't money-shaped. Not `private`:
    /// `CommitPolicy.normalizedCorrection` (fix round 1 finding 2) calls this too, to reject a
    /// line-item correction that wouldn't parse here before it ever reaches `confirmedFacts` -
    /// one parser, read from both the validation and the overlay, so they can't disagree about
    /// what counts as a well-formed line item.
    static func parseLineItem(_ text: String) -> (description: String, amount: Money)? {
        guard text.utf16.count <= 300, !QuoteNumberPatterns.unsafe.numericTest(QuoteNumbers.compact(text)),
            let lastColon = text.lastIndex(of: ":") else { return nil }
        let description = text[..<lastColon].trimmingCharacters(in: .whitespaces)
        let amountText = text[text.index(after: lastColon)...]
        guard !description.isEmpty, description.utf16.count <= 200,
            description.contains(where: { $0.isLetter }),
            !description.contains("$"), !QuoteNumberPatterns.foreign.numericTest(description.lowercased()),
            ClassERedaction.redactClassE(text) == text,
            let amount = QuoteNumbers.inputMoney(String(amountText), signed: true),
            amount.amountCents <= 0 || !QuoteNumberPatterns.adjustment.numericTest(description.lowercased())
        else { return nil }
        if let extra = description.lastIndex(of: ":"),
            QuoteNumbers.inputMoney(String(description[description.index(after: extra)...]), signed: true) != nil
        { return nil }
        return (description, amount)
    }

    /// Splits a line item's display text ("Packing: $75.00") into its description and amount
    /// portions, with no validation - the inverse half of `parseLineItem`, for prefilling
    /// `QuoteSourceSheetView`'s separate description/amount fields (deliverable 1's "offer
    /// separate description and amount fields for line items, so the format can't be wrong") from
    /// the model's or an earlier correction's own rendering. Splits on the *last* colon, the exact
    /// same place `parseLineItem` would, so what the user sees prefilled is what a save would
    /// parse. Falls back to putting the whole text in `description` with an empty `amountText`
    /// when there's no colon to split on at all, rather than throwing some of the text away.
    public static func splitLineItemText(_ text: String) -> (description: String, amountText: String) {
        guard let lastColon = text.lastIndex(of: ":") else { return (text, "") }
        let description = text[text.startIndex..<lastColon].trimmingCharacters(in: .whitespaces)
        let amountText = text[text.index(after: lastColon)...].trimmingCharacters(in: .whitespaces)
        return (description, amountText)
    }

    private static func overlaidMoney(_ factPath: String, _ original: SourcedMoney?, _ confirmedFacts: [String: String]) -> SourcedMoney? {
        guard let text = confirmedFacts[factPath] else {
            guard let original, QuoteNumbers.supported(original.value) else { return nil }
            return original
        }
        guard let money = QuoteNumbers.inputMoney(text) else { return nil }
        return SourcedMoney(value: money, span: nil)
    }

    private static func overlaidNumber(_ factPath: String, _ original: SourcedNumber?, _ confirmedFacts: [String: String]) -> SourcedNumber? {
        guard let text = confirmedFacts[factPath] else {
            guard let original, QuoteNumbers.validShipment(original.value) else { return nil }
            return original
        }
        guard let number = QuoteNumbers.inputMeasurement(text, pounds: factPath == "estimatedWeightLb") else { return nil }
        return SourcedNumber(value: number, span: nil)
    }
}
