import Foundation
import HomerContracts

/// One room's packing deadline on the move-home timeline card (docs/briefs/core-2-3-packing.md
/// Core 3: "Packing timeline... a dated checklist... shows as a card on move home: 'Start packing
/// the garage by Oct 30'").
public struct PackingTimelineEntry: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let roomName: String
    public let roomKind: RoomKind
    /// The date by which packing this room should start, so it's finished before the move.
    public let startByOn: CalendarDate

    public init(id: UUID, roomName: String, roomKind: RoomKind, startByOn: CalendarDate) {
        self.id = id
        self.roomName = roomName
        self.roomKind = roomKind
        self.startByOn = startByOn
    }
}

/// Builds the packing timeline: a dated, ordered checklist of which room to start packing when,
/// from the move's own date window and which rooms actually have moving items (docs/briefs/
/// core-2-3-packing.md Core 3). Deterministic domain logic - the model may only annotate an entry
/// with a note elsewhere (the brief: "a dated checklist... which the model can annotate"); the
/// dates and order themselves never come from a model.
public enum PackingTimelineBuilder {
    /// The documented packing-order rule (brief: "Rarely used rooms go first and the kitchen and
    /// bathroom last"): storage, the garage and outdoor space are rarely touched day to day, so
    /// they can be packed earliest with no disruption; the kitchen and bathroom are used every day
    /// right up to moving day, so they're packed last, bathroom last of all (its contents are
    /// needed right up until departure). A room kind with no entry here (there are none today -
    /// every RoomKind is listed) would sort after every listed kind, never crash.
    static let packingOrder: [RoomKind] = [
        .storage, .garage, .outdoor, .office, .other, .living, .dining, .bedroom, .kitchen, .bathroom,
    ]

    private static func rank(_ kind: RoomKind) -> Int {
        packingOrder.firstIndex(of: kind) ?? packingOrder.count
    }

    /// Builds the timeline. `rooms` is every room in the home; `movingItems` is the household's
    /// moving inventory (`InventoryTotals.movingItems`) - only rooms that actually have at least
    /// one moving item get a timeline entry, so an empty room never shows up with nothing to pack.
    /// `today` is the caller's own notion of "now", as a `CalendarDate` in the home's timezone
    /// (never read from the wall clock here, so this stays a pure, testable function). Returns an
    /// empty list when no move date has been set yet - there is no real deadline to compute
    /// against (an invented one would contradict CLAUDE.md invariant 7's "never guess silently").
    public static func build(
        rooms: [RoomProjection], movingItems: [ItemProjection], moveDateWindow: DateWindow?, today: CalendarDate,
    ) -> [PackingTimelineEntry] {
        guard let moveOn = moveDateWindow?.earliestOn else { return [] }

        let roomIdsWithMovingItems = Set(movingItems.map(\.roomId))
        let roomsToSchedule = rooms.filter { roomIdsWithMovingItems.contains($0.id) }
        guard !roomsToSchedule.isEmpty else { return [] }

        let ordered = roomsToSchedule.sorted { lhs, rhs in
            let lhsRank = rank(lhs.kind)
            let rhsRank = rank(rhs.kind)
            if lhsRank != rhsRank { return lhsRank < rhsRank }
            // Deterministic tiebreak within the same room kind (two bedrooms, say), rather than
            // whatever order the caller's own array happened to be in.
            return lhs.name < rhs.name
        }

        // Never floored to a minimum of 1: the move date can legitimately be today (0 days left)
        // or, in principle, already past (negative) - both mean "no real lead time remains", so
        // every room's offset clamps to 0 below rather than overshooting past the move date by
        // the padding a forced minimum would otherwise introduce.
        let totalDays = CalendarDateMath.daysBetween(today, moveOn)
        let clampedTotalDays = max(totalDays, 0)
        let count = ordered.count
        return ordered.enumerated().map { index, room in
            let fraction = Double(index + 1) / Double(count)
            let offsetDays = Int((Double(totalDays) * fraction).rounded())
            let startByOn = CalendarDateMath.addingDays(min(max(offsetDays, 0), clampedTotalDays), to: today)
            return PackingTimelineEntry(id: room.id, roomName: room.name, roomKind: room.kind, startByOn: startByOn)
        }
    }
}
