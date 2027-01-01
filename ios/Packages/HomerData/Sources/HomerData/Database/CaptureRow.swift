import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// The `captures` table: one row per live capture, mirroring `CaptureProjection`. Removed
/// entirely (not soft-deleted) when the capture is deleted - physical deletion, ADR-0007.
struct CaptureRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "captures"

    var id: String
    var householdId: String
    var homeId: String
    var roomId: String
    var moveId: String?
    var mediaType: String
    var widthPx: Int?
    var heightPx: Int?
    var byteCount: Int
    var sha256: String
    var takenAt: Date
    var custodyPoint: String
    var source: String

    enum Columns {
        static let id = Column("id")
        static let householdId = Column("householdId")
        static let homeId = Column("homeId")
        static let roomId = Column("roomId")
    }

    init(projection: CaptureProjection) {
        id = projection.id.uuidString
        householdId = projection.householdId.uuidString
        homeId = projection.homeId.uuidString
        roomId = projection.roomId.uuidString
        moveId = projection.moveId?.uuidString
        mediaType = projection.mediaType.rawValue
        widthPx = projection.widthPx
        heightPx = projection.heightPx
        byteCount = projection.byteCount
        sha256 = projection.sha256
        takenAt = projection.takenAt
        custodyPoint = projection.custodyPoint.rawValue
        source = projection.source.rawValue
    }

    func toProjection() -> CaptureProjection? {
        guard let id = UUID(uuidString: id), let householdId = UUID(uuidString: householdId),
            let homeId = UUID(uuidString: homeId), let roomId = UUID(uuidString: roomId)
        else {
            return nil
        }
        let moveIdValue = moveId.flatMap(UUID.init(uuidString:))
        if moveId != nil, moveIdValue == nil { return nil }
        return CaptureProjection(
            id: id, householdId: householdId, homeId: homeId, roomId: roomId, moveId: moveIdValue,
            mediaType: CaptureAddedMediaType(rawValue: mediaType), widthPx: widthPx, heightPx: heightPx,
            byteCount: byteCount, sha256: sha256, takenAt: takenAt,
            custodyPoint: CustodyPoint(rawValue: custodyPoint), source: CaptureAddedSource(rawValue: source),
        )
    }
}
