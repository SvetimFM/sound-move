import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// One local observation for all rooms. Only the routing information,
/// date and standard descriptions escape the read. A link carries no
/// item details and cannot make a decision about its source batch.
public struct UnfinishedReviews: Equatable, Sendable {
    public struct Target: Hashable, Sendable {
        let owner: UUID
        let origin: UUID
        let move: UUID
        let rooms: [RoomProjection]

        public init?(_ board: MoveBoard, household: UUID?) {
            guard board.move.householdId == household, !board.rooms.isEmpty,
                board.stage != .closed, MoveStageChangedStage.allKnown.contains(board.stage)
            else { return nil }
            owner = board.move.householdId
            origin = board.move.originHomeId
            move = board.move.id
            rooms = board.rooms
        }
    }

    public struct Link: Identifiable, Equatable, Sendable {
        public let id: UUID
        public let room: RoomProjection
        public let moveID: UUID
        public let source: String
        public let summary: String
        public let date: Date
    }

    public let target: Target
    public let links: [Link]

    init(_ target: Target, db: Database) throws {
        self.target = target
        guard try HouseholdStore.launchState(db).id == target.owner,
            let move = try MoveRow.fetchOne(db, key: target.move.uuidString)?.toProjection(),
            move.householdId == target.owner, move.originHomeId == target.origin,
            try !MoveCleanup.isErasedHome(target.origin, household: target.owner, db: db),
            try InventoryPeriod(move, db: db).open
        else { throw GuidedIssue.changed }
        let owner = target.owner.uuidString
        let origin = target.origin.uuidString
        let rooms = try RoomRow.filter(RoomRow.Columns.householdId == owner && RoomRow.Columns.homeId == origin)
            .fetchAll(db).compactMap { $0.toProjection() }
        guard Set(rooms) == Set(target.rooms) else { throw GuidedIssue.changed }

        let byID = Dictionary(rooms.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let cursor = try InventoryProposalRow.filter(InventoryProposalRow.Columns.householdId == owner)
            .filter(
                sql: "roomId IN (SELECT id FROM rooms WHERE householdId = ? AND homeId = ?)",
                arguments: [owner, origin]
            )
            .fetchCursor(db)
        var open = [InventoryProposal]()
        while let row = try cursor.next() {
            guard let review = row.toProposal(),
                // A legacy record without a move can still be examined
                // in its room. Never guess which move should suggest it.
                review.moveId == target.move,
                review.candidates.contains(where: { $0.status == .pending })
            else { continue }
            open.append(review)
        }
        if open.isEmpty {
            links = []
            return
        }

        let needed = Set(open.map { $0.roomId.uuidString })
        let items = Dictionary(
            grouping: try ItemRow.filter(
                sql: "roomId IN (SELECT id FROM rooms WHERE householdId = ? AND homeId = ?)",
                arguments: [owner, origin]
            ).fetchAll(db)
                .filter { needed.contains($0.roomId) }, by: \.roomId)
        let captures = Dictionary(
            grouping: try CaptureRow.filter(CaptureRow.Columns.homeId == origin).fetchAll(db)
                .filter { needed.contains($0.roomId) }.compactMap { $0.toProjection() }, by: \.roomId)
        var result = [Link]()
        for (roomID, batches) in Dictionary(grouping: open, by: \.roomId) {
            guard let room = byID[roomID] else { continue }
            let records = items[roomID.uuidString] ?? []
            let present = records.compactMap { $0.toProjection() }
            guard records.count == present.count,
                present.allSatisfy({
                    $0.householdId == target.owner && $0.homeId == target.origin && $0.roomId == roomID
                })
            else { continue }
            let sources = (captures[roomID] ?? []).filter {
                RoomPlanAvailability.survey($0, room: room, move: target.move)
            }
            for batch in batches
            where WalkthroughRoom.available(
                batch, room: room, move: target.move, captures: sources, items: present)
            {
                result.append(
                    Link(
                        id: batch.id, room: room, moveID: target.move, source: batch.sourceName,
                        summary: batch.reviewSummary, date: batch.createdAt))
            }
        }
        links = result.sorted { ($0.date, $0.id.uuidString) > ($1.date, $1.id.uuidString) }
    }
}
