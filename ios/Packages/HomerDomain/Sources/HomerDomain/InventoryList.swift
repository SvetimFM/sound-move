import Foundation
import HomerContracts

/// Low-confidence packing envelopes per unit, in cubic feet and pounds. Never a price,
/// truck payload rating or measured weight. A row's ranges describe the whole quantity.
public enum PackedSize: String, Sendable, Hashable, CaseIterable {
    case small = "Small item", book = "Book", dish = "Dish", clothing = "Clothing"
    case medium = "Medium item", carton = "Packed box", chair = "Chair", table = "Table"
    case sofa = "Sofa", bed = "Bed", appliance = "Appliance", large = "Large item"
    var bands: (Double, Double, Double, Double, ItemCategory) {
        switch self {
        case .book: (0.03, 0.14, 0.4, 3, .books)
        case .dish: (0.08, 0.35, 0.2, 2, .kitchenware)
        case .clothing: (0.1, 0.6, 0.2, 3, .clothing)
        case .small: (0.1, 0.7, 0.2, 5, .other)
        case .medium: (1, 3, 2, 20, .other)
        case .carton: (2, 5, 5, 45, .boxes)
        case .chair: (5, 18, 8, 60, .furniture)
        case .table: (10, 45, 15, 130, .furniture)
        case .sofa: (40, 95, 80, 300, .furniture)
        case .bed: (30, 85, 50, 240, .furniture)
        case .appliance: (12, 60, 50, 350, .appliance)
        case .large: (5, 30, 8, 90, .other)
        }
    }
    static func suggested(_ text: String) -> Self {
        let words = Set(text.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init))
        for (names, size): ([String], PackedSize) in [
            (["box","boxes","carton","cartons","caja","cajas"],.carton),
            (["sofa","couch","sectional","sofá","sofás","sillón","sillones"],.sofa),
            (["bed","mattress","cama","camas","colchón","colchones"],.bed),
            (["chair","chairs","silla","sillas"],.chair),
            (["table","desk","mesa","mesas","escritorio","escritorios"],.table),
            (["washer","dryer","fridge","refrigerator","lavadora","secadora","nevera","refrigerador"],.appliance),
            (["book","books","libro","libros"],.book),
            (["plate","plates","glass","glasses","mug","mugs","dishes","plato","platos","vaso","vasos","taza","tazas"],.dish),
            (["sweater","shirt","shirts","clothes","pants","ropa","camisa","camisas","pantalones"],.clothing),
            (["tv","mirror","dresser","shelf","televisor","espejo","cómoda","estante"],.large)
        ] where !words.isDisjoint(with: names) { return size }
        return .medium
    }
}

public struct InventoryLine: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var label: String
    public var quantity: Int
    public var size: PackedSize
    public var fragile: Bool
    public init(_ label: String, quantity: Int = 1, size: PackedSize? = nil, fragile: Bool? = nil) {
        id = UUID()
        self.label = label
        self.quantity = quantity
        let chosen = size ?? PackedSize.suggested(label)
        self.size = chosen
        self.fragile = fragile ?? (chosen == .dish || ["tv","mirror","lamp","glass"].contains { label.lowercased().contains($0) })
    }
    public var volume: VolumeRange {
        .init(lowCuFt: size.bands.0 * Double(quantity), highCuFt: size.bands.1 * Double(quantity),
              confidence: 0.3, method: "packed_size_v1")
    }
    public var weight: WeightRange {
        .init(lowLb: size.bands.2 * Double(quantity), highLb: size.bands.3 * Double(quantity),
              confidence: 0.3, method: "packed_size_v1")
    }

    /// Accept a pasted checklist, bullets, "3 x Lamp" or "3×Lamp". Do not treat an
    /// unmarked leading number ("55 inch TV") as a quantity.
    public static func parse(_ text: String) throws -> [InventoryLine] {
        guard text.utf8.count <= 100_000 else { throw InventoryListError.tooMany }
        var rows: [InventoryLine] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            var label = String(raw).trimmingCharacters(in: .whitespaces)
            guard !label.isEmpty else { continue }
            if let bullet = label.range(of: #"^(?:[-*•] +|\[[ xX]\] +)"#, options: .regularExpression) {
                label.removeSubrange(bullet)
            }
            let count: Int
            do {
                (label, count) = try RoomList.splitLabel(label, quantity: "", line: rows.count + 1)
            } catch let error as RoomListError where error.problem == .privateText {
                throw MoveInputError.access
            } catch {
                throw InventoryListError.quantity
            }
            guard (1...200).contains(label.unicodeScalars.count) else { throw InventoryListError.label }
            guard label == ClassERedaction.redactClassE(label) else { throw MoveInputError.access }
            rows.append(.init(label, quantity: count))
            if rows.count > 300 { throw InventoryListError.tooMany }
        }
        guard !rows.isEmpty else { throw InventoryListError.label }
        return rows
    }

    public static func starter(_ room: RoomKind) -> [InventoryLine] {
        QuickPick.suggestions(for: room).compactMap { pick in
            guard pick.size != .carton else { return nil }
            return InventoryLine(pick.name(.en), size: pick.size, fragile: pick.fragile)
        }
    }
}

public enum InventoryListError: LocalizedError {
    case tooMany, quantity, label, oversized, duplicate
    public var errorDescription: String? {
        switch self {
        case .tooMany: "Add up to 300 lines at a time."
        case .quantity: "Use a count between 1 and 500."
        case .label: "Use one name per line, up to 200 characters each."
        case .oversized: "Split large quantities into smaller groups before saving."
        case .duplicate: "A similar item is already in this room. Review duplicates before saving."
        }
    }
}

extension MoveBoard {
    public func duplicates(_ rows: [InventoryLine], roomID: UUID) -> Set<UUID> {
        func key(_ label: String) -> String { label.trimmingCharacters(in: .whitespaces).lowercased() }
        var labels = Set(items.filter { $0.roomId == roomID }.map { key($0.label) })
        return Set(rows.compactMap { labels.insert(key($0.label)).inserted ? nil : $0.id })
    }

    public func addList(_ rows: [InventoryLine], roomID: UUID, acceptDuplicates: Bool, context: CommandContext) throws -> [EventEnvelope] {
        guard rooms.contains(where: { $0.id == roomID }) else { throw MoveInputError.reference }
        guard !rows.isEmpty && rows.count <= 300 else { throw InventoryListError.tooMany }
        guard acceptDuplicates || duplicates(rows, roomID: roomID).isEmpty else { throw InventoryListError.duplicate }
        let (actor, human) = EventEnvelopeBuilder.userActionProvenance(context: context)
        let heuristic = Provenance(
            source: SourceRef(kind: .derived, id: context.commandId.uuidString, locator: nil),
            extractor: Extractor(kind: .rule, task: "packed_size_v1", taskVersion: "1", model: nil, promptVersion: nil, runId: nil),
            confidence: 0.3
        )
        return try rows.enumerated().map { index, row in
            let name = row.label.trimmingCharacters(in: .whitespacesAndNewlines)
            guard (1...200).contains(name.unicodeScalars.count) else { throw InventoryListError.label }
            guard ClassERedaction.redactClassE(name) == name else { throw MoveInputError.access }
            guard (1...500).contains(row.quantity) else { throw InventoryListError.quantity }
            guard row.volume.highCuFt <= 2000, row.weight.highLb <= 5000 else { throw InventoryListError.oversized }
            let itemID = DeterministicID.derive(from: context.commandId, index: 2 * index)
            let value = ItemAdded(type: "item.added", itemId: itemID, label: name, category: row.size.bands.4,
                                  quantity: row.quantity, quantityIsEstimate: false, volume: row.volume, weight: row.weight,
                                  dimensionRange: nil, fragile: row.fragile, disassemblyNotes: nil,
                                  homeId: move.originHomeId, roomId: roomID)
            return try EventEnvelopeBuilder.makeEnvelope(index: 2 * index + 1, householdId: move.householdId,
                streamType: .item, streamId: itemID, event: .itemAdded(value), actor: actor, provenance: human + [heuristic],
                proposalId: nil, context: context)
        }
    }
}
