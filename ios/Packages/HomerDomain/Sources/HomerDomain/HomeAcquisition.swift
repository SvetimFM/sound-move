import Foundation
import HomerContracts

/// A post-move possession belongs to the destination. Keep private room
/// labels on the erasable item card, never in the permanent move manifest.
public struct HomeAcquisition: Identifiable, Sendable {
    public let id = UUID()
    public let moveID: UUID
    private let householdID: UUID
    private let homeID: UUID
    private let destination: Address?
    private let known: Set<ItemProjection>
    public var line = InventoryLine("")
    public var fields = HomeCardFields()
    public var keepSeparate = false
    public var confirmed = false

    public init(_ board: MoveBoard) {
        moveID = board.move.id
        householdID = board.move.householdId
        homeID = board.move.destinationHomeId
        destination = board.destination?.address
        known = Set(board.settledRooms.flatMap(\.items))
    }

    public func matches(_ board: MoveBoard) -> [ItemProjection] {
        let name = line.label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return [] }
        return board.settledRooms.flatMap(\.items).filter { RegistryAssessment.same($0.label, name) }
    }

    func entries(on board: MoveBoard, context: CommandContext) throws -> [EventEnvelope] {
        guard board.stage == .closed else { throw HomeRecordError.stage }
        guard board.move.id == moveID, board.move.householdId == householdID,
              board.move.destinationHomeId == homeID, homeID != board.move.originHomeId,
              let place = board.destination, place.address == destination else { throw HomeRecordError.stale }
        guard confirmed else { throw HomeRecordError.review }
        let matches = matches(board)
        if !matches.isEmpty {
            guard keepSeparate && Set(matches).isSubset(of: known) else { throw HomeRecordError.duplicate }
        }
        guard let name = HomeText.cleaned(line.label), name.unicodeScalars.count <= 200,
              !name.contains(where: \.isNewline) else { throw InventoryListError.label }
        try HomeText.check([name])
        guard (1...500).contains(line.quantity) else { throw InventoryListError.quantity }
        guard line.volume.highCuFt <= 2_000, line.weight.highLb <= 5_000 else { throw InventoryListError.oversized }
        var result = [EventEnvelope]()
        let roomID: UUID
        if let old = board.destinationRooms.first(where: { $0.name == "Home" && $0.kind == .other }) {
            roomID = old.id
        } else {
            let rooms = try Commands.addRoom(householdId: householdID, homeId: homeID, name: "Home", kind: .other, context: context.part(1))
            guard case .roomAdded(let room) = rooms.first?.event else { throw MoveInputError.invalid }
            result += rooms
            roomID = room.roomId
        }
        let child = context.part(2)
        let id = DeterministicID.derive(from: child.commandId, index: 0)
        let value = ItemAdded(type: "item.added", itemId: id, label: name, category: line.size.bands.4,
            quantity: line.quantity, quantityIsEstimate: false, volume: line.volume, weight: line.weight, dimensionRange: nil,
            fragile: line.fragile, disassemblyNotes: nil, homeId: homeID, roomId: roomID)
        let (actor, human) = EventEnvelopeBuilder.userActionProvenance(context: child)
        let source = Provenance(source: .init(kind: .derived, id: child.commandId.uuidString, locator: nil),
            extractor: .init(kind: .rule, task: "packed_size_v1", taskVersion: "1", model: nil, promptVersion: nil, runId: nil),
            confidence: 0.3)
        let addition = try EventEnvelopeBuilder.makeEnvelope(index: 1, householdId: householdID, streamType: .item, streamId: id,
            event: .itemAdded(value), actor: actor, provenance: human + [source], proposalId: nil, context: child)
        result.append(addition)
        if fields.hasDetails {
            guard let item = ItemProjector.reduce(nil, applying: addition) else { throw MoveInputError.invalid }
            let pending = MoveBoard(move: board.move, homes: [place], items: [item])
            let input = try fields.proposed(move: moveID, item: id)
            result.append(try pending.record(.homeItem(input), context: context.part(3)))
        }
        return result
    }
}
