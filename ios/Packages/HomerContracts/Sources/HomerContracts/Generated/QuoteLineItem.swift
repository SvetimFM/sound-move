// GENERATED FILE - do not edit.
// Source: schemas/ai/QuoteLineItem.schema.json

import Foundation

/// One priced line on a moving quote (for example a base transportation charge, a packing fee, or an accessorial charge such as a stair carry - docs/glossary.md, US moving terms: Accessorial charges). `span` should cover the line as it appears in the document, including both its description and its amount when they appear together.
public struct QuoteLineItem: Codable, Hashable, Sendable {
    /// A short label for this charge, as written or lightly cleaned up from the document (for example "Fuel surcharge" or "Stair carry - 2 flights").
    public let description: String
    /// This line's charge.
    public let amount: Money
    /// Where this line was found in the source document. Null when no specific supporting quote is available.
    public let span: Span?

    public init(description: String, amount: Money, span: Span?) {
        self.description = description
        self.amount = amount
        self.span = span
    }

    private enum CodingKeys: String, CodingKey {
        case description
        case amount
        case span
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.description = try container.decode(String.self, forKey: .description)
        self.amount = try container.decode(Money.self, forKey: .amount)
        self.span = try container.decodeIfPresent(Span.self, forKey: .span)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(description, forKey: .description)
        try container.encode(amount, forKey: .amount)
        try container.encode(span, forKey: .span)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.amount
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/amount")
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
