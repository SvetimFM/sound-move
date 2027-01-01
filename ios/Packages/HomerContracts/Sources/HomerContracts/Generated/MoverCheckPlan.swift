// GENERATED FILE - do not edit.
// Source: schemas/ai/MoverCheckPlan.schema.json

import Foundation

/// What the model returns after reading a mover's paperwork: passages to stop at, and steps it would like taken. A proposal only.
public struct MoverCheckPlan: Codable, Hashable, Sendable {
    /// Flagged passages, most serious first. Empty when nothing stands out.
    public let flags: [MoverFlag]
    /// Steps to ask for, in order. Look up the registration first whenever the paperwork shows a USDOT number.
    public let requests: [MoverStepRequest]

    public init(flags: [MoverFlag], requests: [MoverStepRequest]) {
        self.flags = flags
        self.requests = requests
    }

    private enum CodingKeys: String, CodingKey {
        case flags
        case requests
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.flags = try container.decode([MoverFlag].self, forKey: .flags)
        self.requests = try container.decode([MoverStepRequest].self, forKey: .requests)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(flags, forKey: .flags)
        try container.encode(requests, forKey: .requests)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.flags
            if v0.count > 12 {
                throw ValidationError(pointer: "/flags", keyword: "maxItems", message: "expected at most 12 item(s), got \(v0.count)")
            }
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
        do {
            let v0 = self.requests
            if v0.count > 8 {
                throw ValidationError(pointer: "/requests", keyword: "maxItems", message: "expected at most 8 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/requests" + "/\(i1)")
                    }
                }
            }
        }
    }
}
