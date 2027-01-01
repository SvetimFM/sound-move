import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// Read and verify the same home, role, decision and set of affected
/// moves. Do not reveal the other moves' names, addresses or identities.
public struct HomeSizeTicket: Identifiable, Sendable {
    public let id = UUID()
    public let opening: HomeSizeEdit
    private let decision: UUID?
    private let moves: Set<String>

    public var moveCount: Int { moves.count }
    public var scope: String {
        moveCount == 1
            ? "This home is used by this move."
            : "This home is used by \(moveCount) moves. Saving changes its size for all of them."
    }
    public var saveLabel: String {
        let title = "Save " + opening.role.place + " size"
        return moveCount == 1 ? title : title + " for \(moveCount) moves"
    }

    init(_ board: MoveBoard, role: HomeSizeEdit.Role, db: Database) throws {
        let edit = try HomeSizeEdit(board, role: role)
        opening = edit
        decision = try Self.latest(edit, db)
        let home = edit.homeID.uuidString
        let refs = try String.fetchAll(
            db,
            sql: """
                  SELECT id FROM moves WHERE householdId = ?
                  AND (originHomeId = ? OR destinationHomeId = ?)
                """, arguments: [edit.householdID.uuidString, home, home])
        guard refs.contains(edit.moveID.uuidString) else { throw HomeSizeIssue.changed }
        moves = Set(refs)
    }

    /// Homes use the household stream. Filter by event type first, then
    /// compare the typed target so activity at a different home is harmless.
    private static func latest(_ edit: HomeSizeEdit, _ db: Database) throws -> UUID? {
        let rows = try EventRow.fetchCursor(
            db,
            sql: """
                SELECT * FROM events WHERE householdId = ? AND streamId = ?
                    AND streamType = ? AND type = 'home.size_set'
                ORDER BY hlc DESC, deviceId DESC, id DESC
                """,
            arguments: [edit.householdID.uuidString, edit.householdID.uuidString, StreamType.household.rawValue])
        while let row = try rows.next() {
            let event = try row.decodeEnvelope()
            guard case .homeSizeSet(let value) = event.event else { throw HomeSizeIssue.changed }
            if value.homeId == edit.homeID { return event.id }
        }
        return nil
    }

    func save(_ draft: HomeSizeEdit, board: MoveBoard, context: CommandContext, db: Database) throws {
        guard draft.moveID == opening.moveID, draft.homeID == opening.homeID,
            draft.role == opening.role, draft.householdID == opening.householdID,
            opening.current(board), draft.current(board)
        else { throw HomeSizeIssue.changed }
        let fresh = try Self(board, role: opening.role, db: db)
        guard moves == fresh.moves, decision == fresh.decision, opening == fresh.opening else {
            throw HomeSizeIssue.changed
        }
        let command = try draft.command(on: board, context: context)
        guard command.streamType == .household, command.householdId == opening.householdID,
            command.streamId == opening.householdID, case .homeSizeSet(let value) = command.event,
            value.homeId == draft.homeID
        else { throw HomeSizeIssue.changed }
        try HouseholdStore.appendOne(command, db: db)
        guard try Self.latest(draft, db) == command.id else { throw HomeSizeIssue.changed }
    }
}
