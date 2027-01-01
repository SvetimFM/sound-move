import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// The `items` table: one row per confirmed inventory item, mirroring `ItemProjection`
/// (docs/briefs/phase-1c-inventory-review.md). Unlike `captures`, an item is never removed when
/// its underlying data changes - `item.corrected` updates fields in place, the same row.
/// `volumeJSON`/`weightJSON`/`dimensionRangeJSON` are stored as encoded blobs (like
/// `HomeRow.addressJSON`) since GRDB has no native range-struct column type.
struct ItemRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "items"

    var id: String
    var householdId: String
    var homeId: String
    var roomId: String
    var label: String
    var category: String
    var quantity: Int
    var quantityIsEstimate: Bool
    var rangeQuantity: Int
    var highValue: Bool
    var volumeJSON: Data
    var weightJSON: Data
    var dimensionRangeJSON: Data?
    var fragile: Bool
    var disassemblyNotes: String?
    /// Phase 2b (docs/briefs/phase-2b-make-everything-fit.md): defaults to "undecided" at the
    /// column level (`v15_homeSizeAndItemDisposition`) for every row written before this existed,
    /// matching `ItemProjection.disposition`'s own default.
    var disposition: String

    enum Columns {
        static let id = Column("id")
        static let householdId = Column("householdId")
        static let homeId = Column("homeId")
        static let roomId = Column("roomId")
    }

    init(projection: ItemProjection) throws {
        id = projection.id.uuidString
        householdId = projection.householdId.uuidString
        homeId = projection.homeId.uuidString
        roomId = projection.roomId.uuidString
        label = projection.label
        category = projection.category.rawValue
        quantity = projection.quantity
        quantityIsEstimate = projection.quantityIsEstimate
        rangeQuantity = projection.rangeQuantity
        highValue = projection.highValue
        volumeJSON = try HomerJSON.encoder.encode(projection.volumeRange)
        weightJSON = try HomerJSON.encoder.encode(projection.weightRange)
        dimensionRangeJSON = try projection.dimensionRange.map { try HomerJSON.encoder.encode($0) }
        fragile = projection.fragile
        disassemblyNotes = projection.disassemblyNotes
        disposition = projection.disposition.rawValue
    }

    func toProjection() -> ItemProjection? {
        guard let id = UUID(uuidString: id), let householdId = UUID(uuidString: householdId),
            let homeId = UUID(uuidString: homeId), let roomId = UUID(uuidString: roomId),
            let volumeRange = try? HomerJSON.decoder.decode(VolumeRange.self, from: volumeJSON),
            let weightRange = try? HomerJSON.decoder.decode(WeightRange.self, from: weightJSON)
        else {
            return nil
        }
        let dimensionRange = dimensionRangeJSON.flatMap { try? HomerJSON.decoder.decode(DimensionRange.self, from: $0) }
        return ItemProjection(
            id: id, householdId: householdId, homeId: homeId, roomId: roomId, label: label,
            category: ItemCategory(rawValue: category), quantity: quantity, quantityIsEstimate: quantityIsEstimate,
            volumeRange: volumeRange, weightRange: weightRange, dimensionRange: dimensionRange,
            fragile: fragile, disassemblyNotes: disassemblyNotes, disposition: ItemDisposition(rawValue: disposition),
            rangeQuantity: rangeQuantity, highValue: highValue,
        )
    }
}
