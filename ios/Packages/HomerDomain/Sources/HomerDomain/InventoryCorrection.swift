import Foundation
import HomerContracts

public enum SizingError: LocalizedError, Equatable {
    case range, stale, inches, notes
    public var errorDescription: String? {
        switch self {
        case .range: "Check the range for the whole line. Use positive numbers, low to high, up to 2,000 ft³ and 5,000 lb. For larger totals, make separate lines."
        case .stale: "The count changed or a size is missing. Choose a rough size per piece or enter totals for all pieces."
        case .notes: "Shorten the new disassembly note to 200 characters or clear it. Keep access codes and private details out."
        case .inches: "Check the longest side in inches. Enter a positive range up to 600 inches or clear both fields."
        }
    }
}

/// Human review of an entire inventory line, including any number of identical pieces.
/// Keep typed fields and estimates separate to avoid overwriting machine provenance.
public struct InventoryCorrection: Sendable {
    public enum Basis: String, Sendable, CaseIterable {
        case keep = "Keep recorded ranges", estimate = "Estimate per piece", totals = "Enter totals"
    }
    public let original: ItemProjection
    public var label: String
    public var notes: String
    public var category: ItemCategory
    public var quantity: Int
    public var approximate: Bool
    public var fragile: Bool
    public var highValue: Bool
    public var basis: Basis
    public var size: PackedSize
    public var smallVolume = ""
    public var largeVolume = ""
    public var lowWeight = ""
    public var highWeight = ""
    public var shortEnd: String
    public var longEnd: String

    public init(_ original: ItemProjection) {
        self.original = original
        label = original.label
        notes = original.disassemblyNotes ?? ""
        category = original.category
        quantity = original.quantity
        approximate = original.quantityIsEstimate
        fragile = original.fragile
        highValue = original.highValue
        basis = original.needsSizing ? .totals : .keep
        size = .suggested(original.label)
        shortEnd = original.dimensionRange.map { ShipmentReading.number($0.lowIn) } ?? ""
        longEnd = original.dimensionRange.map { ShipmentReading.number($0.highIn) } ?? ""
    }

    private func pair(_ low: String, _ high: String, maximum: Double, error: SizingError) throws -> (Double, Double) {
        func parse(_ raw: String) throws -> Double {
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard value.range(of: #"^(?:(?:[0-9]{1,4}|[0-9],[0-9]{3})(?:\.[0-9]{1,4})?|\.[0-9]{1,4})$"#, options: .regularExpression) != nil,
                  let n = Double(value.replacingOccurrences(of: ",", with: "")), n > 0, n <= maximum else { throw error }
            return n
        }
        let a = try parse(low), b = try parse(high)
        guard a <= b else { throw error }
        return (a, b)
    }

    public func packing() throws -> ItemPackingSet {
        guard (1...500).contains(quantity) else { throw InventoryListError.quantity }
        let v: VolumeRange, w: WeightRange
        switch basis {
        case .keep:
            guard !original.needsSizing, quantity == original.rangeQuantity else { throw SizingError.stale }
            v = original.volumeRange
            w = original.weightRange
        case .estimate:
            let line = InventoryLine(label, quantity: quantity, size: size)
            v = line.volume
            w = line.weight
            guard v.highCuFt <= 2_000, w.highLb <= 5_000 else { throw SizingError.range }
        case .totals:
            let volume = try pair(smallVolume, largeVolume, maximum: 2000, error: .range)
            let weight = try pair(lowWeight, highWeight, maximum: 5000, error: .range)
            v = .init(lowCuFt: volume.0, highCuFt: volume.1, confidence: nil, method: "household_review")
            w = .init(lowLb: weight.0, highLb: weight.1, confidence: nil, method: "household_review")
        }

        let dim: DimensionRange?
        if shortEnd.isEmpty && longEnd.isEmpty {
            dim = nil
        } else if let old = original.dimensionRange,
                  ShipmentReading.number(old.lowIn) == shortEnd, ShipmentReading.number(old.highIn) == longEnd {
            dim = old
        } else {
            let side = try pair(shortEnd, longEnd, maximum: 600, error: .inches)
            dim = .init(lowIn: side.0, highIn: side.1, confidence: nil, method: "household_review")
        }
        return .init(type: "item.packing_set", itemId: original.id, quantity: quantity, quantityIsEstimate: approximate,
                     volume: v, weight: w, dimensionRange: dim, fragile: fragile, highValue: highValue)
    }

    public func review(in board: MoveBoard, context: CommandContext) throws -> [EventEnvelope] {
        guard board.items.contains(original) || board.additions.contains(original) else { throw MoveInputError.reference }
        let name = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...200).contains(name.unicodeScalars.count) else { throw InventoryListError.label }
        if board.isAfterMove(original) { try HomeText.check([name]) }
        var rows = [EventEnvelope]()
        if name != original.label {
            rows.append(try ItemCommands.correctItem(householdId: original.householdId, itemId: original.id,
                field: .label, value: name, previousValue: original.label, context: context.part(0)))
        }
        if category != original.category {
            rows.append(try ItemCommands.correctItem(householdId: original.householdId, itemId: original.id,
                field: .category, value: category.rawValue, previousValue: original.category.rawValue, context: context.part(1)))
        }
        if notes != (original.disassemblyNotes ?? "") {
            let cleaned = HomeText.cleaned(notes)
            if cleaned != original.disassemblyNotes {
                guard (cleaned?.unicodeScalars.count ?? 0) <= 200 else { throw SizingError.notes }
                try HomeText.check([cleaned])
                // Older item.added events can carry 500 characters. A correction
                // supports 200. Keep the original in its event rather than
                // presenting a truncated quotation as the previous value.
                let prior = original.disassemblyNotes.flatMap { text -> String? in
                    let safe = ClassERedaction.redactClassE(text.precomposedStringWithCompatibilityMapping)
                    return safe.unicodeScalars.count <= 200 ? safe : nil
                }
                rows.append(try ItemCommands.correctItem(householdId: original.householdId,
                    itemId: original.id, field: .disassemblyNotes, value: cleaned ?? "",
                    previousValue: prior, context: context.part(3)))
            }
        }
        // An unrelated name or note correction can be urgent even if
        // nobody has measured a new count yet. Keep sizing outstanding.
        if original.needsSizing, !rows.isEmpty, basis == .totals,
            [smallVolume, largeVolume, lowWeight, highWeight].allSatisfy(\.isEmpty),
            quantity == original.quantity, approximate == original.quantityIsEstimate, highValue == original.highValue,
            fragile == original.fragile, shortEnd == (original.dimensionRange.map { ShipmentReading.number($0.lowIn) } ?? ""),
            longEnd == (original.dimensionRange.map { ShipmentReading.number($0.highIn) } ?? "") {
            return rows
        }
        let value = try packing()
        if quantity != original.quantity || approximate != original.quantityIsEstimate || highValue != original.highValue
            || fragile != original.fragile || value.dimensionRange != original.dimensionRange
            || value.volume != original.volumeRange || value.weight != original.weightRange || original.needsSizing {
            let child = context.part(2)
            let (actor, user) = EventEnvelopeBuilder.userActionProvenance(context: child)
            var sources = user
            if basis == .estimate {
                sources.append(.init(source: .init(kind: .derived, id: child.commandId.uuidString, locator: nil),
                                     extractor: .init(kind: .rule, task: "packed_size_v1", taskVersion: "1",
                                                      model: nil, promptVersion: nil, runId: nil), confidence: 0.3))
            }
            rows.append(try EventEnvelopeBuilder.makeEnvelope(index: 0, householdId: original.householdId, streamType: .item,
                streamId: original.id, event: .itemPackingSet(value), actor: actor, provenance: sources,
                proposalId: nil, context: child))
        }
        return rows
    }
}
