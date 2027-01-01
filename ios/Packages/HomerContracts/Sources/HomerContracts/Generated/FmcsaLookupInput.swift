// GENERATED FILE - do not edit.
// Source: schemas/gateway/FmcsaLookupInput.schema.json

import Foundation

/// The request body for POST /v1/lookups/fmcsa: looks up a mover's federal registration by USDOT number or MC (motor carrier operating authority) number (docs/glossary.md, US moving terms). Exactly one of `usdot` or `mcNumber` must be non-null - the schema cannot express that cross-field rule on its own (schemas/README.md rule 10 disallows oneOf/not for this), so the route validates it in code and returns 400 when both or neither are given.
public struct FmcsaLookupInput: Codable, Hashable, Sendable {
    /// The carrier's USDOT number, digits only (1-8 digits, no punctuation). Null when looking up by `mcNumber` instead.
    public let usdot: String?
    /// The carrier or broker's MC (motor carrier operating authority) number, digits only (1-8 digits, no "MC-" prefix). Null when looking up by `usdot` instead.
    public let mcNumber: String?

    public init(usdot: String?, mcNumber: String?) {
        self.usdot = usdot
        self.mcNumber = mcNumber
    }

    private enum CodingKeys: String, CodingKey {
        case usdot
        case mcNumber
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.usdot = try container.decodeIfPresent(String.self, forKey: .usdot)
        self.mcNumber = try container.decodeIfPresent(String.self, forKey: .mcNumber)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(usdot, forKey: .usdot)
        try container.encode(mcNumber, forKey: .mcNumber)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        if let v0 = self.usdot {
            if v0.range(of: "^[0-9]{1,8}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/usdot", keyword: "pattern", message: "does not match pattern " + "^[0-9]{1,8}$")
            }
        }
        if let v0 = self.mcNumber {
            if v0.range(of: "^[0-9]{1,8}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/mcNumber", keyword: "pattern", message: "does not match pattern " + "^[0-9]{1,8}$")
            }
        }
    }
}
