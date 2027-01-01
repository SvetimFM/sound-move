import Foundation
import HomerContracts

extension MoveBoard {
    /// Proposed offer dates and the initial moving estimate are not a recorded
    /// pickup arrangement. Competing bookings need a decision on this phone.
    var packingBooking: Booking? {
        guard !competingDates.contains(where: { $0.kind == .pickup }) else { return nil }
        let dates = bookings.filter { $0.value.kind == .pickup }
        guard dates.count == 1, let date = dates.first,
            CalendarDateMath.isReal(date.value.startOn), CalendarDateMath.isReal(date.value.endOn),
            date.value.startOn.description <= date.value.endOn.description
        else { return nil }
        return date
    }
    public var shareablePackingWindow: DateWindow? { packingBooking?.window }

    public var itemPackingChoice: PackingGuidanceInputWhoPacks? {
        switch plan?.packing {
        case .mover: .mover
        case .household: .household
        case .shared, .none, .unrecognized: nil
        }
    }
    public var boxPackingChoice: PlanPackingInputWhoPacks? {
        switch plan?.packing {
        case .mover: .mover
        case .household: .household
        case .shared: .mixed
        case .none, .unrecognized: nil
        }
    }
}

extension PackingSelection {
    /// Confirm that each reviewed line still refers to exactly one unboxed
    /// item and one room. A matching label is not an identity.
    func requireOnline(_ board: MoveBoard) throws {
        guard board.stage == .planning else { throw PackingPlanError.handoff }
        guard current(board) else { throw PackingPlanError.stale }
        guard !included.isEmpty else { throw review.isEmpty ? PackingPlanError.empty : PackingPlanError.reviewFirst }
        let ids = Set(original.map(\.id))
        guard
            !board.observations.contains(where: { record in
                record.value.subject == .item && ids.contains(record.value.subjectId)
                    && record.value.status != .beforeLoading
            })
        else { throw PackingPlanError.handoff }
        let roomIDs = Set(original.map(\.roomId))
        guard ids.count == original.count, board.items.lazy.filter({ ids.contains($0.id) }).count == ids.count,
            rooms.count == roomIDs.count, Set(rooms.map(\.id)) == roomIDs,
            included.allSatisfy({ $0.disposition == .move || $0.disposition == .undecided })
        else { throw PackingPlanError.stale }
    }
    func sharedWindow(_ board: MoveBoard, include: Bool) throws -> DateWindow? {
        guard include else { return nil }
        guard let window = board.shareablePackingWindow else { throw PackingPlanError.date }
        return window
    }
}

/// One line of an immutable preview. Local identity, the full room name,
/// and the matching item never get encoded into a service request.
public struct PackingLine: Identifiable, Hashable, Sendable {
    public enum Name: Hashable, Sendable { case same, general, included, withheld }
    public var id: UUID { item.id }
    public let item: ItemProjection
    public let room: RoomProjection
    public let label: String
    public let name: Name
    public let volume: VolumeRange?
    public let weight: WeightRange?
    public let length: DimensionRange?

    init(_ item: ItemProjection, room: RoomProjection, includeName: Bool) throws {
        guard item.roomId == room.id, item.homeId == room.homeId, item.householdId == room.householdId else {
            throw PackingPlanError.stale
        }
        guard item.packingReasons.isEmpty else { throw PackingPlanError.reviewFirst }
        guard (1...500).contains(item.quantity), ItemCategory.allKnown.contains(item.category),
            RoomKind.allKnown.contains(room.kind)
        else { throw PackingPlanError.inventory }
        self.item = item
        self.room = room
        let basic = Self.generic(item)
        if basic == item.label {
            name = .same
        } else if CrewText.field(item.label, limit: 96) != item.label || !PackingText.context(item.label) {
            name = .withheld
        } else {
            name = includeName ? .included : .general
        }
        label = name == .included ? item.label : basic

        volume = item.currentVolume.flatMap { r in
            guard r.confidence?.isFinite != false else { return nil }
            return VolumeRange(lowCuFt: r.lowCuFt, highCuFt: r.highCuFt, confidence: r.confidence, method: "inventory")
        }
        weight = item.currentWeight.flatMap { r in
            guard r.confidence?.isFinite != false else { return nil }
            return WeightRange(lowLb: r.lowLb, highLb: r.highLb, confidence: r.confidence, method: "inventory")
        }
        if let r = item.dimensionRange, item.rangeQuantity == item.quantity,
            r.method != "review_quantity", r.method != "unmeasured_group",
            r.lowIn.isFinite, r.highIn.isFinite, r.highIn > 0, r.lowIn <= r.highIn,
            r.confidence?.isFinite != false, (try? r.validate()) != nil
        {
            length = DimensionRange(lowIn: r.lowIn, highIn: r.highIn, confidence: r.confidence, method: "inventory")
        } else {
            length = nil
        }
    }

    /// Only literal, authored class names can leave by default. A suffix
    /// match avoids calling a “TV stand” a television. The category is
    /// available when the household uses a word we do not recognize.
    private static func generic(_ item: ItemProjection) -> String {
        let words = item.label.folding(
            options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive],
            locale: Locale(identifier: "en_US_POSIX")
        ).split { !$0.isLetter && !$0.isNumber }
        let last = words.last.map(String.init) ?? ""
        switch last {
        case "tv", "television", "televisor", "televisores": return "Television"
        case "monitor", "monitors", "monitores": return "Monitor"
        case "mirror", "mirrors", "espejo", "espejos": return "Mirror"
        case "lamp", "lamps", "lampara", "lamparas": return "Lamp"
        case "frame", "frames", "marco", "marcos": return "Frame"
        case "glass", "glasses", "vasos", "copas":
            return item.category == .kitchenware ? "Glassware" : CrewText.category(item.category, false)
        case "mug", "mugs", "tazas", "cup", "cups": return "Cups or mugs"
        case "dish", "dishes", "plate", "plates", "platos", "vajilla": return "Dishes"
        case "bowl", "bowls", "tazon", "tazones", "cuenco", "cuencos": return "Bowls"
        case "books", "book", "libro", "libros": return "Books"
        case "towels", "toallas", "toalla": return "Towels"
        case "chair", "chairs", "silla", "sillas": return "Chair"
        case "bookshelf", "bookcase", "estanteria": return "Bookcase"
        case "desk", "escritorio": return "Desk"
        case "sofa", "couch": return "Sofa"
        case "table", "mesa": return "Table"
        case "mattress", "colchon": return "Mattress"
        default: return CrewText.category(item.category, false)
        }
    }

    func inventory(_ id: UUID) throws -> PackingInventoryItem {
        guard let volume, let weight else { throw PackingPlanError.sizing }
        return .init(
            itemId: id, label: label, category: item.category, quantity: item.quantity,
            quantityIsEstimate: item.quantityIsEstimate, dimensionRange: length, volume: volume, weight: weight,
            fragile: item.fragile, disassemblyNotes: nil)
    }

    var guidance: PackingGuidanceItem {
        .init(
            label: label, category: item.category, quantity: item.quantity, quantityIsEstimate: item.quantityIsEstimate,
            fragile: item.fragile, disassemblyNotes: nil, dimensionRange: length, volume: volume, weight: weight,
            photo: nil)
    }
}

public struct PackingAdviceRequest: Identifiable, Sendable {
    /// The one-shot local id is intentionally absent from the network input.
    public let id = UUID()
    public let value: PackingGuidanceInput
    public let line: PackingLine
    public var moveID: UUID { selection.moveID }
    public var householdID: UUID { selection.householdID }
    private let selection: PackingSelection

    public init(
        _ board: MoveBoard, item: ItemProjection, role: PackingGuidanceInputWhoPacks? = nil,
        includeName: Bool = false, includePickup: Bool = false
    ) throws {
        let snapshot = PackingSelection(board, roomID: item.roomId, itemID: item.id)
        guard snapshot.original == [item] else { throw PackingPlanError.stale }
        try snapshot.requireOnline(board)
        guard let room = snapshot.rooms.first else { throw PackingPlanError.stale }
        guard let role = role ?? board.itemPackingChoice, PackingGuidanceInputWhoPacks.allKnown.contains(role)
        else { throw PackingPlanError.role }
        let line = try PackingLine(item, room: room, includeName: includeName)
        let pickup = try snapshot.sharedWindow(board, include: includePickup)
        let input = PackingGuidanceInput(
            item: line.guidance, roomKind: room.kind, whoPacks: role, moveDateWindow: pickup)
        guard (try? input.validate()) != nil else { throw PackingPlanError.inventory }
        value = input
        selection = snapshot
        self.line = line
    }

    public func validate(against board: MoveBoard) throws {
        try selection.requireOnline(board)
    }

    public func matches(_ board: MoveBoard) -> Bool { (try? validate(against: board)) != nil }
}
