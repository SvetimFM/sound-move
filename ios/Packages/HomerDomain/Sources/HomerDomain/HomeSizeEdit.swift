import Foundation
import HomerContracts

public enum HomeSizeIssue: Error, LocalizedError, Equatable {
    case changed, unchanged, missing
    public var errorDescription: String? {
        switch self {
        case .changed: "This home or the moves using it changed. Reopen home sizes and check the current record."
        case .unchanged: "This home already has those settings."
        case .missing: "Choose a bedroom count to record a size."
        }
    }
}

/// An optional household fact for one end of a move. This draft never
/// knows the other home's street address or borrows its size.
public struct HomeSizeEdit: Equatable, Sendable {
    public enum Role: String, Sendable, CaseIterable {
        case origin, destination
        public var label: String { self == .origin ? "Moving from" : "Moving to" }
        public var place: String { self == .origin ? "current home" : "new home" }
        public func home(on board: MoveBoard) -> HomeProjection? {
            self == .origin ? board.origin : board.destination
        }
        public func summary(on board: MoveBoard) -> String {
            guard let size = home(on: board)?.size, (0...10).contains(size.bedrooms) else { return "No size recorded" }
            return HomeSizeEdit.bedrooms(size.bedrooms) + " · " + HomeSizeEdit.capacity(size.bedrooms)
        }
    }
    public let moveID: UUID
    public let role: Role
    private let originID: UUID
    private let destinationID: UUID
    private let phaseID: UUID?
    private let target: HomeProjection
    public var householdID: UUID { target.householdId }
    public var homeID: UUID { target.id }
    public var recorded: HomeSizeInfo? { target.size }

    /// A nil choice keeps even a detailed size for which the picker has
    /// no exact band. A blank first entry cannot issue a command.
    public var band: HomeSizeBand?
    public var garage: Bool
    public var basement: Bool
    public var storage: Bool

    public init(_ board: MoveBoard, role: Role) throws {
        guard board.stage == .planning, board.origin != nil, board.destination != nil,
            board.move.originHomeId != board.move.destinationHomeId, let selected = role.home(on: board),
            selected.householdId == board.move.householdId
        else { throw HomeSizeIssue.changed }
        moveID = board.move.id
        self.role = role
        phaseID = board.phases.last?.id
        target = selected
        originID = board.move.originHomeId
        destinationID = board.move.destinationHomeId
        garage = selected.size?.hasGarage ?? false
        basement = selected.size?.hasBasement ?? false
        storage = selected.size?.hasStorageUnit ?? false
    }

    public static func bedrooms(_ count: Int) -> String {
        switch count {
        case 0: "Studio"
        case 1: "1 bedroom"
        case 4: "4+ bedrooms"
        default: "\(count) bedrooms"
        }
    }
    private static func capacity(_ count: Int) -> String {
        let estimate = HomeCapacityEstimator.comfortableCapacity(bedrooms: count)
        return InventoryPrecision.range(estimate.lowCuFt, estimate.highCuFt) + " ft³"
    }

    public var proposed: HomeSizeInfo? {
        guard let count = band?.bedrooms ?? recorded?.bedrooms, (0...10).contains(count) else { return nil }
        let area: AreaRange
        if let original = recorded, original.bedrooms == count || original.floorArea.method != "size_band" {
            area = original.floorArea
        } else if let band {
            area = band.floorArea
        } else {
            return nil
        }
        guard area.lowSqFt.isFinite, area.highSqFt.isFinite, area.lowSqFt >= 0, area.highSqFt >= area.lowSqFt,
            area.highSqFt <= 20_000,
            area.confidence.map({ (0...1).contains($0) }) ?? true
        else {
            return nil
        }
        return HomeSizeInfo(
            bedrooms: count, floorArea: area,
            hasGarage: garage, hasBasement: basement, hasStorageUnit: storage)
    }

    public var changed: Bool { proposed != nil && proposed != recorded }
    public var summary: String {
        guard let proposed else { return "Choose a bedroom count or skip this step." }
        return Self.bedrooms(proposed.bedrooms) + " · " + Self.capacity(proposed.bedrooms)
    }
    public var areaNote: String? {
        guard let area = proposed?.floorArea else { return nil }
        let amount = InventoryPrecision.range(area.lowSqFt, area.highSqFt) + " ft²"
        if area.method == "size_band" {
            return "The record includes a rough floor area of " + amount
                + " from the bedroom band. Confidence " + InventoryEstimate.score(area.confidence) + "."
        }
        return "Keeps the recorded floor area of " + amount + " and its original source."
    }

    public func current(_ board: MoveBoard) -> Bool {
        board.stage == .planning && board.phases.last?.id == phaseID && board.move.id == moveID
            && board.move.householdId == householdID
            && board.move.originHomeId == originID && board.move.destinationHomeId == destinationID
            && board.origin != nil && board.destination != nil && role.home(on: board) == target
    }

    public func command(on board: MoveBoard, context: CommandContext) throws -> EventEnvelope {
        guard current(board) else { throw HomeSizeIssue.changed }
        guard let size = proposed else { throw HomeSizeIssue.missing }
        guard changed else { throw HomeSizeIssue.unchanged }
        let changes = try Commands.setHomeSize(
            householdId: householdID, homeId: homeID, bedrooms: size.bedrooms, floorArea: size.floorArea,
            hasGarage: size.hasGarage, hasBasement: size.hasBasement, hasStorageUnit: size.hasStorageUnit,
            context: context)
        guard changes.count == 1, let change = changes.first else { throw HomeSizeIssue.changed }
        return change
    }
}

extension MoveBoard {
    /// A planning shortcut may not displace a warning or become the
    /// next action after a handoff. The Rooms page retains the record.
    public var showSpaceShortcut: Bool {
        stage == .planning && !items.isEmpty && origin != nil && destination != nil
            && move.originHomeId != move.destinationHomeId
    }
}
