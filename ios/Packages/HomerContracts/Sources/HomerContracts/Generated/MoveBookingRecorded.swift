// GENERATED FILE - do not edit.
// Source: schemas/events/MoveBookingRecorded.schema.json

import Foundation

/// A user-confirmed date commitment or reminder.
public struct MoveBookingRecorded: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// Kind of reservation or deadline.
    public let kind: MoveBookingRecordedKind
    /// Short user-facing label.
    public let label: String
    /// First calendar day.
    public let startOn: CalendarDate
    /// Last calendar day.
    public let endOn: CalendarDate
    /// An earlier reservation of this kind being replaced. Its history remains available.
    public let supersedesId: UUID?

    public init(type: String, moveId: UUID, kind: MoveBookingRecordedKind, label: String, startOn: CalendarDate, endOn: CalendarDate, supersedesId: UUID?) {
        self.type = type
        self.moveId = moveId
        self.kind = kind
        self.label = label
        self.startOn = startOn
        self.endOn = endOn
        self.supersedesId = supersedesId
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case kind
        case label
        case startOn
        case endOn
        case supersedesId
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        self.kind = try container.decode(MoveBookingRecordedKind.self, forKey: .kind)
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
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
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
