// GENERATED FILE - do not edit.
// Source: schemas/gateway/MoverStepResult.schema.json

import Foundation

/// What happened to one step the helper asked for.
public struct MoverStepResult: Codable, Hashable, Sendable {
    /// The step as the helper asked for it.
    public let request: MoverStepRequest
    /// `done` means Swytchcode allowed it and it ran. `blocked` means a rule stopped it before anything left. `drafted` means it was allowed but is left for the person to send. `failed` means it was allowed and the other side did not answer.
    public let status: MoverStepResultStatus
    /// The Swytchcode rule that stopped it. Null unless blocked.
    public let ruleId: String?
    /// The rule's own short sentence. Null unless blocked.
    public let ruleSays: String?

    public init(request: MoverStepRequest, status: MoverStepResultStatus, ruleId: String?, ruleSays: String?) {
        self.request = request
        self.status = status
        self.ruleId = ruleId
        self.ruleSays = ruleSays
    }

    private enum CodingKeys: String, CodingKey {
        case request
        case status
        case ruleId
        case ruleSays
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.request = try container.decode(MoverStepRequest.self, forKey: .request)
        self.status = try container.decode(MoverStepResultStatus.self, forKey: .status)
        self.ruleId = try container.decodeIfPresent(String.self, forKey: .ruleId)
        self.ruleSays = try container.decodeIfPresent(String.self, forKey: .ruleSays)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(request, forKey: .request)
        try container.encode(status, forKey: .status)
        try container.encode(ruleId, forKey: .ruleId)
        try container.encode(ruleSays, forKey: .ruleSays)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.request
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/request")
            }
        }
        do {
            let v0 = self.status
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/status")
            }
        }
        if let v0 = self.ruleId {
            if v0.range(of: "^[a-z0-9-]{3,60}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/ruleId", keyword: "pattern", message: "does not match pattern " + "^[a-z0-9-]{3,60}$")
            }
        }
        if let v0 = self.ruleSays {
            if v0.count < 1 {
                throw ValidationError(pointer: "/ruleSays", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 200 {
                throw ValidationError(pointer: "/ruleSays", keyword: "maxLength", message: "expected at most 200 character(s), got \(v0.count)")
            }
        }
    }
}
