// GENERATED FILE - do not edit.
// Source: schemas/ai/SourcedValuationType.schema.json

import Foundation

/// A valuation (liability protection) conclusion, paired with where it was found. Every "Sourced*" type in schemas/ai/ shares this shape - `value` plus `span` - so the app can render any extracted fact as tap-to-source the same way. `span` is null when `value` is "unknown", or when the model could not point to a specific supporting quote.
public struct SourcedValuationType: Codable, Hashable, Sendable {
    /// The valuation (liability protection) the quote offers.
    public let value: ValuationType
    /// Where this conclusion is supported in the source document. Null when no specific supporting quote is available.
    public let span: Span?

    public init(value: ValuationType, span: Span?) {
        self.value = value
        self.span = span
    }

    private enum CodingKeys: String, CodingKey {
        case value
        case span
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.value = try container.decode(ValuationType.self, forKey: .value)
        self.span = try container.decodeIfPresent(Span.self, forKey: .span)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(value, forKey: .value)
        try container.encode(span, forKey: .span)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.value
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/value")
            }
        }
        if let v0 = self.span {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/span")
            }
        }
    }
}
