import Foundation

/// The plain-words sentence a "Check this" row shows for a fact that didn't verify. The reasons
/// themselves (`QuoteSpanVerification`, `CommitPolicy`) stay technical because they mirror the
/// gateway's verifiers and its shared parity vectors; this maps each one to what it means for the
/// person reading the quote. An unrecognized or missing reason gets the general sentence, never
/// the raw text.
public enum ReviewReasonCopy {
    public static let general = "Homer couldn't confirm this against the document. Check it before you rely on it."

    public static func plainWords(_ reason: String?) -> String {
        guard let reason else { return general }
        if reason == "no span provided" {
            return "Homer couldn't find where the document says this."
        }
        if reason.hasPrefix("quote is too short") {
            return "The cited text is too short to check against the document."
        }
        if reason.hasPrefix("page "), reason.hasSuffix("not found in the source document") {
            return "The cited page isn't in this document."
        }
        if reason.hasPrefix("quote not found") {
            return "Homer couldn't find this text on the cited page."
        }
        if reason.hasPrefix("quote exceeds") {
            return "The cited passage is too long to confirm this value."
        }
        if reason == "the quote does not contain the fact's own stated value" {
            return "The cited text doesn't show this value."
        }
        if reason.hasPrefix("span text not confirmed by Vision OCR") {
            return "This text isn't visible on the printed page. It may be hidden text, so check the page yourself."
        }
        if reason == "this term always needs your confirmation before it's final" {
            return "This term always needs your confirmation before it's final."
        }
        return general
    }
}
