// GENERATED FILE - do not edit.
// Source: schemas/common/CompanyInquiry.schema.json

import Foundation

/// A household member’s independent company check. Records observations only. It does not authenticate a mover.
public struct CompanyInquiry: Codable, Hashable, Sendable {
    /// Role and status the person saw for the relevant household goods service, on the detail page.
    public let authority: CompanyInquiryAuthority
    /// Local comparison of the offered number and the independently sourced number. The digits are never part of this record.
    public let phone: CompanyInquiryPhone
    /// Whether a call to a number obtained independently confirmed this offer and who should receive payment.
    public let callback: CompanyInquiryCallback

    public init(authority: CompanyInquiryAuthority, phone: CompanyInquiryPhone, callback: CompanyInquiryCallback) {
        self.authority = authority
        self.phone = phone
        self.callback = callback
    }

    private enum CodingKeys: String, CodingKey {
        case authority
        case phone
        case callback
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.authority = try container.decode(CompanyInquiryAuthority.self, forKey: .authority)
        self.phone = try container.decode(CompanyInquiryPhone.self, forKey: .phone)
        self.callback = try container.decode(CompanyInquiryCallback.self, forKey: .callback)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(authority, forKey: .authority)
        try container.encode(phone, forKey: .phone)
        try container.encode(callback, forKey: .callback)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.authority
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/authority")
            }
        }
        do {
            let v0 = self.phone
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/phone")
            }
        }
        do {
            let v0 = self.callback
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/callback")
            }
        }
    }
}
