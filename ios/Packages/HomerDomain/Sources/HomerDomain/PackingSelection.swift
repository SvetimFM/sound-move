import Foundation
import HomerContracts

/// The current scope and item snapshot never leave the phone. A manual
/// contents record and an automatic suggestion serve different purposes.
/// A match only removes a line from automated packing, never from custody.
struct PackingSelection: Sendable {
    let moveID: UUID
    let householdID: UUID
    let homeID: UUID
    let phase: UUID?
    let role: MovePlanSelectedPacking?
    let pickup: DateWindow?
    let roomID: UUID?
    let itemID: UUID?
    let bookingID: UUID?
    let rooms: [RoomProjection]
    let original: [ItemProjection]
    let included: [ItemProjection]
    let review: [ItemProjection]

    init(_ board: MoveBoard, roomID: UUID? = nil, itemID: UUID? = nil) {
        moveID = board.move.id
        householdID = board.move.householdId
        homeID = board.move.originHomeId
        phase = board.phases.last?.id
        role = board.plan?.packing
        pickup = board.pickup
        self.roomID = roomID
        self.itemID = itemID
        bookingID = board.packingBooking?.id
        let items = Self.scope(board, roomID, itemID)
        original = items
        let roomIDs = Set(items.map(\.roomId))
        rooms = board.rooms.filter { roomIDs.contains($0.id) }
        var ordinary = [ItemProjection]()
        var separate = [ItemProjection]()
        for item in items {
            if item.packingReasons.isEmpty { ordinary.append(item) } else { separate.append(item) }
        }
        included = ordinary
        review = separate
    }

    private static func scope(_ board: MoveBoard, _ roomID: UUID?, _ itemID: UUID?) -> [ItemProjection] {
        board.needsPacking.filter { (roomID == nil || $0.roomId == roomID) && (itemID == nil || $0.id == itemID) }
    }

    func current(_ board: MoveBoard) -> Bool {
        guard moveID == board.move.id, householdID == board.move.householdId,
            homeID == board.move.originHomeId, phase == board.phases.last?.id,
            role == board.plan?.packing, pickup == board.pickup,
            bookingID == board.packingBooking?.id, Self.scope(board, roomID, itemID) == original
        else { return false }
        let ids = Set(original.map(\.roomId))
        return rooms == board.rooms.filter { ids.contains($0.id) }
    }
}
