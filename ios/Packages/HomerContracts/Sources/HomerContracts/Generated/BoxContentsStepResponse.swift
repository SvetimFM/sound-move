// GENERATED FILE - do not edit.
// Source: schemas/gateway/BoxContentsStepResponse.schema.json

import Foundation

/// Response for one box_contents_step request after validation and redaction.
public struct BoxContentsStepResponse: Codable, Hashable, Sendable {
    /// Surviving suggestions.
    public let output: BoxContentsStepOutput
    /// Deterministic review results.
    public let verification: BoxContentsReport
    /// Usage metadata.
    public let attempts: [GatewayAttempt]

    public init(output: BoxContentsStepOutput, verification: BoxContentsReport, attempts: [GatewayAttempt]) {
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
        self.output = try container.decode(BoxContentsStepOutput.self, forKey: .output)
        self.verification = try container.decode(BoxContentsReport.self, forKey: .verification)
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
            if v0.count > 12 {
                throw ValidationError(pointer: "/attempts", keyword: "maxItems", message: "expected at most 12 item(s), got \(v0.count)")
            }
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
