import Foundation
import HomerContracts

/// Read-only view of the current home and move-day records. A printed
/// number, a typed description, a membership link, the act of sealing a
/// box, a loaded carton and a checked item are six different facts.
public struct BoxFinder: Sendable {
    public struct Location: Identifiable, Hashable, Sendable {
        public let id: UUID
        public let number: Int
        public let room: String
        public let packed: Bool
        public let ordinal: Int
        public let sameNumber: Int
        public var ambiguous: Bool { sameNumber > 1 }
        public var title: String {
            if ambiguous { return "Box \(number) · record \(ordinal) of \(sameNumber)" }
            return "Box \(number)"
        }
        public var explanation: String {
            room + (packed ? " · marked packed" : " · packing unconfirmed")
        }
    }

    public struct Piece: Identifiable, Hashable, Sendable {
        public let id: UUID
        public let name: String
        public let room: String
        public let quantity: Int
        public let approximate: Bool
        public let moving: Bool
        public let packedSeparately: Bool
        public let fragile: Bool
        public let links: [Location]
        public let pickup: String?
        public let delivery: String?
        public let withheld: Bool
        fileprivate let key: PieceSearch.Key
        public var title: String { quantity > 1 ? "\(name) × \(quantity)" : name }
        public var disputed: Bool { links.count > 1 }
        public var needsReview: Bool {
            disputed || (!links.isEmpty && (withheld || !moving || packedSeparately))
        }
        public var explanation: String {
            if disputed {
                return "Listed in more than one box. Check each carton before relying on these links."
            }
            if withheld { return links.isEmpty ? "Kept separately" : "Kept separately but still linked to a box." }
            if !moving {
                return links.isEmpty ? "Set aside for this move" : "Set aside. Check why it’s still listed in this box."
            }
            if packedSeparately {
                return links.isEmpty
                    ? "Marked packed separately" : "Marked packed separately and linked to a box. Check both."
            }
            return links.isEmpty ? "No linked box" : "Listed in the box below. Check the actual contents."
        }
    }

    public struct Carton: Identifiable, Hashable, Sendable {
        public let location: Location
        public let note: String?
        public let pickup: String
        public let delivery: String
        public let fragile: Bool
        public let pieces: [Piece]
        public let unavailable: Int
        fileprivate let key: PieceSearch.Key
        public var id: UUID { location.id }
        /// Distinguish two similar rows on this record without
        /// treating their visible labels as identifiers.
        fileprivate let duplicateTitles: [UUID: String]
        public func linkTitle(for item: Piece) -> String {
            duplicateTitles[item.id] ?? item.title
        }

        fileprivate static func titles(_ entries: [Piece]) -> [UUID: String] {
            guard entries.count > 1 else { return [:] }
            var titles = [UUID: String]()
            let groups = Dictionary(grouping: entries) { $0.title.lowercased() }
            for rows in groups.values where rows.count > 1 {
                for (index, item) in rows.enumerated() {
                    titles[item.id] = "\(item.title) · line \(index + 1) of \(rows.count)"
                }
            }
            return titles
        }

        public var checkContentsFirst: Bool { unavailable > 0 || pieces.contains(where: \.needsReview) }
        public var needsReview: Bool { location.ambiguous || checkContentsFirst }
    }
    public enum Filter: String, CaseIterable, Sendable {
        case all = "Everything"
        case review = "Check links"
        case open = "No linked box"
    }
    public struct Results: Sendable {
        public let boxes: [Carton]
        public let items: [Piece]
        public let invalid: Bool
        public var isEmpty: Bool { boxes.isEmpty && items.isEmpty }
        public var summary: String {
            if invalid { return "Check the tag number or shorten your search." }
            if isEmpty { return "No matches. Check the name, room or number, or clear the filters." }
            return
                "\(boxes.count) box \(boxes.count == 1 ? "record" : "records") · \(items.count) inventory \(items.count == 1 ? "line" : "lines")"
        }
    }

    public let cargo: Reconciliation
    public let move: UUID
    public let household: UUID
    public let home: UUID
    public let boxes: [Carton]
    public let items: [Piece]
    private let byBox: [UUID: Int]
    private let byItem: [UUID: Int]
    public var toReview: Int { boxes.count(where: \.needsReview) }
    public func box(_ id: UUID) -> Carton? { byBox[id].map { boxes[$0] } }
    public func item(_ id: UUID) -> Piece? { byItem[id].map { items[$0] } }
    public func scanned(_ payload: String) -> BoxScanOutcome {
        BoxScanOutcome.resolve(scannedPayload: payload, knownBoxIds: Set(byBox.keys))
    }
    public func find(_ text: String, filter: Filter = .all) -> Results {
        let query = PieceSearch(text)
        let cartons = boxes.filter { box in
            if filter == .open || (filter == .review && !box.needsReview) { return false }
            return query.includes(box.key)
        }
        let pieces = items.filter { piece in
            switch filter {
            case .all: break
            case .review:
                guard piece.needsReview || piece.links.contains(where: \.ambiguous) else { return false }
            case .open:
                guard piece.links.isEmpty && piece.moving && !piece.withheld else { return false }
            }
            return query.includes(piece.key)
        }
        return .init(boxes: cartons, items: pieces, invalid: query.isInvalid)
    }

    /// A box picker shows the actual cartons first. A number always
    /// refers to a printed box number, even when it happens to be a
    /// portable inventory tag on something in a different carton.
    public struct PackingMatch: Identifiable, Hashable, Sendable {
        public let carton: Carton
        public let linkedExample: String?
        public var id: UUID { carton.id }
        public var selectionKey: String {
            let label = carton.location
            return String(label.number) + (label.ambiguous ? ".\(label.ordinal)" : "")
        }
    }

    public func forPacking(_ query: PieceSearch) -> [PackingMatch] {
        guard !query.isInvalid else { return [] }
        return boxes.compactMap { box in
            let match = query.looksForLinkedPiece ? box.pieces.first(where: { query.includes($0.key) }) : nil
            guard query.includes(box.key) || match != nil else { return nil }
            let example = (match ?? box.pieces.first).map(box.linkTitle)
            return PackingMatch(carton: box, linkedExample: example)
        }
    }

    public func truck(_ text: String, arrival: Bool, pendingOnly: Bool) -> [LoadLine] {
        let query = PieceSearch(text)
        return cargo.lines.filter { line in
            if pendingOnly && !line.needsCheck(arrival: arrival) { return false }
            if query.isEmpty { return true }
            if line.subject == .box, let found = box(line.id) { return query.includes(found.key) }
            if line.subject == .item, let found = item(line.id) { return query.includes(found.key) }
            return false
        }
    }

    /// Indexed once for each observed board, never retained on disk.
    public init(_ board: MoveBoard) {
        let cargo = Reconciliation(board)
        self.cargo = cargo
        let lines = cargo.lines
        move = board.move.id
        household = board.move.householdId
        home = board.move.originHomeId
        let rooms = Dictionary(board.rooms.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        let unknown = "Room unavailable"
        let facts = Dictionary(lines.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let grouped = Dictionary(grouping: board.boxes, by: \.number)
        var membership = [UUID: [Location]]()
        var ordinals = [Int: Int]()
        var cartons = [(BoxProjection, Location)]()
        // MoveBoard supplies number then ID order. A duplicate number
        // never collapses two boxes or decides which one is right.
        for box in board.boxes {
            ordinals[box.number, default: 0] += 1
            let label = Location(
                id: box.id, number: box.number, room: rooms[box.roomId] ?? unknown,
                packed: box.hasReached(.packed), ordinal: ordinals[box.number] ?? 1,
                sameNumber: grouped[box.number]?.count ?? 1)
            cartons.append((box, label))
            for id in Set(box.itemIds) { membership[id, default: []].append(label) }
        }
        var entries = [Piece]()
        var pieces = [UUID: Int]()
        for item in board.items where pieces[item.id] == nil {
            let links = membership[item.id] ?? []
            let line = facts[.init(subject: .item, id: item.id)]
            let room = rooms[item.roomId] ?? unknown
            let key = PieceSearch.Key(item: item.label, room: room)
            let entry = Piece(
                id: item.id, name: item.label, room: room, quantity: item.quantity,
                approximate: item.quantityIsEstimate,
                moving: item.disposition == .move || item.disposition == .undecided,
                packedSeparately: board.done.contains(MoveBoard.packedKey(item.id)),
                fragile: item.fragile, links: links, pickup: line?.pickupText, delivery: line?.deliveryText,
                withheld: line?.reviewSeparate == true, key: key)
            pieces[item.id] = entries.count
            entries.append(entry)
        }
        var output = [Carton]()
        var positions = [UUID: Int]()
        for (box, location) in cartons where positions[box.id] == nil {
            let line = facts[.init(subject: .box, id: box.id)]
            var seen = Set<UUID>()
            let linked = box.itemIds.compactMap { id -> Piece? in
                guard seen.insert(id).inserted, let index = pieces[id] else { return nil }
                return entries[index]
            }
            let key = PieceSearch.Key(
                box: true, number: box.number, label: box.contentsSummary ?? "",
                room: location.room)
            let result = Carton(
                location: location, note: box.contentsSummary,
                pickup: line?.pickupText ?? "Check pickup", delivery: line?.deliveryText ?? "Check delivery",
                fragile: box.fragile, pieces: linked,
                unavailable: box.itemIds.count - linked.count, key: key, duplicateTitles: Carton.titles(linked))
            positions[box.id] = output.count
            output.append(result)
        }
        self.byBox = positions
        self.byItem = pieces
        self.boxes = output
        self.items = entries
    }
}

/// Both lookups see the exact same counts, custody and active move.
/// Keep their separate namespaces even for identical printed text.
public struct TruckListIndex: Sendable {
    public let householdTags: BoxFinder
    public let carrierStickers: StickerIndex

    public init(_ board: MoveBoard) {
        let finder = BoxFinder(board)
        householdTags = finder
        carrierStickers = StickerIndex(board, cargo: finder.cargo)
    }
}

/// Display the assignments and the available handoffs from the same snapshot.
public struct BoxRecordIndex: Sendable {
    public let box: BoxFinder.Carton?
    public let handoffs: BoxHandoffIndex

    public init(_ board: MoveBoard, boxID: UUID) {
        let finder = BoxFinder(board)
        box = finder.box(boxID)
        handoffs = BoxHandoffIndex(board, cargo: finder.cargo)
    }
}
