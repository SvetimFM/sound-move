import CryptoKit
import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// A read-only, move-specific confirmation. Used only in memory. Event IDs
/// detect an edit with exactly the same counts. A server timestamp alone
/// does not invalidate a review. Local-only suggestions have no event ID.
public struct MoveRemoval: Equatable, Sendable {
    public let move: MoveProjection
    public let origin: Address
    public let destination: Address
    public let stage: MoveStageChangedStage
    public let pickup: DateWindow?
    public let pieceCount: Int
    public let issues: Int
    public let offers: Int
    public let bookings: Int
    public let charges: Int
    public let reports: Int
    public let crewLogs: Int
    public let homeItems: Int
    public let dateBookings: Int
    public let hasReminders: Bool
    public var roomCount: Int { scope.rooms.count }
    public var itemCount: Int { scope.count(.item) }
    public var boxCount: Int { scope.count(.box) }
    public var documentCount: Int { scope.count(.document) }
    public var captureCount: Int { scope.count(.capture) }
    public var suggestions: Int { scope.reviews.count }

    private let scope: RemovalScope

    init(_ board: MoveBoard, db: Database) throws {
        guard let first = board.origin, let last = board.destination,
            first.householdId == board.move.householdId, last.householdId == first.householdId
        else { throw MoveErasureError.incomplete }
        move = board.move
        origin = first.address
        destination = last.address
        stage = board.stage
        pickup = board.pickup
        pieceCount = (board.items + board.additions).reduce(0) { $0 + $1.quantity }
        issues = board.openIncidents.count
        offers = board.offers.count
        bookings = board.reservations.count
        charges = board.charges.count
        reports = board.observations.count + board.journal.count
        crewLogs = board.crewLogs.count
        homeItems = board.homeHistory.count
        dateBookings = board.bookings.count
        let id = board.move.id.uuidString
        hasReminders =
            try Bool.fetchOne(
                db, sql: "SELECT EXISTS(SELECT 1 FROM phoneReminders WHERE moveId = ?)",
                arguments: [id]) == true
        let scope = try RemovalScope(
            household: board.move.householdId, move: board.move.id,
            first: first.id, last: last.id, db: db)
        guard scope.foundMove, scope.seenHomes.count == 2,
            scope.count(.item) == board.items.count + board.additions.count
        else { throw MoveErasureError.incomplete }
        self.scope = scope
    }
}

/// Establish ownership from creation events, never guesses based on a title,
/// a label, matching addresses or a copied item's source references. Shared
/// household-stream rows must be deleted selectively.
struct RemovalScope: Equatable, Sendable {
    typealias E = EventRow.Columns
    struct Member: Equatable, Sendable {
        let source: String
        let kind: StreamType
    }

    var foundMove = false
    var seenHomes: Set<UUID> = []
    var rooms: Set<UUID> = []
    var direct: [String: String] = [:]  // event ID → stream ID
    var members: [String: Member] = [:]
    var changes: Set<String> = []
    var reviews: [String: Data] = [:]
    var documents: Set<String> = []
    var inventory: Set<String> = []

    func count(_ type: StreamType) -> Int { members.values.filter { $0.kind == type }.count }

    init(household: UUID, move: UUID, first: UUID, last: UUID, db: Database) throws {
        let homes: Set<UUID> = [first, last]
        let homeKeys = homes.map(\.uuidString)
        let owner = household.uuidString
        let id = move.uuidString
        guard Set([move, household, first, last]).count == 4 else { throw MoveErasureError.incomplete }
        for other in try MoveRow.fetchAll(db) {
            if other.id == id {
                guard other.householdId == owner, other.originHomeId == first.uuidString,
                    other.destinationHomeId == last.uuidString
                else { throw MoveErasureError.incomplete }
            } else if homeKeys.contains(other.originHomeId) || homeKeys.contains(other.destinationHomeId) {
                throw MoveErasureError.sharedHome
            }
        }
        for key in homeKeys {
            if let home = try HomeRow.fetchOne(db, key: key), home.householdId != owner {
                throw MoveErasureError.incomplete
            }
        }
        let kinds = [
            "home.added", "home.size_set", "home.address_set", "room.added",
            "item.added", "box.added", "document.received", "capture.added",
        ]
        let rows = try EventRow.filter(E.householdId == owner)
            .filter(E.streamId == id || E.streamType == StreamType.moveEntry.rawValue || kinds.contains(E.type))
            .fetchCursor(db)
        while let row = try rows.next() {
            if row.type == "subject.deleted" || row.type == "move.erased" { continue }
            let entry = try row.decodeEnvelope()
            switch entry.streamType {
            case .move where entry.streamId == move:
                if case .moveCreated(let e) = entry.event {
                    guard e.moveId == move, e.originHomeId == first, e.destinationHomeId == last else {
                        throw MoveErasureError.incomplete
                    }
                    foundMove = true
                }
                direct[row.id] = row.streamId
            case .household where entry.streamId == household:
                guard let home = entry.homeRecordID, homes.contains(home) else { continue }
                direct[row.id] = row.streamId
                if case .homeAdded = entry.event { seenHomes.insert(home) }
                if case .roomAdded(let r) = entry.event { rooms.insert(r.roomId) }
            case .moveEntry where entry.event.boardMoveId == move:
                direct[row.id] = row.streamId
            case .item, .box, .capture, .document:
                let localHome = entry.memberHomeID.map(homes.contains) ?? false
                guard localHome || entry.memberMoveID == move else { continue }
                guard entry.memberHomeID == nil || localHome,
                    entry.memberMoveID == nil || entry.memberMoveID == move,
                    !homeKeys.contains(row.streamId), row.streamId != id, row.streamId != owner
                else { throw MoveErasureError.incomplete }
                if let existing = members[row.streamId], existing.kind != entry.streamType {
                    throw MoveErasureError.incomplete
                }
                if members[row.streamId].map({ $0.source > row.id }) ?? true {
                    members[row.streamId] = Member(source: row.id, kind: entry.streamType)
                }
            default: continue
            }
        }

        // A large household may exceed SQLite's bound-parameter limit.
        // Stream only identifiers here, never a second copy of media or PDFs.
        let ids = Array(members.keys)
        for i in stride(from: 0, to: ids.count, by: 300) {
            let keys = Array(ids[i..<min(i + 300, ids.count)])
            let query = EventRow.select(E.id, E.householdId, E.streamId, E.streamType).filter(keys.contains(E.streamId))
            let cursor = try Row.fetchCursor(db, query)
            while let row = try cursor.next() {
                let key: String = row["streamId"]
                let hh: String = row["householdId"]
                let kind: String = row["streamType"]
                guard hh == owner, kind == members[key]?.kind.rawValue else { throw MoveErasureError.incomplete }
                changes.insert(row["id"])
            }
        }
        // A local suggestion can outlive its document's projection. Honor its
        // move ID too, and reject contradictory ownership before changing it.
        for row in try ProposalRow.filter(ProposalRow.Columns.householdId == owner).fetchAll(db) {
            let named = row.toProposal()?.moveId
            let member = members[row.documentId]?.kind
            guard member == .document || named == move else { continue }
            guard member == nil || member == .document, named == nil || named == move else {
                throw MoveErasureError.incomplete
            }
            if member == nil, let doc = try DocumentRow.fetchOne(db, key: row.documentId),
                doc.householdId != owner || doc.moveId != id
            {
                throw MoveErasureError.incomplete
            }
            documents.insert(row.id)
            reviews["document/" + row.id] = Data(SHA256.hash(data: row.proposalJSON))
        }
        for row in try InventoryProposalRow.filter(InventoryProposalRow.Columns.householdId == owner).fetchAll(db) {
            let proposal = row.toProposal()
            let roomMatch = UUID(uuidString: row.roomId).map(rooms.contains) == true
            guard roomMatch || proposal.map({ homes.contains($0.homeId) }) == true else { continue }
            if let proposal, !homes.contains(proposal.homeId) { throw MoveErasureError.incomplete }
            inventory.insert(row.id)
            reviews["room/" + row.id] = Data(SHA256.hash(data: row.inventoryProposalJSON))
        }
    }
}
