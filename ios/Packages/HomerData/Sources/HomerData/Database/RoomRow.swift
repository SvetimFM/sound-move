import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// The `rooms` table: one row per room, mirroring `RoomProjection`.
struct RoomRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "rooms"

    var id: String
    var householdId: String
    var homeId: String
    var name: String
    var kind: String

    enum Columns {
        static let id = Column("id")
        static let householdId = Column("householdId")
        static let homeId = Column("homeId")
    }

    init(projection: RoomProjection) {
        id = projection.id.uuidString
        householdId = projection.householdId.uuidString
        homeId = projection.homeId.uuidString
        name = projection.name
        kind = projection.kind.rawValue
    }

    func toProjection() -> RoomProjection? {
        guard let id = UUID(uuidString: id), let householdId = UUID(uuidString: householdId),
            let homeId = UUID(uuidString: homeId)
        else {
            return nil
        }
        return RoomProjection(id: id, householdId: householdId, homeId: homeId, name: name, kind: RoomKind(rawValue: kind))
    }
}
