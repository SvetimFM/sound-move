import Testing

@testable import HomerDomain

/// A vector's `value` field is a JSON number for `kind: "number"` and a JSON string for
/// `kind: "digits"`/`"text"` - decoded as whichever it actually is.
private enum FlexibleValue: Decodable {
    case number(Double)
    case string(String)

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Double.self) {
            self = .number(number)
        } else {
            self = .string(try container.decode(String.self))
        }
    }

    var asDouble: Double? {
        if case .number(let value) = self { return value }
        return nil
    }

    var asString: String? {
        if case .string(let value) = self { return value }
        return nil
    }
}

private struct ValueMatchCase: Decodable {
    let name: String
    let kind: String
    let quote: String
    let amountCents: Int?
    let value: FlexibleValue?
    let isoDate: String?
    let pageText: String?
    let expected: Bool
}

private struct ValueMatchVectors: Decodable {
    let description: String
    let cases: [ValueMatchCase]
}

/// Parity with `packages/ai/src/verifiers/value-match.ts`'s five `quoteContains*` functions,
/// driven entirely from `schemas/vectors/value-quote-match.json` - the shared contract
/// (docs/briefs/phase-1b-ios-quote-flow.md).
@Test func valueQuoteMatchVectors() throws {
    let vectors = try VectorFixtures.decode(ValueMatchVectors.self, fromVector: "value-quote-match.json")
    #expect(vectors.cases.count >= 20, "expected at least one vector per value-match function")

    for testCase in vectors.cases {
        let actual: Bool
        switch testCase.kind {
        case "money":
            guard let amountCents = testCase.amountCents else {
                Issue.record("case \"\(testCase.name)\": money case missing amountCents")
                continue
            }
            actual = ValueQuoteMatch.quoteContainsAmountCents(testCase.quote, amountCents)
        case "number":
            guard let value = testCase.value?.asDouble else {
                Issue.record("case \"\(testCase.name)\": number case missing a numeric value")
                continue
            }
            actual = ValueQuoteMatch.quoteContainsNumber(testCase.quote, value)
        case "date":
            guard let isoDate = testCase.isoDate, let pageText = testCase.pageText else {
                Issue.record("case \"\(testCase.name)\": date case missing isoDate/pageText")
                continue
            }
            actual = ValueQuoteMatch.quoteContainsDate(testCase.quote, isoDate, pageText)
        case "digits":
            guard let value = testCase.value?.asString else {
                Issue.record("case \"\(testCase.name)\": digits case missing a string value")
                continue
            }
            actual = ValueQuoteMatch.quoteContainsExactDigits(testCase.quote, value)
        case "text":
            guard let value = testCase.value?.asString else {
                Issue.record("case \"\(testCase.name)\": text case missing a string value")
                continue
            }
            actual = ValueQuoteMatch.quoteContainsText(testCase.quote, value)
        default:
            Issue.record("case \"\(testCase.name)\": unknown kind \"\(testCase.kind)\"")
            continue
        }
        #expect(actual == testCase.expected, "case \"\(testCase.name)\" (\(testCase.kind)): got \(actual), expected \(testCase.expected)")
    }
}

// MARK: - Fix round 2 item 2: the same leading-boundary fix applied to date matching

/// A month name glued directly onto a preceding digit, with no separator at all ("2027June") -
/// must never be read as the month "June": the character immediately before it ('7') is an ASCII
/// word character, so `quoteContainsDate`'s captured leading boundary (`wordStartCaptured`) must
/// reject starting a match there, the same way the old `isPrecededByAsciiWordCharacter` post-hoc
/// check did - this proves the rewrite (boundary moved into the pattern itself, so Swift's
/// `Regex` never even attempts a match at an invalid starting position) didn't weaken that
/// enforcement.
@Test func quoteContainsDateRejectsAMonthNameGluedOntoAPrecedingDigitWithNoSeparator() {
    #expect(!ValueQuoteMatch.quoteContainsDate("2027June 17, 2028", "2028-06-17", ""))
}

/// The companion case: a *second*, cleanly-boundaried occurrence of the same date later in the
/// same quote must still be found, even in the presence of the glued-on, rejected one earlier -
/// the regex engine's own leftmost, non-overlapping search finds both as independent match
/// attempts regardless of how either one is later judged, so rejecting the first can never
/// prevent the second (genuinely separate) occurrence from being tried.
@Test func quoteContainsDateStillFindsACleanlyBoundariedOccurrenceAfterAGluedOnRejectedOne() {
    #expect(ValueQuoteMatch.quoteContainsDate("2027June 17, 2028 but really June 17, 2028", "2028-06-17", ""))
}
