import Testing

@testable import HomerDomain

private struct NormalizationCase: Decodable {
    let name: String
    let input: String
    let expected: String
}

private struct NormalizationVectors: Decodable {
    let description: String
    let cases: [NormalizationCase]
}

/// Parity with `packages/ai/src/page-markers.ts`'s `normalizeSpanText`, driven entirely from
/// `schemas/vectors/span-normalization.json` - the shared contract, not re-typed as Swift
/// literals (docs/briefs/phase-1b-ios-quote-flow.md).
@Test func spanNormalizationVectors() throws {
    let vectors = try VectorFixtures.decode(NormalizationVectors.self, fromVector: "span-normalization.json")
    #expect(vectors.cases.count >= 10, "expected at least one vector per normalization rule")

    for testCase in vectors.cases {
        let actual = SpanNormalization.normalizeSpanText(testCase.input)
        #expect(actual == testCase.expected, "case \"\(testCase.name)\": \(String(reflecting: testCase.input)) -> \(String(reflecting: actual)), expected \(String(reflecting: testCase.expected))")
    }
}

@Test func pageMarkerFormatsAPage() {
    #expect(SpanNormalization.pageMarker(page: 1) == "[[page 1]]")
    #expect(SpanNormalization.pageMarker(page: 12) == "[[page 12]]")
}

@Test func joinPagesAddsOneMarkerEachSeparatedByABlankLine() {
    #expect(SpanNormalization.joinPages(["first", "second"]) == "[[page 1]]\nfirst\n\n[[page 2]]\nsecond")
}

@Test func splitPagesRoundTripsThroughJoinPages() {
    let pages = ["Smith Movers LLC\nUSDOT# 1234567", "Total: $2,450.00"]
    let slices = SpanNormalization.splitPages(SpanNormalization.joinPages(pages))
    #expect(slices == [
        SpanNormalization.PageSlice(page: 1, text: pages[0]),
        SpanNormalization.PageSlice(page: 2, text: pages[1]),
    ])
}

@Test func splitPagesKeepsInternalBlankLinesButTrimsLeadInAndTrailOut() {
    let text = "[[page 1]]\n\nline one\n\nline two\n\n[[page 2]]\nonly line"
    let slices = SpanNormalization.splitPages(text)
    #expect(slices == [
        SpanNormalization.PageSlice(page: 1, text: "line one\n\nline two"),
        SpanNormalization.PageSlice(page: 2, text: "only line"),
    ])
}

@Test func splitPagesDropsUnmarkedLeadingTextAndIgnoresAnImpreciseMarkerLine() {
    let text = "preamble with no marker\n[[page 1]]\nreal content\nnot a marker: [[page 2]]\nstill page 1"
    let slices = SpanNormalization.splitPages(text)
    #expect(slices == [
        SpanNormalization.PageSlice(page: 1, text: "real content\nnot a marker: [[page 2]]\nstill page 1")
    ])
}

@Test func splitPagesReturnsEmptyForTextWithNoMarkersAtAll() {
    #expect(SpanNormalization.splitPages("just plain text, no markers").isEmpty)
}

@Test func validatePageSequenceAcceptsAWellFormedSequence() {
    #expect(SpanNormalization.validatePageSequence(SpanNormalization.joinPages(["a", "b", "c"]), pageCount: 3) == nil)
}

@Test func validatePageSequenceRejectsAGap() {
    let text = "[[page 1]]\na\n\n[[page 3]]\nc"
    #expect(SpanNormalization.validatePageSequence(text, pageCount: 3) != nil)
}
