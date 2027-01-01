import Testing
@testable import HomerDomain

struct ReviewReasonCopyTests {
    /// Every reason `QuoteSpanVerification` and `CommitPolicy` can produce today. A new reason
    /// added there without copy here falls back to the general sentence; this list keeps the
    /// known ones from silently drifting to it.
    static let knownReasons = [
        "no span provided",
        "quote is too short, or has no letters or digits, to be a verifiable citation",
        "page 3 not found in the source document",
        "quote not found, whitespace-normalized, on the stated page",
        "quote exceeds 200 normalized characters, too long to verify a value-bearing fact",
        "the quote does not contain the fact's own stated value",
        "span text not confirmed by Vision OCR of the rendered page (possible hidden or invisible text)",
        "this term always needs your confirmation before it's final",
    ]

    @Test(arguments: knownReasons)
    func everyKnownReasonHasItsOwnPlainSentence(reason: String) {
        let copy = ReviewReasonCopy.plainWords(reason)
        #expect(copy != ReviewReasonCopy.general)
        #expect(copy != reason || reason.hasPrefix("this term always"))
        #expect(!copy.contains("span"))
        #expect(!copy.contains("OCR"))
        #expect(!copy.contains("normalized"))
    }

    @Test func aMissingReasonGetsTheGeneralSentence() {
        #expect(ReviewReasonCopy.plainWords(nil) == ReviewReasonCopy.general)
    }

    @Test func anUnknownReasonGetsTheGeneralSentenceNotTheRawText() {
        let raw = "verifier internal error: offset out of range"
        #expect(ReviewReasonCopy.plainWords(raw) == ReviewReasonCopy.general)
    }

    @Test func theHiddenTextReasonSaysToCheckThePage() {
        let copy = ReviewReasonCopy.plainWords(Self.knownReasons[6])
        #expect(copy.contains("hidden text"))
    }
}
