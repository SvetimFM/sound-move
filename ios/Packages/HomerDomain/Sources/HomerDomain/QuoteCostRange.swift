import Foundation
import HomerContracts

/// A realistic cost estimate as a range, never a point value (docs/architecture/domain-model.md
/// Estimates, units, time: "Ranges everywhere"; docs/briefs/phase-1d-diff-and-risk.md deliverable
/// 4: "Never show it as a single number"). `method` is shown next to the range so the user always
/// knows how it was produced.
public struct QuoteCostRange: Hashable, Sendable {
    public let low: Money
    public let high: Money
    /// 0-1: how confident this v0, rule-based method is in the range it produced.
    public let confidence: Double
    /// A short label for how the range was produced (for example "binding_plus_10pct" or
    /// "nonbinding_volume_ratio") - "method text always shown" (brief deliverable 4).
    public let method: String

    public init(low: Money, high: Money, confidence: Double, method: String) {
        self.low = low
        self.high = high
        self.confidence = confidence
        self.method = method
    }
}

/// Computes `QuoteCostRange`s (docs/briefs/phase-1d-diff-and-risk.md deliverable 4, "Realistic
/// cost range v0"). Rule-based and deterministic - a v0 the AI layer never touches.
public enum QuoteCostEstimator {
    /// Binding: total to total plus this fraction (brief: "total to total plus 10%").
    public static let bindingCeilingFraction = 0.10
    /// Not-to-exceed: total minus this fraction to total (brief: "total minus 10% to total").
    public static let notToExceedFloorFraction = 0.10
    /// Nonbinding (or unclear) without a volume ratio to work from: total to total plus this
    /// fraction (brief: "else total to total plus 30%").
    public static let volumelessCeilingFraction = 0.30

    /// The volume ratio (our estimate ÷ quoted volume) is clamped to [`volumeRatioFloor`,
    /// `volumeRatioCeiling`] before it scales the total, so one wildly off quoted-volume figure
    /// can't blow the range up or collapse it toward zero (fix round 1, item 1: "the cost range is
    /// never a point and never unbounded"). The method text gets a "_clamped" suffix whenever this
    /// actually changes the ratio, so the clamp is as visible as the method always is.
    public static let volumeRatioFloor = 0.7
    public static let volumeRatioCeiling = 1.5

    /// Every range must have *some* daylight between its ends - never a point value - even when
    /// the (possibly clamped) ratio is exactly 1.0, which would otherwise scale the total by
    /// exactly 1 and leave low == high (fix round 1, item 1).
    public static let minimumSpreadFraction = 0.10

    /// - Parameters:
    ///   - quote: The extracted quote. Returns `nil` when it states no total at all (brief
    ///     deliverable 4 implies a range built *from* the total; `QuoteRiskAssessor`'s
    ///     `noTotalStated` rule is what tells the user there's nothing to range yet).
    ///   - householdVolumeEstimateCuFt: The household's own estimated shipment volume (for
    ///     example summed from `InventoryItemSummary.volumeRange`), when one exists. Used only for
    ///     a nonbinding quote's volume ratio (brief: "our volume estimate ÷ quoted volume when
    ///     both exist").
    public static func realisticCostRange(quote: QuoteExtraction, householdVolumeEstimateCuFt: Double?) -> QuoteCostRange? {
        guard let total = quote.total, QuoteNumbers.supported(total.value), total.value.amountCents > 0 else { return nil }
        let range = illustration(quote: quote, total: total, householdVolumeEstimateCuFt: householdVolumeEstimateCuFt)
        guard range.low.amountCents < range.high.amountCents else { return nil }
        return range
    }

    private static func illustration(quote: QuoteExtraction, total: SourcedMoney, householdVolumeEstimateCuFt: Double?) -> QuoteCostRange {
        let totalCents = total.value.amountCents
        let currency = total.value.currency

        switch quote.quoteType.value {
        case .binding:
            return QuoteCostRange(
                low: Money(amountCents: totalCents, currency: currency),
                high: Money(amountCents: percent(totalCents, 110), currency: currency),
                confidence: 0.8, method: "binding_plus_10pct",
            )

        case .bindingNotToExceed:
            return QuoteCostRange(
                low: Money(amountCents: percent(totalCents, 90), currency: currency),
                high: Money(amountCents: totalCents, currency: currency),
                confidence: 0.8, method: "not_to_exceed_minus_10pct",
            )

        case .nonbinding:
            return volumeAwareRange(
                totalCents: totalCents, currency: currency, quote: quote, householdVolumeEstimateCuFt: householdVolumeEstimateCuFt,
                confidenceWithRatio: 0.6, confidenceWithoutRatio: 0.5,
                methodWithRatio: "nonbinding_volume_ratio", methodWithoutRatio: "nonbinding_plus_30pct",
            )

        case .hourly, .unknown, .unrecognized:
            // Not in the brief's table (it covers binding, nonbinding and not-to-exceed only).
            // An hourly or undetermined quote type carries at least as much uncertainty as a
            // nonbinding one, so it gets the same shape of range with lower confidence, rather
            // than silently falling back to the binding formula's narrow +10%.
            return volumeAwareRange(
                totalCents: totalCents, currency: currency, quote: quote, householdVolumeEstimateCuFt: householdVolumeEstimateCuFt,
                confidenceWithRatio: 0.4, confidenceWithoutRatio: 0.3,
                methodWithRatio: "quote_type_unclear_volume_ratio", methodWithoutRatio: "quote_type_unclear_plus_30pct",
            )
        }
    }

    private static func volumeAwareRange(
        totalCents: Int, currency: String, quote: QuoteExtraction, householdVolumeEstimateCuFt: Double?,
        confidenceWithRatio: Double, confidenceWithoutRatio: Double, methodWithRatio: String, methodWithoutRatio: String,
    ) -> QuoteCostRange {
        if let ourVolume = householdVolumeEstimateCuFt, ourVolume.isFinite, ourVolume > 0, ourVolume < 10_000_000,
            let quotedVolume = quote.estimatedVolumeCuFt?.value, QuoteNumbers.validShipment(quotedVolume),
            let ours = Int128(exactly: (ourVolume * 1_000_000).rounded()), ours > 0,
            let written = Int128(exactly: (quotedVolume * 1_000_000).rounded()), written > 0
        {
            // Keep six decimal places in the household estimate. Bound the ratio
            // before multiplying, then round once in cents, including half cents.
            let ratio = ours * 10
            let clamped = min(max(ratio, written * 7), written * 15)
            let divisor = written * 10
            let adjustedCents = Int((Int128(totalCents) * clamped + divisor / 2) / divisor)
            let low = min(totalCents, adjustedCents)
            let high = max(totalCents, adjustedCents)
            let method = clamped == ratio ? methodWithRatio : "\(methodWithRatio)_clamped"
            return QuoteCostRange(
                low: Money(amountCents: low, currency: currency),
                high: Money(amountCents: max(high, percent(low, 110)), currency: currency),
                confidence: confidenceWithRatio, method: method,
            )
        }
        return QuoteCostRange(
            low: Money(amountCents: totalCents, currency: currency),
            high: Money(amountCents: percent(totalCents, 130), currency: currency),
            confidence: confidenceWithoutRatio, method: methodWithoutRatio,
        )
    }

    /// Supported inputs stay below one billion cents. No binary rounding
    /// in the percentages or truncation at the half-cent boundary.
    private static func percent(_ cents: Int, _ points: Int) -> Int {
        (cents * points + 50) / 100
    }

    /// "The method text always shown" (brief deliverable 4) - spells out what a short method
    /// label (this type's own `method` string) means, for whatever UI shows a `QuoteCostRange`/
    /// `QuoteAnalysisCostRange` next to its range. Covers every method string `realisticCostRange`
    /// can produce, including its own "_clamped" variants.
    ///
    /// Moved here (docs/briefs/phase-2a-compare-quotes.md) from `QuoteCardView`'s own private
    /// copy, which the quote card still calls - the comparison screen needed the identical text
    /// for its own "explain a derived value" tap target, and a method label should mean the same
    /// thing wherever it's shown rather than drifting across two independently maintained copies.
    private static let volumeExplanation = "This illustration scales price by the ratio of your inventory volume midpoint to the quoted volume. It limits the scale to 70–150% and uses a minimum 10% spread. Actual charges may use hours, weight or other terms and fall outside this illustration."

    public static func planningExplanation(_ value: QuoteAnalysisCostRange) -> String {
        let confidence = value.confidence >= 0.7 ? "higher" : value.confidence >= 0.5 ? "moderate" : "low"
        return methodExplanation(for: value.method) + " The rule assigns \(confidence) confidence. This is an uncalibrated planning assumption."
    }

    public static func methodExplanation(for method: String) -> String {
        switch method {
        case "binding_plus_10pct":
            "This is a binding estimate according to the recorded terms. We show the quoted price and a planning scenario with 10% added for possible extra services. This assumption sets no legal limit. Check the signed scope and any written changes."
        case "not_to_exceed_minus_10pct":
            "This is a not-to-exceed quote according to the recorded terms. For planning, we show the quoted total and a scenario 10% lower. Check which services and later changes the written cap covers."
        case "nonbinding_plus_30pct":
            "This is a nonbinding estimate according to the recorded terms. Without two comparable volumes, Homer shows the quote and a scenario 30% higher. The actual bill can fall outside this illustration. Ask for the actual rates and scope."
        case "quote_type_unclear_plus_30pct":
            "We haven't confirmed whether this quote is binding. This illustration adds 30% for planning. Actual charges can differ. For hourly work, ask for crew size, hourly rate, minimum hours and travel charges."
        default:
            if method.hasPrefix("nonbinding_volume_ratio") {
                "This is a nonbinding estimate according to the recorded terms. " + volumeExplanation
            } else if method.hasPrefix("quote_type_unclear_volume_ratio") {
                "We haven't confirmed whether this quote is binding. " + volumeExplanation
            } else {
                "The planning method is unavailable. Check the original quote and ask for a current total."
            }
        }
    }
}
