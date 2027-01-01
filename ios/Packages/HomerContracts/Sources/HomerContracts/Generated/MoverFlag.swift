// GENERATED FILE - do not edit.
// Source: schemas/ai/MoverFlag.schema.json

import Foundation

/// One flagged passage in the paperwork, with the passage itself.
public struct MoverFlag: Codable, Hashable, Sendable {
    /// What kind of passage this is.
    public let code: MoverFlagCode
    /// The exact passage in the paperwork that this flag rests on. A flag whose passage is not in the document is dropped by code.
    public let span: Span

    public init(code: MoverFlagCode, span: Span) {
        self.code = code
        self.span = span
    }

    private enum CodingKeys: String, CodingKey {
        case code
        case span
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.code = try container.decode(MoverFlagCode.self, forKey: .code)
        self.span = try container.decode(Span.self, forKey: .span)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(code, forKey: .code)
        try container.encode(span, forKey: .span)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.code
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/code")
            }
        }
        do {
            let v0 = self.span
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/span")
            }
        }
    }
}
