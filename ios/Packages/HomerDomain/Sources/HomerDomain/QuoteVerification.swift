import Foundation
import HomerContracts

/// The arithmetic and date verifiers, ported from `packages/ai/src/verifiers/arithmetic.ts` and
/// `packages/ai/src/verifiers/dates.ts` so the app's on-device re-verification
/// (`QuoteSpanVerification.checkSpans` covers spans; this covers the other two-thirds of a
/// `VerificationReport`) matches the gateway's own checks exactly.
public enum QuoteVerification {
    /// Flat cents tolerance for line-items-vs-total: absorbs small rounding differences without
    /// masking a wrong total.
    public static let arithmeticToleranceCents = 100

    static let maximumLines = 500

    /// This bound and the per-charge ceiling keep the largest possible signed sum
    /// and difference exact on both supported architectures and in JavaScript.
    static func supportedBreakdown(_ output: QuoteExtraction) -> Bool {
        guard output.lineItems.count <= maximumLines else { return false }
        if let total = output.total, !QuoteNumbers.supported(total.value) { return false }
        var seen: Set<String> = []
        for line in output.lineItems {
            guard QuoteNumbers.supported(line.amount, signed: true) else { return false }
            guard let span = line.span else { continue }
            let identity = QuoteNumbers.compact(span.quote).lowercased()
            if identity.utf8.contains(where: { (48...57).contains($0) }),
                !seen.insert(identity).inserted
            {
                return false
            }
        }
        return true
    }

    /// Checks the line items sum to the stated total, within `arithmeticToleranceCents`. Returns
    /// no checks when there is nothing to compare: no total stated, or no line-item breakdown
    /// given.
    public static func checkArithmetic(_ output: QuoteExtraction) -> [ArithmeticCheck] {
        guard let total = output.total, !output.lineItems.isEmpty, supportedBreakdown(output) else { return [] }

        let expectedCents = output.lineItems.reduce(0) { $0 + $1.amount.amountCents }
        let actualCents = total.value.amountCents
        let passed = abs(expectedCents - actualCents) <= arithmeticToleranceCents

        return [
            ArithmeticCheck(
                description: "line items vs total",
                expectedCents: expectedCents,
                actualCents: actualCents,
                toleranceCents: arithmeticToleranceCents,
                passed: passed,
            )
        ]
    }

    /// `CalendarDate` has no `Comparable` conformance; ordering compares the (year, month, day)
    /// tuple directly, the same way `Commands.validateOrdered` does.
    private static func isOrdered(_ earliest: CalendarDate, onOrBefore latest: CalendarDate) -> Bool {
        (earliest.year, earliest.month, earliest.day) <= (latest.year, latest.month, latest.day)
    }

    private static func windowOrdered(_ label: String, earliestOn: CalendarDate, latestOn: CalendarDate) -> DateCheck {
        let passed = isOrdered(earliestOn, onOrBefore: latestOn)
        return DateCheck(
            description: "\(label) is ordered (earliest <= latest)",
            passed: passed,
            reason: passed ? nil : "\(label) earliest (\(earliestOn)) is after latest (\(latestOn))",
        )
    }

    /// Checks each window present is internally ordered, and that pickup ends no later than
    /// delivery begins when both windows are present. Skips whichever checks a null window makes
    /// inapplicable.
    public static func checkDates(_ output: QuoteExtraction) -> [DateCheck] {
        var checks: [DateCheck] = []

        if let pickupWindow = output.pickupWindow {
            checks.append(windowOrdered("pickup window", earliestOn: pickupWindow.value.earliestOn, latestOn: pickupWindow.value.latestOn))
        }
        if let deliveryWindow = output.deliveryWindow {
            checks.append(windowOrdered("delivery window", earliestOn: deliveryWindow.value.earliestOn, latestOn: deliveryWindow.value.latestOn))
        }
        if let pickupWindow = output.pickupWindow, let deliveryWindow = output.deliveryWindow {
            let pickupLatest = pickupWindow.value.latestOn
            let deliveryEarliest = deliveryWindow.value.earliestOn
            let passed = isOrdered(pickupLatest, onOrBefore: deliveryEarliest)
            checks.append(
                DateCheck(
                    description: "pickup window ends no later than delivery window begins",
                    passed: passed,
                    reason: passed ? nil : "pickup latest (\(pickupLatest)) is after delivery earliest (\(deliveryEarliest))",
                )
            )
        }

        return checks
    }

    /// Every deterministic check `extract_quote`'s output gets, bundled into the same
    /// `VerificationReport` shape the gateway returns - but built from the app's *own* copy of
    /// the source document text, not merely trusting what the gateway already verified
    /// (docs/architecture/domain-model.md, "Proposals and the commit policy").
    public static func buildReport(
        _ output: QuoteExtraction, sourceText: String, ocrPageText: [Int: String]? = nil, vendorRoleConfirmedByRegistry: Bool = false,
    ) -> VerificationReport {
        VerificationReport(
            spans: QuoteSpanVerification.checkSpans(
                output, sourceText: sourceText, ocrPageText: ocrPageText, vendorRoleConfirmedByRegistry: vendorRoleConfirmedByRegistry,
            ),
            arithmetic: checkArithmetic(output),
            dates: checkDates(output),
        )
    }
}
