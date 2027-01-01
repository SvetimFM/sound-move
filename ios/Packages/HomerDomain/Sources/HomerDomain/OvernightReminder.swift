import Foundation
import HomerContracts

/// The public task name stays stable in a calendar. Its check belongs to
/// one set of travel decisions. A completed bag check says nothing about
/// individual items or which questions were relevant to the household.
public struct OvernightReminder: Equatable, Sendable {
    public static let task = "essentials"
    public static let prefix = task + "-"
    public let completion: String
    public let done: Bool
    public static func recognizes(_ key: String) -> Bool {
        key == task || key.hasPrefix(prefix)
    }

    public init(_ board: MoveBoard) {
        let dates = Set(
            board.entries.compactMap { entry -> UUID? in
                guard case .moveBookingRecorded(let booking) = entry.event,
                    booking.kind == .pickup || booking.kind == .delivery
                else { return nil }
                return entry.streamId
            })
        var revisions = dates
        var prior: MovePlanSelected?
        var legacy = false
        var hasVersionedMark = false
        // A return to the same dates or method is still another journey.
        // Only the choice of transport matters here, not a packing preference.
        for entry in board.entries {
            switch entry.event {
            case .moveBookingRecorded where dates.contains(entry.streamId):
                legacy = false
            case .moveBookingChosen(let selection) where dates.contains(selection.keepId):
                revisions.insert(entry.streamId)
                legacy = false
            case .movePlanSelected(let plan):
                if plan.method != prior?.method || plan.offerId != prior?.offerId {
                    revisions.insert(entry.streamId)
                    legacy = false
                }
                prior = plan
            case .moveTaskChanged(let task) where task.key == Self.task:
                legacy = task.done
                if !task.done { revisions.insert(entry.streamId) }
            case .moveTaskChanged(let task) where task.key.hasPrefix(Self.prefix):
                hasVersionedMark = true
            default: break
            }
        }
        let key = Self.prefix + CostContext.overnightKey(board, revisions: revisions)
        completion = key
        // Older native builds saved the plain task name. Preserve a confirmed
        // check only on the original, unchanged route and before any new mark.
        done = board.done.contains(key) || (legacy && !hasVersionedMark && board.routeRevision == RouteRevision())
    }
}

extension MoveBoard {
    func overnightReset(removing id: UUID, context: CommandContext) throws -> EventEnvelope? {
        guard let removed = entries.first(where: { $0.streamId == id }),
            entries.contains(where: { entry in
                guard case .moveTaskChanged(let value) = entry.event else { return false }
                return OvernightReminder.recognizes(value.key) && value.done
            })
        else { return nil }
        switch removed.event {
        case .moveBookingRecorded(let value):
            guard value.kind == .pickup || value.kind == .delivery else { return nil }
        case .moveBookingChosen(let decision):
            guard
                entries.contains(where: { row in
                    guard row.streamId == decision.keepId, case .moveBookingRecorded(let value) = row.event else {
                        return false
                    }
                    return value.kind == .pickup || value.kind == .delivery
                })
            else { return nil }
        case .movePlanSelected: break
        case .moveOfferRecorded:
            guard
                entries.contains(where: { row in
                    if case .movePlanSelected(let plan) = row.event { return plan.offerId == id }
                    return false
                })
            else { return nil }
        default: return nil
        }
        // This marker leaves no copy of a withdrawn date or offer.
        let (actor, provenance) = EventEnvelopeBuilder.userActionProvenance(context: context)
        let reset = MoveTaskChanged(
            type: "move.task_changed", moveId: move.id, key: OvernightReminder.task, done: false)
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 1, householdId: move.householdId, streamType: .moveEntry,
            streamId: DeterministicID.derive(from: context.commandId, index: 0), event: .moveTaskChanged(reset),
            actor: actor, provenance: provenance, proposalId: nil, context: context)
    }
}
