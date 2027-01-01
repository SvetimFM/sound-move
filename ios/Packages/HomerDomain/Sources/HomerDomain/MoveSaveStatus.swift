import Foundation
import HomerContracts

/// A completed local write and the next read are separate outcomes. Keep only
/// the *kind* of change in the recovery screen. A later read always uses the
/// current log, even if somebody else has corrected or removed the entry.
public struct MoveSaveStatus: Equatable, Sendable {
    public enum Change: CaseIterable, Sendable {
        case payment, refund, expense, request, delivery, issue, offer, reservation, schedule, crew, rental
        case home, visit, reminder, room, item, carton, document, removal, other

        public init(_ action: MoveAction) {
            switch action {
            case .money(let kind, _, _, _, _):
                switch kind {
                case .payment: self = .payment
                case .refund: self = .refund
                case .expense: self = .expense
                case .extraRequested: self = .request
                case .unrecognized: self = .other
                }
            case .release: self = .delivery
            case .issue, .lossValues, .releaseContact: self = .issue
            case .offer, .chooseReference: self = .offer
            case .reservation: self = .reservation
            case .book, .chooseBooking, .utilityDay: self = .schedule
            case .crew: self = .crew
            case .homeItem: self = .home
            case .journal: self = .visit
            case .task, .mailReview, .bagReady: self = .reminder
            case .delete, .eraseCost, .removeRelease: self = .removal
            default: self = .other
            }
        }

        public var title: String {
            switch self {
            case .payment: "Payment entry saved"
            case .refund: "Refund entry saved"
            case .expense: "Expense saved"
            case .request: "Extra request saved"
            case .delivery: "Delivery report saved"
            case .issue: "Issue updated"
            case .offer: "Offer details saved"
            case .reservation: "Reservation details saved"
            case .schedule: "Dates saved"
            case .crew: "Crew log updated"
            case .rental: "Rental visit saved"
            case .home: "Home record updated"
            case .visit: "Note saved"
            case .reminder: "Checklist updated"
            case .room: "Room added"
            case .item: "Item updated"
            case .carton: "Box plan saved"
            case .document: "Document saved"
            case .removal: "Removal recorded"
            case .other: "Change saved"
            }
        }
    }

    public struct Waiting: LocalizedError, Equatable, Sendable {
        public var errorDescription: String? {
            "Your last change is saved. Reload this move before adding another entry."
        }
    }

    public private(set) var pending: Change?
    public private(set) var triedAgain = false

    public init() {}

    public var detail: String? {
        guard let pending else { return nil }
        let lead =
            triedAgain
            ? "This device saved the change, but the move still won’t open. Try reloading later or reopen the move."
            : "This device saved the change. Reload the move to see the latest records."
        switch pending {
        case .payment, .refund, .expense, .request:
            return lead + " Check the ledger before recording another amount."
        default:
            return lead + " You don’t need to save it again."
        }
    }

    public func requireCurrent() throws {
        if pending != nil { throw Waiting() }
    }

    /// Only errors before storage returns can take the caller back to the editor.
    public func recording<Value>(
        _ change: Change, write: () throws -> Value, refresh: () throws -> Void
    ) throws -> (value: Value, status: Self) {
        try requireCurrent()
        let value = try write()
        return (value, Self.afterSaving(change, refresh: refresh))
    }

    /// Also used when a document has already finished saving asynchronously.
    public static func afterSaving(_ change: Change, refresh: () throws -> Void) -> Self {
        var status = Self()
        do { try refresh() } catch { status.pending = change }
        return status
    }

    /// No command, old snapshot, form contents or sync callback is retained for a retry.
    public func reload(_ refresh: () throws -> Void) -> Self {
        guard let pending else { return self }
        var status = Self.afterSaving(pending, refresh: refresh)
        status.triedAgain = status.pending != nil
        return status
    }
}
