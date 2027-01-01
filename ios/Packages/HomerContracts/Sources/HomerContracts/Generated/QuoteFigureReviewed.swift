// GENERATED FILE - do not edit.
// Source: schemas/events/QuoteFigureReviewed.schema.json

import Foundation

/// A household member records or omits one quote figure or checks the complete set of price lines against the original. A concurrent answer outside the reviewed history stays open until reviewed together.
public struct QuoteFigureReviewed: Codable, Hashable, Sendable {
    /// The discriminator for a human decision on a figure from one quote.
    public let type: String
    /// The document stream containing this reading.
    public let documentId: UUID
    /// The exact quote.extracted event visible when the person reviewed the page.
    public let readingId: UUID
    /// A scalar path, a reading-specific charge or credit, or lineItems for a complete-list review.
    public let factPath: String
    /// Record a value, omit one figure or confirm the rows of the current itemization.
    public let operation: QuoteFigureReviewedOperation
    /// The household member's checked value for record. Null for omissions and whole-list reviews.
    public let value: String?
    /// The price decisions visible for this field. A complete-list review includes the line decisions for the document.
    public let basisIds: [UUID]

    public init(type: String, documentId: UUID, readingId: UUID, factPath: String, operation: QuoteFigureReviewedOperation, value: String?, basisIds: [UUID]) {
        self.type = type
        self.documentId = documentId
        self.readingId = readingId
        self.factPath = factPath
        self.operation = operation
        self.value = value
        self.basisIds = basisIds
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case documentId
        case readingId
        case factPath
        case operation
        case value
        case basisIds
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let documentIdString = try container.decode(String.self, forKey: .documentId)
        guard let documentIdValue = UUID(uuidString: documentIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .documentId, in: container, debugDescription: "Invalid UUID string for documentId")
        }
        self.documentId = documentIdValue
        let readingIdString = try container.decode(String.self, forKey: .readingId)
        guard let readingIdValue = UUID(uuidString: readingIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .readingId, in: container, debugDescription: "Invalid UUID string for readingId")
        }
        self.readingId = readingIdValue
        self.factPath = try container.decode(String.self, forKey: .factPath)
        self.operation = try container.decode(QuoteFigureReviewedOperation.self, forKey: .operation)
        self.value = try container.decodeIfPresent(String.self, forKey: .value)
        self.basisIds = try container.decode([UUID].self, forKey: .basisIds)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(documentId.uuidString.lowercased(), forKey: .documentId)
        try container.encode(readingId.uuidString.lowercased(), forKey: .readingId)
        try container.encode(factPath, forKey: .factPath)
        try container.encode(operation, forKey: .operation)
        try container.encode(value, forKey: .value)
        try container.encode(basisIds.map { value0 in value0.uuidString.lowercased() }, forKey: .basisIds)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.factPath
            if v0.count < 1 {
                throw ValidationError(pointer: "/factPath", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 128 {
                throw ValidationError(pointer: "/factPath", keyword: "maxLength", message: "expected at most 128 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.operation
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/operation")
            }
        }
        if let v0 = self.value {
            if v0.count < 1 {
                throw ValidationError(pointer: "/value", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 300 {
                throw ValidationError(pointer: "/value", keyword: "maxLength", message: "expected at most 300 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.basisIds
            if v0.count > 3000 {
                throw ValidationError(pointer: "/basisIds", keyword: "maxItems", message: "expected at most 3000 item(s), got \(v0.count)")
            }
        }
    }
}
