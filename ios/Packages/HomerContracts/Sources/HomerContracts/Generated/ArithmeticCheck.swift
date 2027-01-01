// GENERATED FILE - do not edit.
// Source: schemas/gateway/ArithmeticCheck.schema.json

import Foundation

/// One arithmetic consistency check on a task's output (for example line items summing to the stated total), as part of a VerificationReport.
public struct ArithmeticCheck: Codable, Hashable, Sendable {
    /// A short human-readable label for what this check compares (for example "line items vs total").
    public let description: String
    /// The value computed from the output's parts, in integer cents (for example the sum of the line items).
    public let expectedCents: Int
    /// The value stated directly in the output, in integer cents (for example the stated total).
    public let actualCents: Int
    /// How many cents `expectedCents` and `actualCents` are allowed to differ by and still pass.
    public let toleranceCents: Int
    /// True when `expectedCents` and `actualCents` differ by no more than `toleranceCents`.
    public let passed: Bool

    public init(description: String, expectedCents: Int, actualCents: Int, toleranceCents: Int, passed: Bool) {
        self.description = description
        self.expectedCents = expectedCents
        self.actualCents = actualCents
        self.toleranceCents = toleranceCents
        self.passed = passed
    }

    private enum CodingKeys: String, CodingKey {
        case description
        case expectedCents
        case actualCents
        case toleranceCents
        case passed
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.description = try container.decode(String.self, forKey: .description)
        self.expectedCents = try container.decode(Int.self, forKey: .expectedCents)
        self.actualCents = try container.decode(Int.self, forKey: .actualCents)
        self.toleranceCents = try container.decode(Int.self, forKey: .toleranceCents)
        self.passed = try container.decode(Bool.self, forKey: .passed)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(description, forKey: .description)
        try container.encode(expectedCents, forKey: .expectedCents)
        try container.encode(actualCents, forKey: .actualCents)
        try container.encode(toleranceCents, forKey: .toleranceCents)
        try container.encode(passed, forKey: .passed)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
    }
}
