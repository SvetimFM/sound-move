// GENERATED FILE - do not edit.
// Source: schemas/common/CrewShift.schema.json

import Foundation

/// An independent, editable time log. Replaced and removed marks remain available for private review.
public struct CrewShift: Codable, Hashable, Sendable {
    /// Part of the job this log covers.
    public let part: CrewShiftPart
    /// The reviewed, non-proposed offer version, when chosen.
    public let offerId: UUID?
    /// One chronological list of starts and an optional finish.
    public let marks: [CrewStamp]
    /// Prior readings kept in correction order.
    public let retired: [CrewStamp]
    /// Only terms and figures the resident entered.
    public let bill: CrewBill

    public init(part: CrewShiftPart, offerId: UUID?, marks: [CrewStamp], retired: [CrewStamp], bill: CrewBill) {
        self.part = part
        self.offerId = offerId
        self.marks = marks
        self.retired = retired
        self.bill = bill
    }

    private enum CodingKeys: String, CodingKey {
        case part
        case offerId
        case marks
        case retired
        case bill
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.part = try container.decode(CrewShiftPart.self, forKey: .part)
        if let offerIdString = try container.decodeIfPresent(String.self, forKey: .offerId) {
            guard let offerIdValue = UUID(uuidString: offerIdString) else {
                throw DecodingError.dataCorruptedError(forKey: .offerId, in: container, debugDescription: "Invalid UUID string for offerId")
            }
            self.offerId = offerIdValue
        } else {
            self.offerId = nil
        }
        self.marks = try container.decode([CrewStamp].self, forKey: .marks)
        self.retired = try container.decode([CrewStamp].self, forKey: .retired)
        self.bill = try container.decode(CrewBill.self, forKey: .bill)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(part, forKey: .part)
        try container.encode(offerId?.uuidString.lowercased(), forKey: .offerId)
        try container.encode(marks, forKey: .marks)
        try container.encode(retired, forKey: .retired)
        try container.encode(bill, forKey: .bill)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.part
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/part")
            }
        }
        do {
            let v0 = self.marks
            if v0.count < 1 {
                throw ValidationError(pointer: "/marks", keyword: "minItems", message: "expected at least 1 item(s), got \(v0.count)")
            }
            if v0.count > 64 {
                throw ValidationError(pointer: "/marks", keyword: "maxItems", message: "expected at most 64 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/marks" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.retired
            if v0.count < 0 {
                throw ValidationError(pointer: "/retired", keyword: "minItems", message: "expected at least 0 item(s), got \(v0.count)")
            }
            if v0.count > 64 {
                throw ValidationError(pointer: "/retired", keyword: "maxItems", message: "expected at most 64 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/retired" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.bill
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/bill")
            }
        }
    }
}
