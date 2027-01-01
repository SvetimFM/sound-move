// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleContact.schema.json

import Foundation

/// Manual follow-up log. No sent message, receipt, phone number, request text or authority claim.
public struct SeattleContact: Codable, Hashable, Sendable {
    /// Unique identity within this portable file.
    public let id: UUID
    /// Household-reported time to millisecond precision.
    public let occurredAt: Date
    /// Prospective business.
    public let leadId: UUID
    /// Activity the resident recorded.
    public let kind: SeattleContactKind
    /// Route at the time of contact.
    public let route: SeattleContactRoute
    /// Day chosen for a survey.
    public let surveyOn: CalendarDate?
    /// Optional reminder to follow up.
    public let followUpOn: CalendarDate?

    public init(id: UUID, occurredAt: Date, leadId: UUID, kind: SeattleContactKind, route: SeattleContactRoute, surveyOn: CalendarDate?, followUpOn: CalendarDate?) {
        self.id = id
        self.occurredAt = occurredAt
        self.leadId = leadId
        self.kind = kind
        self.route = route
        self.surveyOn = surveyOn
        self.followUpOn = followUpOn
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case occurredAt
        case leadId
        case kind
        case route
        case surveyOn
        case followUpOn
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let idString = try container.decode(String.self, forKey: .id)
        guard let idValue = UUID(uuidString: idString) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: container, debugDescription: "Invalid UUID string for id")
        }
        self.id = idValue
        self.occurredAt = try container.decode(Date.self, forKey: .occurredAt)
        let leadIdString = try container.decode(String.self, forKey: .leadId)
        guard let leadIdValue = UUID(uuidString: leadIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .leadId, in: container, debugDescription: "Invalid UUID string for leadId")
        }
        self.leadId = leadIdValue
        self.kind = try container.decode(SeattleContactKind.self, forKey: .kind)
        self.route = try container.decode(SeattleContactRoute.self, forKey: .route)
        self.surveyOn = try container.decodeIfPresent(CalendarDate.self, forKey: .surveyOn)
        self.followUpOn = try container.decodeIfPresent(CalendarDate.self, forKey: .followUpOn)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(occurredAt, forKey: .occurredAt)
        try container.encode(leadId.uuidString.lowercased(), forKey: .leadId)
        try container.encode(kind, forKey: .kind)
        try container.encode(route, forKey: .route)
        try container.encode(surveyOn, forKey: .surveyOn)
        try container.encode(followUpOn, forKey: .followUpOn)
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
            let v0 = self.route
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/route")
            }
        }
    }
}
