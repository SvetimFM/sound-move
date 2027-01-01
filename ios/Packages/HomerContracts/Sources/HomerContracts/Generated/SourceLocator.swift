// GENERATED FILE - do not edit.
// Source: schemas/common/SourceLocator.schema.json

import Foundation

/// Where inside a source a fact was found, so the UI can show "why do we believe this?" and code can verify a quoted span against the source text. Every field is null unless it applies to the source's kind.
public struct SourceLocator: Codable, Hashable, Sendable {
    /// The 1-based page number within a document. Null for sources that are not paginated.
    public let page: Int?
    /// A human-readable section label within the document (for example "Section 8"). Null when the source has no section structure.
    public let section: String?
    /// The verbatim span of text the fact was extracted from. Code checks this string is present in the source's extracted text (whitespace-normalized) before a fact can auto-commit. Null for non-text sources such as a capture.
    public let quote: String?
    /// The 0-based character offset where `quote` begins in the source's extracted text. Null when `quote` is null.
    public let charStart: Int?
    /// The 0-based, exclusive character offset where `quote` ends in the source's extracted text. Null when `quote` is null.
    public let charEnd: Int?
    /// For a video capture, the timestamp in milliseconds of the frame the fact was observed in. Null for sources that are not video.
    public let frameMs: Int?
    /// For a capture (photo) source, where in that image the fact was seen - the same box an inventory candidate item carried before it was confirmed (docs/briefs/phase-1c-inventory-review.md). Null for sources that are not a single image, and for a capture-sourced fact with no specific box (the whole photo is the evidence).
    public let boundingBox: BoundingBox?

    public init(page: Int?, section: String?, quote: String?, charStart: Int?, charEnd: Int?, frameMs: Int?, boundingBox: BoundingBox?) {
        self.page = page
        self.section = section
        self.quote = quote
        self.charStart = charStart
        self.charEnd = charEnd
        self.frameMs = frameMs
        self.boundingBox = boundingBox
    }

    private enum CodingKeys: String, CodingKey {
        case page
        case section
        case quote
        case charStart
        case charEnd
        case frameMs
        case boundingBox
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.page = try container.decodeIfPresent(Int.self, forKey: .page)
        self.section = try container.decodeIfPresent(String.self, forKey: .section)
        self.quote = try container.decodeIfPresent(String.self, forKey: .quote)
        self.charStart = try container.decodeIfPresent(Int.self, forKey: .charStart)
        self.charEnd = try container.decodeIfPresent(Int.self, forKey: .charEnd)
        self.frameMs = try container.decodeIfPresent(Int.self, forKey: .frameMs)
        self.boundingBox = try container.decodeIfPresent(BoundingBox.self, forKey: .boundingBox)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(page, forKey: .page)
        try container.encode(section, forKey: .section)
        try container.encode(quote, forKey: .quote)
        try container.encode(charStart, forKey: .charStart)
        try container.encode(charEnd, forKey: .charEnd)
        try container.encode(frameMs, forKey: .frameMs)
        try container.encode(boundingBox, forKey: .boundingBox)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        if let v0 = self.page {
            if v0 < 1 {
                throw ValidationError(pointer: "/page", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
        }
        if let v0 = self.charStart {
            if v0 < 0 {
                throw ValidationError(pointer: "/charStart", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
        }
        if let v0 = self.charEnd {
            if v0 < 0 {
                throw ValidationError(pointer: "/charEnd", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
        }
        if let v0 = self.frameMs {
            if v0 < 0 {
                throw ValidationError(pointer: "/frameMs", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
        }
        if let v0 = self.boundingBox {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/boundingBox")
            }
        }
    }
}
