import HomerContracts

/// A `DocumentText` that has been through `ClassERedaction` - and *only* that way: the
/// initializer below is `fileprivate` to this file, so the sole way to produce one is
/// `ClassERedaction.redact(_:)` (fix round 1 item A3: "`GatewayClient` accepts only a
/// `RedactedDocumentText` type, produced solely by the redaction function, so no caller can skip
/// it"). Before this type existed, redaction was a *convention* - "callers apply this to the
/// outgoing copy only, immediately before `GatewayClientProtocol.classifyDocument`/
/// `extractQuote`" was a doc comment, not something the compiler checked, so a future call site
/// could forget it and send unredacted text to the gateway. Now `GatewayClientProtocol`'s two
/// methods take this type instead of a plain `DocumentText`, so that mistake is a compile error.
public struct RedactedDocumentText: Sendable {
    public let text: String
    public let pageCount: Int

    fileprivate init(text: String, pageCount: Int) {
        self.text = text
        self.pageCount = pageCount
    }

    /// The plain `DocumentText` this wraps - what `GatewayClient` actually validates and encodes
    /// (it already knows how; duplicating that here would just be a second copy to keep in
    /// sync). Round-tripping through this never re-exposes anything unredacted: it's the same
    /// `text`/`pageCount` this value already carries.
    public var documentText: DocumentText {
        DocumentText(text: text, pageCount: pageCount)
    }

    /// classify_document never needs more than the first 2 pages or about 8,000 characters
    /// (fix round 1 item B9, "classification minimization... on device before calling
    /// classify_document" - packages/ai/src/tasks/classify-document.ts's own minimization is
    /// then redundant defense in depth, not the only trim). Safe to construct directly here
    /// (not through `ClassERedaction.redact`): subsetting an already-redacted text can only ever
    /// remove content, never reintroduce something unredacted.
    public func minimizedForClassification() -> RedactedDocumentText {
        let maxPages = 2
        let maxCharacters = 8_000
        let pages = SpanNormalization.splitPages(text).prefix(maxPages).map(\.text)
        let joined = SpanNormalization.joinPages(pages)
        let capped = joined.count > maxCharacters ? String(joined.prefix(maxCharacters)) : joined
        return RedactedDocumentText(text: capped, pageCount: min(pageCount, maxPages))
    }
}

extension ClassERedaction {
    /// The one producer of `RedactedDocumentText` - see that type's own doc comment.
    public static func redact(_ input: DocumentText) -> RedactedDocumentText {
        RedactedDocumentText(text: DocumentPrivacy.removingStreetLines(redactClassE(input.text)), pageCount: input.pageCount)
    }

    /// The same redaction for a mover's own paperwork, with one difference:
    /// a line that says how to pay, asks for a code or an ID, or talks to
    /// software stays readable. Dropping it whole, as the ordinary pass does
    /// with any line holding a phone number, would hide the one sentence this
    /// check exists for. `schemas/vectors/mover-paperwork.json` holds this and
    /// the gateway's filter to the same answers. Everything else is unchanged:
    /// access codes, streets and other contact lines never leave the device,
    /// and a card number inside a payment line is masked.
    public static func redactMoverPaper(_ input: DocumentText) -> RedactedDocumentText {
        RedactedDocumentText(text: DocumentPrivacy.keepingPaymentLines(redactClassE(input.text)), pageCount: input.pageCount)
    }
}
