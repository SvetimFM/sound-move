import Foundation
import GRDB
import HomerDomain

/// The `households` table: one row, mirroring `HouseholdProjection`. Rebuildable from the
/// `household`-type stream's events at any time (docs/architecture/domain-model.md
/// Projections), and never synced - only events are.
struct HouseholdRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "households"

    var id: String
    var name: String?

    enum Columns {
        static let id = Column("id")
    }

    init(projection: HouseholdProjection) {
        id = projection.id.uuidString
        name = projection.name
    }

    func toProjection() -> HouseholdProjection? {
        guard let uuid = UUID(uuidString: id) else { return nil }
        return HouseholdProjection(id: uuid, name: name)
    }
}
