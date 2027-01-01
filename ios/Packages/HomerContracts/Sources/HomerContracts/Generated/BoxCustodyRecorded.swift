// GENERATED FILE - do not edit.
// Source: schemas/events/BoxCustodyRecorded.schema.json

import Foundation

/// A box reached one point in its custody chain - packed, loaded, unloaded, delivered or opened (docs/briefs/phase-2d-diy-and-container-moves.md part 2d-2 "Scanning"), recorded by scanning its label (or, in a batch scan, one of several scanned in a row) or by hand. Never carries location: this event (and every other box event) deliberately has no field for GPS or live position, so there is nothing here for the device to leak even by mistake (CLAUDE.md invariant 8, docs/architecture/privacy-and-security.md class E). On the box's own stream, like `box.corrected`. Recording the same custody point again (a box re-opened, or a mis-tap corrected by scanning again) overwrites that point's prior timestamp - custody state is "the latest time each point was reached," not an immutable history of every tap.
public struct BoxCustodyRecorded: Codable, Hashable, Sendable {
    /// Discriminator; always "box.custody_recorded".
    public let type: String
    /// The id of the box whose custody was recorded.
    public let boxId: UUID
    /// Which point in the box's custody chain was reached.
    public let custodyPoint: BoxCustodyPoint
    /// When this custody point was reached, device time.
    public let occurredAt: Date
    /// Who recorded this custody point: the household member themselves, or a hired crew member's scan.
    public let who: BoxCustodyRecordedWho

    public init(type: String, boxId: UUID, custodyPoint: BoxCustodyPoint, occurredAt: Date, who: BoxCustodyRecordedWho) {
        self.type = type
        self.boxId = boxId
        self.custodyPoint = custodyPoint
        self.occurredAt = occurredAt
        self.who = who
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case boxId
        case custodyPoint
        case occurredAt
        case who
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let boxIdString = try container.decode(String.self, forKey: .boxId)
        guard let boxIdValue = UUID(uuidString: boxIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .boxId, in: container, debugDescription: "Invalid UUID string for boxId")
        }
        self.boxId = boxIdValue
        self.custodyPoint = try container.decode(BoxCustodyPoint.self, forKey: .custodyPoint)
        self.occurredAt = try container.decode(Date.self, forKey: .occurredAt)
        self.who = try container.decode(BoxCustodyRecordedWho.self, forKey: .who)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(boxId.uuidString.lowercased(), forKey: .boxId)
        try container.encode(custodyPoint, forKey: .custodyPoint)
        try container.encode(occurredAt, forKey: .occurredAt)
        try container.encode(who, forKey: .who)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.custodyPoint
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/custodyPoint")
            }
        }
        do {
            let v0 = self.who
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/who")
            }
        }
    }
}
