import Foundation
import HomerContracts

/// An all-day prompt for a Seattle endpoint. No address or plate goes to
/// the temporary worksheet. An empty-container drop happens at the origin.
/// The collection date is not evidence of delivery to the new home.
public struct StreetStop: Equatable, Hashable, Sendable {
    public enum Side: String, Sendable, CaseIterable { case pickup, delivery }
    public let side: Side
    public let day: CalendarDate?
    public let container: Bool
    private let revision: String

    public var signDay: CalendarDate? { StreetReview.signReminder(day) }

    func completion(_ base: String) -> String { "street-" + base + "-" + revision }

    static func legacy(_ key: String) -> Bool {
        [
            "curb-pickup", "curb-delivery", "post-pickup", "post-delivery",
            "container-pickup", "container-delivery",
        ].contains(key)
    }

    init?(_ board: MoveBoard, side: Side) {
        let from = side == .pickup
        let home = from ? board.origin : board.destination
        guard MoveRoute.isSeattle(home?.address) else { return nil }
        self.side = side
        let kinds: [MoveBookingRecordedKind] = from ? [.pickup, .parkingOrigin] : [.delivery, .parkingDestination]
        let pending = board.competingDates.filter { kinds.contains($0.kind) }
        let bookings = board.bookings.filter { kinds.contains($0.value.kind) }
        let intent = from ? board.pickup : board.delivery
        let offer = from ? board.selected?.value.terms.pickup : board.selected?.value.terms.delivery
        let containers = board.reservations.filter { $0.value.terms.kind == .container }
        container = board.plan?.method == .container || !containers.isEmpty
        var candidates = [intent?.earliestOn, offer?.earliestOn].compactMap { $0 }
        candidates += bookings.map(\.value.startOn)
        if from {
            candidates += containers.compactMap { $0.value.terms.startWindow?.earliestOn }
        }
        day = pending.isEmpty ? candidates.min(by: { $0.description < $1.description }) : nil

        var references = bookings.map(\.id)
        let edits = board.routeRevision
        if let version = from ? edits.origin : edits.destination { references.append(version) }
        if from, let window = edits.window { references.append(window) }
        // Keeping the original booking after a conflict is still a new
        // decision. A previously checked task belongs to the earlier plan.
        let relevant = Set(board.entries.compactMap { e -> UUID? in
            guard case .moveBookingRecorded(let booking) = e.event, kinds.contains(booking.kind)
            else { return nil }
            return e.streamId
        })
        for entry in board.entries {
            if case .moveBookingChosen(let selection) = entry.event, relevant.contains(selection.keepId) {
                references.append(entry.streamId)
            }
        }
        // Changing carriers or switching away and back calls for a fresh
        // review. A budget-only save keeps the same consecutive run.
        var run: UUID?
        for entry in board.entries.reversed() {
            guard case .movePlanSelected(let other) = entry.event else { continue }
            guard other.method == board.plan?.method, other.offerId == board.plan?.offerId else { break }
            run = entry.streamId
        }
        if let run { references.append(run) }
        references += pending.flatMap(\.ids)
        if from { references += containers.map(\.id) }
        revision = CostContext.streetKey(
            board, home: home, side: side, windows: [intent, offer],
            references: references, container: container)
    }
}

extension MoveTask {
    public var streetAction: String? {
        guard let street else { return nil }
        let purpose = id.hasPrefix("post-") ? "notice" : "parking"
        return "Check \(street.side.rawValue) \(purpose)"
    }
}

extension MoveBoard {
    public var streetStops: [StreetStop] {
        StreetStop.Side.allCases.compactMap { StreetStop(self, side: $0) }
    }
}
