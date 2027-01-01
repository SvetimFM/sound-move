// GENERATED FILE - do not edit.
// Source: schemas/events/VendorVerified.schema.json

import Foundation

/// A quote's vendor was looked up against FMCSA by USDOT or MC number (docs/briefs/phase-1d-wiring.md deliverable 1: 'look it up once per vendor and commit vendor.verified with the VendorRegistration and external_api provenance'). Lives on the quote's own document stream, like quote.extracted - one document has at most one quote, and so at most one vendor to verify. At most one of these is ever committed per document: looked up once, not re-checked on every recompute.
public struct VendorVerified: Codable, Hashable, Sendable {
    /// Discriminator; always "vendor.verified".
    public let type: String
    /// The document whose quote this vendor belongs to.
    public let documentId: UUID
    /// The vendor's FMCSA federal registration, as looked up.
    public let registration: VendorRegistration

    public init(type: String, documentId: UUID, registration: VendorRegistration) {
        self.type = type
        self.documentId = documentId
        self.registration = registration
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case documentId
        case registration
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let documentIdString = try container.decode(String.self, forKey: .documentId)
        guard let documentIdValue = UUID(uuidString: documentIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .documentId, in: container, debugDescription: "Invalid UUID string for documentId")
        }
        self.documentId = documentIdValue
        self.registration = try container.decode(VendorRegistration.self, forKey: .registration)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(documentId.uuidString.lowercased(), forKey: .documentId)
        try container.encode(registration, forKey: .registration)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.registration
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/registration")
            }
        }
    }
}
