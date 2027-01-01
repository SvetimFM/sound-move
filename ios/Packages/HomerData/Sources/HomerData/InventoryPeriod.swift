import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// Room capture is for an open move. A later correction can reopen
/// delivery, but it cannot grant an earlier sheet permission to proceed.
/// Only move stage events and the tombstones that can hide them matter.
/// Feed those into the normal board reducer so ordering and removal
/// follow the same rules as the move the person sees.
struct InventoryPeriod: Equatable, Sendable {
    let open: Bool
    private let closures: Set<UUID>

    init(_ move: MoveProjection, db: Database) throws {
        typealias Events = EventRow.Columns
        let changes = try EventRow.filter(Events.householdId == move.householdId.uuidString)
            .filter(Events.streamType == StreamType.moveEntry.rawValue)
            .filter(Events.type == "move.stage_changed" || Events.type == "subject.deleted")
            .fetchAll(db).map { try $0.decodeEnvelope() }
        let stage = MoveBoard(move: move, events: changes).stage
        open = MoveStageChangedStage.allKnown.contains(stage) && stage != .closed
        closures = Set(
            changes.compactMap { event in
                guard case .moveStageChanged(let change) = event.event,
                    change.moveId == move.id, change.stage == .closed
                else { return nil }
                return event.id
            })
    }
}
