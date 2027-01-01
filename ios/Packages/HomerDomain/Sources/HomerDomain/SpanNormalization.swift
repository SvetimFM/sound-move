import Foundation

/// The page-marker convention and span-matching text normalization pipeline, ported from
/// `packages/ai/src/page-markers.ts` so the app's on-device span re-verification
/// (`QuoteSpanVerification`) agrees with the gateway's (docs/briefs/phase-1b-ios-quote-flow.md;
/// `schemas/vectors/span-normalization.json` is the shared contract for `normalizeSpanText`).
public enum SpanNormalization {
    // MARK: - Page markers

    public static func pageMarker(page: Int) -> String {
        "[[page \(page)]]"
    }

    /// Joins per-page text into one `DocumentText.text` value, one marker per page - what the
    /// app sends the gateway after on-device PDF/OCR extraction.
    public static func joinPages(_ pages: [String]) -> String {
        pages.enumerated()
            .map { index, text in "\(pageMarker(page: index + 1))\n\(text)" }
            .joined(separator: "\n\n")
    }

    public struct PageSlice: Equatable, Sendable {
        public let page: Int
        public let text: String

        public init(page: Int, text: String) {
            self.page = page
            self.text = text
        }
    }

    // `nonisolated(unsafe)`: a `Regex` built once from a fixed, hand-written pattern and used only
    // for read-only matching is safe to share across threads even though the type itself predates
    // `Sendable` conformance - the standard escape hatch for this exact pattern under Swift 6's
    // complete concurrency checking (CLAUDE.md: "Swift 6 with complete concurrency checking").
    nonisolated(unsafe) private static let pageMarkerLine = try! Regex(#"\[\[page (\d+)\]\]"#)

    /// Whether `line`, once trimmed, is exactly a page-marker shape (`[[page N]]`) - used to
    /// strip any marker-shaped line already present in text extracted from a document's own
    /// content, before real markers are added around it (`DocumentTextExtractor` in HomerData),
    /// so the document's own content can never forge a fake page boundary.
    public static func isPageMarkerLine(_ line: String) -> Bool {
        line.trimmingCharacters(in: .whitespacesAndNewlines).wholeMatch(of: pageMarkerLine) != nil
    }

    /// Splits a `DocumentText.text` value back into its per-page slices - the source span
    /// verification checks a fact's quote against. A marker line must be the entire trimmed
    /// line; unmarked leading text (before the first marker) is silently dropped, matching the
    /// TypeScript implementation.
    public static func splitPages(_ text: String, preservingEdges: Bool = false) -> [PageSlice] {
        var slices: [PageSlice] = []
        var currentPage: Int?
        var buffer: [Substring] = []

        func flush() {
            if let currentPage {
                let joined = buffer.joined(separator: "\n")
                // For a whole-line check, trimming Foundation whitespace
                // would also erase U+200B at the edge of a printed row.
                let content = preservingEdges ? joined : joined.trimmingCharacters(in: .whitespacesAndNewlines)
                slices.append(PageSlice(page: currentPage, text: content))
            }
        }

        for line in text.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "\n" || $0 == "\r\n" }) {
            let trimmedLine = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if let match = trimmedLine.wholeMatch(of: pageMarkerLine),
                let pageText = match.output[1].substring, let page = Int(pageText)
            {
                flush()
                currentPage = page
                buffer = []
                continue
            }
            buffer.append(line)
        }
        flush()
        return slices
    }

    /// A complete source begins with its first marker. The slicer alone
    /// can also read a fragment and would drop an unmarked retraction.
    static func startsAtPageOne(_ text: String) -> Bool {
        let marker = pageMarker(page: 1)
        return text == marker || text.hasPrefix(marker + "\n") || text.hasPrefix(marker + "\r\n")
    }

    /// Validates that a `DocumentText`'s page markers are exactly `1..pageCount`, in order, with
    /// no gaps, duplicates or out-of-order pages. `nil` when well-formed, a human-readable reason
    /// otherwise. The app runs this on the text it is about to send, as a sanity check before the
    /// gateway's own (independent) check of the same thing.
    public static func validatePageSequence(_ text: String, pageCount: Int) -> String? {
        let pages = splitPages(text).map(\.page)
        if startsAtPageOne(text), pages.count == pageCount, pages.enumerated().allSatisfy({ index, page in page == index + 1 }) {
            return nil
        }
        return "page markers must be exactly 1..\(pageCount), in order with no gaps or duplicates (found: \(pages))"
    }

    // MARK: - Normalization

    /// Collapses runs of whitespace (including newlines) to a single space and trims the ends.
    public static func normalizeWhitespace(_ text: String) -> String {
        let collapsed = text.replacing(whitespaceRun, with: " ")
        return collapsed.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    nonisolated(unsafe) private static let whitespaceRun = try! Regex(#"\s+"#)

    // Curly quote/apostrophe variants -> their ASCII equivalent.
    nonisolated(unsafe) private static let curlySingleQuotes = try! Regex("[‘’‚‛]")
    nonisolated(unsafe) private static let curlyDoubleQuotes = try! Regex("[“”„‟]")
    // En dash (U+2013) and em dash (U+2014) -> ASCII hyphen.
    nonisolated(unsafe) private static let enEmDashes = try! Regex("[–—]")
    // Non-breaking space -> a regular space.
    nonisolated(unsafe) private static let nbsp = try! Regex("[ ]")
    // Soft hyphen (U+00AD): a discretionary line-break point with no visible glyph - dropped.
    nonisolated(unsafe) private static let softHyphen = try! Regex("­")
    // A hyphen immediately followed by a line break (optionally with leading indentation on the
    // next line) is word-wrap hyphenation, not a real hyphen: "ware-\nhouse" -> "warehouse".
    nonisolated(unsafe) private static let lineWrapHyphenation = try! Regex(#"-\n[ \t]*"#)

    /// The full span-matching normalization pipeline: NFKC, curly quotes/apostrophes -> ASCII,
    /// en/em dashes -> "-", NBSP -> space, drop soft hyphens, join line-wrap hyphenation, then
    /// collapse whitespace and trim. Case is preserved throughout.
    /// `schemas/vectors/span-normalization.json` is the shared input/expected corpus this and
    /// `packages/ai/src/page-markers.ts`'s `normalizeSpanText` both satisfy.
    public static func normalizeSpanText(_ text: String) -> String {
        let nfkc = text.precomposedStringWithCompatibilityMapping
        let asciiSingleQuotes = nfkc.replacing(curlySingleQuotes, with: "'")
        let asciiQuotes = asciiSingleQuotes.replacing(curlyDoubleQuotes, with: "\"")
        let asciiDashes = asciiQuotes.replacing(enEmDashes, with: "-")
        let spacedNbsp = asciiDashes.replacing(nbsp, with: " ")
        let noSoftHyphens = spacedNbsp.replacing(softHyphen, with: "")
        let dehyphenated = noSoftHyphens.replacing(lineWrapHyphenation, with: "")
        return normalizeWhitespace(dehyphenated)
    }

    /// Fix round 1 item 13 ("tap-to-source highlighting"): curly quotes/apostrophes -> ASCII and
    /// en/em dashes -> "-", like the first few steps of `normalizeSpanText`, but *without* NFKC,
    /// soft-hyphen removal, line-wrap joining or whitespace collapsing - a narrower variant for
    /// PDFKit's own `findString`, which needs the original line breaks and spacing intact to
    /// match a multi-line PDF text run, but still needs an exact character match for quote/dash
    /// glyphs a model may have "cleaned up" when it transcribed the quote.
    public static func asciiPunctuationVariant(_ text: String) -> String {
        let asciiSingleQuotes = text.replacing(curlySingleQuotes, with: "'")
        let asciiQuotes = asciiSingleQuotes.replacing(curlyDoubleQuotes, with: "\"")
        return asciiQuotes.replacing(enEmDashes, with: "-")
    }
}
