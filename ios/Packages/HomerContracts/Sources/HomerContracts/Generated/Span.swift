// GENERATED FILE - do not edit.
// Source: schemas/ai/Span.schema.json

import Foundation

/// Where in a DocumentText one extracted fact was found: the page it appears on and a verbatim quote from it. Code checks that `quote` is present (whitespace-normalized) on page `page` of the source text before the fact it supports can be trusted; the gateway's verification report records the result per fact. Copy `quote` exactly as it appears in the document - do not paraphrase, summarize or correct spelling. Keep it specific and short: a quote longer than 300 characters (normalized) is reported as unverified for any fact whose value is checked against it (money, numbers, dates, identifiers, names) - cite the one sentence or line that actually supports the value, not the whole page.
public struct Span: Codable, Hashable, Sendable {
    /// The 1-based page number this quote appears on, matching one of the document's "[[page N]]" markers.
    public let page: Int
    /// The exact verbatim text from the document that supports the fact, copied character-for-character (including spacing and punctuation) from the stated page. Never paraphrase.
    public let quote: String

    public init(page: Int, quote: String) {
        self.page = page
        self.quote = quote
    }

    private enum CodingKeys: String, CodingKey {
        case page
        case quote
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.page = try container.decode(Int.self, forKey: .page)
        self.quote = try container.decode(String.self, forKey: .quote)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(page, forKey: .page)
        try container.encode(quote, forKey: .quote)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.page
            if v0 < 1 {
                throw ValidationError(pointer: "/page", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
        }
        do {
            let v0 = self.quote
            if v0.count < 1 {
                throw ValidationError(pointer: "/quote", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
        }
    }
}
