// GENERATED FILE - do not edit.
// Source: schemas/ai/QuoteService.schema.json

import Foundation

/// One service a moving quote explicitly says is included or excluded (for example "packing materials", "appliance disconnection", or "shuttle service"). Used for both the included and excluded service lists on QuoteExtraction - which list an instance belongs to is determined by where it is placed, not by a field on this type.
public struct QuoteService: Codable, Hashable, Sendable {
    /// A short label for the service, as written or lightly cleaned up from the document.
    public let description: String
    /// Where this service was found in the source document. Null when no specific supporting quote is available.
    public let span: Span?

    public init(description: String, span: Span?) {
        self.description = description
        self.span = span
    }

    private enum CodingKeys: String, CodingKey {
        case description
        case span
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.description = try container.decode(String.self, forKey: .description)
        self.span = try container.decodeIfPresent(Span.self, forKey: .span)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(description, forKey: .description)
        try container.encode(span, forKey: .span)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        if let v0 = self.span {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/span")
            }
        }
    }
}
