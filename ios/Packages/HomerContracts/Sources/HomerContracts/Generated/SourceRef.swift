// GENERATED FILE - do not edit.
// Source: schemas/common/SourceRef.schema.json

import Foundation

/// The origin of a fact: what kind of source it came from, which instance of that source, and where in it. Every Provenance carries one.
public struct SourceRef: Codable, Hashable, Sendable {
    /// The category of source. `document` is an uploaded or forwarded file, `capture` is a photo, video frame or RoomPlan scan, `user_input` is something a member typed or chose, `external_api` is data fetched from a third-party service (for example FMCSA), and `derived` is a fact computed from other already-committed facts.
    public let kind: SourceRefKind
    /// The identifier of the source instance: a document id, capture id, external API call id, or the id of the derivation rule for `derived`.
    public let id: String
    /// Where inside the source the fact was found. Null when the source has no finer location than the id itself (for example a single-value user input).
    public let locator: SourceLocator?

    public init(kind: SourceRefKind, id: String, locator: SourceLocator?) {
        self.kind = kind
        self.id = id
        self.locator = locator
    }

    private enum CodingKeys: String, CodingKey {
        case kind
        case id
        case locator
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.kind = try container.decode(SourceRefKind.self, forKey: .kind)
        self.id = try container.decode(String.self, forKey: .id)
        self.locator = try container.decodeIfPresent(SourceLocator.self, forKey: .locator)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        try container.encode(id, forKey: .id)
        try container.encode(locator, forKey: .locator)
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
        if let v0 = self.locator {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/locator")
            }
        }
    }
}
