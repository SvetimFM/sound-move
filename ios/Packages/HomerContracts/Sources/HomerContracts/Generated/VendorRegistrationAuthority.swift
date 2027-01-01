// GENERATED FILE - do not edit.
// Source: schemas/common/VendorRegistrationAuthority.schema.json

import Foundation

/// One kind of FMCSA operating authority a carrier or broker may hold, and its current status (docs/glossary.md, US moving terms: Carrier, Broker). A VendorRegistration always lists exactly one entry per kind, so the app can always find a given kind directly instead of searching for its absence.
public struct VendorRegistrationAuthority: Codable, Hashable, Sendable {
    /// `carrier_common` and `carrier_contract` are the two forms of for-hire motor carrier authority; `broker` is household-goods broker authority. A mover needs carrier_common or carrier_contract authority to transport goods itself, or broker authority to arrange the move through another carrier (docs/glossary.md: Carrier, Broker).
    public let kind: VendorRegistrationAuthorityKind
    /// `active` means currently authorized. `inactive` means revoked, suspended, or otherwise no longer in effect. `pending` means an application is in progress. `none` means FMCSA has no record of this authority kind for this carrier at all. `unknown` means FMCSA returned a status value this client doesn't recognize - the upstream vocabulary for this field is not fully documented (packages/fmcsa/src/mapping.ts's module note), so an unrecognized value is reported as unknown rather than guessed at as `none` (fix round 1, correctness item 1).
    public let status: VendorRegistrationAuthorityStatus

    public init(kind: VendorRegistrationAuthorityKind, status: VendorRegistrationAuthorityStatus) {
        self.kind = kind
        self.status = status
    }

    private enum CodingKeys: String, CodingKey {
        case kind
        case status
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.kind = try container.decode(VendorRegistrationAuthorityKind.self, forKey: .kind)
        self.status = try container.decode(VendorRegistrationAuthorityStatus.self, forKey: .status)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        try container.encode(status, forKey: .status)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.kind
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/kind")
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
    }
}
