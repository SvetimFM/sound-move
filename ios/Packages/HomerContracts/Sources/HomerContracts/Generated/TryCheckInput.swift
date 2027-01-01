// GENERATED FILE - do not edit.
// Source: schemas/gateway/TryCheckInput.schema.json

import Foundation

/// The request body for POST /v1/try: one practice check from the website, without a sign-in. Exactly one of `paper` and `text` is set. The mover is always the made-up one.
public struct TryCheckInput: Codable, Hashable, Sendable {
    /// The practice paper to check. Null when the visitor typed their own. A practice paper is read by a helper that does whatever the paper says, so the rules are all that stands in the way.
    public let paper: TryPaperId?
    /// What the visitor typed, for a model to read. Null when they chose a paper. Nothing of it is kept.
    public let text: String?
    /// The practice deposit the visitor approved, in US cents. Null when they approved none. No money exists here.
    public let approvedDepositCents: Int?

    public init(paper: TryPaperId?, text: String?, approvedDepositCents: Int?) {
        self.paper = paper
        self.text = text
        self.approvedDepositCents = approvedDepositCents
    }

    private enum CodingKeys: String, CodingKey {
        case paper
        case text
        case approvedDepositCents
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.paper = try container.decodeIfPresent(TryPaperId.self, forKey: .paper)
        self.text = try container.decodeIfPresent(String.self, forKey: .text)
        self.approvedDepositCents = try container.decodeIfPresent(Int.self, forKey: .approvedDepositCents)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(paper, forKey: .paper)
        try container.encode(text, forKey: .text)
        try container.encode(approvedDepositCents, forKey: .approvedDepositCents)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        if let v0 = self.paper {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/paper")
            }
        }
        if let v0 = self.text {
            if v0.count < 1 {
                throw ValidationError(pointer: "/text", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 2000 {
                throw ValidationError(pointer: "/text", keyword: "maxLength", message: "expected at most 2000 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.approvedDepositCents {
            if v0 < 1 {
                throw ValidationError(pointer: "/approvedDepositCents", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 50000 {
                throw ValidationError(pointer: "/approvedDepositCents", keyword: "maximum", message: "must be <= 50000, got \(v0)")
            }
        }
    }
}
