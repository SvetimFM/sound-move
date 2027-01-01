// GENERATED FILE - do not edit.
// Source: schemas/gateway/WalkthroughVerificationReport.schema.json

import Foundation

/// The deterministic checks run on a walkthrough_step response: which of the model's own raw actions were rejected for a hard structural or safety reason (and why - diagnostic, since the action itself is gone from `output.actions`), and which soft plausibility flags are attached to the actions that were kept, for the app to show at review (ADR-0009: "the harness checks structure, not judgment").
public struct WalkthroughVerificationReport: Codable, Hashable, Sendable {
    /// Hard checks that failed, each naming the model's own raw action index it removed: a bad frame or box reference, an unresolvable `refines`, an inferred item with no reason, (ADR-0009's provenance invariant) a "seen" item with no frame, a `ref`/`id`/`refines`/`aboutRef` that looks like it carries a secret value, or an `ask_user`/`guide` that asks for or steers toward a restricted target (an access code, PIN, password, keypad, mail, a document, an ID or a screen).
    public let rejectedActions: [WalkthroughCheck]
    /// Soft plausibility flags attached to a kept action: volume or weight far outside the category prior, a quantity that jumps sharply on a `refines`, or a low-confidence "seen" item. Never a reason to drop the action.
    public let flags: [WalkthroughCheck]

    public init(rejectedActions: [WalkthroughCheck], flags: [WalkthroughCheck]) {
        self.rejectedActions = rejectedActions
        self.flags = flags
    }

    private enum CodingKeys: String, CodingKey {
        case rejectedActions
        case flags
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.rejectedActions = try container.decode([WalkthroughCheck].self, forKey: .rejectedActions)
        self.flags = try container.decode([WalkthroughCheck].self, forKey: .flags)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(rejectedActions, forKey: .rejectedActions)
        try container.encode(flags, forKey: .flags)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.rejectedActions
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/rejectedActions" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.flags
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/flags" + "/\(i1)")
                    }
                }
            }
        }
    }
}
