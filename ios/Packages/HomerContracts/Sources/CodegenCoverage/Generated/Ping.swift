// GENERATED FILE - do not edit.
// Source: schemas/events/Ping.schema.json

import Foundation
import HomerContracts

/// Test fixture: one member of a dotted-discriminator union.
public struct Ping: Codable, Hashable, Sendable {
    /// Discriminator; always "signal.ping".
    public let type: String
    /// A sequence number. Non-negative, to exercise validate()'s minimum check when Ping is recursed into through the Signal union.
    public let sequence: Int

    public init(type: String, sequence: Int) {
        self.type = type
        self.sequence = sequence
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case sequence
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        self.sequence = try container.decode(Int.self, forKey: .sequence)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(sequence, forKey: .sequence)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.sequence
            if v0 < 0 {
                throw ValidationError(pointer: "/sequence", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
        }
    }
}
