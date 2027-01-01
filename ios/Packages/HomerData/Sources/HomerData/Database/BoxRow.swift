import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// One entry of `BoxRow.custodyJSON` - `BoxProjection.custodyByPoint` as a flat array rather than
/// a JSON object keyed by `BoxCustodyPoint`, since `Dictionary<SomeEnum, SomeStruct>` has no clean
/// native JSON object encoding in `Codable` (only `String`/`Int` keys do) - an array of
/// `(point, occurredAt, who)` entries round-trips exactly and reads as ordinary JSON.
private struct BoxCustodyEntryDTO: Codable {
    var point: String
    var occurredAt: Date
    var who: String
}

/// The `boxes` table: one row per live labeled box, mirroring `BoxProjection` (docs/briefs/
/// phase-2d-diy-and-container-moves.md part 2d-2). Removed entirely (not soft-deleted) once its
/// `subject.deleted` tombstone is processed - physical deletion, ADR-0007, the same choice
/// `CaptureRow`/`DocumentRow` make for their own tombstones.
struct BoxRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "boxes"

    var id: String
    var householdId: String
    var homeId: String
    var roomId: String
    var number: Int
    var contentsSummary: String?
    var fragile: Bool
    var captureIdsJSON: Data
    var itemIdsJSON: Data
    var custodyJSON: Data

    enum Columns {
        static let id = Column("id")
        static let householdId = Column("householdId")
        static let homeId = Column("homeId")
        static let roomId = Column("roomId")
    }

    init(projection: BoxProjection) throws {
        id = projection.id.uuidString
        householdId = projection.householdId.uuidString
        homeId = projection.homeId.uuidString
        roomId = projection.roomId.uuidString
        number = projection.number
        contentsSummary = projection.contentsSummary
        fragile = projection.fragile
        captureIdsJSON = try HomerJSON.encoder.encode(projection.captureIds)
        itemIdsJSON = try HomerJSON.encoder.encode(projection.itemIds)
        let entries = projection.custodyByPoint.map { point, record in
            BoxCustodyEntryDTO(point: point.rawValue, occurredAt: record.occurredAt, who: record.who.rawValue)
        }
        custodyJSON = try HomerJSON.encoder.encode(entries)
    }

    func toProjection() -> BoxProjection? {
        guard let id = UUID(uuidString: id), let householdId = UUID(uuidString: householdId),
            let homeId = UUID(uuidString: homeId), let roomId = UUID(uuidString: roomId),
            let captureIds = try? HomerJSON.decoder.decode([UUID].self, from: captureIdsJSON),
            let itemIds = try? HomerJSON.decoder.decode([UUID].self, from: itemIdsJSON),
            let entries = try? HomerJSON.decoder.decode([BoxCustodyEntryDTO].self, from: custodyJSON)
        else {
            return nil
        }
        var custodyByPoint: [BoxCustodyPoint: BoxCustodyRecord] = [:]
        for entry in entries {
            let point = BoxCustodyPoint(rawValue: entry.point)
            guard case .unrecognized = point else {
                custodyByPoint[point] = BoxCustodyRecord(occurredAt: entry.occurredAt, who: BoxCustodyRecordedWho(rawValue: entry.who))
                continue
            }
        }
        return BoxProjection(
            id: id, householdId: householdId, homeId: homeId, roomId: roomId, number: number,
            contentsSummary: contentsSummary, fragile: fragile, captureIds: captureIds, itemIds: itemIds,
            custodyByPoint: custodyByPoint,
        )
    }
}
