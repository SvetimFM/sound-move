import Foundation
import HomerContracts

/// A read-only queue over one delivery. Every result represents one
/// load line. A link is a way to get to the carton, never an extra
/// contribution to the piece count.
public struct UnpackingIndex: Sendable {
    public enum Filter: String, CaseIterable, Sendable {
        case pending = "Still checking"
        case separate = "Off the load"
        case reports = "Missing or damaged"
        case all = "All lines"
    }

    public struct Link: Hashable, Sendable, Identifiable {
        public let id: UUID
        public let title: String
        public let room: String
        public let delivery: String
        public let received: Bool
        public let ambiguous: Bool
    }

    public struct Row: Hashable, Sendable, Identifiable {
        public let id: LoadLine.Key
        public var subjectID: UUID { id.id }
        public var carton: Bool { id.subject == .box }
        public let title: String
        public let originalRoom: String
        public let currentRoom: String?
        public let labelNote: String?
        public let condition: String
        public let fragile: Bool
        public let estimated: Bool
        public let grouped: Bool
        public var reviewAction: String {
            if separateConflict { return "Review pickup" }
            if personal { return "Review how it came home" }
            if withheld { return "Review off-load choice" }
            if carton { return "Review carton delivery" }
            if grouped { return "Count pieces or report damage" }
            return "Review condition or loss"
        }
        public let received: Bool
        public let withheld: Bool
        public let separateConflict: Bool
        public let personal: Bool
        public var reviewSeparate: Bool { withheld || separateConflict }
        public let unchecked: Int
        public let missing: Int
        public let damaged: Int
        public let stickers: [String]
        public let stickerReview: Bool
        public let links: [Link]
        public let warning: String?
        public let contents: Link?
        public let pendingInside: Int
        public let unavailable: Int
        public var pending: Bool { separateConflict || unchecked > 0 || pendingInside > 0 }
        public var report: Bool { missing > 0 || damaged > 0 }
        fileprivate let scope: MoveProjection
        fileprivate let key: PieceSearch.Key
        fileprivate let target: StickerSubject
        fileprivate var priority: Int {
            if separateConflict { return -1 }
            if carton && received && pendingInside > 0 { return 0 }
            if carton && unchecked > 0 { return 1 }
            if unchecked > 0 { return 2 }
            if report { return 3 }
            return 4
        }
    }

    public struct Results: Sendable {
        public let rows: [Row]
        public let message: String?
        public let showAll: Bool
        public let hiddenSeparate: Int
        public var hasHiddenSeparate: Bool { hiddenSeparate > 0 }
        public var summary: String {
            message ?? "\(rows.count) matching \(rows.count == 1 ? "line" : "lines")"
        }
        fileprivate static func empty(_ message: String, showAll: Bool = false) -> Self {
            .init(rows: [], message: message, showAll: showAll, hiddenSeparate: 0)
        }
    }

    private let origin: MoveBoard
    private let lines: [LoadLine.Key: LoadLine]
    private let stickerIndex: StickerIndex
    private let ordered: [Row]
    public let boxes: CargoCount
    public let items: CargoCount
    public let estimated: Bool
    public var active: Bool { origin.stage.isArrival }
    public var empty: Bool { ordered.isEmpty }
    public func isPersonal(item: UUID) -> Bool { lines[.init(subject: .item, id: item)]?.personal == true }
    public func isPersonal(box: UUID) -> Bool { lines[.init(subject: .box, id: box)]?.personal == true }
    public var hasStickers: Bool { !origin.stickers.isEmpty }
    public var unchecked: Bool { items.unchecked > 0 || boxes.unchecked > 0 }
    public var hasSeparateLines: Bool {
        items.withheld + boxes.withheld > 0 || hasConflict
    }
    public var hasConflict: Bool { items.separateConflicts + boxes.separateConflicts > 0 }
    public func initialFilter(for text: String) -> Filter {
        if !text.isEmpty {
            let results = find(text)
            if results.rows.isEmpty && results.hasHiddenSeparate { return .separate }
        }
        if text.isEmpty && !unchecked && !hasConflict {
            return items.withheld > items.personal || boxes.withheld > boxes.personal ? .separate : .all
        }
        return .pending
    }
    public var summary: String {
        guard active else { return "Open the delivery stage to check arrivals." }
        guard !empty else { return "No belongings on this load." }
        let pieces = Self.amount(items.unchecked, "piece", "pieces")
        let cartons = Self.amount(boxes.unchecked, "box", "boxes")
        if hasConflict { return "Review conflicting pickup records before relying on these counts." }
        if !unchecked && (items.withheld > items.personal || boxes.withheld > boxes.personal) {
            return "Shipment checked. Review what stayed off the load."
        }
        if !unchecked { return "Nothing left unchecked. Review the recorded outcomes." }
        if items.unchecked == 0 { return "\(cartons) unchecked" }
        if boxes.unchecked == 0 { return "\(pieces) unchecked" }
        return "\(pieces) and \(cartons) unchecked"
    }

    private static func amount(_ number: Int, _ singular: String, _ plural: String) -> String {
        "\(number) \(number == 1 ? singular : plural)"
    }

    public init(_ board: MoveBoard) {
        self.init(board, index: TruckListIndex(board))
    }

    init(_ board: MoveBoard, index: TruckListIndex) {
        origin = board
        let finder = index.householdTags
        let cargo = finder.cargo
        let tags = index.carrierStickers
        stickerIndex = tags
        boxes = cargo.boxCount
        items = cargo.itemCount
        estimated = cargo.lines.contains(where: \.approximate)
        let facts = Dictionary(cargo.lines.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        lines = facts
        let live = cargo.lines.filter { $0.subject == .item }
        let titles = Dictionary(grouping: live, by: { PieceSearch.fold($0.label) })
        var positions = [String: Int]()
        var links = [UUID: Link]()
        for box in finder.boxes {
            let location = box.location
            guard let line = facts[.init(subject: .box, id: box.id)] else { continue }
            links[box.id] = .init(
                id: box.id, title: location.title, room: location.room, delivery: line.deliveryText,
                received: line.received && !line.reviewSeparate, ambiguous: location.ambiguous)
        }
        var entries = [Row]()
        var seen = Set<LoadLine.Key>()
        for line in cargo.lines where seen.insert(line.key).inserted {
            let target = StickerSubject(line)
            let tag = tags[target]
            var name = line.label
            var labelNote: String?
            var room: String?
            var locations = [Link]()
            var inspection: Link?
            var problem: String?
            var pendingInside = 0
            var unavailable = 0
            let key: PieceSearch.Key
            if line.subject == .box, let box = finder.box(line.id), let link = links[line.id] {
                name = link.title
                labelNote = box.note
                key = .init(box: true, number: box.location.number, label: box.note ?? "", room: link.room)
                unavailable = box.unavailable
                for piece in box.pieces {
                    guard let child = facts[.init(subject: .item, id: piece.id)] else {
                        unavailable += 1
                        continue
                    }
                    if !line.reviewSeparate && !piece.needsReview && piece.moving && !child.reviewSeparate {
                        pendingInside += child.uncheckedUnits
                    }
                }
                if let duplicate = line.collision {
                    problem = duplicate.warning
                } else if box.checkContentsFirst {
                    problem = "Some links need review. Check each actual piece."
                }
                if link.received && !link.ambiguous && !box.pieces.isEmpty { inspection = link }
            } else if line.subject == .item, let piece = finder.item(line.id) {
                let group = PieceSearch.fold(line.label)
                positions[group, default: 0] += 1
                if let size = titles[group]?.count, size > 1 {
                    name += " · line \(positions[group] ?? 1) of \(size)"
                }
                if line.confirmedAtHome { room = board.homeRecords[line.id]?.value.roomLabel }
                key = .init(item: piece.name, room: room ?? piece.room, original: piece.room)
                locations = piece.links.compactMap { links[$0.id] }
                if piece.needsReview || !piece.moving {
                    problem = piece.explanation
                } else if locations.contains(where: \.ambiguous) {
                    problem = "Several cartons have this number. Match a label before relying on it."
                } else if !line.reviewSeparate && locations.count == 1, locations.first?.received == true {
                    inspection = locations.first
                } else if locations.isEmpty && !line.reviewSeparate && !line.received {
                    problem = piece.packedSeparately ? "Marked packed separately" : "No linked carton"
                }
            } else {
                continue
            }
            entries.append(
                .init(
                    id: line.key, title: name, originalRoom: line.room, currentRoom: room, labelNote: labelNote,
                    condition: line.deliveryText, fragile: line.fragile, estimated: line.approximate,
                    grouped: line.isGroup,
                    received: line.received, withheld: line.withheld,
                    separateConflict: line.separateConflict, personal: line.personal,
                    unchecked: line.withheld ? 0 : line.uncheckedUnits, missing: line.missingUnits,
                    damaged: line.damagedUnits,
                    stickers: tag?.codes ?? [], stickerReview: tag?.needsReview ?? false,
                    links: locations, warning: problem, contents: inspection, pendingInside: pendingInside,
                    unavailable: unavailable, scope: board.move, key: key, target: target))
        }
        ordered = entries.sorted { $0.priority < $1.priority }
    }

    public func find(_ text: String = "", filter: Filter = .pending, sticker: Bool = false) -> Results {
        guard active else { return .empty(summary) }
        guard !empty else { return .empty("No belongings on this load. Check the original moving list.") }
        let candidates: [Row]
        let query = PieceSearch(text)
        if sticker {
            if query.isEmpty { return .empty("Enter the mover’s sticker, including any leading zeros.") }
            switch stickerIndex.lookup(text) {
            case .invalid: return .empty("Check the short number printed on the mover’s sticker.")
            case .unknown: return .empty("No exact sticker match. Check the prefix and zeros.")
            case .ambiguous: return .empty("This sticker needs review. Compare its assignments at the truck.")
            case .match(_, let match): candidates = ordered.filter { $0.target == match.id }
            }
        } else {
            guard !query.isInvalid else { return .empty("Check the tag number or shorten the search.") }
            candidates = query.isEmpty ? ordered : ordered.filter { query.includes($0.key) }
        }
        guard !candidates.isEmpty else {
            return .empty("No matches. Check the label, room or number, or clear the search.")
        }
        let visible = candidates.filter { row in
            switch filter {
            case .all: true
            case .pending: row.pending
            case .separate: row.reviewSeparate
            case .reports: row.report
            }
        }
        let hidden = filter == .pending ? candidates.count { $0.reviewSeparate && !$0.pending } : 0
        if visible.isEmpty {
            if filter == .separate { return .empty("No matching off-load lines.", showAll: true) }
            if filter == .reports { return .empty("No matching loss or damage reports.", showAll: true) }
            return Results(rows: [], message: "No unchecked pieces or cartons in these results.", showAll: true,
                           hiddenSeparate: hidden)
        }
        return Results(rows: visible, message: nil, showAll: false, hiddenSeparate: hidden)
    }

    public func review(_ row: Row, on board: MoveBoard) throws -> ConditionReview {
        guard active, ordered.contains(row), let record = lines[row.id] else { throw CountError.stale }
        guard !record.reviewSeparate else { throw SeparateError.review }
        let choice = ConditionReview(record, on: origin)
        try choice.check(on: board)
        return choice
    }

    public func separateReview(_ row: Row, on board: MoveBoard) throws -> SeparateReview {
        guard active, ordered.contains(row), let record = lines[row.id], record.reviewSeparate else {
            throw SeparateError.changed
        }
        try ConditionReview(record, on: origin).check(on: board)
        return SeparateReview(record, on: origin)
    }

    public func inspect(_ row: Row, on board: MoveBoard) throws -> BoxInspection {
        guard active, ordered.contains(row), let link = row.contents else { throw InspectionError.stale }
        let review = try BoxInspection(origin, boxID: link.id)
        guard try BoxInspection(board, boxID: link.id) == review else { throw InspectionError.stale }
        return review
    }
}

extension CargoCount {
    public var unpackingSummary: String {
        arrivalSummary + separateSummary
    }
}
