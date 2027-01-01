// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughRoomStatusAction.schema.json

import Foundation

/// The model's own read of how covered this room is, shown to the user as a coverage line (for example "Mostly covered - still to check: closet, under the bed"). At most one per step is meaningful; emit it whenever the picture has changed enough to be worth updating.
public struct WalkthroughRoomStatusAction: Codable, Hashable, Sendable {
    /// Discriminator; always "room_status".
    public let type: String
    /// How covered this room looks so far, from "just_started" to "complete".
    public let coverage: WalkthroughRoomStatusActionCoverage
    /// Areas that likely still need a look, in plain words (for example "closet", "under the bed"). Empty when coverage is "complete" or nothing specific remains.
    public let remainingAreas: [String]
    /// A one-line summary of where things stand, in plain words the user will see.
    public let summary: String

    public init(type: String, coverage: WalkthroughRoomStatusActionCoverage, remainingAreas: [String], summary: String) {
        self.type = type
        self.coverage = coverage
        self.remainingAreas = remainingAreas
        self.summary = summary
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case coverage
        case remainingAreas
        case summary
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        self.coverage = try container.decode(WalkthroughRoomStatusActionCoverage.self, forKey: .coverage)
        self.remainingAreas = try container.decode([String].self, forKey: .remainingAreas)
        self.summary = try container.decode(String.self, forKey: .summary)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(coverage, forKey: .coverage)
        try container.encode(remainingAreas, forKey: .remainingAreas)
        try container.encode(summary, forKey: .summary)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.coverage
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/coverage")
            }
        }
        do {
            let v0 = self.remainingAreas
            if v0.count > 8 {
                throw ValidationError(pointer: "/remainingAreas", keyword: "maxItems", message: "expected at most 8 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    if v1.count < 1 {
                        throw ValidationError(pointer: "/remainingAreas" + "/\(i1)", keyword: "minLength", message: "expected at least 1 character(s), got \(v1.count)")
                    }
                    if v1.count > 80 {
                        throw ValidationError(pointer: "/remainingAreas" + "/\(i1)", keyword: "maxLength", message: "expected at most 80 character(s), got \(v1.count)")
                    }
                }
            }
        }
        do {
            let v0 = self.summary
            if v0.count < 1 {
                throw ValidationError(pointer: "/summary", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 200 {
                throw ValidationError(pointer: "/summary", keyword: "maxLength", message: "expected at most 200 character(s), got \(v0.count)")
            }
        }
    }
}
