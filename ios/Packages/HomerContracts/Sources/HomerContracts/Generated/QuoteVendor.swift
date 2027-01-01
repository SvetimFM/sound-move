// GENERATED FILE - do not edit.
// Source: schemas/ai/QuoteVendor.schema.json

import Foundation

/// The moving company that issued a quote: its name and regulatory identifiers (docs/glossary.md, US moving terms: USDOT number, MC number), and whether it is the carrier or a broker. Leave `name`, `usdot` or `mcNumber` null when the document does not state them - do not guess or invent an identifier.
public struct QuoteVendor: Codable, Hashable, Sendable {
    /// The vendor's company name. Null when the document does not state it.
    public let name: SourcedText?
    /// The vendor's USDOT number, as printed (digits only or with any punctuation the document uses). Null when the document does not state one.
    public let usdot: SourcedText?
    /// The vendor's MC (motor carrier operating authority) number, as printed. Null when the document does not state one.
    public let mcNumber: SourcedText?
    /// Whether this vendor is the carrier that will move the goods or a broker arranging the move.
    public let role: SourcedVendorRole

    public init(name: SourcedText?, usdot: SourcedText?, mcNumber: SourcedText?, role: SourcedVendorRole) {
        self.name = name
        self.usdot = usdot
        self.mcNumber = mcNumber
        self.role = role
    }

    private enum CodingKeys: String, CodingKey {
        case name
        case usdot
        case mcNumber
        case role
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.name = try container.decodeIfPresent(SourcedText.self, forKey: .name)
        self.usdot = try container.decodeIfPresent(SourcedText.self, forKey: .usdot)
        self.mcNumber = try container.decodeIfPresent(SourcedText.self, forKey: .mcNumber)
        self.role = try container.decode(SourcedVendorRole.self, forKey: .role)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        try container.encode(usdot, forKey: .usdot)
        try container.encode(mcNumber, forKey: .mcNumber)
        try container.encode(role, forKey: .role)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        if let v0 = self.name {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/name")
            }
        }
        if let v0 = self.usdot {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/usdot")
            }
        }
        if let v0 = self.mcNumber {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/mcNumber")
            }
        }
        do {
            let v0 = self.role
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/role")
            }
        }
    }
}
