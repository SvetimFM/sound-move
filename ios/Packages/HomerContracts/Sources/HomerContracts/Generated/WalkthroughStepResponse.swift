// GENERATED FILE - do not edit.
// Source: schemas/gateway/WalkthroughStepResponse.schema.json

import Foundation

/// The gateway's response envelope for POST /v1/tasks/walkthrough_step: the step's actions (hard-checked and redacted), the verification report, and every router candidate attempt made.
public struct WalkthroughStepResponse: Codable, Hashable, Sendable {
    /// The step's actions, after hard structural checks have removed any that failed and class E redaction has run over every free-text field.
    public let output: WalkthroughStepOutput
    /// The checks run on the model's raw output: which actions were rejected and why, and which soft flags are attached to the actions that were kept.
    public let verification: WalkthroughVerificationReport
    /// Every router candidate attempt made while producing this result, in the order they were tried.
    public let attempts: [GatewayAttempt]

    public init(output: WalkthroughStepOutput, verification: WalkthroughVerificationReport, attempts: [GatewayAttempt]) {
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
        self.output = try container.decode(WalkthroughStepOutput.self, forKey: .output)
        self.verification = try container.decode(WalkthroughVerificationReport.self, forKey: .verification)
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
