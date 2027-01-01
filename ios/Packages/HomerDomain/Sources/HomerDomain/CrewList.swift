import Foundation
import HomerContracts

/// Volatile, scoped to a single preview. No preference, event, disk storage or
/// sharing target gets either this value or the household review rows.
public struct CrewChoices: Hashable, Sendable {
    public var spanish = false
    public var includeDestination = false
    public var includeNames = false
    public var includeRooms = false
    public var includeNotes = false
    public var roomID: UUID?
    public var omitted: Set<UUID> = []
    private var confirmed: Set<UUID> = []

    public func inScope(_ row: CrewList.Line) -> Bool { roomID == nil || roomID == row.marker.id }

    public mutating func include(_ row: CrewList.Line, _ on: Bool) {
        if row.needsDecision {
            if on { confirmed.insert(row.id) } else { confirmed.remove(row.id) }
        } else if on {
            omitted.remove(row.id)
        } else {
            omitted.insert(row.id)
        }
    }
    public init() {}

    public func covers(_ row: CrewList.Line) -> Bool {
        inScope(row) && !omitted.contains(row.id) && (!row.needsDecision || confirmed.contains(row.id))
    }
}

struct CrewBasis: Equatable, Sendable {
    let move: MoveProjection
    let routeRevision: RouteRevision
    let destination: HomeProjection?
    let rooms: [RoomProjection]
    let items: [ItemProjection]
    let boxes: [BoxProjection]
    let observations: [Condition]
    let separate: [SeparateRecord]
    let phases: [MoveRecord<MoveStageChanged>]
    let done: Set<String>
    init(_ board: MoveBoard) {
        move = board.move
        routeRevision = board.routeRevision
        destination = board.destination
        rooms = board.rooms
        items = board.items
        boxes = board.boxes
        observations = board.observations
        separate = board.separateRecords.map(\.beforeReceipt)
        phases = board.phases
        done = board.done
    }
}

/// A brief is intentionally narrower than reconciliation. The latter
/// retains item and carton evidence separately even after they are linked.
/// A volunteer is handed exactly one job per physical group or carton.
public struct CrewList: Sendable {
    public enum Hold: Hashable, Sendable {
        case subject, room, number, summary, links, unclear, separate, privateReview
        case withheld, loaded, count, receipt, late, excluded, overlap

        public func reason(_ spanish: Bool) -> String {
            switch self {
            case .subject: spanish ? "Comprueba el registro repetido." : "Check duplicate records."
            case .room: spanish ? "Verifica la habitación y su clave." : "Match the room and its code."
            case .number: spanish ? "Revisa el número de caja." : "Check the box number and label."
            case .summary: spanish ? "Anota qué contiene la caja." : "Identify what’s in this box."
            case .links:
                spanish ? "Confirma el contenido y la caja de cada artículo." : "Match each item to just one carton."
            case .overlap:
                spanish
                    ? "También figura en una etiqueta. Comprueba por separado las piezas sueltas."
                    : "Also named on a carton. Check any remaining loose pieces separately."
            case .unclear: spanish ? "Decide si se va a llevar." : "Decide what’s moving."
            case .separate: spanish ? "Ya se empacó por separado." : "Marked packed separately."
            case .privateReview: spanish ? "Revisa antes de empacar." : "Check before packing."
            case .withheld: spanish ? "Fuera de la carga." : "Kept off the load."
            case .loaded: spanish ? "Ya está en el camión." : "Already loaded."
            case .count: spanish ? "Comprueba el recuento al recoger." : "Check the pickup count."
            case .receipt: spanish ? "Ya tiene actividad de entrega." : "Has delivery activity."
            case .late: spanish ? "Se añadió después de empezar a cargar." : "Added after pickup began."
            case .excluded: spanish ? "Se quitó de la mudanza." : "Taken off the move."
            }
        }
    }

    public struct Exception: Sendable {
        public let localName: String
        public let reason: Hold
    }
    public struct Line: Identifiable, Sendable {
        public let id: UUID
        public let marker: RoomMarker
        public let localName: String
        public let fragile: Bool
        public let count: Int
        public let approximate: Bool
        public let boxNumber: Int?
        /// Only on the household choice screen. A linked carton is confirmed as a whole.
        public let needsDecision: Bool
        public let localContents: [String]
        let item: ItemProjection?
        let safeName: String?
        let safeNote: String?
        public var canShowName: Bool { safeName != nil }
        public var canShowNote: Bool { safeNote != nil }
    }
    public struct Area: Identifiable, Sendable {
        public var id: UUID { marker.id }
        public let marker: RoomMarker
        public let localName: String
    }

    private let basis: CrewBasis?
    public let available: Bool
    public let destination: String?
    public let areas: [Area]
    public let lines: [Line]
    public let exceptions: [Exception]

    public init(_ board: MoveBoard) {
        let rooms = Dictionary(board.rooms.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.init(
            .init(
                items: board.items, boxes: board.boxes, roomsById: rooms,
                destinationAddress: board.destination?.address), history: board)
    }
    public func matches(_ board: MoveBoard) -> Bool { basis == CrewBasis(board) }

    init(_ input: CrewBriefing.Input, history: MoveBoard? = nil) {
        basis = history.map(CrewBasis.init)
        available = history == nil || history?.stage == .planning || history?.stage == .pickup
        destination = CrewText.destination(input.destinationAddress)
        guard available else {
            areas = []
            lines = []
            exceptions = []
            return
        }

        let ids = input.items.map(\.id) + input.boxes.map(\.id)
        let duplicated = Set(Dictionary(grouping: ids, by: { $0 }).filter { $0.value.count > 1 }.keys)
        let byID = Dictionary(input.items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let parents = Dictionary(grouping: input.boxes.flatMap(\.itemIds), by: { $0 }).mapValues(\.count)
        let labels = BoxNumberConflict.index(input.boxes)
        let mentions = DescribedPieces(items: input.items, boxes: input.boxes, assigned: parents)
        let trail = Dictionary(
            (history.map { Reconciliation($0).lines } ?? []).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first })
        let markers = RoomMarkers(
            rooms: history?.rooms ?? Array(input.roomsById.values),
            extra: history == nil ? input.boxes.map(\.roomId) + input.items.map(\.roomId) : [])
        var held: [Exception] = []
        var jobs: [Line] = []

        func stop(_ id: UUID) -> Hold? {
            if duplicated.contains(id) { return .subject }
            guard let line = trail[id] else { return nil }
            if line.scanAt != nil || line.deliveryNote != nil { return .receipt }
            if line.reviewSeparate { return .withheld }
            if line.pickupRecount { return .count }
            if line.loaded { return .loaded }
            if line.pickupNote != nil && !line.restored { return .count }
            if line.addedLater { return .late }
            return nil
        }

        func check(_ item: ItemProjection) -> Hold? {
            if let result = stop(item.id) { return result }
            if item.disposition != .move && item.disposition != .undecided { return .excluded }
            if history?.done.contains(MoveBoard.packedKey(item.id)) == true { return .separate }
            if !(1...500).contains(item.quantity) { return .count }
            if !item.packingReasons.isEmpty { return .privateReview }
            if markers[item.roomId] == nil { return .room }
            if item.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .unclear }
            return nil
        }

        let ordered = LoadOrderHeuristic.byWeight(input.items.filter { parents[$0.id] == nil })
        for item in ordered {
            if let reason = check(item) {
                held.append(.init(localName: item.label, reason: reason))
                continue
            }
            if mentions.possible.contains(item.id) {
                held.append(.init(localName: item.label, reason: .overlap))
                continue
            }
            guard let marker = markers[item.roomId] else { continue }
            jobs.append(
                .init(
                    id: item.id, marker: marker, localName: item.label, fragile: item.fragile, count: item.quantity,
                    approximate: item.quantityIsEstimate, boxNumber: nil, needsDecision: item.disposition == .undecided,
                    localContents: [], item: item,
                    safeName: CrewText.field(item.label, limit: 80),
                    safeNote: item.disassemblyNotes.flatMap { CrewText.field($0) }))
        }

        func checkBox(_ box: BoxProjection) -> Hold? {
            guard (1...9999).contains(box.number), labels[box.id] == nil else { return .number }
            if let reason = stop(box.id) { return reason }
            if box.hasReached(.opened) || box.hasReached(.delivered) || box.hasReached(.unloaded) { return .receipt }
            if box.hasReached(.loaded) { return .loaded }
            if markers[box.roomId] == nil { return .room }
            let summary = (box.contentsSummary ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !PackingReason.check(summary).isEmpty { return .privateReview }
            if summary.isEmpty && box.itemIds.isEmpty { return .summary }
            for item in mentions.boxes[box.id] ?? [] {
                if let reason = check(item) { return reason }
                if item.fragile && !box.fragile { return .links }
            }
            for id in box.itemIds {
                guard parents[id] == 1, let child = byID[id] else { return .links }
                if let reason = check(child) { return reason }
            }
            return nil
        }
        var cartons: [Line] = []
        for box in input.boxes {
            let name = "Box \(box.number)"
            if let reason = checkBox(box) {
                held.append(.init(localName: name, reason: reason))
                continue
            }
            guard let marker = markers[box.roomId] else { continue }
            let fragile = box.fragile || box.itemIds.contains { byID[$0]?.fragile == true }
            let members = box.itemIds.compactMap { byID[$0] }
            let names = members.map { "\($0.quantityIsEstimate ? "≈ " : "")\($0.quantity) × \($0.label)" }
            cartons.append(
                .init(
                    id: box.id, marker: marker, localName: name, fragile: fragile, count: 1,
                    approximate: false, boxNumber: box.number,
                    needsDecision: mentions.boxes[box.id] != nil || members.contains { $0.disposition == .undecided },
                    localContents: (names.isEmpty || mentions.boxes[box.id] != nil)
                        ? [box.contentsSummary].compactMap { $0 } : names, item: nil,
                    safeName: nil, safeNote: nil))
        }
        // Keep the same order across languages, even if room names are opted in.
        jobs += cartons.sorted { ($0.marker.label(), $0.boxNumber ?? 0) < ($1.marker.label(), $1.boxNumber ?? 0) }
        areas = Set(jobs.map(\.marker)).sorted { $0.label() < $1.label() }.map {
            .init(marker: $0, localName: input.roomsById[$0.id]?.name ?? $0.label())
        }
        lines = jobs
        exceptions = held
    }

    public func copy(_ choices: CrewChoices = .init()) -> CrewHandout { CrewHandout(self, choices) }
}
