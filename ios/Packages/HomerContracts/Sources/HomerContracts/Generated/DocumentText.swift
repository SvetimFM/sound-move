// GENERATED FILE - do not edit.
// Source: schemas/ai/DocumentText.schema.json

import Foundation

/// The input shared by classify_document and extract_quote: the full text of a document that the app already extracted on device, with page boundaries marked inline so a model's page citations can be checked against the source. Page markers: before each page's text, the literal line "[[page N]]" (N is the 1-based page number, no extra whitespace inside the brackets), followed by a newline, then that page's text; pages are joined with a blank line. For example a two-page document is `"[[page 1]]\nfirst page text\n\n[[page 2]]\nsecond page text"`. A span's `page` field always refers to one of these markers. The app must redact class E data (access codes - gate, door, lockbox, alarm, garage, keypad and entry codes or PINs - docs/architecture/privacy-and-security.md) from this text on device before sending it; the gateway also runs a best-effort redaction pass before any model call as defense in depth, but the device is the authoritative control.
public struct DocumentText: Codable, Hashable, Sendable {
    /// The document's full text, with every page prefixed by its "[[page N]]" marker as described above. This is the only source a fact's span can be checked against.
    public let text: String
    /// The number of pages in `text`, i.e. the highest N used in a "[[page N]]" marker. Lets a model (or validation code) know the valid page range without re-scanning the text. Capped well above any real document so a malformed or hostile value fails validation immediately instead of driving an allocation sized by this field.
    public let pageCount: Int

    public init(text: String, pageCount: Int) {
        self.text = text
        self.pageCount = pageCount
    }

    private enum CodingKeys: String, CodingKey {
        case text
        case pageCount
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.text = try container.decode(String.self, forKey: .text)
        self.pageCount = try container.decode(Int.self, forKey: .pageCount)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(text, forKey: .text)
        try container.encode(pageCount, forKey: .pageCount)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.text
            if v0.count > 200000 {
                throw ValidationError(pointer: "/text", keyword: "maxLength", message: "expected at most 200000 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.pageCount
            if v0 < 1 {
                throw ValidationError(pointer: "/pageCount", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 1000 {
                throw ValidationError(pointer: "/pageCount", keyword: "maximum", message: "must be <= 1000, got \(v0)")
            }
        }
    }
}
