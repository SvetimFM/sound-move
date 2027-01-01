import Foundation
import HomerContracts

/// How urgently a `QuoteRiskFlag` needs the user's attention. Ordered `critical < high <
/// medium` so `[QuoteRiskFlag].sorted { $0.severity < $1.severity }` ranks the most urgent first
/// (docs/briefs/phase-1d-diff-and-risk.md: "ranked critical > high > medium").
public enum QuoteRiskSeverity: Hashable, Sendable, Comparable {
    case critical
    case high
    case medium

    private var rank: Int {
        switch self {
        case .critical: return 0
        case .high: return 1
        case .medium: return 2
        }
    }

    public static func < (lhs: QuoteRiskSeverity, rhs: QuoteRiskSeverity) -> Bool {
        lhs.rank < rhs.rank
    }
}

/// Every risk rule `QuoteRiskAssessor.assessQuoteRisk` evaluates (docs/briefs/
/// phase-1d-diff-and-risk.md's risk-rule table, in the table's own order).
public enum QuoteRiskRule: Hashable, Sendable, CaseIterable {
    case vendorNotAuthorizedOrOutOfService
    case brokerOnly
    case nonbindingQuote
    case releasedValueProtection
    case inventoryGaps
    case highDeposit
    case lineItemsDontAddUp
    case noTotalStated
    /// Fix round 1 item 7: the quote's stated USDOT and MC number don't agree with the same
    /// FMCSA registration (`QuoteAnalysisWiring.identifiersMismatch`).
    case identifierMismatch
}

/// What a `QuoteRiskFlag` or `QuoteRiskCheckNote` rests on: one fact in the `QuoteExtraction`
/// (addressable by its fact path, the same convention `packages/ai/src/verifiers/spans.ts`'s
/// `checkSpans` uses - a dotted field path with bracketed array indices, e.g. "total",
/// "vendor.role", "lineItems[0]"), a `VendorRegistration` field, or the whole inventory
/// comparison.
public enum QuoteRiskSource: Hashable, Sendable {
    /// A `QuoteExtraction` fact. Gated by the caller's verified-fact-path set: an unverified fact
    /// never produces this source on a flag, only a `QuoteRiskCheckNote`.
    case quoteFact(String)
    /// A `VendorRegistration` field. Never gated by the verified-fact-path set: FMCSA
    /// registration data is a trusted `external_api` source with no span to verify
    /// (docs/architecture/domain-model.md Provenance).
    case vendorRegistration(String)
    /// The household/quote inventory comparison as a whole (`InventoryMatchResult`), not one
    /// scalar fact. Carries which side of the comparison actually fired, so
    /// `AttentionCardBuilder` can show only the matching actions (fix round 1, item 4).
    case inventoryMatch(InventoryGapsTrigger)
}

/// Which part of the inventory comparison fired Rule 5 (`QuoteRiskRule.inventoryGaps`): items the
/// quote doesn't list, a box-count shortfall, or both (fix round 1, item 4: "card actions match
/// the trigger").
public enum InventoryGapsTrigger: Hashable, Sendable {
    case missingItems
    case boxShortfall
    case both
}

/// One risk flag: a severity, a plain-language explanation that assists rather than accuses
/// (docs/briefs/phase-1d-diff-and-risk.md Notes: "Copy is careful... Flags explain and cite their
/// source; they never accuse"), and the fact or vendor field it rests on.
public struct QuoteRiskFlag: Hashable, Sendable {
    public let rule: QuoteRiskRule
    public let severity: QuoteRiskSeverity
    public let explanation: String
    public let source: QuoteRiskSource

    public init(rule: QuoteRiskRule, severity: QuoteRiskSeverity, explanation: String, source: QuoteRiskSource) {
        self.rule = rule
        self.severity = severity
        self.explanation = explanation
        self.source = source
    }
}

/// A rule that would fire or clear if a fact were verified, but can't yet because the fact hasn't
/// been re-checked against its source on device (docs/briefs/phase-1d-diff-and-risk.md: "Use only
/// verified facts... an unverified fact can't trigger or clear a flag. Instead it adds a 'check
/// this' note" - "Check this" is the badge docs/briefs/phase-1b-ios-quote-flow.md's quote card
/// already uses for an unverified fact).
///
/// `factPaths` carries *every* unverified fact path behind the note (fix round 1, item 5), not
/// just one - for example Rule 7 lists every unverified line item plus `total` when that is also
/// unverified, and Rule 6 lists both `deposit` and `total` when both are unverified.
public struct QuoteRiskCheckNote: Hashable, Sendable {
    public let rule: QuoteRiskRule
    public let factPaths: [String]
    public let note: String

    public init(rule: QuoteRiskRule, factPaths: [String], note: String) {
        self.rule = rule
        self.factPaths = factPaths
        self.note = note
    }
}

/// `QuoteRiskAssessor.assessQuoteRisk`'s full result.
public struct QuoteRiskAssessment: Hashable, Sendable {
    public let flags: [QuoteRiskFlag]
    public let checkNotes: [QuoteRiskCheckNote]

    public init(flags: [QuoteRiskFlag], checkNotes: [QuoteRiskCheckNote]) {
        self.flags = flags
        self.checkNotes = checkNotes
    }
}

/// Evaluates every rule in docs/briefs/phase-1d-diff-and-risk.md's risk-rule table against one
/// quote. Pure and deterministic: no model calls, no events - the later wiring phase commits the
/// result as part of `quote.analyzed` (brief deliverable 2) once that event exists.
public enum QuoteRiskAssessor {
    /// Mirrors `packages/ai/src/verifiers/arithmetic.ts`'s `ARITHMETIC_TOLERANCE_CENTS`, so a
    /// per-cubic-foot rate that doesn't divide evenly doesn't false-positive here either.
    public static let arithmeticToleranceCents = QuoteVerification.arithmeticToleranceCents

    /// A deposit above this fraction of the total is flagged (brief: "Deposit over 20% of the
    /// total").
    private static let depositPercent = 20
    public static let highDepositThreshold = Double(depositPercent) / 100

    /// Evaluates every risk rule for one quote.
    ///
    /// - Parameters:
    ///   - quote: The extracted quote.
    ///   - verifiedFactPaths: Which of `quote`'s fact paths have re-verified their span against
    ///     the app's own copy of the source document (docs/architecture/domain-model.md
    ///     Provenance). A rule that rests on a fact not in this set never produces a flag for it -
    ///     only a `QuoteRiskCheckNote`.
    ///   - vendorRegistration: The mover's FMCSA registration, when it has been looked up. `nil`
    ///     when it hasn't (not yet checked, or the lookup came back unavailable) - the
    ///     registration-based rules simply don't fire, rather than treating "unchecked" as "bad"
    ///     (brief deliverable 1: "never 'unverified = bad'").
    ///   - inventoryMatch: The household's own items matched against the quote's listed
    ///     inventory (`QuoteInventoryMatcher.matchInventory`), or `nil` when there is no household
    ///     inventory yet to compare against (brief: "if it's empty, show 'Scan your home to
    ///     compare'" - there is nothing for the inventory-gaps rule to evaluate either).
    public static func assessQuoteRisk(
        quote: QuoteExtraction,
        verifiedFactPaths: Set<String>,
        vendorRegistration: VendorRegistration?,
        inventoryMatch: InventoryMatchResult?, route: MoveRoute = .unknown,
    ) -> QuoteRiskAssessment {
        var flags: [QuoteRiskFlag] = []
        var notes: [QuoteRiskCheckNote] = []

        appendVendorAuthorityFlag(vendorRegistration: vendorRegistration, flags: &flags)
        appendBrokerFlag(quote: quote, verifiedFactPaths: verifiedFactPaths, vendorRegistration: vendorRegistration, flags: &flags, notes: &notes)
        appendNonbindingFlag(quote: quote, verifiedFactPaths: verifiedFactPaths, flags: &flags, notes: &notes)
        appendReleasedValueFlag(quote: quote, verifiedFactPaths: verifiedFactPaths, route: route, flags: &flags, notes: &notes)
        appendInventoryGapsFlag(quote: quote, verifiedFactPaths: verifiedFactPaths, inventoryMatch: inventoryMatch, flags: &flags, notes: &notes)
        appendHighDepositFlag(quote: quote, verifiedFactPaths: verifiedFactPaths, flags: &flags, notes: &notes)
        appendArithmeticFlag(quote: quote, verifiedFactPaths: verifiedFactPaths, flags: &flags, notes: &notes)
        appendNoTotalFlag(quote: quote, flags: &flags)
        appendIdentifierMismatchFlag(quote: quote, verifiedFactPaths: verifiedFactPaths, vendorRegistration: vendorRegistration, flags: &flags, notes: &notes)

        return QuoteRiskAssessment(flags: flags, checkNotes: notes)
    }

    // MARK: - Rule 1: not allowed to operate, or out of service (critical)

    private static func appendVendorAuthorityFlag(vendorRegistration: VendorRegistration?, flags: inout [QuoteRiskFlag]) {
        guard let registration = vendorRegistration,
              registration.operatingStatus != .active || !registration.allowedToOperate || registration.outOfServiceOn != nil
        else { return }
        let explanation: String =
            registration.operatingStatus == .outOfService || registration.outOfServiceOn != nil
            ? "The FMCSA lookup on \(registration.savedDate) shows an out-of-service concern. Check the date, identity and current authority directly before booking."
            : "The FMCSA lookup on \(registration.savedDate) raises an operating status concern. Check the date, identity and current household goods authority directly before booking."
        flags.append(QuoteRiskFlag(
            rule: .vendorNotAuthorizedOrOutOfService, severity: .critical, explanation: explanation,
            source: .vendorRegistration("operatingStatus"),
        ))
    }

    // MARK: - Rule 2: broker authority only, or the quote says broker (high)

    private static func appendBrokerFlag(
        quote: QuoteExtraction, verifiedFactPaths: Set<String>, vendorRegistration: VendorRegistration?,
        flags: inout [QuoteRiskFlag], notes: inout [QuoteRiskCheckNote],
    ) {
        let explanation = "This record indicates a broker. Ask who will carry the shipment, who gets paid and which company is responsible for loss or damage."

        if let registration = vendorRegistration {
            let brokerActive = registration.authorities.contains { $0.kind == .broker && $0.status == .active }
            let carrierActive = registration.authorities.contains {
                ($0.kind == .carrierCommon || $0.kind == .carrierContract) && $0.status == .active
            }
            if brokerActive && !carrierActive && registration.operatingStatus == .active && registration.allowedToOperate && registration.outOfServiceOn == nil {
                let dated = "FMCSA lookup · \(registration.savedDate). " + explanation
                flags.append(QuoteRiskFlag(rule: .brokerOnly, severity: .high, explanation: dated, source: .vendorRegistration("authorities")))
                return
            }
        }

        guard quote.vendor.role.value == .broker else { return }
        if verifiedFactPaths.contains("vendor.role") {
            flags.append(QuoteRiskFlag(rule: .brokerOnly, severity: .high, explanation: explanation, source: .quoteFact("vendor.role")))
        } else {
            notes.append(QuoteRiskCheckNote(
                rule: .brokerOnly, factPaths: ["vendor.role"],
                note: "We couldn't confirm this vendor's role against the document yet - check whether this company is the carrier or a broker.",
            ))
        }
    }

    // MARK: - Rule 3: nonbinding quote (medium)

    private static func appendNonbindingFlag(
        quote: QuoteExtraction, verifiedFactPaths: Set<String>, flags: inout [QuoteRiskFlag], notes: inout [QuoteRiskCheckNote],
    ) {
        guard quote.quoteType.value == .nonbinding else { return }
        if verifiedFactPaths.contains("quoteType") {
            flags.append(QuoteRiskFlag(
                rule: .nonbindingQuote, severity: .medium,
                explanation: "A nonbinding estimate can change. Ask for the final written estimate, itemized charges and any added services or tariff exceptions. Check the delivery bill separately from the final balance.",
                source: .quoteFact("quoteType"),
            ))
        } else {
            notes.append(QuoteRiskCheckNote(
                rule: .nonbindingQuote, factPaths: ["quoteType"],
                note: "We couldn't confirm the quote type against the document yet - check whether this is a binding or nonbinding estimate.",
            ))
        }
    }

    // MARK: - Rule 4: Released Value Protection (medium)

    private static func appendReleasedValueFlag(
        quote: QuoteExtraction, verifiedFactPaths: Set<String>, route: MoveRoute,
        flags: inout [QuoteRiskFlag], notes: inout [QuoteRiskCheckNote],
    ) {
        guard quote.valuation.value == .releasedValue else { return }
        if verifiedFactPaths.contains("valuation") {
            flags.append(QuoteRiskFlag(
                rule: .releasedValueProtection, severity: .medium,
                explanation: releasedValueExplanation(route: route), source: .quoteFact("valuation"),
            ))
        } else {
            notes.append(QuoteRiskCheckNote(
                rule: .releasedValueProtection, factPaths: ["valuation"],
                note: "We couldn't confirm the valuation terms against the document yet - check what liability protection this quote actually offers.",
            ))
        }
    }

    /// Endpoints are a routing hint. A cited term never establishes a waiver,
    /// article weight, loss amount or entitlement to payment.
    private static func releasedValueExplanation(route: MoveRoute) -> String {
        switch route {
        case .interstate:
            "Check the whole shipment. If interstate rules apply and you sign for Released Value, the limit is $0.60 per pound per article. Find the signed choice and ask about Full Value Protection before deciding."
        case .washington:
            "Check the whole shipment. For a move entirely within Washington, compare the Basic Value Protection terms with the current UTC tariff. Ask for the signed choice and replacement cost options."
        case .otherState:
            "Check the rules for this shipment with the state regulator. Ask for the signed valuation choice, the limit for one article and the cost of replacement protection."
        case .unknown:
            "Confirm which rules cover the whole shipment. Ask for the signed valuation choice and any limit on a single article. A quote alone cannot establish what you selected."
        }
    }

    // MARK: - Rule 5: inventory gaps (high)

    /// `inventoryMatch` is assumed already computed from only-verified quote entries (fix round
    /// 1, item 3: `QuoteInventoryMatcher.matchInventory`'s own `verifiedFactPaths` gate) - this
    /// rule doesn't re-filter it. It separately checks `quote.inventory` against the same
    /// `verifiedFactPaths` to note any entry that gate excluded, independent of whether the
    /// verified subset itself produces a flag (fix round 1, item 5: "check notes carry every
    /// unverified fact path").
    private static func appendInventoryGapsFlag(
        quote: QuoteExtraction, verifiedFactPaths: Set<String>, inventoryMatch: InventoryMatchResult?,
        flags: inout [QuoteRiskFlag], notes: inout [QuoteRiskCheckNote],
    ) {
        guard let match = inventoryMatch else { return }

        let unverifiedInventoryPaths = quote.inventory.indices.filter { !verifiedFactPaths.contains("inventory[\($0)]") }.map { "inventory[\($0)]" }
        if !unverifiedInventoryPaths.isEmpty {
            let plural = unverifiedInventoryPaths.count == 1 ? "one inventory line" : "\(unverifiedInventoryPaths.count) inventory lines"
            notes.append(QuoteRiskCheckNote(
                rule: .inventoryGaps, factPaths: unverifiedInventoryPaths,
                note: "We couldn't confirm \(plural) on the quote against the document yet - check whether the quote's listed inventory is complete.",
            ))
        }

        let hasMissing = !match.missing.isEmpty
        let hasBoxShortfall = match.boxes.isShortfallOverThreshold
        guard hasMissing || hasBoxShortfall else { return }

        var parts: [String] = []
        if hasMissing {
            let names = match.missing.prefix(3).map {
                $0.quotedQuantity > 0
                    ? "\($0.label) (\($0.quotedQuantity) of \($0.householdQuantity))"
                    : "\($0.label) (\($0.householdQuantity) on your list)"
            }
            let more = match.missing.count > 3 ? ", and \(match.missing.count - 3) more" : ""
            parts.append("Check how many the estimate includes for \(names.joined(separator: ", "))\(more).")
        }
        if hasBoxShortfall {
            parts.append(match.boxes.quotedCount == 0
                ? "Check whether the \(match.boxes.estimatedCount) boxes on your moving list are covered."
                : "The quote lists \(match.boxes.quotedCount) boxes. Your moving list shows \(match.boxes.estimatedCount).")
        }
        let trigger: InventoryGapsTrigger = hasMissing && hasBoxShortfall ? .both : hasMissing ? .missingItems : .boxShortfall
        flags.append(QuoteRiskFlag(rule: .inventoryGaps, severity: .high, explanation: parts.joined(separator: " "), source: .inventoryMatch(trigger)))
    }

    // MARK: - Rule 6: deposit over 20% of the total (medium)

    private static func appendHighDepositFlag(
        quote: QuoteExtraction, verifiedFactPaths: Set<String>, flags: inout [QuoteRiskFlag], notes: inout [QuoteRiskCheckNote],
    ) {
        guard let deposit = quote.deposit, let total = quote.total else { return }
        guard QuoteNumbers.supported(deposit.value), QuoteNumbers.supported(total.value), total.value.amountCents > 0 else {
            notes.append(.init(rule: .highDeposit, factPaths: ["deposit", "total"],
                note: "Check both USD amounts and a positive total before comparing the deposit."))
            return
        }

        let depositVerified = verifiedFactPaths.contains("deposit")
        let totalVerified = verifiedFactPaths.contains("total")
        guard depositVerified, totalVerified else {
            var unverified: [String] = []
            if !depositVerified { unverified.append("deposit") }
            if !totalVerified { unverified.append("total") }
            notes.append(QuoteRiskCheckNote(
                rule: .highDeposit, factPaths: unverified,
                note: "We couldn't confirm the deposit and total against the document yet - check how much of the total the deposit represents.",
            ))
            return
        }

        let paid = deposit.value.amountCents, price = total.value.amountCents
        guard paid * 100 > price * depositPercent else { return }
        let percent = (paid * 100 + price / 2) / price
        let share: String
        if paid > price { share = "The requested deposit exceeds the quoted total." }
        else if percent == depositPercent { share = "The deposit is just over \(depositPercent)% of the quoted total." }
        else if percent == 100 && paid < price { share = "The deposit is nearly the entire quoted total." }
        else { share = "The deposit is \(percent)% of the quoted total." }
        flags.append(QuoteRiskFlag(
            rule: .highDeposit, severity: .medium,
            explanation: share + " Ask what the deposit covers and when you can get it back.",
            source: .quoteFact("deposit"),
        ))
    }

    // MARK: - Rule 7: line items don't add up (high)

    private static func appendArithmeticFlag(
        quote: QuoteExtraction, verifiedFactPaths: Set<String>, flags: inout [QuoteRiskFlag], notes: inout [QuoteRiskCheckNote],
    ) {
        guard quote.total != nil, !quote.lineItems.isEmpty else { return }
        guard let result = QuoteVerification.checkArithmetic(quote).first else {
            notes.append(.init(rule: .lineItemsDontAddUp, factPaths: ["lineItems", "total"],
                note: "Check each distinct charge and credit, the currency and the total before adding these lines."))
            return
        }
        guard !result.passed else { return }
        let expectedCents = result.expectedCents, actualCents = result.actualCents
        let totalVerified = verifiedFactPaths.contains("total")
        let allLineItemsVerified = quote.lineItems.indices.allSatisfy { verifiedFactPaths.contains("lineItems[\($0)]") }
        guard totalVerified, allLineItemsVerified else {
            var unverified = quote.lineItems.indices.filter { !verifiedFactPaths.contains("lineItems[\($0)]") }.map { "lineItems[\($0)]" }
            if !totalVerified { unverified.append("total") }
            notes.append(QuoteRiskCheckNote(
                rule: .lineItemsDontAddUp, factPaths: unverified,
                note: "The line items and the stated total don't match, but we haven't confirmed all of them against the document yet - check the math before relying on it.",
            ))
            return
        }

        flags.append(QuoteRiskFlag(
            rule: .lineItemsDontAddUp, severity: .high,
            explanation: "The line items add up to \(formatDollars(expectedCents)), but the quote states a total of \(formatDollars(actualCents)). Worth asking the mover to reconcile this before you book.",
            source: .quoteFact("total"),
        ))
    }

    // MARK: - Rule 9: USDOT/MC cross-check mismatch (high)

    /// Fix round 1 item 7: only considers a mismatch once both identifiers have verified (span or
    /// user confirmation/correction - `verifiedFactPaths`), the same gate every other rule uses,
    /// and only when there is a registration to cross-check against at all.
    private static func appendIdentifierMismatchFlag(
        quote: QuoteExtraction, verifiedFactPaths: Set<String>, vendorRegistration: VendorRegistration?,
        flags: inout [QuoteRiskFlag], notes: inout [QuoteRiskCheckNote],
    ) {
        guard let registration = vendorRegistration else { return }
        guard quote.vendor.usdot != nil, quote.vendor.mcNumber != nil else { return }
        guard verifiedFactPaths.contains("vendor.usdot"), verifiedFactPaths.contains("vendor.mcNumber") else {
            notes.append(QuoteRiskCheckNote(
                rule: .identifierMismatch, factPaths: ["vendor.usdot", "vendor.mcNumber"],
                note: "We couldn't confirm the USDOT and MC numbers against the document yet - check that they agree with the same FMCSA registration.",
            ))
            return
        }
        guard QuoteAnalysisWiring.identifiersMismatch(quote: quote, registration: registration) else { return }
        flags.append(QuoteRiskFlag(
            rule: .identifierMismatch, severity: .high,
            explanation: "This quote's USDOT and MC numbers don't both match the same FMCSA registration - worth confirming which company is actually booked before you pay a deposit.",
            source: .vendorRegistration("mcNumbers"),
        ))
    }

    // MARK: - Rule 8: no total stated (medium)

    private static func appendNoTotalFlag(quote: QuoteExtraction, flags: inout [QuoteRiskFlag]) {
        // Absence, not a claimed value - there is no span to verify, so this is never gated by
        // verifiedFactPaths.
        guard quote.total == nil else { return }
        flags.append(QuoteRiskFlag(
            rule: .noTotalStated, severity: .medium,
            explanation: "This quote doesn't state a single total price, so there's nothing yet to compare against the final bill.",
            source: .quoteFact("total"),
        ))
    }

    /// Formats integer cents as dollars without going through a locale-sensitive formatter -
    /// Money is always integer cents (docs/architecture/domain-model.md Estimates, units, time),
    /// and this text is US-English copy either way.
    private static func formatDollars(_ cents: Int) -> String {
        let sign = cents < 0 ? "-" : ""
        let magnitude = abs(cents)
        let dollars = magnitude / 100
        let remainder = magnitude % 100
        return "\(sign)$\(dollars).\(remainder < 10 ? "0" : "")\(remainder)"
    }
}
