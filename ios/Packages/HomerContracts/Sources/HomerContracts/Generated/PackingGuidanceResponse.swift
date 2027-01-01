// GENERATED FILE - do not edit.
// Source: schemas/gateway/PackingGuidanceResponse.schema.json

import Foundation

/// The gateway's response envelope for POST /v1/tasks/packing_guidance: the verified output, its verification report, and every router candidate attempt made. `verification` is always empty - there is no document or photo text to check spans against - but kept for the same envelope shape every other task route returns.
public struct PackingGuidanceResponse: Codable, Hashable, Sendable {
    /// The item's packing guidance cards.
    public let output: PackingGuidanceOutput
    /// Always empty for this task (no spans, arithmetic or dates to check).
    public let verification: VerificationReport
    /// Every router candidate attempt made while producing this result, in the order they were tried.
    public let attempts: [GatewayAttempt]

    public init(output: PackingGuidanceOutput, verification: VerificationReport, attempts: [GatewayAttempt]) {
        self.output = output
        self.verification = verification
        self.attempts = attempts
    }

    private enum CodingKeys: String, CodingKey {
        case output
        case verification
        case attempts
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.output = try container.decode(PackingGuidanceOutput.self, forKey: .output)
        self.verification = try container.decode(VerificationReport.self, forKey: .verification)
        self.attempts = try container.decode([GatewayAttempt].self, forKey: .attempts)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(output, forKey: .output)
        try container.encode(verification, forKey: .verification)
        try container.encode(attempts, forKey: .attempts)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.output
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/output")
            }
        }
        do {
            let v0 = self.verification
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/verification")
            }
        }
        do {
            let v0 = self.attempts
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/attempts" + "/\(i1)")
                    }
                }
            }
        }
    }
}
