// GENERATED FILE - do not edit.
// Source: schemas/ai/GuidanceTimeEstimateAction.schema.json

import Foundation

/// How long packing this item is likely to take, as a range (CLAUDE.md invariant 7) - never a bare number.
public struct GuidanceTimeEstimateAction: Codable, Hashable, Sendable {
    /// Discriminator; always "time_estimate".
    public let type: String
    /// What the estimate covers, in a few words (for example "Wrapping and boxing" or "Disassembly").
    public let label: String
    /// The estimated time, in minutes.
    public let minutes: DurationRange

    public init(type: String, label: String, minutes: DurationRange) {
        self.type = type
        self.label = label
        self.minutes = minutes
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case label
        case minutes
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        self.label = try container.decode(String.self, forKey: .label)
        self.minutes = try container.decode(DurationRange.self, forKey: .minutes)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(label, forKey: .label)
        try container.encode(minutes, forKey: .minutes)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.label
            if v0.count < 1 {
                throw ValidationError(pointer: "/label", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 100 {
                throw ValidationError(pointer: "/label", keyword: "maxLength", message: "expected at most 100 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.minutes
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/minutes")
            }
        }
    }
}
