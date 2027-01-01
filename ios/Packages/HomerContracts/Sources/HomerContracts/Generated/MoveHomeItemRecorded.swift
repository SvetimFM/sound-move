// GENERATED FILE - do not edit.
// Source: schemas/events/MoveHomeItemRecorded.schema.json

import Foundation

/// Private details for a delivered item or an item added after move-in. Corrections replace the whole card.
public struct MoveHomeItemRecorded: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// Received inventory line or an independent destination item.
    public let itemId: UUID
    /// Room in the new home. Otherwise use the room on the original inventory.
    public let roomLabel: String?
    /// Manufacturer as written on the product.
    public let manufacturer: String?
    /// Model number or name.
    public let model: String?
    /// User-supplied serial number. Private unless specifically requested.
    public let serial: String?
    /// Purchase day as provided by the resident.
    public let purchasedOn: CalendarDate?
    /// Purchase price if known.
    public let paid: Money?
    /// Private receipt reference or location, no account numbers.
    public let receipt: String?
    /// Last day of warranty as supplied by the user.
    public let warrantyEndsOn: CalendarDate?
    /// Date the resident wants to check or service this item.
    public let careOn: CalendarDate?
    /// Private maintenance note.
    public let careNote: String?
    /// First card in this private history. Null on an original or legacy card.
    public let seriesId: UUID?
    /// Earlier versions reviewed together. Null on a card written before version tracking.
    public let previousIds: [UUID]?
    /// Resident-selected months between planned visits, starting from actual work. Requires a next service date.
    public let intervalMonths: Int?

    public init(type: String, moveId: UUID, itemId: UUID, roomLabel: String?, manufacturer: String?, model: String?, serial: String?, purchasedOn: CalendarDate?, paid: Money?, receipt: String?, warrantyEndsOn: CalendarDate?, careOn: CalendarDate?, careNote: String?, seriesId: UUID?, previousIds: [UUID]?, intervalMonths: Int?) {
        self.type = type
        self.moveId = moveId
        self.itemId = itemId
        self.roomLabel = roomLabel
        self.manufacturer = manufacturer
        self.model = model
        self.serial = serial
        self.purchasedOn = purchasedOn
        self.paid = paid
        self.receipt = receipt
        self.warrantyEndsOn = warrantyEndsOn
        self.careOn = careOn
        self.careNote = careNote
        self.seriesId = seriesId
        self.previousIds = previousIds
        self.intervalMonths = intervalMonths
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case itemId
        case roomLabel
        case manufacturer
        case model
        case serial
        case purchasedOn
        case paid
        case receipt
        case warrantyEndsOn
        case careOn
        case careNote
        case seriesId
        case previousIds
        case intervalMonths
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        let itemIdString = try container.decode(String.self, forKey: .itemId)
        guard let itemIdValue = UUID(uuidString: itemIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .itemId, in: container, debugDescription: "Invalid UUID string for itemId")
        }
        self.itemId = itemIdValue
        self.roomLabel = try container.decodeIfPresent(String.self, forKey: .roomLabel)
        self.manufacturer = try container.decodeIfPresent(String.self, forKey: .manufacturer)
        self.model = try container.decodeIfPresent(String.self, forKey: .model)
        self.serial = try container.decodeIfPresent(String.self, forKey: .serial)
        self.purchasedOn = try container.decodeIfPresent(CalendarDate.self, forKey: .purchasedOn)
        self.paid = try container.decodeIfPresent(Money.self, forKey: .paid)
        self.receipt = try container.decodeIfPresent(String.self, forKey: .receipt)
        self.warrantyEndsOn = try container.decodeIfPresent(CalendarDate.self, forKey: .warrantyEndsOn)
        self.careOn = try container.decodeIfPresent(CalendarDate.self, forKey: .careOn)
        self.careNote = try container.decodeIfPresent(String.self, forKey: .careNote)
        if let seriesIdString = try container.decodeIfPresent(String.self, forKey: .seriesId) {
            guard let seriesIdValue = UUID(uuidString: seriesIdString) else {
                throw DecodingError.dataCorruptedError(forKey: .seriesId, in: container, debugDescription: "Invalid UUID string for seriesId")
            }
            self.seriesId = seriesIdValue
        } else {
            self.seriesId = nil
        }
        self.previousIds = try container.decodeIfPresent([UUID].self, forKey: .previousIds)
        self.intervalMonths = try container.decodeIfPresent(Int.self, forKey: .intervalMonths)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(itemId.uuidString.lowercased(), forKey: .itemId)
        try container.encode(roomLabel, forKey: .roomLabel)
        try container.encode(manufacturer, forKey: .manufacturer)
        try container.encode(model, forKey: .model)
        try container.encode(serial, forKey: .serial)
        try container.encode(purchasedOn, forKey: .purchasedOn)
        try container.encode(paid, forKey: .paid)
        try container.encode(receipt, forKey: .receipt)
        try container.encode(warrantyEndsOn, forKey: .warrantyEndsOn)
        try container.encode(careOn, forKey: .careOn)
        try container.encode(careNote, forKey: .careNote)
        try container.encode(seriesId?.uuidString.lowercased(), forKey: .seriesId)
        try container.encode(previousIds?.map { value0 in value0.uuidString.lowercased() }, forKey: .previousIds)
        try container.encode(intervalMonths, forKey: .intervalMonths)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        if let v0 = self.roomLabel {
            if v0.count < 1 {
                throw ValidationError(pointer: "/roomLabel", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 80 {
                throw ValidationError(pointer: "/roomLabel", keyword: "maxLength", message: "expected at most 80 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.manufacturer {
            if v0.count < 1 {
                throw ValidationError(pointer: "/manufacturer", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 100 {
                throw ValidationError(pointer: "/manufacturer", keyword: "maxLength", message: "expected at most 100 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.model {
            if v0.count < 1 {
                throw ValidationError(pointer: "/model", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 100 {
                throw ValidationError(pointer: "/model", keyword: "maxLength", message: "expected at most 100 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.serial {
            if v0.count < 1 {
                throw ValidationError(pointer: "/serial", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 100 {
                throw ValidationError(pointer: "/serial", keyword: "maxLength", message: "expected at most 100 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.paid {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/paid")
            }
        }
        if let v0 = self.receipt {
            if v0.count < 1 {
                throw ValidationError(pointer: "/receipt", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 160 {
                throw ValidationError(pointer: "/receipt", keyword: "maxLength", message: "expected at most 160 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.careNote {
            if v0.count < 1 {
                throw ValidationError(pointer: "/careNote", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 300 {
                throw ValidationError(pointer: "/careNote", keyword: "maxLength", message: "expected at most 300 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.previousIds {
            if v0.count > 3000 {
                throw ValidationError(pointer: "/previousIds", keyword: "maxItems", message: "expected at most 3000 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/previousIds", keyword: "uniqueItems", message: "items must be unique")
            }
        }
        if let v0 = self.intervalMonths {
            if v0 < 1 {
                throw ValidationError(pointer: "/intervalMonths", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 120 {
                throw ValidationError(pointer: "/intervalMonths", keyword: "maximum", message: "must be <= 120, got \(v0)")
            }
        }
    }
}
