import Foundation
import HomerContracts

public enum CartonStyle: String, CaseIterable, Hashable, Sendable {
    case small = "Small", medium = "Medium", large = "Large", dish = "Dish pack", wardrobe = "Wardrobe"
    // Nominal interior volume and a conservative planning target. Check actual carton ratings.
    public var cubicFeet: Double {
        switch self { case .small: 1.5; case .medium: 3; case .large: 4.5; case .dish: 5; case .wardrobe: 10 }
    }
    public var targetLb: Double { self == .small ? 35 : 40 }
}

public struct Carton: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let roomId: UUID
    public var style: CartonStyle
    public internal(set) var contents: [ItemProjection]
    var hint: CartonHint? = nil
    private var validHint: CartonHint? {
        guard let hint, hint.style == style, hint.ids == Set(contents.map(\.id)) else { return nil }
        return hint
    }
    /// The proposed range never replaces inventory totals. It disappears
    /// as soon as the proposed carton or its contents no longer match.
    public var proposedWeight: WeightRange? { validHint?.estimate }
    public var proposedReference: String? { validHint?.reference }
    public var packingNote: String? { validHint?.note }
    public var fragile: Bool { contents.contains(where: \.fragile) || validHint?.fragile == true }
    public var tooManyItems: Bool { contents.count > 500 }
    public var inventoryWeight: InventoryWeightTotal? { InventoryTotals.totalWeight(contents) }
    public var lowLb: Double? { inventoryWeight?.lowLb }
    public var highLb: Double? { inventoryWeight?.highLb }
    public var confidenceLabel: String {
        let values = contents.compactMap { $0.currentWeight?.confidence }
        guard values.count == contents.count, let minimum = values.min() else { return "confidence unknown" }
        return "lowest item confidence \(InventoryEstimate.score(minimum))"
    }
    public var highVolume: Double? { InventoryTotals.totalVolume(contents)?.highCuFt }
    public var warnings: [String] {
        var notes: [String] = []
        if contents.contains(where: \.needsSizing) { notes.append("Size or weight needs review. Update these lines in Rooms.") }
        // A partial sum cannot be a box total, but even the known lines can cross a target.
        let knownPounds = InventoryPrecision.sum(contents.compactMap { $0.currentWeight?.highLb })
        let knownVolume = InventoryPrecision.sum(contents.compactMap { $0.currentVolume?.highCuFt })
        if knownPounds > style.targetLb { notes.append("May be heavy. Split the contents and check the box rating.") }
        if knownVolume > style.cubicFeet { notes.append("May need more space. Check measurements and padding.") }
        if fragile && contents.contains(where: { !$0.fragile && ($0.currentWeight?.highLb ?? 0) >= 10 }) {
            notes.append("Separate breakables from heavy items.")
        }
        if let estimate = proposedWeight {
            if estimate.highLb > style.targetLb, knownPounds <= style.targetLb {
                notes.append("The proposed weight may exceed the planning target. Check the weight and carton rating.")
            }
            if let weight = inventoryWeight,
               estimate.highLb < weight.lowLb || estimate.lowLb > weight.highLb {
                notes.append("The proposed weight differs from your inventory. Check the contents before packing.")
            }
        }
        if tooManyItems { notes.append("Split this box into groups of 500 lines or fewer.") }
        for flag in validHint?.flags ?? [] where !notes.contains(flag) { notes.append(flag) }
        return notes
    }
    var summary: String {
        let names = contents.map { $0.quantity > 1 ? "\($0.label) × \($0.quantity)" : $0.label }
        let label = ClassERedaction.redactClassE("\(style.rawValue) · " + names.joined(separator: ", "))
        // The complete item references remain on the box even when the printed label is shorter.
        guard label.unicodeScalars.count > 500 else { return label }
        return String(label.unicodeScalars.prefix(496)) + "…"
    }
}

/// An editable, uncommitted suggestion. Whole inventory lines are indivisible. Splitting a
/// carton moves a line, never two copies of an item's UUID to two different labels.
public struct BoxPlanner: Sendable {
    public private(set) var cartons: [Carton] = []
    public private(set) var loose: [ItemProjection] = []
    private let selection: PackingSelection
    private var inventory: [ItemProjection] { selection.included }
    public var checkFirst: [ItemProjection] { selection.review }
    let requestID: UUID?

    let source: Provenance?

    init(cartons: [Carton], request: PackingRequest, source: Provenance) {
        self.cartons = cartons
        self.selection = request.selection
        self.requestID = request.id
        self.source = source
        let assigned = Set(cartons.flatMap { $0.contents.map(\.id) })
        loose = inventory.filter { !assigned.contains($0.id) }
    }

    public func isCurrent(on board: MoveBoard) -> Bool { selection.current(board) }

    public init(_ board: MoveBoard, roomID: UUID? = nil) {
        source = nil
        selection = PackingSelection(board, roomID: roomID)
        requestID = nil
        for item in inventory {
            guard let space = item.currentVolume, let weight = item.currentWeight,
                  ![.boxes, .furniture, .appliance].contains(item.category),
                  space.highCuFt <= 10, weight.highLb <= 40 else {
                loose.append(item)
                continue
            }
            let style: CartonStyle
            if item.fragile { style = .dish }
            else if item.category == .books { style = .small }
            else if item.category == .clothing && space.highCuFt > 4 { style = .wardrobe }
            else { style = space.highCuFt > 3 ? .large : .medium }
            guard space.highCuFt <= style.cubicFeet, weight.highLb <= style.targetLb else {
                loose.append(item)
                continue
            }
            if let i = cartons.firstIndex(where: { carton in
                guard carton.roomId == item.roomId, carton.style == style,
                      let volume = carton.highVolume, let pounds = carton.highLb else { return false }
                return InventoryPrecision.sum([volume, space.highCuFt]) <= style.cubicFeet &&
                    InventoryPrecision.sum([pounds, weight.highLb]) <= style.targetLb &&
                    carton.summary.count + item.label.count < 460
            }) {
                cartons[i].contents.append(item)
            } else {
                cartons.append(.init(id: UUID(), roomId: item.roomId, style: style, contents: [item]))
            }
        }
    }

    public mutating func resize(_ id: UUID, to style: CartonStyle) {
        guard let i = cartons.firstIndex(where: { $0.id == id }) else { return }
        cartons[i].style = style
    }

    public mutating func assign(_ itemID: UUID, to target: UUID?, newStyle: CartonStyle? = nil) {
        guard let item = inventory.first(where: { $0.id == itemID }) else { return }
        if let target {
            guard let box = cartons.first(where: { $0.id == target }), box.roomId == item.roomId,
                  !box.contents.contains(where: { $0.id == itemID }) else { return }
        }
        loose.removeAll { $0.id == itemID }
        for index in cartons.indices { cartons[index].contents.removeAll { $0.id == itemID } }
        cartons.removeAll { $0.contents.isEmpty }
        if let index = cartons.firstIndex(where: { $0.id == target }) {
            cartons[index].contents.append(item)
        } else if let newStyle {
            cartons.append(.init(id: UUID(), roomId: item.roomId, style: newStyle, contents: [item]))
        } else { loose.append(item) }
    }

    public mutating func merge(_ source: UUID, into destination: UUID) {
        guard source != destination, let from = cartons.first(where: { $0.id == source }),
              cartons.contains(where: { $0.id == destination && $0.roomId == from.roomId }) else { return }
        for item in from.contents { assign(item.id, to: destination) }
    }

    public func commit(to board: MoveBoard, reviewedWarnings: Bool, context: CommandContext) throws -> [EventEnvelope] {
        guard selection.current(board) else { throw MoveInputError.reference }
        let current = Set(inventory)
        var assigned = Set(board.boxes.flatMap(\.itemIds))
        guard !cartons.isEmpty else { throw MoveInputError.invalid }
        guard let numbers = BoxManifest.numbers(board.boxes, count: cartons.count) else { throw BoxLabelError.full }
        let (actor, provenance) = EventEnvelopeBuilder.userActionProvenance(context: context)
        return try cartons.enumerated().map { index, box in
            guard !box.contents.isEmpty, !box.tooManyItems, board.rooms.contains(where: { $0.id == box.roomId }),
                  box.contents.allSatisfy({ current.contains($0) && $0.roomId == box.roomId && assigned.insert($0.id).inserted })
            else { throw MoveInputError.reference }
            guard box.warnings.isEmpty || reviewedWarnings else { throw MoveInputError.invalid }
            let id = DeterministicID.derive(from: context.commandId, index: index * 2)
            try BoxCommands.checkSummary(box.summary)
            let value = BoxAdded(type: "box.added", boxId: id, number: numbers[index], homeId: board.move.originHomeId,
                                 roomId: box.roomId, contentsSummary: box.summary, fragile: box.fragile, captureIds: [],
                                 itemIds: box.contents.map(\.id))
            return try EventEnvelopeBuilder.makeEnvelope(index: index * 2 + 1, householdId: board.move.householdId,
                streamType: .box, streamId: id, event: .boxAdded(value), actor: actor,
                provenance: provenance + (source.map { [$0] } ?? []), proposalId: nil, context: context)
        }
    }
}
