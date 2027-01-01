import Testing
@testable import HomerDomain

struct QuoteCostMethodExplanationTests {
    /// An unconfirmed quote type (for example a "binding" claim waiting on the user) must not be
    /// described as nonbinding: the copy says the type isn't confirmed yet.
    @Test(arguments: ["quote_type_unclear_plus_30pct", "quote_type_unclear_volume_ratio_1.2"])
    func anUnclearQuoteTypeIsNotCalledNonbinding(method: String) {
        let copy = QuoteCostEstimator.methodExplanation(for: method)
        #expect(!copy.hasPrefix("This is a nonbinding estimate"))
        #expect(copy.contains("haven't confirmed whether this quote is binding"))
    }

    @Test(arguments: ["nonbinding_plus_30pct", "nonbinding_volume_ratio_1.2"])
    func aNonbindingQuoteIsCalledNonbinding(method: String) {
        #expect(QuoteCostEstimator.methodExplanation(for: method).hasPrefix("This is a nonbinding estimate"))
    }

    @Test func bindingAndNotToExceedKeepTheirOwnCopy() {
        #expect(QuoteCostEstimator.methodExplanation(for: "binding_plus_10pct").hasPrefix("This is a binding estimate"))
        #expect(QuoteCostEstimator.methodExplanation(for: "not_to_exceed_minus_10pct").hasPrefix("This is a not-to-exceed quote"))
    }
}
