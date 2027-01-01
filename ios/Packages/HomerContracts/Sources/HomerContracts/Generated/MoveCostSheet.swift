// GENERATED FILE - do not edit.
// Source: schemas/common/MoveCostSheet.schema.json

import Foundation

/// A resident's separate working budget. No commitments, transfers or deposits are made by saving a worksheet.
public struct MoveCostSheet: Codable, Hashable, Sendable {
    /// Short name for this option. No personal details.
    public let title: String
    /// How the household would move under this option.
    public let method: MoveCostSheetMethod
    /// One written price, when selected. The amount lives on the source.
    public let offerId: UUID?
    /// Specific versions of active service reservations to include exactly once.
    public let reservationIds: [UUID]
    /// Additional entered rates only. Do not repeat the prices already included in selected sources.
    public let lines: [MoveCostLine]
    /// Cost areas the household explicitly reviewed, including bundled and inapplicable costs.
    public let checked: [MoveCostCategory]
    /// Household checked that the work covers the move as planned, without duplicating a charge.
    public let aligned: Bool

    public init(title: String, method: MoveCostSheetMethod, offerId: UUID?, reservationIds: [UUID], lines: [MoveCostLine], checked: [MoveCostCategory], aligned: Bool) {
        self.title = title
        self.method = method
        self.offerId = offerId
        self.reservationIds = reservationIds
        self.lines = lines
        self.checked = checked
        self.aligned = aligned
    }

    private enum CodingKeys: String, CodingKey {
        case title
        case method
        case offerId
        case reservationIds
        case lines
        case checked
        case aligned
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.title = try container.decode(String.self, forKey: .title)
        self.method = try container.decode(MoveCostSheetMethod.self, forKey: .method)
        if let offerIdString = try container.decodeIfPresent(String.self, forKey: .offerId) {
            guard let offerIdValue = UUID(uuidString: offerIdString) else {
                throw DecodingError.dataCorruptedError(forKey: .offerId, in: container, debugDescription: "Invalid UUID string for offerId")
            }
            self.offerId = offerIdValue
        } else {
            self.offerId = nil
        }
        self.reservationIds = try container.decode([UUID].self, forKey: .reservationIds)
        self.lines = try container.decode([MoveCostLine].self, forKey: .lines)
        self.checked = try container.decode([MoveCostCategory].self, forKey: .checked)
        self.aligned = try container.decode(Bool.self, forKey: .aligned)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(title, forKey: .title)
        try container.encode(method, forKey: .method)
        try container.encode(offerId?.uuidString.lowercased(), forKey: .offerId)
        try container.encode(reservationIds.map { value0 in value0.uuidString.lowercased() }, forKey: .reservationIds)
        try container.encode(lines, forKey: .lines)
        try container.encode(checked, forKey: .checked)
        try container.encode(aligned, forKey: .aligned)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.title
            if v0.count < 1 {
                throw ValidationError(pointer: "/title", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 60 {
                throw ValidationError(pointer: "/title", keyword: "maxLength", message: "expected at most 60 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.method
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/method")
            }
        }
        do {
            let v0 = self.reservationIds
            if v0.count > 30 {
                throw ValidationError(pointer: "/reservationIds", keyword: "maxItems", message: "expected at most 30 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/reservationIds", keyword: "uniqueItems", message: "items must be unique")
            }
        }
        do {
            let v0 = self.lines
            if v0.count > 30 {
                throw ValidationError(pointer: "/lines", keyword: "maxItems", message: "expected at most 30 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/lines" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.checked
            if v0.count > 8 {
                throw ValidationError(pointer: "/checked", keyword: "maxItems", message: "expected at most 8 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/checked", keyword: "uniqueItems", message: "items must be unique")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/checked" + "/\(i1)")
                    }
                }
            }
        }
    }
}
