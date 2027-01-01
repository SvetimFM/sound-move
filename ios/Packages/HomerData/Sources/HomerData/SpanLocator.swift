import HomerDomain
import PDFKit

/// Finds a span's exact on-page `PDFSelection` for the tap-to-source sheet's highlight (fix
/// round 1 item 13, "tap-to-source highlighting"). PDFKit's `findString` needs an
/// exact-character match against the PDF's own text, which a model's lightly-cleaned-up
/// transcription of a quote - straight quotes where the PDF has curly ones, or vice versa;
/// collapsed whitespace - can miss even though the citation is genuine. Lives in `HomerData`
/// (not the app target, which has no test target of its own) so this is directly testable,
/// mirroring `HouseholdBootstrapper`'s own reason for living here.
public enum SpanLocator {
    /// Tries `findString` with `quote` itself, then its normalized form
    /// (`SpanNormalization.normalizeSpanText` - NFKC, curly quotes/dashes to ASCII, whitespace
    /// collapsed), then an ASCII-punctuation-only variant that keeps the original whitespace/line
    /// breaks (curly quotes/dashes to ASCII but no collapsing) - in that order, stopping at the
    /// first one that finds a selection on `page`. Falls back to text-only display (returning
    /// `nil`) only once every variant has failed.
    public static func findSelection(for quote: String, onPage page: PDFPage, in document: PDFDocument) -> PDFSelection? {
        var candidates = [quote]
        let normalized = SpanNormalization.normalizeSpanText(quote)
        if !candidates.contains(normalized) { candidates.append(normalized) }
        let asciiPunctuation = SpanNormalization.asciiPunctuationVariant(quote)
        if !candidates.contains(asciiPunctuation) { candidates.append(asciiPunctuation) }

        for candidate in candidates {
            guard !candidate.isEmpty else { continue }
            let matches = document.findString(candidate, withOptions: [.caseInsensitive])
            if let found = matches.first(where: { $0.pages.contains(page) }) {
                return found
            }
        }
        return nil
    }
}
