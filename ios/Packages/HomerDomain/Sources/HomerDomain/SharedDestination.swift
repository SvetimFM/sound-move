import Foundation
import HomerContracts

/// The visible destination of a shared or pasted item. This is a review
/// snapshot only. It never travels with an inbox item or into a PDF.
public struct SharedDestination: Equatable, Sendable {
    public let move: MoveProjection
    public let origin: String
    public let destination: String
    public let pickup: DateWindow?
    private let stage: MoveStageChangedStage

    public init(_ board: MoveBoard) {
        move = board.move
        origin = Self.label(board.origin, fallback: "Origin")
        destination = Self.label(board.destination, fallback: "Destination")
        pickup = board.pickup
        stage = board.stage
    }

    private static func label(_ home: HomeProjection?, fallback: String) -> String {
        guard let home else { return fallback }
        let place = [home.address.city, home.address.region].filter { !$0.isEmpty }.joined(separator: ", ")
        return place.isEmpty ? "Undecided" : place
    }

    public var route: String { "\(origin) → \(destination)" }
    public var reference: String { "Move \(move.id.uuidString.prefix(8))" }
    public var isClosed: Bool { stage == .closed }

    public func matches(_ board: MoveBoard?) -> Bool {
        board.map(SharedDestination.init) == self
    }

    /// The picker needs to describe a local erasure even if its local
    /// summary failed. Never show counts obtained for another household.
    public static func switching(local: UUID?, summary: HouseholdSummary?) -> String {
        let pending =
            " Pending PDFs and messages stay separate on this iPhone. Nothing is added to another household automatically. Open Shared items to review or discard each copy."
        let counts: String
        if let local, let summary, local == summary.householdId {
            let rooms = "\(summary.roomCount) room\(summary.roomCount == 1 ? "" : "s")"
            let documents = "\(summary.documentCount) document\(summary.documentCount == 1 ? "" : "s")"
            counts = " (\(rooms), \(documents))"
        } else {
            counts = ""
        }
        return "This iPhone’s household\(counts) hasn’t synced to iCloud. Switching removes it from this iPhone."
            + pending
    }
}
