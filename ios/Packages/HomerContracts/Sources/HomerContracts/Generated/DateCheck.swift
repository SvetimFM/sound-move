// GENERATED FILE - do not edit.
// Source: schemas/gateway/DateCheck.schema.json

import Foundation

/// One date consistency check on a task's output (for example a window's earliest date not being after its latest, or pickup not being after delivery), as part of a VerificationReport.
public struct DateCheck: Codable, Hashable, Sendable {
    /// A short human-readable label for what this check compares (for example "pickup window is ordered").
    public let description: String
    /// True when the dates involved are consistent.
    public let passed: Bool
    /// Why `passed` is false, naming the dates involved. Null when `passed` is true.
    public let reason: String?

    public init(description: String, passed: Bool, reason: String?) {
        self.description = description
        self.passed = passed
        self.reason = reason
    }

    private enum CodingKeys: String, CodingKey {
        case description
        case passed
        case reason
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.description = try container.decode(String.self, forKey: .description)
        self.passed = try container.decode(Bool.self, forKey: .passed)
        self.reason = try container.decodeIfPresent(String.self, forKey: .reason)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(description, forKey: .description)
        try container.encode(passed, forKey: .passed)
        try container.encode(reason, forKey: .reason)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
    }
}
