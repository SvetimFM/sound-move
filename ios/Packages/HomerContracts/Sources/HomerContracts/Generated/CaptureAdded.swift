// GENERATED FILE - do not edit.
// Source: schemas/events/CaptureAdded.schema.json

import Foundation

/// A photo was captured for a room - downsampled, stripped of location metadata, hashed for evidence and encrypted on device - or a room was scanned with RoomPlan, whose structured summary is hashed and encrypted the same way. Captures get their own stream, keyed by captureId, so one capture can be deleted (ADR-0007) without touching any other event.
public struct CaptureAdded: Codable, Hashable, Sendable {
    /// Discriminator; always "capture.added".
    public let type: String
    /// The id of the capture that was added, and of its own event stream.
    public let captureId: UUID
    /// The home the captured room belongs to.
    public let homeId: UUID
    /// The room this capture was taken in.
    public let roomId: UUID
    /// The move this capture was taken for, when it was taken during a move's walkthrough. Null for a capture taken outside any move (for example later, as House Genie).
    public let moveId: UUID?
    /// The encoding of the stored plaintext content, before encryption. HEIC is preferred for a photo; JPEG is the fallback on a device or simulator without HEIC encoding. roomplan_summary is a JSON-encoded RoomPlanSummary, from an on-device RoomPlan scan, not an image at all.
    public let mediaType: CaptureAddedMediaType
    /// The stored image's width in pixels, after downsampling to at most 2048px on the long edge. Null for a roomplan_summary capture, which has no pixels.
    public let widthPx: Int?
    /// The stored image's height in pixels, after downsampling to at most 2048px on the long edge. Null for a roomplan_summary capture, which has no pixels.
    public let heightPx: Int?
    /// The size in bytes of the stored plaintext content (the image, or the JSON-encoded RoomPlanSummary), before encryption.
    public let byteCount: Int
    /// The SHA-256 hash, as 64 lowercase hex characters, of the stored plaintext bytes - taken before encryption, so it verifies what the photo or scan actually shows regardless of which device holds the key.
    public let sha256: String
    /// When the photo or scan was taken, from the device's own clock (can be earlier than this event's recordedAt for an offline capture).
    public let takenAt: Date
    /// Where in the move this capture was taken.
    public let custodyPoint: CustodyPoint
    /// Whether this capture came from the in-app camera, was imported from the photo library, or is an on-device RoomPlan scan. The simulator has no camera and no LiDAR, so its captures are always photo_library.
    public let source: CaptureAddedSource

    public init(type: String, captureId: UUID, homeId: UUID, roomId: UUID, moveId: UUID?, mediaType: CaptureAddedMediaType, widthPx: Int?, heightPx: Int?, byteCount: Int, sha256: String, takenAt: Date, custodyPoint: CustodyPoint, source: CaptureAddedSource) {
        self.type = type
        self.captureId = captureId
        self.homeId = homeId
        self.roomId = roomId
        self.moveId = moveId
        self.mediaType = mediaType
        self.widthPx = widthPx
        self.heightPx = heightPx
        self.byteCount = byteCount
        self.sha256 = sha256
        self.takenAt = takenAt
        self.custodyPoint = custodyPoint
        self.source = source
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case captureId
        case homeId
        case roomId
        case moveId
        case mediaType
        case widthPx
        case heightPx
        case byteCount
        case sha256
        case takenAt
        case custodyPoint
        case source
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let captureIdString = try container.decode(String.self, forKey: .captureId)
        guard let captureIdValue = UUID(uuidString: captureIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .captureId, in: container, debugDescription: "Invalid UUID string for captureId")
        }
        self.captureId = captureIdValue
        let homeIdString = try container.decode(String.self, forKey: .homeId)
        guard let homeIdValue = UUID(uuidString: homeIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .homeId, in: container, debugDescription: "Invalid UUID string for homeId")
        }
        self.homeId = homeIdValue
        let roomIdString = try container.decode(String.self, forKey: .roomId)
        guard let roomIdValue = UUID(uuidString: roomIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .roomId, in: container, debugDescription: "Invalid UUID string for roomId")
        }
        self.roomId = roomIdValue
        if let moveIdString = try container.decodeIfPresent(String.self, forKey: .moveId) {
            guard let moveIdValue = UUID(uuidString: moveIdString) else {
                throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
            }
            self.moveId = moveIdValue
        } else {
            self.moveId = nil
        }
        self.mediaType = try container.decode(CaptureAddedMediaType.self, forKey: .mediaType)
        self.widthPx = try container.decodeIfPresent(Int.self, forKey: .widthPx)
        self.heightPx = try container.decodeIfPresent(Int.self, forKey: .heightPx)
        self.byteCount = try container.decode(Int.self, forKey: .byteCount)
        self.sha256 = try container.decode(String.self, forKey: .sha256)
        self.takenAt = try container.decode(Date.self, forKey: .takenAt)
        self.custodyPoint = try container.decode(CustodyPoint.self, forKey: .custodyPoint)
        self.source = try container.decode(CaptureAddedSource.self, forKey: .source)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(captureId.uuidString.lowercased(), forKey: .captureId)
        try container.encode(homeId.uuidString.lowercased(), forKey: .homeId)
        try container.encode(roomId.uuidString.lowercased(), forKey: .roomId)
        try container.encode(moveId?.uuidString.lowercased(), forKey: .moveId)
        try container.encode(mediaType, forKey: .mediaType)
        try container.encode(widthPx, forKey: .widthPx)
        try container.encode(heightPx, forKey: .heightPx)
        try container.encode(byteCount, forKey: .byteCount)
        try container.encode(sha256, forKey: .sha256)
        try container.encode(takenAt, forKey: .takenAt)
        try container.encode(custodyPoint, forKey: .custodyPoint)
        try container.encode(source, forKey: .source)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.mediaType
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/mediaType")
            }
        }
        if let v0 = self.widthPx {
            if v0 < 1 {
                throw ValidationError(pointer: "/widthPx", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
        }
        if let v0 = self.heightPx {
            if v0 < 1 {
                throw ValidationError(pointer: "/heightPx", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
        }
        do {
            let v0 = self.byteCount
            if v0 < 1 {
                throw ValidationError(pointer: "/byteCount", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
        }
        do {
            let v0 = self.sha256
            if v0.range(of: "^[0-9a-f]{64}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/sha256", keyword: "pattern", message: "does not match pattern " + "^[0-9a-f]{64}$")
            }
        }
        do {
            let v0 = self.custodyPoint
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/custodyPoint")
            }
        }
        do {
            let v0 = self.source
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/source")
            }
        }
    }
}
