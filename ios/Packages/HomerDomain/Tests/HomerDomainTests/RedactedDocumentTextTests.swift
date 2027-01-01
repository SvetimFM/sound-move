import Testing

import HomerContracts
@testable import HomerDomain

/// Fix round 1 item A3: `RedactedDocumentText` can only be produced by `ClassERedaction.redact`,
/// and item B9: classify_document is minimized on device before the network call even considers
/// sending the rest.
@Test func redactProducesRedactedTextAndPreservesPageCount() {
    let input = DocumentText(text: "Gate code: 4521\nTotal: $300", pageCount: 1)
    let redacted = ClassERedaction.redact(input)
    #expect(redacted.text == "Gate code: [REDACTED]\nTotal: $300")
    #expect(redacted.pageCount == 1)
    #expect(redacted.documentText.text == redacted.text)
}

@Test func minimizedForClassificationKeepsOnlyTheFirstTwoPages() {
    let input = DocumentText(
        text: SpanNormalization.joinPages(["page one", "page two", "page three"]),
        pageCount: 3,
    )
    let minimized = ClassERedaction.redact(input).minimizedForClassification()
    let pages = SpanNormalization.splitPages(minimized.text).map(\.page)
    #expect(pages == [1, 2])
    #expect(!minimized.text.contains("page three"))
    #expect(minimized.pageCount == 2)
}

@Test func minimizedForClassificationCapsAtEightThousandCharacters() {
    let longPage = String(repeating: "x", count: 20_000)
    let input = DocumentText(text: SpanNormalization.joinPages([longPage]), pageCount: 1)
    let minimized = ClassERedaction.redact(input).minimizedForClassification()
    #expect(minimized.text.count <= 8_000)
}

@Test func minimizedForClassificationNeverReintroducesRedactedContent() {
    let input = DocumentText(text: "Gate code: 4521\n" + String(repeating: "y", count: 9_000), pageCount: 1)
    let minimized = ClassERedaction.redact(input).minimizedForClassification()
    #expect(!minimized.text.contains("4521"))
}
