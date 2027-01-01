import Foundation
import HomerContracts

/// Both ends need attention. Neither a city label nor a selected mover
/// identifies who supplies electricity or who pays a water bill.
public enum UtilityHome: String, Sendable, CaseIterable, Identifiable {
    case old, new
    public var id: String { rawValue }
    public var kind: MoveBookingRecordedKind { self == .old ? .servicesOld : .servicesNew }
    public var taskID: String { "services-" + rawValue }
    public var taskTitle: String {
        self == .old ? "Confirm final bills at the old home" : "Confirm service at the new home"
    }
    public var action: String { self == .old ? "Old home utilities" : "New home utilities" }
}

extension MoveBookingRecordedKind {
    public var utilityHome: UtilityHome? {
        switch self {
        case .servicesOld: .old
        case .servicesNew: .new
        default: nil
        }
    }
}

/// An independent handover day is optional. Use only the corresponding
/// truck date as a fallback for an early prompt, never to fill the form.
/// The worksheet contains no address, account, role or contact information.
public struct UtilityStop: Sendable, Equatable, Hashable, Identifiable {
    public let home: UtilityHome
    public let date: CalendarDate?
    public let truck: CalendarDate?
    public let disputed: Bool
    public let bookingID: UUID?
    public let completion: String
    public var id: String { completion }
    public var dayCompletion: String { completion + "-day" }
    public var reminder: CalendarDate? {
        guard !disputed, let anchor = date ?? truck else { return nil }
        return anchor.shifted(-14)
    }

    public init(_ board: MoveBoard, home: UtilityHome) {
        self.home = home
        let from = home == .old
        let service = home.kind
        let travel: MoveBookingRecordedKind = from ? .pickup : .delivery
        let saved = board.bookings.last { $0.value.kind == service }
        let pending = board.competingDates
        let valid =
            saved.map { record in
                record.value.startOn == record.value.endOn
                    && CalendarDateMath.isReal(record.value.startOn)
                    && record.value.label == service.label
            } ?? true
        disputed = !valid || pending.contains { $0.kind == service }
        bookingID = disputed ? nil : saved?.id
        date = disputed ? nil : saved?.value.startOn
        let travelWindow = from ? board.pickup : board.delivery
        truck = pending.contains { $0.kind == travel } ? nil : travelWindow?.earliestOn

        let relevant = Set(
            board.entries.compactMap { e -> UUID? in
                guard case .moveBookingRecorded(let r) = e.event,
                    r.kind == service || r.kind == travel
                else { return nil }
                return e.streamId
            })
        var references = Array(relevant)
        for entry in board.entries {
            // A deletion can expose an older date. The batch includes an
            // explicit reset without retaining the day or the removed ID.
            if case .moveTaskChanged(let task) = entry.event, !task.done && task.key == home.taskID {
                references.append(entry.streamId)
            }
            if case .moveBookingChosen(let selection) = entry.event, relevant.contains(selection.keepId) {
                references.append(entry.streamId)
            }
        }
        let edits = board.routeRevision
        if let version = from ? edits.origin : edits.destination { references.append(version) }
        if from, let window = edits.window { references.append(window) }
        // Include consecutive versions of the offered travel window.
        // A price-only edit should not undo either home's work.
        var previous: DateWindow?
        let offers = Dictionary(board.offers.map { ($0.id, $0.value.terms) }, uniquingKeysWith: { a, _ in a })
        for entry in board.entries {
            guard case .movePlanSelected(let plan) = entry.event else { continue }
            let terms = plan.offerId.flatMap { offers[$0] }
            let next = from ? terms?.pickup : terms?.delivery
            if previous != next { references.append(entry.streamId) }
            previous = next
        }
        let key = CostContext.utilityKey(board, home: home, window: travelWindow, service: date, references: references)
        completion = home.taskID + "-" + key
    }

    func booking(on board: MoveBoard, day: CalendarDate) throws -> MoveBookingRecorded {
        guard !disputed, self == UtilityStop(board, home: home) else { throw MoveInputError.reference }
        guard CalendarDateMath.isReal(day), (1900...2199).contains(day.year), date != day else {
            throw UtilityDateError.change
        }
        return .init(
            type: "move.booking_recorded", moveId: board.move.id, kind: home.kind,
            label: home.kind.label, startOn: day, endOn: day, supersedesId: bookingID)
    }
}

public enum UtilityDateError: LocalizedError, Equatable {
    case change
    public var errorDescription: String? { "Choose a different calendar date between 1900 and 2199." }
}

extension MoveBoard {
    /// Removal of a correction can restore byte-for-byte identical dates.
    /// Reopen both reviews and retire earlier sheets for this home. Use the
    /// existing reversible task event so the household sees the reset and
    /// never needs to keep the erased contents to detect a stale screen.
    func utilityReset(removing id: UUID, context: CommandContext) throws -> EventEnvelope? {
        guard let row = entries.first(where: { $0.streamId == id }) else { return nil }
        let kind: MoveBookingRecordedKind
        switch row.event {
        case .moveBookingRecorded(let booking): kind = booking.kind
        case .moveBookingChosen(let decision):
            guard let source = entries.first(where: { $0.streamId == decision.keepId }),
                case .moveBookingRecorded(let booking) = source.event
            else { return nil }
            kind = booking.kind
        default: return nil
        }
        let home: UtilityHome
        switch kind {
        case .servicesOld, .pickup: home = .old
        case .servicesNew, .delivery: home = .new
        default: return nil
        }
        if kind.utilityHome == nil
            && !entries.contains(where: { e in
                switch e.event {
                case .moveBookingRecorded(let value): return value.kind == home.kind
                case .moveTaskChanged(let value): return value.key.hasPrefix(home.taskID + "-")
                default: return false
                }
            })
        {
            return nil
        }
        let (actor, provenance) = EventEnvelopeBuilder.userActionProvenance(context: context)
        let reset = MoveTaskChanged(type: "move.task_changed", moveId: move.id, key: home.taskID, done: false)
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 1, householdId: move.householdId, streamType: .moveEntry,
            streamId: DeterministicID.derive(from: context.commandId, index: 0), event: .moveTaskChanged(reset),
            actor: actor, provenance: provenance, proposalId: nil, context: context)
    }
}
