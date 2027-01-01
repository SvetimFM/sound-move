// GENERATED FILE - do not edit.
// Source: schemas/gateway/BoxContentsReport.schema.json

import Foundation

/// Counts rejected actions without returning their text. Warnings require user review.
public struct BoxContentsReport: Codable, Hashable, Sendable {
    /// Number of omitted actions.
    public let rejectedCount: Int
    /// Concise review hints.
    public let warnings: [String]

    public init(rejectedCount: Int, warnings: [String]) {
        self.rejectedCount = rejectedCount
        self.warnings = warnings
    }

    private enum CodingKeys: String, CodingKey {
        case rejectedCount
        case warnings
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.rejectedCount = try container.decode(Int.self, forKey: .rejectedCount)
        self.warnings = try container.decode([String].self, forKey: .warnings)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(rejectedCount, forKey: .rejectedCount)
        try container.encode(warnings, forKey: .warnings)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.rejectedCount
            if v0 < 0 {
                throw ValidationError(pointer: "/rejectedCount", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 60 {
                throw ValidationError(pointer: "/rejectedCount", keyword: "maximum", message: "must be <= 60, got \(v0)")
            }
        }
        do {
            let v0 = self.warnings
            if v0.count > 12 {
                throw ValidationError(pointer: "/warnings", keyword: "maxItems", message: "expected at most 12 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    if v1.count < 1 {
                        throw ValidationError(pointer: "/warnings" + "/\(i1)", keyword: "minLength", message: "expected at least 1 character(s), got \(v1.count)")
                    }
                    if v1.count > 240 {
                        throw ValidationError(pointer: "/warnings" + "/\(i1)", keyword: "maxLength", message: "expected at most 240 character(s), got \(v1.count)")
                    }
                }
            }
        }
    }
}
