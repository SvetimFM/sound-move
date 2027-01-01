import Foundation

/// Shared by the manual agreement reader and the phone's independent
/// check of a proposed quote. A wider vocabulary may *withdraw* a
/// proposed price without being suitable for producing one.
struct PriceContext {
    typealias Field = AgreementPriceIssue.Field
    private typealias P = QuoteNumberPatterns
    private typealias N = QuoteNumbers

    let lower: String
    let shadow: String
    let fields: Set<Field>
    let isForeign: Bool
    let isExcessive: Bool
    private let signal: Bool

    private static func replace(_ pattern: NSRegularExpression, in text: String, with replacement: String = " ")
        -> String
    {
        pattern.stringByReplacingMatches(
            in: text, range: NSRange(location: 0, length: text.utf16.count), withTemplate: replacement)
    }

    private static func headings(_ s: String) -> Set<Field> {
        var result = Set<Field>()
        if P.depositHeading.numericTest(s) || P.maybeDeposit.numericTest(s) { result.insert(.deposit) }
        let rest = replace(P.otherTotal, in: s)
        if !P.priceStreet.numericTest(s) && (P.priceHeading.numericTest(rest) || P.maybeTotal.numericTest(rest)) {
            result.insert(.total)
        }
        return result
    }

    init(_ lower: String) {
        self.lower = lower
        let normalized = lower.precomposedStringWithCompatibilityMapping
        shadow = N.compact(Self.replace(P.priceControls, in: normalized, with: "")).lowercased()
        fields = Self.headings(shadow)
        signal = P.priceSignal.numericTest(shadow)
        isForeign =
            !P.priceWeight.numericTest(shadow) && P.foreign.numericTest(Self.replace(P.priceArticle, in: shadow))
        isExcessive = lower.utf16.count > 300 && (signal || !fields.isEmpty)
    }

    /// An inactive row says nothing about prices. A blocked row can
    /// invalidate a reading, even when a dollar amount is missing.
    enum Evidence { case inactive, blocked, possible }
    func evidence(prior: String, next: String, after: String) -> Evidence {
        guard !fields.isEmpty else { return .inactive }
        let hasDigit = shadow.utf8.contains { (48...57).contains($0) }
        func looseAmount(_ s: String) -> Bool { P.detachedValue.numericTest(s) && !P.priceQuantity.numericTest(s) }
        let detached =
            !hasDigit
            && (P.detached.numericTest(shadow) || P.priceBare.numericTest(shadow)
                || looseAmount(next) || looseAmount(prior))
        let figure = P.priceNumber.numericTest(shadow) && !P.priceDate.numericTest(shadow)
        let doubtful =
            !P.priceMetadata.numericTest(shadow)
            && (P.pricePending.numericTest(Self.replace(P.pricePolicy, in: shadow))
                || P.priceSpelled.numericTest(shadow) || (!hasDigit && P.priceVersion.numericTest(shadow)))
        guard signal || detached || figure || doubtful else { return .inactive }
        guard fields.count == 1, hasDigit, !detached, !doubtful, !isExcessive, !isForeign,
            lower.utf8.elementsEqual(shadow.utf8), !P.unsafe.numericTest(lower), !P.question.numericTest(lower),
            !P.priceVersion.numericTest(lower)
        else { return .blocked }
        if P.prior.numericTest(prior) && !P.priceParty.numericTest(prior) && !P.priceLine.numericTest(prior) {
            return .blocked
        }
        if P.following.numericTest(next) && !P.priceLine.numericTest(next) {
            // A detached deposit can stop the deposit without vetoing a
            // separate total. Never infer what the loose amount represents.
            let other = Self.headings(after)
            guard P.detachedValue.numericTest(next), P.detached.numericTest(after),
                other.count == 1 && other != fields
            else { return .blocked }
        }
        return .possible
    }

    /// Supports a label read locally or an independent repetition only.
    /// The main model citation must use the strict, complete row grammar.
    func simpleAmount(_ field: Field) -> Int? {
        guard lower.utf16.count <= 300, ClassERedaction.redactClassE(lower) == lower,
            P.money.numberOfMatches(in: lower, range: NSRange(location: 0, length: lower.utf16.count)) == 1,
            let token = N.amounts(lower).first, token.value >= 0, token.text.contains("$") || token.text.contains("usd")
        else { return nil }
        switch field {
        case .total:
            guard P.priceRecognition.numericTest(token.template) || P.total.numericTest(token.template) else {
                return nil
            }
        case .deposit:
            guard P.depositRecognition.numericTest(token.template) || P.deposit.numericTest(token.template) else {
                return nil
            }
        }
        return token.value
    }

    static func validService(_ text: String, label: String, cents: Int) -> Bool {
        Self(text).fields.isEmpty && !P.priceHold.numericTest(label) && (cents < 0 || !P.priceCredit.numericTest(label))
    }
}
