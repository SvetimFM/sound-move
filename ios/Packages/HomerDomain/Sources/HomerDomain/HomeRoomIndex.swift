import Foundation
import HomerContracts

/// A search within the private, received household. Keep maker, model
/// and serial lookups out of the unpacking queue and the printed manifest.
public struct HomeRoomIndex: Sendable {
    public let rooms: [SettledRoom]
    private let keys: [LoadLine.Key: PieceSearch.Key]
    private let details: [UUID: [String]]

    public init(_ board: MoveBoard) {
        self.init(board, rooms: board.settledRooms)
    }

    init(_ board: MoveBoard, rooms settled: [SettledRoom]) {
        rooms = settled
        let original = Dictionary(board.rooms.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        var labels = [LoadLine.Key: PieceSearch.Key]()
        var cards = [UUID: [String]]()
        for room in settled {
            for piece in room.items {
                let source = original[piece.roomId]
                labels[.init(subject: .item, id: piece.id)] = .init(
                    item: piece.label, room: room.name, original: source)
                if let card = board.homeRecords[piece.id]?.value {
                    cards[piece.id] = [card.manufacturer, card.model, card.serial].compactMap {
                        $0.map(PieceSearch.fold)
                    }
                }
            }
            for box in room.boxes {
                labels[.init(subject: .box, id: box.id)] = .init(
                    box: true, number: box.number, label: box.contentsSummary ?? "", room: room.name)
            }
        }
        keys = labels
        details = cards
    }

    public func matching(_ text: String) -> [SettledRoom] {
        let query = PieceSearch(text)
        if query.isEmpty { return rooms }
        guard text.utf16.prefix(121).count <= 120 else { return [] }
        let literal = PieceSearch.fold(text)
        let numeric = !literal.isEmpty && literal.utf8.allSatisfy { $0 >= 48 && $0 <= 57 }
        func matches(_ key: LoadLine.Key) -> Bool {
            if let label = keys[key], query.includes(label) { return true }
            guard key.subject == .item, let terms = details[key.id] else { return false }
            // Preserve an exact numeric serial even outside the tag range.
            // Typed tags can only identify household numbers.
            if numeric { return terms.contains(literal) }
            guard !query.isInvalid, !query.numbered else { return false }
            return terms.contains { $0.contains(literal) }
        }
        return rooms.compactMap { room in
            let items = room.items.filter { matches(.init(subject: .item, id: $0.id)) }
            let cartons = room.boxes.filter { matches(.init(subject: .box, id: $0.id)) }
            guard !items.isEmpty || !cartons.isEmpty else { return nil }
            return SettledRoom(id: room.id, name: room.name, items: items, boxes: cartons)
        }
    }
}

/// One read of the current load supports both lists. The household
/// directory can use private home fields while the unpacking queue
/// only sees information relevant to the delivery.
public struct HomeScreenIndex: Sendable {
    public let cargo: Reconciliation
    public let directory: HomeRoomIndex
    public let overview: HomeOverview
    public let unpacking: UnpackingIndex
    private let conflicts: [UUID: BoxNumberConflict]

    public init(_ board: MoveBoard, today: CalendarDate) {
        let truck = TruckListIndex(board)
        cargo = truck.householdTags.cargo
        let rooms = board.settledRooms(in: cargo)
        directory = .init(board, rooms: rooms)
        overview = .init(board, today: today, rooms: rooms, cargo: cargo)
        unpacking = .init(board, index: truck)
        conflicts = Dictionary(
            cargo.lines.compactMap { line in
                line.collision.map { (line.id, $0) }
            }, uniquingKeysWith: { a, _ in a })
    }

    public struct Results: Sendable {
        public let rooms: [SettledRoom]
        public let pending: Int
        public let offLoad: Bool
        public let message: String?
    }

    public func search(_ text: String) -> Results {
        let rooms = directory.matching(text)
        let query = PieceSearch(text)
        let matches = query.isEmpty ? nil : unpacking.find(text)
        let offLoad = matches?.rows.isEmpty == true && matches?.hasHiddenSeparate == true
        let pending = offLoad ? matches?.hiddenSeparate ?? 0 : matches?.rows.count ?? 0
        let message: String?
        if !rooms.isEmpty {
            message = nil
        } else if query.isEmpty {
            message = unpacking.hasSeparateLines ? "Check what came home separately." :
                "Confirm delivery or add a possession to start this list."
        } else if pending > 0 {
            message = offLoad ? "No confirmed room yet. Review what stayed off the load." :
                "No confirmed room yet. Check the delivery above."
        } else if query.isInvalid {
            message = "Check the tag number or shorten your search."
        } else {
            message = "No match in your rooms. Try the original label or review delivery."
        }
        return .init(rooms: rooms, pending: pending, offLoad: offLoad, message: message)
    }

    public func title(_ box: BoxProjection) -> String {
        conflicts[box.id]?.title ?? "Box \(box.number)"
    }
}
