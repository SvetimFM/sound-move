import Foundation
import HomerContracts

public enum BoxLabelError: LocalizedError, Equatable {
    case full, stale, resolved, confirm
    public var errorDescription: String? {
        switch self {
        case .full: "There aren’t enough free box numbers. Each home can use numbers 1 through 9999."
        case .stale: "The box list changed. Reopen the record and match the label again."
        case .resolved: "This number is no longer shared. Check the current labels."
        case .confirm: "Match the physical carton to this record before saving."
        }
    }
}

/// Several cartons share a printed number. The ordinal distinguishes
/// rows on screen only. Keep all IDs so a third box arriving or being
/// removed during a condition review invalidates the earlier selection.
public struct BoxNumberConflict: Hashable, Sendable {
    public let number: Int
    public let position: Int
    private let identities: [UUID]
    public var count: Int { identities.count }
    public var title: String { "Box \(number) · record \(position) of \(count)" }
    public var warning: String {
        "\(count) boxes use number \(number). Match the QR label, photo or contents to this record."
    }

    public static func index(_ boxes: [BoxProjection]) -> [UUID: Self] {
        var result = [UUID: Self]()
        for group in BoxManifest.duplicateNumberGroups(boxes) {
            let identities = group.map(\.id)
            for (i, box) in group.enumerated() {
                result[box.id] = .init(number: box.number, position: i + 1, identities: identities)
            }
        }
        return result
    }
}

/// Preview one specific label change. The carton ID encoded in the QR
/// label never changes. A new collision after a later sync is distinct.
public struct BoxRelabel: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let moveID: UUID
    public let householdID: UUID
    public let carton: BoxFinder.Carton
    public let replacement: Int
    public var original: Int { carton.location.number }
    private let label: BoxProjection
    private let group: BoxNumberConflict
    private let stageID: UUID?
    private let stickers: [UUID]

    public init(on board: MoveBoard, boxID: UUID) throws {
        guard let box = board.boxes.first(where: { $0.id == boxID }) else { throw BoxLabelError.stale }
        let index = BoxFinder(board)
        guard let chosen = index.box(boxID),
            let conflict = index.cargo.lines.first(where: { $0.id == boxID && $0.subject == .box })?.collision
        else { throw BoxLabelError.resolved }
        guard let number = BoxManifest.nextNumber(board.boxes) else { throw BoxLabelError.full }
        id = box.id
        moveID = board.move.id
        householdID = board.move.householdId
        label = box
        carton = chosen
        replacement = number
        group = conflict
        stageID = board.phases.last?.id
        stickers = board.stickers.filter { $0.value.subject == .box && $0.value.subjectId == boxID }.map(\.id)
    }

    public func correction(on board: MoveBoard, matched: Bool, context: CommandContext) throws -> EventEnvelope {
        guard matched else { throw BoxLabelError.confirm }
        guard self == (try? BoxRelabel(on: board, boxID: id)) else { throw BoxLabelError.stale }
        return try BoxCommands.correctBox(
            householdId: householdID, boxId: id, field: .number,
            value: String(replacement), previousValue: String(original), context: context)
    }
}

/// Keep the label numbers shown while a plan is edited. A second
/// packer can create a box locally or send one through sync at any time.
/// Room names on the preview and eligibility of selected items are
/// rechecked in the writer. Changes to unrelated chores don't interfere.
public struct BoxLabelPlan: Sendable {
    public let moveID: UUID
    public let householdID: UUID
    private let home: UUID
    private let phase: UUID?
    private let inventory: [BoxProjection]
    private let rooms: [UUID: RoomProjection]

    public init(_ board: MoveBoard) {
        moveID = board.move.id
        householdID = board.move.householdId
        home = board.move.originHomeId
        phase = board.phases.last?.id
        inventory = board.boxes
        rooms = Dictionary(board.rooms.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    public func room(_ id: UUID) -> String { rooms[id]?.name ?? "Room" }
    public func numbers(_ plan: BoxPlanner) -> [Int]? {
        BoxManifest.numbers(inventory, count: plan.cartons.count)
    }

    public func events(
        on board: MoveBoard, plan: BoxPlanner, request: PackingRequest? = nil, reviewed: Bool,
        context: CommandContext
    ) throws -> [EventEnvelope] {
        guard let proposed = numbers(plan) else { throw BoxLabelError.full }
        guard board.move.id == moveID, board.move.householdId == householdID, board.move.originHomeId == home,
            board.phases.last?.id == phase,
            proposed == BoxManifest.numbers(board.boxes, count: plan.cartons.count),
            plan.cartons.allSatisfy({ carton in
                guard let prior = rooms[carton.roomId] else { return false }
                return board.rooms.contains(prior)
            })
        else { throw BoxLabelError.stale }
        guard plan.requestID == request?.id else { throw PackingPlanError.stale }
        try request?.validate(against: board)
        return try plan.commit(to: board, reviewedWarnings: reviewed, context: context)
    }
}
