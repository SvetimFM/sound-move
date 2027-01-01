// GENERATED FILE - do not edit.
// Source: schemas/common/Money.schema.json

import Foundation

/// An exact amount of currency. Always integer cents, never a floating-point amount, so arithmetic (summing line items, comparing totals) is exact.
public struct Money: Codable, Hashable, Sendable {
    /// The amount in minor units (cents for USD). Can be negative for a credit or refund.
    public let amountCents: Int
    /// The ISO 4217 currency code, three uppercase letters (for example "USD").
    public let currency: String

    public init(amountCents: Int, currency: String) {
        self.amountCents = amountCents
        self.currency = currency
    }

    private enum CodingKeys: String, CodingKey {
        case amountCents
        case currency
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.amountCents = try container.decode(Int.self, forKey: .amountCents)
        self.currency = try container.decode(String.self, forKey: .currency)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(amountCents, forKey: .amountCents)
        try container.encode(currency, forKey: .currency)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.currency
            if v0.range(of: "^[A-Z]{3}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/currency", keyword: "pattern", message: "does not match pattern " + "^[A-Z]{3}$")
            }
        }
    }
}
