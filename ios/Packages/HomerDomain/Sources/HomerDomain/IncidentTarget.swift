import Foundation
import HomerContracts

/// An in-memory reading destination. Never persist the position in a list or
/// treat the reminder as authority to edit an older version.
public struct IncidentTarget: Sendable, Hashable {
    public let entryID: UUID
    private let household: UUID
    private let move: UUID

    public init(_ entryID: UUID, on board: MoveBoard) {
        self.entryID = entryID
        household = board.move.householdId
        move = board.move.id
    }

    public func belongs(to board: MoveBoard) -> Bool {
        household == board.move.householdId && move == board.move.id
    }

    public func label(on board: MoveBoard) -> String? {
        guard belongs(to: board) else { return nil }
        return board.deliveryReportLabel(entryID) ?? board.chargeReportLabel(entryID)
    }

    public func deliveryLabel(on board: MoveBoard) -> String? {
        guard belongs(to: board) else { return nil }
        return board.deliveryReportLabel(entryID)
    }
}

extension MoveBoard {
    /// A contact in the activity log belongs to its original report.
    /// During partial sync keep a missing parent unavailable. Never
    /// fall through to the general deletion path for these records.
    public func deliveryHistoryTarget(_ id: UUID) -> IncidentTarget? {
        if let contact = releaseContacts.first(where: { $0.id == id }) {
            let parent = contact.value.reportId
            let target = releases.contains(where: { $0.id == parent }) ? parent : id
            return IncidentTarget(target, on: self)
        }
        return releases.contains(where: { $0.id == id }) ? IncidentTarget(id, on: self) : nil
    }

    /// Keep the saved ID even when the new count is not readable yet.
    /// On reload it can show this report or the unavailable state.
    public func targetForNewReport(_ id: UUID, after save: MoveSaveStatus) -> IncidentTarget? {
        guard save.pending != nil || incidents.count > IncidentDirectory.inlineLimit else { return nil }
        return IncidentTarget(id, on: self)
    }

    /// A missing target is distinct from a request for the full list. A
    /// closed report is still available, but its old draft is not.
    public func reports(focusing selected: IncidentTarget?) -> [MoveIncident] {
        guard let selected else { return reportsForReview }
        guard selected.belongs(to: self),
            let incident = incidents.first(where: { $0.id == selected.entryID })
        else { return [] }
        return [incident]
    }
}
