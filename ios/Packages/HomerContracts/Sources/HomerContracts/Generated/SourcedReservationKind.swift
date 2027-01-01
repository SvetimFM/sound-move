// GENERATED FILE - do not edit.
// Source: schemas/ai/SourcedReservationKind.schema.json

import Foundation

/// Type of equipment or work, with a supporting source line when available.
public struct SourcedReservationKind: Codable, Hashable, Sendable {
    /// One supported booking class.
    public let value: SourcedReservationKindValue
    /// Source associated with this service.
    public let span: Span?

    public init(value: SourcedReservationKindValue, span: Span?) {
        self.value = value
        self.span = span
    }

    private enum CodingKeys: String, CodingKey {
        case value
        case span
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.value = try container.decode(SourcedReservationKindValue.self, forKey: .value)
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
