import Foundation
import HomerContracts

public enum SpaceReviewError: Error, LocalizedError, Equatable {
    case changed, shared, choices, closed
    public var errorDescription: String? {
        switch self {
        case .changed: "The home, list or loading records changed. Reopen the space check and review the current items."
        case .shared: "Another move uses this home. Review both lists before changing a shared item in \(MoveDestination.rooms.label)."
        case .choices: "Choose a plan for every group you tried without, or return it to the list."
        case .closed: "Check the loading records for this move before changing the list."
        }
    }
}

/// A temporary local experiment. A line can participate without a
/// disposition. Only explicit answers can become item events.
public struct SpaceReview: Equatable, Sendable {
    public struct Row: Equatable, Identifiable, Sendable {
        public let item: ItemProjection
        public let number: Int
        public let room: String
        public let blocked: String?
        public let clues: [String]
        public let canSuggest: Bool
        public var id: UUID { item.id }
        public var moving: Bool { item.disposition == .move || item.disposition == .undecided }
        public var title: String {
            (item.quantityIsEstimate ? "About " : "") + "\(item.quantity) × \(item.label)"
        }
        public var context: String { "Line \(number) · " + room }
        public var volume: String {
            guard let range = item.currentVolume else { return "Review this group’s size" }
            return InventoryPrecision.range(range.lowCuFt, range.highCuFt) + " ft³"
        }
        public var basis: String {
            guard let range = item.currentVolume else { return "No usable volume for this count" }
            return InventoryEstimate.volumeNote(range)
        }
    }

    /// Compare factual inputs, including physical evidence on lines that
    /// are no longer in the moving total. A payment or a personal reminder
    /// cannot invalidate an unrelated experiment.
    private struct Basis: Equatable, Sendable {
        let moveID, householdID, origin, destination: UUID
        let size: HomeSizeInfo?
        let items: [ItemProjection]
        let rooms: [RoomProjection]
        let boxes: [BoxProjection]
        let custody: Set<UUID>
        let quotes: Set<UUID>
        let packed: Set<UUID>
        let planning: Bool
        let valid: Bool

        init(_ board: MoveBoard) {
            let move = board.move
            moveID = move.id
            householdID = move.householdId
            origin = move.originHomeId
            destination = move.destinationHomeId
            size = board.destination?.size
            items = board.items.sorted { $0.id.uuidString < $1.id.uuidString }
            rooms = board.rooms.sorted { $0.id.uuidString < $1.id.uuidString }
            boxes = board.boxes.sorted { $0.id.uuidString < $1.id.uuidString }
            custody = Set(
                board.phases.map(\.id) + board.observations.map(\.id)
                    + board.separateRecords.map(\.id) + board.stickers.map(\.id))
            quotes = Set(board.offers.map(\.id) + board.scopes.values.map(\.id) + board.measurements.values.map(\.id))
            packed = Set(
                board.items.compactMap {
                    board.done.contains(MoveBoard.packedKey($0.id)) ? $0.id : nil
                })
            planning = board.stage == .planning
            valid =
                board.origin != nil && board.destination != nil && move.originHomeId != move.destinationHomeId
                && Set(items.map(\.id)).count == items.count && Set(rooms.map(\.id)).count == rooms.count
                && Set(boxes.map(\.id)).count == boxes.count
        }
    }

    private let basis: Basis
    public var householdID: UUID { basis.householdID }
    public var moveID: UUID { basis.moveID }
    public var homeID: UUID { basis.origin }
    public var ready: Bool { basis.valid && basis.planning }
    public var hasPaperwork: Bool { !basis.quotes.isEmpty }
    public let rows: [Row]
    public let boxCaution: String?
    public private(set) var selected = Set<UUID>()
    public private(set) var answers = [UUID: ItemDisposition]()
    public private(set) var trialBand: HomeSizeBand?
    public var bedrooms: Int? { trialBand?.bedrooms ?? basis.size?.bedrooms }
    public var capacity: VolumeRange? {
        guard let bedrooms, bedrooms >= 0 else { return nil }
        return HomeCapacityEstimator.comfortableCapacity(bedrooms: bedrooms)
    }

    public init(_ board: MoveBoard) {
        let source = Basis(board)
        basis = source
        guard source.valid else {
            rows = []
            boxCaution = "Review the current home and its inventory before making choices."
            return
        }
        let rooms = Dictionary(source.rooms.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let numbered = Dictionary(
            grouping: source.boxes.flatMap { box in box.itemIds.map { ($0, box.number) } }, by: { $0.0 })
        let handled = Set(
            board.phases.flatMap { $0.value.itemIds } + board.observations.map { $0.value.subjectId }
                + board.separateRecords.map { $0.value.subjectId })
        let stickers = Self.stickers(board)
        let rank = InventoryRanking.rank(items: InventoryTotals.movingItems(source.items), roomsById: rooms)
        let ordered = rank.map(\.item) + InventoryTotals.setAsideItems(source.items)
        let ranked = Dictionary(rank.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var table = [Row]()
        for (index, item) in ordered.enumerated() {
            let room = rooms[item.roomId]
            let links = numbered[item.id]?.map { $0.1 }.sorted() ?? []
            let reason: String?
            if !source.valid {
                reason = "Review the current home and its inventory."
            } else if !source.planning || handled.contains(item.id) {
                reason = "Check the existing loading or handoff record."
            } else if !links.isEmpty {
                reason =
                    links.count == 1
                    ? "Check box \(links[0]) before changing this group."
                    : "Check the carton links before changing this group."
            } else if stickers.contains(item.id) {
                reason = "Review the mover stickers first."
            } else if source.packed.contains(item.id) {
                reason = "Review this packed item in \(MoveDestination.rooms.label) first."
            } else if room == nil || !ItemDisposition.allKnown.contains(item.disposition) || item.quantity < 1 {
                reason = "Review the room, count and moving plan first."
            } else if item.currentVolume == nil {
                reason = "Update this group’s size in \(MoveDestination.rooms.label) first."
            } else {
                reason = nil
            }
            var hints = [String]()
            if let r = ranked[item.id] {
                if r.isInGarageOrStorageRoom { hints.append("Garage or storage room") }
                if r.isDuplicateCategory { hints.append("Similar item name") }
                if r.isLikelyGuestOrSpare { hints.append("Guest or spare in the name") }
            }
            let suggest =
                reason == nil && ranked[item.id] != nil && !item.highValue
                && !item.fragile && !item.quantityIsEstimate && !item.needsSizing
                && item.category != .boxes && item.packingReasons.isEmpty
            table.append(
                Row(
                    item: item, number: index + 1, room: room?.name ?? "Room missing", blocked: reason, clues: hints,
                    canSuggest: suggest))
        }
        rows = table
        let planned = board.scopes.values.compactMap { $0.value.plannedBoxes }.max() ?? 0
        if planned > source.boxes.count {
            boxCaution =
                "An earlier plan lists \(planned) boxes. You have \(source.boxes.count) numbered. Check what the list still needs."
        } else if !source.boxes.isEmpty || source.items.contains(where: { $0.category == .boxes }) {
            boxCaution = "Check box counts against the items inside. Numbered labels add no space of their own."
        } else {
            boxCaution = nil
        }
    }

    private static func stickers(_ board: MoveBoard) -> Set<UUID> {
        guard !board.stickers.isEmpty else { return [] }
        let active = StickerIndex(board).lines
        let certain = Set(active.filter { !$0.needsReview && $0.codes.isEmpty }.map { $0.id.id })
        return Set(board.stickers.map { $0.value.subjectId }).subtracting(certain)
    }

    public func current(_ board: MoveBoard) -> Bool { basis == Basis(board) }

    public mutating func trySize(_ size: HomeSizeBand?) {
        trialBand = size
    }

    public var changed: [Row] { rows.filter { selected.contains($0.id) } }
    public var unanswered: Int { selected.count - answers.count }
    public var canSave: Bool { ready && !selected.isEmpty && unanswered == 0 }

    public mutating func include(_ id: UUID, inTrial on: Bool) {
        guard let row = rows.first(where: { $0.id == id }), row.blocked == nil else { return }
        if on {
            selected.insert(id)
            if !row.moving { answers[id] = .move }
        } else {
            selected.remove(id)
            answers[id] = nil
        }
    }

    public mutating func choose(_ disposition: ItemDisposition?, for id: UUID) {
        guard selected.contains(id), let row = rows.first(where: { $0.id == id }), row.moving else { return }
        if let disposition, !Self.destinations.contains(disposition) { return }
        answers[id] = disposition
    }

    public static let destinations: [ItemDisposition] = [.storage, .donate, .sell, .discard]

    public mutating func clear() {
        selected.removeAll()
        answers.removeAll()
    }

    /// Try a bounded set of current lines, stopping if the upper estimate
    /// would already fit. A manual selection always wins over suggestions.
    public var suggestion: [Row] {
        guard selected.isEmpty, let capacity else { return [] }
        var remaining = rows.filter(\.moving).map(\.item)
        guard let full = InventoryTotals.totalVolume(remaining), full.highCuFt > capacity.lowCuFt else { return [] }
        var trial = [Row]()
        for row in rows where row.canSuggest && remaining.count > 1 {
            trial.append(row)
            remaining.removeAll { $0.id == row.id }
            if trial.count == 3 || (InventoryTotals.totalVolume(remaining)?.highCuFt ?? .infinity) <= capacity.lowCuFt {
                break
            }
        }
        return trial
    }

    public mutating func trySuggestion() {
        for row in suggestion { include(row.id, inTrial: true) }
    }

    /// The database verifies the complete projection while rollback is
    /// possible, including unchanged rows and the original group ranges.
    public func saved(on board: MoveBoard) -> Bool {
        guard canSave, board.move.id == moveID, board.move.householdId == householdID,
            board.move.originHomeId == homeID, board.move.destinationHomeId == basis.destination,
            board.destination?.size == basis.size, board.items.count == basis.items.count else { return false }
        let expected = basis.items.map { item in
            if let choice = answers[item.id] { return item.withDisposition(choice) }
            return item
        }
        return Set(board.items) == Set(expected)
    }

    public func commands(on board: MoveBoard, context: CommandContext) throws -> [EventEnvelope] {
        guard current(board), basis.valid else { throw SpaceReviewError.changed }
        guard ready else { throw SpaceReviewError.closed }
        guard canSave, Set(answers.keys) == selected, changed.count == answers.count else {
            throw SpaceReviewError.choices
        }
        return try changed.enumerated().map { index, row in
            guard row.blocked == nil, let plan = answers[row.id],
                row.moving ? Self.destinations.contains(plan) : plan == .move
            else { throw SpaceReviewError.choices }
            return try ItemCommands.setDisposition(
                householdId: householdID, itemId: row.id, disposition: plan, context: context.part(index))
        }
    }
}

extension SpaceReview {
    /// Calculate each group directly. Subtracting independent intervals
    /// would double-count the uncertainty of the groups taken out.
    public struct Total: Equatable, Sendable {
        public let lines, quantity, estimates, unknown: Int
        public let bounds: InventoryVolumeTotal?
        public let confidence: Double?
        private let includesSize: Bool
        public var pieces: String {
            let prefix = estimates > 0 ? "About " : ""
            return prefix
                + "\(quantity) \(quantity == 1 ? "piece" : "pieces") · \(lines) \(lines == 1 ? "line" : "lines")"
        }
        public var volume: String {
            guard lines > 0 else { return "No items" }
            guard let bounds else {
                return unknown == 1 ? "1 size to review" : "\(unknown) sizes to review"
            }
            return InventoryPrecision.range(bounds.lowCuFt, bounds.highCuFt) + " ft³"
        }
        public var basis: String {
            guard lines > 0 else { return "No volume estimate" }
            guard bounds != nil else { return "Update the missing sizes before relying on a total." }
            return "Sum of whole groups · Lowest input confidence " + InventoryEstimate.inputLevel(confidence, includesSize: includesSize)
        }

        init(_ items: [ItemProjection]) {
            lines = items.count
            quantity = items.reduce(0) { $0 + $1.quantity }
            estimates = items.filter(\.quantityIsEstimate).count
            let sizes = items.compactMap(\.currentVolume)
            includesSize = sizes.contains(where: InventoryEstimate.recordedSize)
            unknown = lines - sizes.count
            bounds = InventoryTotals.volume(ranges: sizes, lines: lines)
            let scores = sizes.compactMap(\.confidence)
            confidence = scores.count == lines ? scores.min() : nil
        }
    }

    public struct Comparison: Equatable, Sendable {
        public let current, setAside, leaving, returning, remaining: Total
        public let before, after: FitAssessment?
        public let coverage: String
        public let capacity: String?
        public let home: String
        public let trial: Bool

        public var update: String {
            let line = trial ? "Would move" : "Moving"
            let more = after.map { ". " + $0.headline } ?? ""
            return line + " · " + remaining.pieces + " · " + remaining.volume + more
        }

        public static let note =
            "Compare the upper and lower volume estimates. The percentage compares their midpoints. A bedroom count cannot tell you the layout, doorway clearance or what fits through a turn. Check the rooms and measure large pieces before deciding."
    }

    public var comparison: Comparison {
        let active = rows.filter(\.moving)
        let aside = rows.filter { !$0.moving }
        let leaving = active.filter { selected.contains($0.id) }.map(\.item)
        let returning = aside.filter { selected.contains($0.id) }.map(\.item)
        let taken =
            active.filter { !selected.contains($0.id) }.map(\.item) + returning.map { $0.withDisposition(.move) }
        let expected = Set(basis.rooms.map(\.id))
        let represented = Set(basis.items.map(\.roomId)).intersection(expected).count
        let capacity = self.capacity
        func fit(_ moved: [ItemProjection]) -> FitAssessment? {
            let result = FitEvaluator.evaluate(
                confirmedItems: moved, totalRoomsCount: expected.count,
                destinationCapacity: capacity, roomIDs: expected)
            guard case .assessed(let value) = result else { return nil }
            return value
        }
        let all = active.map(\.item)
        let before = fit(all)
        let home: String
        if let bedrooms, bedrooms >= 0 {
            let size = HomeSizeBand.allCases.first { $0.bedrooms == bedrooms }?.displayLabel ?? "5+ bedrooms"
            home = (trialBand == nil ? "Recorded · " : "Trying · ") + size
        } else {
            home = "Choose a home size to compare"
        }
        let range = capacity.map { band in
            InventoryPrecision.range(band.lowCuFt, band.highCuFt) + " ft³ · Bedroom estimate · Confidence "
                + InventoryEstimate.score(band.confidence)
        }
        let coverage =
            expected.isEmpty
            ? "Check the rooms before relying on the list."
            : "\(represented) of \(expected.count) rooms have entries. Check for anything still missing."
        return Comparison(
            current: Total(all), setAside: Total(aside.map(\.item)), leaving: Total(leaving),
            returning: Total(returning), remaining: Total(taken),
            before: before, after: selected.isEmpty ? before : fit(taken),
            coverage: coverage, capacity: range, home: home, trial: !selected.isEmpty)
    }

    public static let followUp =
        "My moving list has changed. Please confirm which items and services are included and send an updated written estimate with any separate charges. Please keep the previous version available for comparison."
}
