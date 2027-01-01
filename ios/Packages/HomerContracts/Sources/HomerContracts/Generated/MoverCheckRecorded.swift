// GENERATED FILE - do not edit.
// Source: schemas/events/MoverCheckRecorded.schema.json

import Foundation

/// A personal record of checking an official source, never an endorsement.
public struct MoverCheckRecorded: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// Offer reviewed.
    public let offerId: UUID
    /// Registry chosen for this route.
    public let source: MoverCheckRecordedSource
    /// What the user found.
    public let result: MoverCheckRecordedResult
    /// Legal name as seen in the registry.
    public let registeredName: String?
    /// Identifier seen in the registry.
    public let registration: String?
    /// Company on the offer, or the named company that takes custody.
    public let subject: MoverCheckRecordedSubject
    /// Independent checks for this party. Null in earlier or imported notes.
    public let inquiry: CompanyInquiry?
    /// Discrepancies for this offer and party reviewed and explicitly resolved in this check. Null for older, imported or non-resolving checks.
    public let resolvedCheckIds: [UUID]?
    /// Comparison of a separate carrier’s written number with its own independent listing. True for equal, false for a recorded difference, null for no comparison including earlier and imported records. The extra transcription is discarded.
    public let carrierNumberMatched: Bool?

    public init(type: String, moveId: UUID, offerId: UUID, source: MoverCheckRecordedSource, result: MoverCheckRecordedResult, registeredName: String?, registration: String?, subject: MoverCheckRecordedSubject, inquiry: CompanyInquiry?, resolvedCheckIds: [UUID]?, carrierNumberMatched: Bool?) {
        self.type = type
        self.moveId = moveId
        self.offerId = offerId
        self.source = source
        self.result = result
        self.registeredName = registeredName
        self.registration = registration
        self.subject = subject
        self.inquiry = inquiry
        self.resolvedCheckIds = resolvedCheckIds
        self.carrierNumberMatched = carrierNumberMatched
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case offerId
        case source
        case result
        case registeredName
        case registration
        case subject
        case inquiry
        case resolvedCheckIds
        case carrierNumberMatched
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        let offerIdString = try container.decode(String.self, forKey: .offerId)
        guard let offerIdValue = UUID(uuidString: offerIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .offerId, in: container, debugDescription: "Invalid UUID string for offerId")
        }
        self.offerId = offerIdValue
        self.source = try container.decode(MoverCheckRecordedSource.self, forKey: .source)
        self.result = try container.decode(MoverCheckRecordedResult.self, forKey: .result)
        self.registeredName = try container.decodeIfPresent(String.self, forKey: .registeredName)
        self.registration = try container.decodeIfPresent(String.self, forKey: .registration)
        self.subject = try container.decode(MoverCheckRecordedSubject.self, forKey: .subject)
        self.inquiry = try container.decodeIfPresent(CompanyInquiry.self, forKey: .inquiry)
        self.resolvedCheckIds = try container.decodeIfPresent([UUID].self, forKey: .resolvedCheckIds)
        self.carrierNumberMatched = try container.decodeIfPresent(Bool.self, forKey: .carrierNumberMatched)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(offerId.uuidString.lowercased(), forKey: .offerId)
        try container.encode(source, forKey: .source)
        try container.encode(result, forKey: .result)
        try container.encode(registeredName, forKey: .registeredName)
        try container.encode(registration, forKey: .registration)
        try container.encode(subject, forKey: .subject)
        try container.encode(inquiry, forKey: .inquiry)
        try container.encode(resolvedCheckIds?.map { value0 in value0.uuidString.lowercased() }, forKey: .resolvedCheckIds)
        try container.encode(carrierNumberMatched, forKey: .carrierNumberMatched)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.source
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/source")
            }
        }
        do {
            let v0 = self.result
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/result")
            }
        }
        if let v0 = self.registeredName {
            if v0.count < 1 {
                throw ValidationError(pointer: "/registeredName", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 160 {
                throw ValidationError(pointer: "/registeredName", keyword: "maxLength", message: "expected at most 160 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.registration {
            if v0.count < 1 {
                throw ValidationError(pointer: "/registration", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 64 {
                throw ValidationError(pointer: "/registration", keyword: "maxLength", message: "expected at most 64 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.subject
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/subject")
            }
        }
        if let v0 = self.inquiry {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/inquiry")
            }
        }
        if let v0 = self.resolvedCheckIds {
            if v0.count < 1 {
                throw ValidationError(pointer: "/resolvedCheckIds", keyword: "minItems", message: "expected at least 1 item(s), got \(v0.count)")
            }
            if v0.count > 3000 {
                throw ValidationError(pointer: "/resolvedCheckIds", keyword: "maxItems", message: "expected at most 3000 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/resolvedCheckIds", keyword: "uniqueItems", message: "items must be unique")
            }
        }
    }
}
