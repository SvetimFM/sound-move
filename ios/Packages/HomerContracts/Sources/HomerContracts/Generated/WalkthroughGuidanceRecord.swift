// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughGuidanceRecord.schema.json

import Foundation

/// One guidance prompt already given earlier in this session, and what happened to it - sent back on every step so the model never repeats a prompt for the same target once it has been shown. Never nag: if an entry's `outcome` is "done" or "skipped", do not emit another `guide` action with the same `kind` and `target`.
public struct WalkthroughGuidanceRecord: Codable, Hashable, Sendable {
    /// This prompt's id, matching the `id` the original `guide` action was given.
    public let id: String
    /// What kind of look or adjustment this prompt asked for.
    public let kind: WalkthroughGuidanceKind
    /// What the prompt pointed at, in words (for example "the bookshelf").
    public let target: String
    /// "pending" (shown to the user, no response yet), "done" (the user followed it - new frames responding to it are coming or have arrived), or "skipped" (the user declined, or nothing more was offered).
    public let outcome: WalkthroughGuidanceRecordOutcome

    public init(id: String, kind: WalkthroughGuidanceKind, target: String, outcome: WalkthroughGuidanceRecordOutcome) {
        self.id = id
        self.kind = kind
        self.target = target
        self.outcome = outcome
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case kind
        case target
        case outcome
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.kind = try container.decode(WalkthroughGuidanceKind.self, forKey: .kind)
        self.target = try container.decode(String.self, forKey: .target)
        self.outcome = try container.decode(WalkthroughGuidanceRecordOutcome.self, forKey: .outcome)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(kind, forKey: .kind)
        try container.encode(target, forKey: .target)
        try container.encode(outcome, forKey: .outcome)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.id
            if v0.count < 1 {
                throw ValidationError(pointer: "/id", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 64 {
                throw ValidationError(pointer: "/id", keyword: "maxLength", message: "expected at most 64 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.kind
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/kind")
            }
        }
        do {
            let v0 = self.target
            if v0.count < 1 {
                throw ValidationError(pointer: "/target", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 120 {
                throw ValidationError(pointer: "/target", keyword: "maxLength", message: "expected at most 120 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.outcome
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/outcome")
            }
        }
    }
}
