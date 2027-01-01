import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// The `homes` table: one row per home, mirroring `HomeProjection`. `address` is stored as its
/// encoded JSON (there's no need to query into its fields yet, and this keeps the row shape in
/// lockstep with the contract type without hand-mirroring every nested field as its own column).
/// `sizeJSON` (phase 2b, docs/briefs/phase-2b-make-everything-fit.md) is `nil` until
/// `home.size_set` commits for this home - like `dimensionRangeJSON` on `ItemRow`, a plain
/// Codable blob rather than its own columns.
struct HomeRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "homes"

    var id: String
    var householdId: String
    var addressJSON: Data
    var kind: String?
    var sizeJSON: Data?

    enum Columns {
        static let id = Column("id")
        static let householdId = Column("householdId")
    }

    init(projection: HomeProjection) throws {
        id = projection.id.uuidString
        householdId = projection.householdId.uuidString
        addressJSON = try HomerJSON.encoder.encode(projection.address)
        kind = projection.kind?.rawValue
        sizeJSON = try projection.size.map { try HomerJSON.encoder.encode($0) }
    }

    func toProjection() throws -> HomeProjection? {
        guard let id = UUID(uuidString: id), let householdId = UUID(uuidString: householdId) else { return nil }
        let address = try HomerJSON.decoder.decode(Address.self, from: addressJSON)
        let size = sizeJSON.flatMap { try? HomerJSON.decoder.decode(HomeSizeInfo.self, from: $0) }
        return HomeProjection(id: id, householdId: householdId, address: address, kind: kind.map(HomeKind.init(rawValue:)), size: size)
    }
}
