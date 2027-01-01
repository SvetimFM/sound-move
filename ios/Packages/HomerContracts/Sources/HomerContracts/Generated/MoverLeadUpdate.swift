// GENERATED FILE - do not edit.
// Source: schemas/events/MoverLeadUpdate.schema.json

import Foundation

/// A confirmed contact, survey, follow-up or decision. Opening a draft or the share sheet cannot create this event.
public struct MoverLeadUpdate: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// Original prospect entry.
    public let leadId: UUID
    /// Exact company details reviewed.
    public let profileId: UUID
    /// The current versions shown for this choice. Concurrent changes remain separate until reviewed together.
    public let previousIds: [UUID]
    /// Route in effect during this review.
    public let route: MoverLeadUpdateRoute
    /// What the resident says happened.
    public let kind: MoverLeadUpdateKind
    /// Confirmed survey date, only for a survey.
    public let surveyOn: CalendarDate?
    /// Optional reminder chosen by the resident.
    public let followUpOn: CalendarDate?
    /// On a confirmed request, a local fingerprint of the inquiry's shared scope for comparing later changes.
    public let scopeMark: String?
    /// Optional groups confirmed in a request, recorded without their contents.
    public let included: [MoverLeadUpdateIncluded]

    public init(type: String, moveId: UUID, leadId: UUID, profileId: UUID, previousIds: [UUID], route: MoverLeadUpdateRoute, kind: MoverLeadUpdateKind, surveyOn: CalendarDate?, followUpOn: CalendarDate?, scopeMark: String?, included: [MoverLeadUpdateIncluded]) {
        self.type = type
        self.moveId = moveId
        self.leadId = leadId
        self.profileId = profileId
        self.previousIds = previousIds
        self.route = route
        self.kind = kind
        self.surveyOn = surveyOn
        self.followUpOn = followUpOn
        self.scopeMark = scopeMark
        self.included = included
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case leadId
        case profileId
        case previousIds
        case route
        case kind
        case surveyOn
        case followUpOn
        case scopeMark
        case included
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        let leadIdString = try container.decode(String.self, forKey: .leadId)
        guard let leadIdValue = UUID(uuidString: leadIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .leadId, in: container, debugDescription: "Invalid UUID string for leadId")
        }
        self.leadId = leadIdValue
        let profileIdString = try container.decode(String.self, forKey: .profileId)
        guard let profileIdValue = UUID(uuidString: profileIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .profileId, in: container, debugDescription: "Invalid UUID string for profileId")
        }
        self.profileId = profileIdValue
        self.previousIds = try container.decode([UUID].self, forKey: .previousIds)
        self.route = try container.decode(MoverLeadUpdateRoute.self, forKey: .route)
        self.kind = try container.decode(MoverLeadUpdateKind.self, forKey: .kind)
        self.surveyOn = try container.decodeIfPresent(CalendarDate.self, forKey: .surveyOn)
        self.followUpOn = try container.decodeIfPresent(CalendarDate.self, forKey: .followUpOn)
        self.scopeMark = try container.decodeIfPresent(String.self, forKey: .scopeMark)
        self.included = try container.decode([MoverLeadUpdateIncluded].self, forKey: .included)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(leadId.uuidString.lowercased(), forKey: .leadId)
        try container.encode(profileId.uuidString.lowercased(), forKey: .profileId)
        try container.encode(previousIds.map { value0 in value0.uuidString.lowercased() }, forKey: .previousIds)
        try container.encode(route, forKey: .route)
        try container.encode(kind, forKey: .kind)
        try container.encode(surveyOn, forKey: .surveyOn)
        try container.encode(followUpOn, forKey: .followUpOn)
        try container.encode(scopeMark, forKey: .scopeMark)
        try container.encode(included, forKey: .included)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.previousIds
            if v0.count > 3000 {
                throw ValidationError(pointer: "/previousIds", keyword: "maxItems", message: "expected at most 3000 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/previousIds", keyword: "uniqueItems", message: "items must be unique")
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
        do {
            let v0 = self.kind
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/kind")
            }
        }
        if let v0 = self.scopeMark {
            if v0.range(of: "^[a-f0-9]{64}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/scopeMark", keyword: "pattern", message: "does not match pattern " + "^[a-f0-9]{64}$")
            }
        }
        do {
            let v0 = self.included
            if v0.count > 5 {
                throw ValidationError(pointer: "/included", keyword: "maxItems", message: "expected at most 5 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/included", keyword: "uniqueItems", message: "items must be unique")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/included" + "/\(i1)")
                    }
                }
            }
        }
    }
}
