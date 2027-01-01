// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleBooking.schema.json

import Foundation

/// A reservation or reminder, keeping previous versions.
public struct SeattleBooking: Codable, Hashable, Sendable {
    /// Reference valid only inside this file. Never use as an event, stream, or household ID.
    public let id: UUID
    /// Time reported in the file, without server verification.
    public let occurredAt: Date
    /// Kind of reservation or deadline.
    public let kind: SeattleBookingKind
    /// Short user-facing label.
    public let label: String
    /// First calendar day.
    public let startOn: CalendarDate
    /// Last calendar day.
    public let endOn: CalendarDate
    /// An earlier reservation of this kind being replaced. Its history remains available.
    public let supersedesId: UUID?

    public init(id: UUID, occurredAt: Date, kind: SeattleBookingKind, label: String, startOn: CalendarDate, endOn: CalendarDate, supersedesId: UUID?) {
        self.id = id
        self.occurredAt = occurredAt
        self.kind = kind
        self.label = label
        self.startOn = startOn
        self.endOn = endOn
        self.supersedesId = supersedesId
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case occurredAt
        case kind
        case label
        case startOn
        case endOn
        case supersedesId
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let idString = try container.decode(String.self, forKey: .id)
        guard let idValue = UUID(uuidString: idString) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: container, debugDescription: "Invalid UUID string for id")
        }
        self.id = idValue
        self.occurredAt = try container.decode(Date.self, forKey: .occurredAt)
        self.kind = try container.decode(SeattleBookingKind.self, forKey: .kind)
        self.label = try container.decode(String.self, forKey: .label)
        self.startOn = try container.decode(CalendarDate.self, forKey: .startOn)
        self.endOn = try container.decode(CalendarDate.self, forKey: .endOn)
        if let supersedesIdString = try container.decodeIfPresent(String.self, forKey: .supersedesId) {
            guard let supersedesIdValue = UUID(uuidString: supersedesIdString) else {
                throw DecodingError.dataCorruptedError(forKey: .supersedesId, in: container, debugDescription: "Invalid UUID string for supersedesId")
            }
            self.supersedesId = supersedesIdValue
        } else {
            self.supersedesId = nil
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(occurredAt, forKey: .occurredAt)
        try container.encode(kind, forKey: .kind)
        try container.encode(label, forKey: .label)
        try container.encode(startOn, forKey: .startOn)
        try container.encode(endOn, forKey: .endOn)
        try container.encode(supersedesId?.uuidString.lowercased(), forKey: .supersedesId)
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
            let v0 = self.label
            if v0.count < 1 {
                throw ValidationError(pointer: "/label", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 120 {
                throw ValidationError(pointer: "/label", keyword: "maxLength", message: "expected at most 120 character(s), got \(v0.count)")
            }
        }
    }
}
