// GENERATED FILE - do not edit.
// Source: schemas/common/ReleaseContact.schema.json

import Foundation

/// One update on a delivery problem. Does not itself change an issue state, payment or shipment count.
public struct ReleaseContact: Codable, Hashable, Sendable {
    /// What the resident recorded.
    public let kind: ReleaseContactKind
    /// What was asked, the response or correction, without account or access details.
    public let detail: String

    public init(kind: ReleaseContactKind, detail: String) {
        self.kind = kind
        self.detail = detail
    }

    private enum CodingKeys: String, CodingKey {
        case kind
        case detail
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.kind = try container.decode(ReleaseContactKind.self, forKey: .kind)
        self.detail = try container.decode(String.self, forKey: .detail)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        try container.encode(detail, forKey: .detail)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.kind
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/kind")
            }
        }
        do {
            let v0 = self.detail
            if v0.count < 1 {
                throw ValidationError(pointer: "/detail", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 500 {
                throw ValidationError(pointer: "/detail", keyword: "maxLength", message: "expected at most 500 character(s), got \(v0.count)")
            }
        }
    }
}
