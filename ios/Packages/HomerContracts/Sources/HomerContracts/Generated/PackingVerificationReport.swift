// GENERATED FILE - do not edit.
// Source: schemas/gateway/PackingVerificationReport.schema.json

import Foundation

/// The deterministic checks run on a plan_packing output after schema validation: structural checks (room/item references resolve) and soft flags (weight over a box type's typical limit, fragile mixed with heavy in one box, an item too large for any box type). This task has no document spans, arithmetic or dates to check, so it uses its own report shape rather than the shared VerificationReport.
public struct PackingVerificationReport: Codable, Hashable, Sendable {
    /// Room-index and item-ref reference checks - one or more per box in PackingPlan.boxes.
    public let structuralChecks: [PackingCheck]
    /// Weight-limit, fragile-mixed-with-heavy and item-too-large flags. Informational only - shown at review, never a rejection (ADR-0009).
    public let softFlags: [PackingCheck]

    public init(structuralChecks: [PackingCheck], softFlags: [PackingCheck]) {
        self.structuralChecks = structuralChecks
        self.softFlags = softFlags
    }

    private enum CodingKeys: String, CodingKey {
        case structuralChecks
        case softFlags
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.structuralChecks = try container.decode([PackingCheck].self, forKey: .structuralChecks)
        self.softFlags = try container.decode([PackingCheck].self, forKey: .softFlags)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(structuralChecks, forKey: .structuralChecks)
        try container.encode(softFlags, forKey: .softFlags)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.structuralChecks
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/structuralChecks" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.softFlags
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/softFlags" + "/\(i1)")
                    }
                }
            }
        }
    }
}
