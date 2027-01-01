import Foundation
import HomerContracts

public struct HouseholdDecision: Identifiable, Equatable, Sendable {
    public enum Kind: Sendable, Equatable { case warranty, service, review }

    public let id: String
    public let item: ItemProjection
    public let kind: Kind
    public let day: CalendarDate?
    public let title: String
    public let detail: String
    public let needsAttention: Bool
}

public extension SettledRoom {
    var pieces: Int { items.reduce(0) { $0 + $1.quantity } }
}

/// A digest of confirmed household facts. A warranty end is a date entered
/// by the resident, never a promise of coverage. Boxes and pieces do not add.
public struct HomeOverview: Sendable {
    public let delivered: Int
    public let personal: Int
    public let personalBoxes: Int
    public let acquired: Int
    public let boxes: Int
    public let rooms: Int
    public let hasWarrantyDate: Int
    public let needsWarrantyReview: Int
    public let carePlans: Int
    public let pending: [HouseholdDecision]
    public let privateReviews: [ItemProjection]
    public var total: Int { delivered + personal + acquired }
    public var summary: String {
        var lines = ["\(delivered) pieces confirmed"]
        if personal > 0 { lines.append("\(personal) brought home separately") }
        if acquired > 0 { lines.append("\(acquired) added later") }
        lines.append("\(boxes) boxes checked" + (personalBoxes > 0 ? " (\(personalBoxes) brought home separately)" : ""))
        lines.append("\(rooms) rooms")
        return lines.joined(separator: " · ")
    }

    public init(_ board: MoveBoard, today: CalendarDate) {
        let cargo = Reconciliation(board)
        self.init(board, today: today, rooms: board.settledRooms(in: cargo), cargo: cargo)
    }

    init(_ board: MoveBoard, today: CalendarDate, rooms: [SettledRoom], cargo: Reconciliation) {
        let items = rooms.flatMap(\.items)
        let confirmed = Set(items.map(\.id))
        self.rooms = rooms.count
        boxes = rooms.reduce(0) { $0 + $1.boxes.count }
        personal = cargo.itemCount.personal
        personalBoxes = cargo.boxCount.personal
        delivered = items.filter { !board.isAfterMove($0) }.reduce(0) { $0 + $1.quantity } - personal
        acquired = board.additions.reduce(0) { $0 + $1.quantity }
        hasWarrantyDate = items.filter { board.homeRecords[$0.id]?.value.warrantyEndsOn != nil }.count
        carePlans = items.filter { board.homeRecords[$0.id]?.value.careOn != nil }.count
        needsWarrantyReview = rooms.flatMap(\.warrantyCandidates).filter { board.homeRecords[$0.id]?.value.warrantyEndsOn == nil }.count
        privateReviews = board.items.filter { !confirmed.contains($0.id) && board.homeHistory[$0.id] != nil }
        var decisions: [HouseholdDecision] = []
        for item in items {
            if board.homeHistory[item.id]?.unsettled == true {
                decisions.append(.init(id: "review-" + item.id.uuidString, item: item, kind: .review, day: nil,
                    title: "Review household edits", detail: item.label, needsAttention: true))
            }
            guard let card = board.homeRecords[item.id] else { continue }
            for (name, date) in [("warranty", card.value.warrantyEndsOn), ("care", card.value.careOn)] {
                guard let date else { continue }
                let id = card.taskKey(name, on: date)
                guard !board.done.contains(id) else { continue }
                let left = CalendarDateMath.daysBetween(today, date)
                let warranty = name == "warranty"
                let when: String
                if left < 0 {
                    when = warranty ? "Recorded warranty end passed" : "Service overdue"
                } else if left == 0 {
                    when = warranty ? "Warranty date today" : "Service due today"
                } else {
                    when = warranty ? "Check warranty" : "Planned service"
                }
                decisions.append(.init(id: id, item: item, kind: warranty ? .warranty : .service, day: date, title: when,
                    detail: item.label + " · " + date.description, needsAttention: left <= (warranty ? 30 : 7)))
            }
        }
        pending = decisions.sorted { a, b in
            (a.day?.description ?? "", a.item.label, a.id) < (b.day?.description ?? "", b.item.label, b.id)
        }
    }
}

public extension MoveBoard {
    var householdStarted: Bool { stage == .closed || phases.contains { $0.value.stage == .closed } }
}
