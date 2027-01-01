import Foundation
import HomerContracts

/// A one-use request for one specific transition. The UI can display this
/// review for as long as needed without letting a later phase retarget it.
public struct TruckStageReview: Identifiable, Sendable {
    public let id = UUID()
    public let from: MoveStageChangedStage
    public let to: MoveStageChangedStage
    public let summary: String
    public let remainingLines: Int
    public let openReports: Int
    public let skipsPickup: Bool

    private let basis: Basis
    public var householdID: UUID { basis.move.householdId }
    public var moveID: UUID { basis.move.id }

    public init(_ board: MoveBoard, alreadyAtDelivery: Bool = false) throws {
        from = board.stage
        guard MoveStageChangedStage.allKnown.contains(from),
            !alreadyAtDelivery || from == .planning || from == .pickup
        else { throw TruckStageError.changed }
        skipsPickup = alreadyAtDelivery
        to = alreadyAtDelivery ? .delivery : from.next
        let cargo = Reconciliation(board)
        basis = Basis(board, cargo)
        summary =
            cargo.lines.isEmpty
            ? "No belongings on this list."
            : (from.isArrival ? cargo.deliverySummary : cargo.pickupSummary)
        remainingLines = cargo.lines.lazy.filter { $0.needsCheck(arrival: board.stage.isArrival) }.count
        openReports = board.incidents(using: cargo).filter { board.issues[$0.id]?.value.state != .resolved }.count
    }
    public var asksBeforeSaving: Bool { skipsPickup || from == .delivery || from == .pickup }
    public var title: String {
        if skipsPickup { return "Already at delivery?" }
        return from.actionTitle
    }
    public var action: String {
        if skipsPickup { return "Start delivery" }
        return from == .delivery ? "Close move" : from.actionTitle
    }
    public var effect: String {
        if skipsPickup {
            return "Start checking deliveries now. Homer keeps earlier notes and leaves pickup checks as they are."
        }
        if from == .delivery {
            return "Closing keeps open reports and unchecked lines. It files no claim. You can reopen delivery."
        }
        switch from {
        case .planning: return "Keep a snapshot of the current list. Check off each piece when it leaves."
        case .transit: return "Switch to delivery. Unchecked pieces stay unchecked."
        case .closed: return "Return to delivery. Earlier records stay in place."
        default: return "Move to transit. Unchecked pieces stay on the delivery list. Nothing will be marked loaded."
        }
    }

    /// Rebuild after entering the writer transaction, then append the
    /// existing event type. Preserve the pickup snapshot and its semantics.
    public func event(on board: MoveBoard, context: CommandContext) throws -> EventEnvelope {
        guard board.stage == from, basis == Basis(board, Reconciliation(board)) else { throw TruckStageError.changed }
        return try board.record(.stage(to), context: context.retrying(id))
    }

    /// Capture the actual subjects as well as the displayed totals. The
    /// journal and server timestamps have no bearing on these decisions.
    /// One pass over the list avoids a full ConditionReview for each line.
    private struct Basis: Equatable, Sendable {
        let move: MoveProjection
        let route: RouteRevision
        let phases: [UUID]
        let plan: MovePlanSelected?
        let selected: UUID?
        let checks: Set<UUID>
        let items: [ItemProjection]
        let boxes: [BoxProjection]
        let evidence: [UUID]
        let photos: [UUID]
        let stickers: [UUID]
        let requests: [UUID]
        let releases: [UUID]
        let updates: [UUID: UUID]

        init(_ board: MoveBoard, _ cargo: Reconciliation) {
            move = board.move
            route = board.routeRevision
            phases = board.phases.map(\.id)
            plan = board.plan
            selected = board.selected?.id
            checks = Set(board.offerChecks.values.flatMap { $0.map(\.id) })
            let subjects = Set(cargo.lines.map(\.id))
            items = board.items.filter { subjects.contains($0.id) }
            boxes = board.boxes
            evidence = board.observations.map(\.id)
            photos = cargo.lines.flatMap {
                [$0.beforePhotoID, $0.loadingPhotoID, $0.deliveryPhotoID].compactMap { $0 }
            }
            stickers = board.stickers.map(\.id)
            requests = board.charges.filter { $0.value.kind == .extraRequested }.map(\.id)
            releases = board.releases.map(\.id)
            updates = board.issues.mapValues(\.id)
        }
    }
}

public enum TruckStageError: LocalizedError, Equatable {
    case changed

    public var errorDescription: String? {
        "The move changed. Review the latest counts before changing stages."
    }
}
