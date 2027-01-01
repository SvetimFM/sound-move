import Foundation
import HomerContracts

public enum InspectionError: LocalizedError {
    case stale, invalid
    public var errorDescription: String? {
        switch self {
        case .stale: "The check no longer matches the current records. Close it and review the box again."
        case .invalid: "Select the lines you physically checked. Update exceptions one at a time."
        }
    }
}

/// Build indexed versions of the current load, custody and item links once.
/// These are also the rules for finding what still needs checking at home.
struct InspectionIndex {
    let cargo: Reconciliation
    let tags: StickerIndex
    let assigned: [UUID: [UUID]]
    let moving: Set<UUID>
    let done: Set<String>
    let delivery: Bool

    init(_ board: MoveBoard, cargo: Reconciliation) {
        self.cargo = cargo
        tags = StickerIndex(board, cargo: cargo)
        var owners = [UUID: [UUID]]()
        for box in board.boxes {
            for id in box.itemIds { owners[id, default: []].append(box.id) }
        }
        assigned = owners
        moving = Set(board.moving.map(\.id))
        done = board.done
        delivery = board.stage.isArrival
    }

    func skip(_ line: LoadLine, in carton: LoadLine) -> String? {
        if line.reviewSeparate { return line.separateConflict ? line.separateStatus : "Kept separately" }
        if delivery && line.deliveryNote?.value.status == .unchecked { return "Left unchecked · review individually" }
        if delivery && (line.deliveryNote != nil || line.status != .unchecked) { return line.deliveryText }
        if !delivery && (line.pickupNote != nil || line.loaded || line.deliveryNote != nil) {
            return line.deliveryNote == nil ? line.pickupText : "Delivery already recorded"
        }
        if carton.collision != nil { return "Match this box before checking items as a group" }
        if tags[StickerSubject(carton)]?.needsReview == true { return "Check the carton’s mover sticker" }
        if carton.reviewSeparate || (delivery && carton.status == .missing) {
            return "Check this piece separately from the carton"
        }
        if done.contains(MoveBoard.packedKey(line.id)) { return "Marked packed separately" }
        if !moving.contains(line.id) { return "No longer on the moving list" }
        if assigned[line.id] != [carton.id] { return "Check the box assignment" }
        if line.approximate { return "Estimate only. Count this line separately." }
        if line.pickupRecount || (delivery && line.pickupNote != nil && !line.loaded) {
            return "Check the pickup count and count this line separately."
        }
        if let sticker = tags[StickerSubject(line)],
            sticker.needsReview || (!sticker.codes.isEmpty && sticker.codes.count != line.quantity)
        {
            return "Check the item stickers and count this line separately."
        }
        return nil
    }
}

/// A QR scan is a statement about one carton. This separate, explicit review
/// covers only the inventory IDs linked to it. Free text is never a count.
public struct BoxInspection: Hashable, Identifiable, Sendable {
    public struct Line: Identifiable, Sendable, Hashable {
        public let id: UUID
        public let label: String
        public let room: String
        public let quantity: Int
        public let approximate: Bool
        public let stickers: [String]
        public let skip: String?
        public let fragile: Bool
        public let position: Int
        public let sameName: Int
        public var title: String {
            sameName > 1 ? "\(label) · line \(position) of \(sameName)" : label
        }
    }

    public let id: UUID
    public var moveID: UUID { move.id }
    public var householdID: UUID { move.householdId }
    public var number: Int { box.number }
    public var room: String { cartonState.room }
    public var note: String? { box.contentsSummary }
    public let stickers: [String]
    public let arrival: Bool
    public let lines: [Line]
    public var eligible: [Line] { lines.filter { $0.skip == nil } }
    public let unavailable: Int
    public var cartonLabel: String { arrival ? cartonState.deliveryText : cartonState.pickupText }
    public var collision: BoxNumberConflict? { cartonState.collision }

    // Compare the exact subjects behind the screen. Two old and new links
    // can have the same count or contribute identical text to a summary.
    private let move: MoveProjection
    private let route: RouteRevision
    private let stages: [UUID]
    private let choiceID: UUID?
    private let offer: Offer?
    private let box: BoxProjection
    private let cartonState: LoadLine
    private let items: [ItemProjection]
    private let state: [LoadLine]
    private let ownership: [UUID: [UUID]]
    private let photos: [CaptureProjection]
    private let tagHistory: [MoveRecord<MoveTagsRecorded>]
    private let issues: [MoveRecord<MoveIssueUpdated>]
    private let amounts: [MoveRecord<MoveLossValueRecorded>]

    public init(_ board: MoveBoard, boxID: UUID) throws {
        let index = InspectionIndex(board, cargo: Reconciliation(board))
        guard let cartonBox = board.boxes.first(where: { $0.id == boxID }), !cartonBox.itemIds.isEmpty,
            let carton = index.cargo.lines.first(where: { $0.subject == .box && $0.id == boxID })
        else { throw InspectionError.stale }
        id = boxID
        box = cartonBox
        move = board.move
        route = board.routeRevision
        stages = board.phases.map(\.id)
        choiceID =
            board.entries.last {
                if case .movePlanSelected = $0.event { return true }
                return false
            }?.streamId
        offer = board.selected?.beforeReceipt
        arrival = index.delivery
        cartonState = carton.beforeReceipts
        stickers = index.tags[StickerSubject(carton)]?.codes ?? []

        let contents = Set(cartonBox.itemIds)
        let records = index.cargo.lines.filter { $0.subject == .item && contents.contains($0.id) }
        guard Set(records.map(\.id)).count == records.count else { throw InspectionError.stale }
        items = board.items.filter { contents.contains($0.id) }
        state = records.map(\.beforeReceipts)
        unavailable = contents.count - records.count
        ownership = index.assigned.filter { contents.contains($0.key) }
        let involved = [carton] + records
        let targets = Set(involved.map(StickerSubject.init))
        tagHistory = board.stickers.filter { targets.contains(StickerSubject($0.value)) }.map(\.beforeReceipt)
        let disputes = involved.compactMap { $0.issue?.id }
        issues = disputes.compactMap { board.issues[$0]?.beforeReceipt }
        amounts = disputes.compactMap { board.lossValues[$0]?.beforeReceipt }
        let observed = Set(involved.flatMap { line in ConditionMoment.allCases.compactMap { line.photo(at: $0) } })
            .union(cartonBox.captureIds)
        photos = board.captures.filter { observed.contains($0.id) }

        let groups = Dictionary(grouping: records) { $0.label.lowercased() }
        var positions = [String: Int]()
        lines = records.map { line in
            let key = line.label.lowercased()
            positions[key, default: 0] += 1
            return Line(
                id: line.id, label: line.label, room: line.room, quantity: line.quantity, approximate: line.approximate,
                stickers: index.tags[StickerSubject(line)]?.codes ?? [], skip: index.skip(line, in: carton),
                fragile: line.fragile, position: positions[key] ?? 1, sameName: groups[key]?.count ?? 1)
        }
    }

    public func summary(_ selected: Set<UUID>) -> String {
        let marked = eligible.filter { selected.contains($0.id) }
        let pieces = marked.reduce(0) { $0 + $1.quantity }
        let count = marked.count
        return "\(count) \(count==1 ? "line" : "lines") · \(pieces) \(pieces==1 ? "piece" : "pieces")"
    }

    public func checked(_ ids: Set<UUID>, in board: MoveBoard, context: CommandContext) throws -> [EventEnvelope] {
        guard try BoxInspection(board, boxID: id) == self else { throw InspectionError.stale }
        guard !ids.isEmpty, ids.isSubset(of: Set(eligible.map(\.id))) else { throw InspectionError.invalid }
        return try lines.enumerated().compactMap { index, row in
            guard ids.contains(row.id) else { return nil }
            return try board.record(
                .condition(
                    row.id, .item, arrival ? .received : .loaded,
                    detail: "Checked individually in Box \(number)", capture: nil), context: context.part(index))
        }
    }

    /// A successful batch must be visible in the household's actual tally.
    /// Reconcile once after the last insert, before the transaction commits.
    public func requireApplied(_ entries: [EventEnvelope], checked ids: Set<UUID>, on board: MoveBoard) throws {
        guard board.move == move, board.stage.isArrival == arrival, entries.count == ids.count, !ids.isEmpty,
            board.boxes.first(where: { $0.id == id }) == box
        else { throw InspectionError.stale }
        let chosen = eligible.filter { ids.contains($0.id) }
        guard chosen.count == ids.count else { throw InspectionError.invalid }
        let current = Reconciliation(board).lines.filter { $0.subject == .item && ids.contains($0.id) }
        let byID = Dictionary(grouping: current, by: \.id)
        for (line, event) in zip(chosen, entries) {
            guard case .moveConditionRecorded(let expected) = event.event,
                expected.subject == .item, expected.subjectId == line.id, expected.offerId == offer?.id,
                expected.moveId == moveID, event.householdId == householdID,
                byID[line.id]?.count == 1, let checked = byID[line.id]?.first, checked.quantity == line.quantity,
                let saved = arrival ? checked.deliveryNote : checked.pickupNote,
                saved.id == event.streamId, saved.value == expected
            else { throw InspectionError.stale }
            if arrival {
                guard checked.received, checked.status == .received, checked.arrivedUnits == line.quantity,
                    checked.damagedUnits == 0, checked.missingUnits == 0
                else { throw InspectionError.stale }
            } else {
                guard checked.loaded, !checked.pickupRecount, checked.pickupUnits == line.quantity else {
                    throw InspectionError.stale
                }
            }
        }
    }
}
