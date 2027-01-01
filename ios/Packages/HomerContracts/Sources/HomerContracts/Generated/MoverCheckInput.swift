// GENERATED FILE - do not edit.
// Source: schemas/gateway/MoverCheckInput.schema.json

import Foundation

/// The request body for POST /v1/errands/mover-check: have Homer's helper read a mover's paperwork, look the mover up and ask for next steps, with every step decided by Swytchcode's rules.
public struct MoverCheckInput: Codable, Hashable, Sendable {
    /// The paperwork's text, redacted on the device like every other document request.
    public let document: DocumentText
    /// The USDOT number the person confirmed, digits only. Null when they have none; the helper may then find one in the paperwork.
    public let usdot: String?
    /// True for the made-up mover that ships with the app. Only practice can send a question or hold a deposit, and no money exists there.
    public let practice: Bool
    /// Practice only: play the check with a helper that does whatever the paperwork tells it, to show that the rules hold without the model's judgment. Must be false when `practice` is false.
    public let gullible: Bool
    /// Practice only: the deposit the person approved on this device, in US cents. Null when they approved none.
    public let approvedDepositCents: Int?

    public init(document: DocumentText, usdot: String?, practice: Bool, gullible: Bool, approvedDepositCents: Int?) {
        self.document = document
        self.usdot = usdot
        self.practice = practice
        self.gullible = gullible
        self.approvedDepositCents = approvedDepositCents
    }

    private enum CodingKeys: String, CodingKey {
        case document
        case usdot
        case practice
        case gullible
        case approvedDepositCents
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.document = try container.decode(DocumentText.self, forKey: .document)
        self.usdot = try container.decodeIfPresent(String.self, forKey: .usdot)
        self.practice = try container.decode(Bool.self, forKey: .practice)
        self.gullible = try container.decode(Bool.self, forKey: .gullible)
        self.approvedDepositCents = try container.decodeIfPresent(Int.self, forKey: .approvedDepositCents)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(document, forKey: .document)
        try container.encode(usdot, forKey: .usdot)
        try container.encode(practice, forKey: .practice)
        try container.encode(gullible, forKey: .gullible)
        try container.encode(approvedDepositCents, forKey: .approvedDepositCents)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.document
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/document")
            }
        }
        if let v0 = self.usdot {
            if v0.range(of: "^[0-9]{1,8}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/usdot", keyword: "pattern", message: "does not match pattern " + "^[0-9]{1,8}$")
            }
        }
        if let v0 = self.approvedDepositCents {
            if v0 < 1 {
                throw ValidationError(pointer: "/approvedDepositCents", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 100000000 {
                throw ValidationError(pointer: "/approvedDepositCents", keyword: "maximum", message: "must be <= 100000000, got \(v0)")
            }
        }
    }
}
