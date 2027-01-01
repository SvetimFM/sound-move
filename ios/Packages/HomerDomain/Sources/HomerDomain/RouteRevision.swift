import Foundation
import HomerContracts

/// Only the identities of the winning edits. Reusing an old address or date
/// must not restore a permission a household previously checked off. Keep
/// the address payloads and other household events out of the move history.
public struct RouteRevision: Hashable, Sendable {
    private(set) var origin: UUID?
    private(set) var destination: UUID?
    private(set) var window: UUID?

    public init() {}

    public init(_ events: [EventEnvelope], for move: MoveProjection) {
        for e in EventOrder.sorted(events) where e.householdId == move.householdId {
            switch e.event {
            case .homeAddressSet(let v) where e.streamType == .household && e.streamId == move.householdId:
                if v.homeId == move.originHomeId { origin = e.id }
                if v.homeId == move.destinationHomeId { destination = e.id }
            case .moveDateWindowChanged(let v)
                where e.streamType == .move && e.streamId == move.id && v.moveId == move.id:
                window = e.id
            default: continue
            }
        }
    }
}
