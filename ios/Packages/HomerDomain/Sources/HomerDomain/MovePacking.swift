import CryptoKit
import Foundation
import HomerContracts

extension MoveBoard {
    public static func packedKey(_ item: UUID) -> String { "packed-" + item.uuidString }
    public var loosePieces: [ItemProjection] {
        let boxed = Set(boxes.flatMap(\.itemIds))
        return moving.filter { !boxed.contains($0.id) }
    }
    public var needsPacking: [ItemProjection] {
        loosePieces.filter { !done.contains(Self.packedKey($0.id)) }
    }
}

extension MoveBoard {
    /// Keep separate decisions out of ordinary room tasks and supply estimates.
    /// The moving list still includes those items for custody and reconciliation.
    public var itemsForPacking: [ItemProjection] {
        moving.filter { $0.packingReasons.isEmpty }
    }

    /// Set a target two days before pickup and allow time for exceptions.
    public var packingDates: [PackingTimelineEntry] {
        guard plan?.packing != .mover, let pickup else { return [] }
        let last = pickup.earliestOn.shifted(-2)
        let finish = DateWindow(earliestOn: last, latestOn: last, flexibility: .exact)
        return PackingTimelineBuilder.build(
            rooms: rooms, movingItems: itemsForPacking, moveDateWindow: finish, today: last.shifted(-19))
    }

    public func packingTask(_ room: String) -> String {
        switch plan?.packing {
        case .household: "Pack \(room)"
        case .mover: "Confirm crew packing for \(room)"
        case .shared: "Pack your part of \(room)"
        case .none, .unrecognized: "Plan who packs \(room)"
        }
    }

    /// Room tasks cover the whole move. The shopping estimate only
    /// covers loose pieces that still need packing and can be grouped.
    public var unpackedForSupplies: [ItemProjection] {
        needsPacking.filter { $0.packingReasons.isEmpty }
    }

    public var packingEssentials: [PackingSupply] {
        let moving = unpackedForSupplies
        guard !moving.isEmpty else { return [] }
        var supplies = ["Packing tape", "Labels and a marker"]
        if moving.contains(where: \.fragile) { supplies += ["Wrapping paper and padding", "Fragile labels"] }
        if moving.contains(where: { $0.category == .furniture }) {
            supplies += ["Moving blankets", "Bags for hardware"]
        }
        return supplies.map { PackingSupply(name: $0, source: .basic) }
    }

    /// Keep the volume estimate distinct from the actual plan, including similarly
    /// named AI suggestions. A change in quantities needs a fresh confirmation.
    public func supplies(cached: [GuidanceCard]) -> [PackingSupply] {
        let estimate = PackingMaterialsAggregator.checklist(guidanceActions: [], movingItems: unpackedForSupplies)
        let extras = PackingMaterialsAggregator.checklist(guidanceActions: cached, movingItems: [])
        return packingEssentials + estimate.map { PackingSupply(name: $0.name, source: .volume, range: $0) }
            + extras.map { PackingSupply(name: ClassERedaction.redactClassE($0.name), source: .guidance, range: $0) }
    }
}

extension PackingTimelineEntry {
    public var taskKey: String { "pack-\(id.uuidString)" }
}

public struct PackingSupply: Identifiable, Sendable, Hashable {
    public enum Source: String, Sendable {
        case basic = "Basic supplies"
        case volume = "Volume estimate · 50% confidence"
        case guidance = "Item guidance · check quantities"
    }
    public let name: String
    public let source: Source
    public let range: PackingMaterialChecklistEntry?

    init(name: String, source: Source, range: PackingMaterialChecklistEntry? = nil) {
        self.name = name
        self.source = source
        self.range = range
    }

    public var label: String {
        guard let range else { return name }
        let quantity = range.lowCount == range.highCount ? "\(range.lowCount)" : "\(range.lowCount)–\(range.highCount)"
        return "\(name) · \(quantity)"
    }

    /// Share the same source distinctions the resident reviewed on screen.
    public static func shoppingList(_ remaining: [PackingSupply], practice: Bool) -> String {
        guard !remaining.isEmpty else { return "" }
        var lines = ["Supplies to check"]
        if remaining.contains(where: { $0.source != .basic }) {
            lines.append("Estimates may overlap. Compare them and subtract supplies you have.")
        }
        for source in [Source.basic, .volume, .guidance] {
            let section = remaining.filter { $0.source == source }
            guard !section.isEmpty else { continue }
            let heading = source == .guidance && practice ? "Practice suggestions" : source.rawValue
            lines += ["", heading] + section.map { "• " + $0.label }
        }
        return lines.joined(separator: "\n")
    }

    public var id: String {
        let key = Data((source.rawValue + "|" + label).utf8)
        return "supply-" + SHA256.hash(data: key).prefix(16).map { String(format: "%02x", $0) }.joined()
    }
}

public enum PackingBasics {
    /// Local advice is available before the optional online preview. A
    /// potential exception replaces the ordinary instructions altogether.
    public static func steps(for item: ItemProjection, role: MovePlanSelectedPacking? = nil) -> [String] {
        let reasons = item.packingReasons
        let words = PackingWords()
        if !reasons.isEmpty {
            return reasons.map { words.advice($0) } + [words[.general]]
        }
        var steps: [String] = []
        switch role {
        case .mover:
            return [
                "Confirm this item appears on the crew’s written packing list. Ask which materials and labor the price includes.",
                "Point out fragile parts, prior damage and any manufacturer instructions. Ask which pieces need separate protection.",
                "Leave the piece accessible for inspection. Compare the label and condition record with the actual item before handoff.",
            ]
        case .shared:
            steps.append(
                "Agree who packs this piece. If the crew handles it, leave it accessible and check the written scope. Use these steps only for your part."
            )
        case .household: break
        case .none, .unrecognized:
            steps.append(
                "Decide who packs this piece. Leave it accessible if a crew needs to inspect it. Use these steps if you’re packing it yourself."
            )
        }
        if item.needsSizing {
            steps.append(
                "The recorded size or weight needs a check. Review the count and dimensions in Rooms before choosing a box."
            )
        }
        if item.quantityIsEstimate || item.quantity > 1 {
            steps.append("Check the actual count first. Keep a tally if this group needs more than one package.")
        }
        if item.dimensionRange != nil {
            steps.append("Compare the longest side with the inside of the package. Allow room for padding.")
        }
        if item.fragile {
            steps.append(
                "Record the current condition. Protect each piece separately, pad the gaps and mark it fragile.")
        }
        let tokens = Set(
            item.label.folding(
                options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive],
                locale: Locale(identifier: "en_US_POSIX")
            ).split { !$0.isLetter && !$0.isNumber }.map(String.init))
        func contains(_ strings: String...) -> Bool { !tokens.isDisjoint(with: strings) }
        if contains("tv", "television", "televisor", "monitor", "screen", "pantalla") {
            steps.append(
                "Check the model’s transport instructions and original supports. Plan for a screen carton that keeps pressure off the display."
            )
            steps.append(
                "Label the cables and stand hardware. Check which way the screen must travel before loading it.")
        } else if contains("mirror", "mirrors", "espejo", "espejos", "framed") {
            steps.append(
                "Check for cracks or loose hardware. Ask about a fitted mirror carton or professional crating for a large or damaged piece."
            )
            steps.append(
                "Protect the face and corners without putting adhesive on the finish. Keep other objects from pressing on the glass."
            )
        } else if contains("lamp", "lamps", "lampara", "lamparas") {
            steps.append(
                "Check the manufacturer’s instructions before removing parts. Protect the shade separately so the base can’t crush it."
            )
            steps.append("Check the bulb type and any batteries before deciding what can go in the box.")
        } else if contains(
            "dish", "dishes", "mug", "mugs", "plate", "plates", "glasses", "bowls", "platos", "tazas", "copas",
            "vajilla")
        {
            steps.append("Keep a small set for the last night. Check whether you need a dish carton with dividers.")
            steps.append(
                "Wrap each piece, cushion the base and separate handles and rims. Fill gaps so the pieces can’t strike each other."
            )
        } else {
            switch item.category {
            case .books:
                steps.append(
                    "Choose smaller cartons for dense books. Align spines and fill gaps to protect the covers.")
            case .electronics, .appliance:
                steps.append(
                    "Check the manufacturer’s instructions for transport locks, batteries and required service. Label cords by device."
                )
            case .furniture:
                steps.append(
                    "Measure the piece, doorways and turns. Check the assembly guide and plan any help before taking it apart."
                )
                steps.append(
                    "Record the assembled shape. Label hardware by section and keep an inventory of loose parts.")
            case .clothing:
                steps.append("Keep a change of clothes for the trip. Group the rest by drawer or closet.")
            case .boxes:
                steps.append(
                    "Check seams and the contents record. Match the existing number before adding another label.")
            case .kitchenware:
                steps.append(
                    "Set aside what you need before the first night. Separate pieces with padding and check the handles and lids."
                )
            default:
                steps.append(
                    "Check what the carrier accepts and what needs separate handling. Keep anything you’ll need on arrival accessible."
                )
            }
        }
        if item.disassemblyNotes != nil {
            steps.append(
                "Review your private disassembly notes and the original instructions before loosening any parts.")
        }
        steps.append(
            "Check the package rating, fit and weight before sealing. Arrange help if you’re unsure about lifting it.")
        steps.append("Label the destination room and a number. Keep the detailed contents on your private list.")
        return steps
    }
}
