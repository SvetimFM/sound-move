// GENERATED FILE - do not edit.
// Source: schemas/gateway/FactSpanCheck.schema.json

import Foundation

/// Whether one extracted fact's source span checked out against the document text, as part of a VerificationReport. One of these exists for every fact-bearing field in the task's output, whether or not that fact carried a span at all.
public struct FactSpanCheck: Codable, Hashable, Sendable {
    /// Which field in the task's output this check covers, as a short dotted/bracketed path (for example "vendor.name" or "lineItems[2]").
    public let factPath: String
    /// The page number the fact's span claimed, if it had one. Null when the fact had no span.
    public let page: Int?
    /// The verbatim quote the fact's span claimed, if it had one. Null when the fact had no span.
    public let quote: String?
    /// True only when a span was given and `quote` was found, whitespace-normalized, on the stated page of the source document.
    public let verified: Bool
    /// Why `verified` is false (for example "no span provided" or "quote not found on the stated page"). Null when `verified` is true.
    public let reason: String?

    public init(factPath: String, page: Int?, quote: String?, verified: Bool, reason: String?) {
        self.factPath = factPath
        self.page = page
        self.quote = quote
        self.verified = verified
        self.reason = reason
    }

    private enum CodingKeys: String, CodingKey {
        case factPath
        case page
        case quote
        case verified
        case reason
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.factPath = try container.decode(String.self, forKey: .factPath)
        self.page = try container.decodeIfPresent(Int.self, forKey: .page)
        self.quote = try container.decodeIfPresent(String.self, forKey: .quote)
        self.verified = try container.decode(Bool.self, forKey: .verified)
        self.reason = try container.decodeIfPresent(String.self, forKey: .reason)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(factPath, forKey: .factPath)
        try container.encode(page, forKey: .page)
        try container.encode(quote, forKey: .quote)
        try container.encode(verified, forKey: .verified)
        try container.encode(reason, forKey: .reason)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
    }
}
