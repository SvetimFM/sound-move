import Foundation

/// Mirrors packages/ai/src/verifiers/valuation.ts. These checks are only
/// evidence for wording. The user reviews every valuation option separately.
enum ValuationCitation {
    private static let blocked =
        #"(?:\?|\[\s*\]|\b(?:not|without|no(?! (?:extra|additional) (?:charge|cost)\b)|don't|won't|isn't|doesn't|didn't|declin(?:e[ds]?|ing)|waiv(?:e[ds]?|ing)|reject(?:ed|s)?|cancel(?:led|ed|s)?|remov(?:ed|e)|exclud(?:e[sd]?|ing)|available|either|or|optional|options|choose|unchecked|unselected|pending|n/a|freight|overage|linehaul|transport(?:ation)?)\b)"#
    private static let released = #"\b(?:released value|release value protection)\b"#
    private static let full = #"\bfull value\b"#
    private static let priced =
        #"\b(?:valuation|liability)\b[^.!?;]{0,55}\$\s*0[.]60\s+per\s+(?:pound|lb)\s+per\s+article\b"#

    static func supports(quote: String, page: String, value: String) -> Bool {
        guard !quote.isEmpty, let range = page.range(of: quote),
            page[page.index(after: range.lowerBound)...].range(of: quote) == nil
        else { return false }
        let before = String(page[..<range.lowerBound].suffix(96))
        let after = String(page[range.upperBound...].prefix(96))
        func has(_ text: String, _ pattern: String) -> Bool {
            text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
        }
        if has(before, #"[a-z0-9_]$"#) && has(quote, #"^[a-z0-9_]"#) { return false }
        if has(quote, #"[a-z0-9_]$"#) && has(after, #"^[a-z0-9_]"#) { return false }
        let left = before.split(omittingEmptySubsequences: false, whereSeparator: { ".!?".contains($0) }).last ?? ""
        let right = has(quote, #"[.!?]$"#) ? "" : String(after.prefix(throughFirstOf: ".!?"))
        let context = String(left) + quote + right
        guard !has(context, blocked) else { return false }
        if value == "full_value" {
            return has(quote, full) && !has(context, released) && !has(context, priced)
        }
        return value == "released_value" && !has(context, full) && (has(quote, released) || has(quote, priced))
    }
}

extension String {
    fileprivate func prefix(throughFirstOf punctuation: String) -> Substring {
        guard let index = firstIndex(where: { punctuation.contains($0) }) else { return self[...] }
        return self[...index]
    }
}
