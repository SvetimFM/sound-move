// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleCheck.schema.json

import Foundation

/// A person's observation about one party to one offer. No registry response or endorsement.
public struct SeattleCheck: Codable, Hashable, Sendable {
    /// Reference valid only inside this file. Never use as an event, stream, or household ID.
    public let id: UUID
    /// Time reported in the file, without server verification.
    public let occurredAt: Date
    /// Offer reviewed.
    public let offerId: UUID
    /// Registry chosen for this route.
    public let source: SeattleCheckSource
    /// Company on the offer, or the named company that takes custody.
    public let subject: SeattleCheckSubject
    /// What the user found.
    public let result: SeattleCheckResult
    /// Legal name as seen in the registry.
    public let registeredName: String?
    /// Identifier seen in the registry.
    public let registration: String?

    public init(id: UUID, occurredAt: Date, offerId: UUID, source: SeattleCheckSource, subject: SeattleCheckSubject, result: SeattleCheckResult, registeredName: String?, registration: String?) {
        self.id = id
        self.occurredAt = occurredAt
        self.offerId = offerId
        self.source = source
        self.subject = subject
        self.result = result
        self.registeredName = registeredName
        self.registration = registration
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case occurredAt
        case offerId
        case source
        case subject
        case result
        case registeredName
        case registration
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let idString = try container.decode(String.self, forKey: .id)
        guard let idValue = UUID(uuidString: idString) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: container, debugDescription: "Invalid UUID string for id")
        }
        self.id = idValue
        self.occurredAt = try container.decode(Date.self, forKey: .occurredAt)
        let offerIdString = try container.decode(String.self, forKey: .offerId)
        guard let offerIdValue = UUID(uuidString: offerIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .offerId, in: container, debugDescription: "Invalid UUID string for offerId")
        }
        self.offerId = offerIdValue
        self.source = try container.decode(SeattleCheckSource.self, forKey: .source)
        self.subject = try container.decode(SeattleCheckSubject.self, forKey: .subject)
        self.result = try container.decode(SeattleCheckResult.self, forKey: .result)
        self.registeredName = try container.decodeIfPresent(String.self, forKey: .registeredName)
        self.registration = try container.decodeIfPresent(String.self, forKey: .registration)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(occurredAt, forKey: .occurredAt)
        try container.encode(offerId.uuidString.lowercased(), forKey: .offerId)
        try container.encode(source, forKey: .source)
        try container.encode(subject, forKey: .subject)
        try container.encode(result, forKey: .result)
        try container.encode(registeredName, forKey: .registeredName)
        try container.encode(registration, forKey: .registration)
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
            let v0 = self.subject
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/subject")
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
    }
}
