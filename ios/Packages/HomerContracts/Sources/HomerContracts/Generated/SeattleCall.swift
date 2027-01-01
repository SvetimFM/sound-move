// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleCall.schema.json

import Foundation

/// Recorded results of independent company inquiries. No phone numbers.
public struct SeattleCall: Codable, Hashable, Sendable {
    /// Check in the enclosed move.
    public let checkId: UUID
    /// Resident observations for the checked company.
    public let inquiry: CompanyInquiry

    public init(checkId: UUID, inquiry: CompanyInquiry) {
        self.checkId = checkId
        self.inquiry = inquiry
    }

    private enum CodingKeys: String, CodingKey {
        case checkId
        case inquiry
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let checkIdString = try container.decode(String.self, forKey: .checkId)
        guard let checkIdValue = UUID(uuidString: checkIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .checkId, in: container, debugDescription: "Invalid UUID string for checkId")
        }
        self.checkId = checkIdValue
        self.inquiry = try container.decode(CompanyInquiry.self, forKey: .inquiry)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(checkId.uuidString.lowercased(), forKey: .checkId)
        try container.encode(inquiry, forKey: .inquiry)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.inquiry
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/inquiry")
            }
        }
    }
}
