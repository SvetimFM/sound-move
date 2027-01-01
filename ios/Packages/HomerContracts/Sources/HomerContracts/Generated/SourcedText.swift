// GENERATED FILE - do not edit.
// Source: schemas/ai/SourcedText.schema.json

import Foundation

/// A short text fact extracted from a document, paired with where it was found. Every "Sourced*" type in schemas/ai/ shares this shape - `value` plus `span` - so the app can render any extracted fact as tap-to-source the same way. `span` is null when the model could not point to a specific quote for this value; a null span is reported as unverified rather than failing extraction.
public struct SourcedText: Codable, Hashable, Sendable {
    /// The extracted text, exactly as it should be shown to the user (not necessarily the verbatim quote - for example a cleaned-up vendor name).
    public let value: String
    /// Where this value was found in the source document. Null when no specific supporting quote is available.
    public let span: Span?

    public init(value: String, span: Span?) {
        self.value = value
        self.span = span
    }

    private enum CodingKeys: String, CodingKey {
        case value
        case span
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.value = try container.decode(String.self, forKey: .value)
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
            if v0.count < 1 {
                throw ValidationError(pointer: "/value", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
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
