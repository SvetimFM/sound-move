import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// The `moves` table: one row per move, mirroring `MoveProjection`. `dateWindow` is stored as its
/// encoded JSON, same rationale as `HomeRow.addressJSON`.
struct MoveRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "moves"

    var id: String
    var householdId: String
    var originHomeId: String
    var destinationHomeId: String
    var dateWindowJSON: Data?
    var captureIntent: String?

    enum Columns {
        static let id = Column("id")
        static let householdId = Column("householdId")
    }

    init(projection: MoveProjection) throws {
        id = projection.id.uuidString
        householdId = projection.householdId.uuidString
        originHomeId = projection.originHomeId.uuidString
        destinationHomeId = projection.destinationHomeId.uuidString
        dateWindowJSON = try projection.dateWindow.map { try HomerJSON.encoder.encode($0) }
        captureIntent = projection.captureIntent?.rawValue
    }

    func toProjection() throws -> MoveProjection? {
        guard let id = UUID(uuidString: id),
            let householdId = UUID(uuidString: householdId),
            let originHomeId = UUID(uuidString: originHomeId),
            let destinationHomeId = UUID(uuidString: destinationHomeId)
        else {
            return nil
        }
        let dateWindow = try dateWindowJSON.map { try HomerJSON.decoder.decode(DateWindow.self, from: $0) }
        return MoveProjection(
            id: id,
            householdId: householdId,
            originHomeId: originHomeId,
            destinationHomeId: destinationHomeId,
            dateWindow: dateWindow,
            captureIntent: captureIntent.map(CaptureIntent.init(rawValue:)),
        )
    }
}
