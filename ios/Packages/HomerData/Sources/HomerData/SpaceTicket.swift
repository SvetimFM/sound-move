import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// In-memory proof of which household decisions were visible when
/// the private experiment began. No durable parallel list.
public struct SpaceTicket: Identifiable, Sendable {
    public let id = UUID()
    public let review: SpaceReview
    public let shared: Bool
    private let history: [String: String]

    init(_ board: MoveBoard, db: Database) throws {
        review = SpaceReview(board)
        shared = try Self.shared(board, db: db)
        history = try ItemDecisionHistory.latest(
            db, householdID: board.move.householdId,
            ids: Set(board.items.map { $0.id.uuidString }))
    }

    private static func shared(_ board: MoveBoard, db: Database) throws -> Bool {
        try Bool.fetchOne(
            db,
            sql: """
                SELECT EXISTS (
                    SELECT 1 FROM moves WHERE householdId = ? AND originHomeId = ? AND id <> ?
                )
                """,
            arguments: [
                board.move.householdId.uuidString, board.move.originHomeId.uuidString, board.move.id.uuidString,
            ]) == true
    }

    func save(_ draft: SpaceReview, board: MoveBoard, context: CommandContext, db: Database) throws {
        guard review.current(board), draft.current(board) else { throw SpaceReviewError.changed }
        guard !shared, try !Self.shared(board, db: db) else { throw SpaceReviewError.shared }
        let owner = review.householdID
        let desired = draft.answers
        let ids = Set(desired.keys.map(\.uuidString))
        let prior = try ItemDecisionHistory.latest(db, householdID: owner, ids: ids)
        guard ids.allSatisfy({ prior[$0] == history[$0] }) else { throw SpaceReviewError.changed }

        let changes = try draft.commands(on: board, context: context)
        guard changes.count == ids.count else { throw SpaceReviewError.changed }
        var expected = [String: String]()
        for change in changes {
            guard change.householdId == owner, change.streamType == .item,
                case .itemDispositionSet(let value) = change.event,
                value.itemId == change.streamId, value.disposition == desired[change.streamId],
                expected[change.streamId.uuidString] == nil
            else { throw SpaceReviewError.changed }
            try HouseholdStore.appendOne(change, db: db)
            expected[change.streamId.uuidString] = change.id.uuidString
        }
        guard try ItemDecisionHistory.latest(db, householdID: owner, ids: ids) == expected else {
            throw SpaceReviewError.changed
        }
    }
}

/// Identity check shared by the moving-list confirmation and the space
/// worksheet. Equal values can still be distinct household decisions.
enum ItemDecisionHistory {
    static func latest(_ db: Database, householdID: UUID, ids: Set<String>) throws -> [String: String] {
        guard !ids.isEmpty else { return [:] }
        var latest = [String: String]()
        let cursor = try Row.fetchCursor(
            db,
            sql: """
                SELECT streamId, id FROM events
                WHERE householdId = ? AND streamType = ? AND type = 'item.disposition_set'
                ORDER BY hlc DESC, deviceId DESC, id DESC
                """, arguments: [householdID.uuidString, StreamType.item.rawValue])
        while let row = try cursor.next() {
            let key: String = row["streamId"]
            if ids.contains(key) && latest[key] == nil {
                latest[key] = row["id"]
                if latest.count == ids.count { break }
            }
        }
        return latest
    }
}
