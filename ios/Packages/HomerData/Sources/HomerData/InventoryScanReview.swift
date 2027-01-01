import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// A one-run request, made only by choosing actual photos from the room.
/// A fresh list is required after any item removal or change to a source.
public struct InventoryScanReview: Sendable {
    public let room: RoomProjection
    public let moveID: UUID
    public let photos: [CaptureProjection]
    public let measured: CaptureProjection?
    public let used: Set<UUID>
    public let sensitive: Set<UUID>
    private let removals: Set<UUID>
    private let period: InventoryPeriod

    init(room: RoomProjection, moveID: UUID, db: Database) throws {
        let home = room.homeId, household = room.householdId
        guard try HouseholdRow.fetchOne(db)?.toProjection()?.id == household,
              try RoomRow.fetchOne(db, key: room.id.uuidString)?.toProjection() == room,
              let move = try MoveRow.fetchOne(db, key: moveID.uuidString)?.toProjection(),
              move.originHomeId == home, move.householdId == household else { throw MoveInputError.reference }
        period = try InventoryPeriod(move, db: db)
        guard period.open else { throw MoveInputError.reference }
        self.room = room
        self.moveID = moveID
        let captures = try CaptureRow.filter(CaptureRow.Columns.roomId == room.id.uuidString)
            .fetchAll(db).compactMap { $0.toProjection() }.filter {
                RoomPlanAvailability.survey($0, room: room, move: moveID)
            }
        measured = RoomPlanAvailability.currentRoomPlanCapture(in: captures)
        photos = RoomPlanAvailability.photoCaptures(from: captures)
            .sorted { ($0.takenAt, $0.id.uuidString) > ($1.takenAt, $1.id.uuidString) }
        let erasures = try EventRow.filter(EventRow.Columns.householdId == household.uuidString)
            .filter(EventRow.Columns.streamType == StreamType.item.rawValue && EventRow.Columns.type == "subject.deleted")
            .fetchAll(db).map { try $0.decodeEnvelope() }
        removals = Set(erasures.map(\.id))
        let removed = Set(erasures.map(\.streamId))
        var caution = Set(erasures.flatMap { InventoryReferences.sources.ids(in: $0) ?? [] })
        let batches = try InventoryProposalRow.filter(InventoryProposalRow.Columns.roomId == room.id.uuidString)
            .fetchAll(db).compactMap { $0.toProposal() }
        var known = Set(batches.flatMap { $0.images.map(\.captureId) })
        let past = try EventRow.filter(EventRow.Columns.householdId == household.uuidString)
            .filter(EventRow.Columns.type == "observation.recorded").fetchAll(db)
        for row in past {
            guard case .observationRecorded(let value) = try row.decodeEnvelope().event else { continue }
            known.insert(value.captureId)
            if !removed.isDisjoint(with: value.itemIds) { caution.insert(value.captureId) }
        }
        used = known
        sensitive = caution
    }

    public func choose(_ selected: Set<UUID>, includeMeasurement: Bool) throws -> InventoryScan {
        let images = photos.filter { selected.contains($0.id) }
        guard (1...CaptureSelection.maxCapturesPerRun).contains(images.count), images.count == selected.count,
              !includeMeasurement || measured != nil else { throw MoveInputError.reference }
        return .init(review: self, images: images, measured: includeMeasurement ? measured : nil)
    }

    fileprivate func accepts(_ scan: InventoryScan) -> Bool {
        scan.review.room == room && scan.review.moveID == moveID && scan.review.period == period
            && scan.review.removals == removals
            && scan.images.allSatisfy(photos.contains) && (scan.measured == nil || scan.measured == measured)
            && scan.images.allSatisfy { sensitive.contains($0.id) == scan.review.sensitive.contains($0.id) }
    }
}

public struct InventoryScan: Sendable {
    public let review: InventoryScanReview
    public let images: [CaptureProjection]
    public let measured: CaptureProjection?

    fileprivate init(review: InventoryScanReview, images: [CaptureProjection], measured: CaptureProjection?) {
        self.review = review
        self.images = images
        self.measured = measured
    }

    func check(db: Database) throws {
        let now = try InventoryScanReview(room: review.room, moveID: review.moveID, db: db)
        guard now.accepts(self) else { throw MoveInputError.reference }
    }
}
