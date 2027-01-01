// GENERATED FILE - do not edit.
// Source: schemas/events/DocumentReceived.schema.json

import Foundation

/// A document (for example a mover's quote PDF) was ingested, either through the share extension's App Group inbox or an in-app file import. Documents get their own stream, keyed by documentId, like captures - so the classification and quote facts extracted from one document never touch any other event. Only the document's plaintext hash is recorded here; its bytes live in the encrypted blob store (ios/Packages/HomerData), the same as a capture's image.
public struct DocumentReceived: Codable, Hashable, Sendable {
    /// Discriminator; always "document.received".
    public let type: String
    /// The id of the document that was received, and of its own event stream.
    public let documentId: UUID
    /// The move this document was ingested for.
    public let moveId: UUID
    /// The SHA-256 hash, as 64 lowercase hex characters, of the document's plaintext bytes - taken before encryption, so it verifies what the document actually contains regardless of which device holds the key.
    public let sha256: String
    /// The number of pages in the document, from the on-device PDF text extraction pass.
    public let pageCount: Int
    /// The size in bytes of the document's plaintext file, before encryption.
    public let byteCount: Int
    /// How this document reached the app.
    public let channel: DocumentReceivedChannel
    /// When the app finished importing the document, from the device's own clock.
    public let receivedAt: Date

    public init(type: String, documentId: UUID, moveId: UUID, sha256: String, pageCount: Int, byteCount: Int, channel: DocumentReceivedChannel, receivedAt: Date) {
        self.type = type
        self.documentId = documentId
        self.moveId = moveId
        self.sha256 = sha256
        self.pageCount = pageCount
        self.byteCount = byteCount
        self.channel = channel
        self.receivedAt = receivedAt
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case documentId
        case moveId
        case sha256
        case pageCount
        case byteCount
        case channel
        case receivedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let documentIdString = try container.decode(String.self, forKey: .documentId)
        guard let documentIdValue = UUID(uuidString: documentIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .documentId, in: container, debugDescription: "Invalid UUID string for documentId")
        }
        self.documentId = documentIdValue
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        self.sha256 = try container.decode(String.self, forKey: .sha256)
        self.pageCount = try container.decode(Int.self, forKey: .pageCount)
        self.byteCount = try container.decode(Int.self, forKey: .byteCount)
        self.channel = try container.decode(DocumentReceivedChannel.self, forKey: .channel)
        self.receivedAt = try container.decode(Date.self, forKey: .receivedAt)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(documentId.uuidString.lowercased(), forKey: .documentId)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(sha256, forKey: .sha256)
        try container.encode(pageCount, forKey: .pageCount)
        try container.encode(byteCount, forKey: .byteCount)
        try container.encode(channel, forKey: .channel)
        try container.encode(receivedAt, forKey: .receivedAt)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.sha256
            if v0.range(of: "^[0-9a-f]{64}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/sha256", keyword: "pattern", message: "does not match pattern " + "^[0-9a-f]{64}$")
            }
        }
        do {
            let v0 = self.pageCount
            if v0 < 1 {
                throw ValidationError(pointer: "/pageCount", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
        }
        do {
            let v0 = self.byteCount
            if v0 < 1 {
                throw ValidationError(pointer: "/byteCount", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
        }
        do {
            let v0 = self.channel
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/channel")
            }
        }
    }
}
