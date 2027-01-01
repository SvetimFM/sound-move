import Foundation
import HomerContracts

/// A preview owns one short-lived set of choices. Each change produces
/// fresh references. No label or date preference survives a new preview.
public struct PackingPreview: Sendable {
    public enum Scope: Hashable, Sendable {
        case item(ItemProjection)
        case boxes(room: UUID?)
    }

    public enum Choice: Hashable, Sendable {
        case responsibility(PlanPackingInputWhoPacks)
        case name(UUID, Bool)
        case pickup(Bool)
    }

    public enum Request: Sendable, Identifiable {
        case advice(PackingAdviceRequest)
        case boxes(PackingRequest)
        public var id: UUID {
            switch self {
            case .advice(let r): r.id
            case .boxes(let r): r.id
            }
        }
        public var lines: [PackingLine] {
            switch self {
            case .advice(let r): [r.line]
            case .boxes(let r): r.lines
            }
        }
    }

    private let selection: PackingSelection
    public let scope: Scope
    public let window: DateWindow?
    public private(set) var role: PlanPackingInputWhoPacks?
    public private(set) var pickup = false
    public private(set) var names = Set<UUID>()
    public private(set) var request: Request?
    public private(set) var problem: PackingPlanError?
    public var checkFirst: [ItemProjection] { selection.review }
    public var eligible: [ItemProjection] { selection.included }
    public var sizing: [ItemProjection] { eligible.filter(\.needsSizing) }
    public var roles: [PlanPackingInputWhoPacks] {
        if case .item = scope { return [.household, .mover] }
        return [.household, .mover, .mixed]
    }

    public init(_ board: MoveBoard, scope: Scope) {
        self.scope = scope
        window = board.shareablePackingWindow
        switch scope {
        case .item(let item):
            selection = PackingSelection(board, roomID: item.roomId, itemID: item.id)
            role = board.itemPackingChoice.map { PlanPackingInputWhoPacks(rawValue: $0.rawValue) }
        case .boxes(let room):
            selection = PackingSelection(board, roomID: room)
            role = board.boxPackingChoice
        }
        rebuild(board)
    }

    public func matches(_ board: MoveBoard) -> Bool { selection.current(board) }

    /// Called by an explicit control. A control from an older preview
    /// cannot carry an opt-in forward to a changed inventory.
    public mutating func choose(_ choice: Choice, on board: MoveBoard) {
        guard matches(board) else {
            invalidate(.stale)
            return
        }
        switch choice {
        case .responsibility(let who):
            guard roles.contains(who) else {
                invalidate(.role)
                return
            }
            if who != role {
                pickup = false
                names.removeAll()
            }
            role = who
        case .name(let id, let include):
            guard let line = request?.lines.first(where: { $0.id == id }),
                line.name == .general || line.name == .included
            else {
                invalidate(.stale)
                return
            }
            if include { names.insert(id) } else { names.remove(id) }
        case .pickup(let include):
            guard !include || window != nil else {
                invalidate(.date)
                return
            }
            pickup = include
        }
        rebuild(board)
    }

    private mutating func invalidate(_ issue: PackingPlanError) {
        problem = issue
        names.removeAll()
        pickup = false
        request = nil
    }
    private mutating func rebuild(_ board: MoveBoard) {
        do {
            try selection.requireOnline(board)
            guard let role, roles.contains(role) else { throw PackingPlanError.role }
            switch scope {
            case .item(let item):
                let chosen = PackingGuidanceInputWhoPacks(rawValue: role.rawValue)
                request = .advice(
                    try PackingAdviceRequest(
                        board, item: item, role: chosen,
                        includeName: names.contains(item.id), includePickup: pickup))
            case .boxes(let room):
                request = .boxes(
                    try PackingRequest(board, roomID: room, role: role, includeNames: names, includePickup: pickup))
            }
            problem = nil
        } catch let error as PackingPlanError { invalidate(error) } catch { invalidate(.inventory) }
    }
}

extension PackingRequest {
    public struct Group: Identifiable, Sendable {
        public var id: UUID { room.id }
        public let room: RoomProjection
        public let alias: String
        public let lines: [PackingLine]
    }
    /// Each alias is paired with its local room only for this preview.
    public var groups: [Group] {
        let grouped = Dictionary(grouping: lines, by: { $0.room.id })
        return zip(roomIDs, value.rooms).compactMap { id, outgoing in
            guard let items = grouped[id], let room = items.first?.room else { return nil }
            return Group(room: room, alias: outgoing.roomName, lines: items)
        }
    }
}
