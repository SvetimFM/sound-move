import Foundation
import HomerContracts

public typealias SeparateRecord = MoveRecord<MoveSeparateRecorded>

extension SeparateChoice {
    public var title: String {
        switch self {
        case .here: "Brought home separately"
        case .apart: "Home confirmation withdrawn"
        case .shipment: "Returned to shipment list"
        case .unrecognized: "Check this earlier decision"
        }
    }
}

extension MoveSeparateRecorded {
    var lineKey: LoadLine.Key { .init(subject: .init(rawValue: subject.rawValue), id: subjectId) }
}

/// Occurrence times describe the household's history. Neither a timestamp nor a
/// server receipt can choose between two independent versions of one decision.
public struct SeparateHistory: Hashable, Sendable {
    public let records: [SeparateRecord]
    public let versions: [SeparateRecord]
    public let incomplete: Bool
    public let changedQuantity: Bool
    public var competing: Bool { versions.count > 1 }
    var needsReview: Bool { incomplete || changedQuantity || competing }
    var current: SeparateChoice? { needsReview ? nil : versions.first?.value.choice }

    init(_ history: [SeparateRecord], pickup: Condition?, quantity: Int) {
        records = history.map(\.beforeReceipt)
        let active = pickup?.value.status == .withheld ? records.filter { $0.value.pickupId == pickup?.id } : []
        guard !active.isEmpty else {
            versions = []
            incomplete = false
            changedQuantity = false
            return
        }
        // A missing branch, including one in a cycle, must not disappear merely
        // because some other branch has a single visible tip.
        var children = [UUID: [UUID]]()
        var counts = [UUID: Int]()
        var ready = [UUID]()
        var invalid = false
        for row in active {
            if (try? row.value.validate()) == nil { invalid = true }
            counts[row.id] = row.value.previousIds.count
            if row.value.previousIds.isEmpty { ready.append(row.id) }
            for prior in row.value.previousIds { children[prior, default: []].append(row.id) }
        }
        var processed = 0
        while let next = ready.popLast() {
            processed += 1
            for child in children[next] ?? [] {
                counts[child, default: 0] -= 1
                if counts[child] == 0 { ready.append(child) }
            }
        }
        versions = active.filter { children[$0.id] == nil }
        incomplete = invalid || processed != active.count || versions.isEmpty
        changedQuantity = versions.contains { $0.value.expected != quantity }
    }
}

extension LoadLine {
    public var restored: Bool { pickupNote?.value.status == .withheld && separate.current == .shipment }
    public var reviewSeparate: Bool { pickupNote?.value.status == .withheld && !restored }
    public var otherHandoff: Bool { deliveryNote != nil || scanAt != nil || loaded || unloadingAfterPickup }
    public var separateConflict: Bool { reviewSeparate && (otherHandoff || separate.needsReview) }
    public var withheld: Bool { reviewSeparate && !otherHandoff }
    public var personal: Bool { withheld && separate.current == .here }
    public var confirmedAtHome: Bool { personal || (received && !separateConflict) }
    public var arrivalID: UUID? { personal ? separate.versions.first?.id : deliveryNote?.id }
    public var separateStatus: String {
        if separate.incomplete { return "Waiting for earlier checks" }
        if separate.competing { return "Compare household decisions" }
        if separate.changedQuantity { return "Quantity changed · check the whole line" }
        if separateConflict { return "Pickup and handoff disagree" }
        if personal { return SeparateChoice.here.title }
        return "Kept off the load"
    }
}

public enum SeparateError: LocalizedError, Equatable {
    case review, earlier, choice
    case count(Int)
    case confirmation, changed, timing
    public var errorDescription: String? {
        switch self {
        case .review: "Review the off-load decision for this line first."
        case .earlier: "Wait for earlier checks to sync before changing this decision."
        case .choice: "Choose what you have confirmed for this line."
        case .count(let quantity):
            "Enter exactly \(quantity) after checking the whole line. Leave a partial group separate."
        case .confirmation: "Check the label and the change before saving."
        case .changed: "The load or this record changed. Reopen the line and check it again."
        case .timing: "This choice could not be confirmed in the current move. Check the latest history."
        }
    }
}

/// Only this review can take a kept line into a room or back to the
/// shipment list. Neither operation generates a condition or custody event.
public struct SeparateReview: Identifiable, Sendable {
    public var id: LoadLine.Key { line.key }
    public var line: LoadLine { review.line }
    public var householdID: UUID { review.householdID }
    public var moveID: UUID { review.moveID }
    public var originID: UUID { review.originID }
    public let total: Int
    public let sticker: StickerLine?
    public let placedIn: String?
    public let linkedBoxes: [Int]
    private let review: ConditionReview
    private let privateIDs: Set<UUID>
    public var choice: SeparateChoice? { didSet { if oldValue != choice { confirmed = false } } }
    public var count = "" { didSet { if oldValue != count { confirmed = false } } }
    public var matchedCarton = false { didSet { if oldValue != matchedCarton { confirmed = false } } }
    public var confirmed = false
    public var needsCount: Bool { choice == .here && (line.isGroup || line.approximate) }
    public var options: [SeparateChoice] {
        guard line.reviewSeparate, !line.separate.incomplete else { return [] }
        if line.otherHandoff { return [.shipment] }
        var choices: [SeparateChoice] = []
        if !line.personal && review.arrival { choices.append(.here) }
        if line.personal || line.separate.needsReview { choices.append(.apart) }
        choices.append(.shipment)
        return choices
    }
    public var reason: (any LocalizedError)? {
        if line.separate.incomplete { return SeparateError.earlier }
        guard let choice, options.contains(choice) else { return SeparateError.choice }
        if line.collision != nil && !matchedCarton { return BoxLabelError.confirm }
        if needsCount && count != String(line.quantity) { return SeparateError.count(line.quantity) }
        if !confirmed { return SeparateError.confirmation }
        return nil
    }
    public var newTotal: Int { total + (line.withheld ? line.quantity : 0) }

    public init(_ line: LoadLine, on board: MoveBoard) {
        review = ConditionReview(line, on: board)
        let cargo = Reconciliation(board)
        total = line.subject == .box ? cargo.boxCount.total : cargo.itemCount.total
        sticker = StickerIndex(board, cargo: cargo)[StickerSubject(line)]
        let history = line.subject == .item ? board.homeHistory[line.id] : nil
        placedIn = line.personal ? history?.current?.value.roomLabel : nil
        privateIDs = history?.allIDs ?? []
        linkedBoxes =
            line.subject == .item ? board.boxes.filter { $0.itemIds.contains(line.id) }.map(\.number).sorted() : []
    }

    func payload(in board: MoveBoard) throws -> MoveSeparateRecorded {
        if let reason { throw reason }
        guard let choice, let pickup = line.pickupNote, line.reviewSeparate else { throw SeparateError.review }
        try review.check(on: board)
        let history = line.subject == .item ? board.homeHistory[line.id] : nil
        guard privateIDs == history?.allIDs ?? [] else { throw SeparateError.changed }
        if choice == .shipment {
            let cargo = Reconciliation(board)
            guard total == (line.subject == .box ? cargo.boxCount.total : cargo.itemCount.total)
            else { throw SeparateError.changed }
        }
        return .init(
            type: "move.separate_recorded", moveId: moveID, subject: .init(rawValue: line.subject.rawValue),
            subjectId: line.id, pickupId: pickup.id, expected: line.quantity, choice: choice,
            previousIds: line.separate.versions.map(\.id))
    }

    public func requireApplied(_ change: EventEnvelope, on board: MoveBoard) throws {
        guard let choice, change.householdId == householdID, board.move.id == moveID,
            board.move.householdId == householdID,
            case .moveSeparateRecorded(let record) = change.event, record.choice == choice,
            record.pickupId == line.pickupNote?.id, record.lineKey == id,
            let saved = Reconciliation(board).lines.first(where: { $0.key == id }),
            saved.separate.current == choice,
            saved.separate.versions.first?.id == change.streamId,
            saved.separate.versions.first?.value == record,
            saved.pickupNote?.id == line.pickupNote?.id,
            saved.personal == (choice == .here), saved.restored == (choice == .shipment),
            saved.deliveryNote?.id == line.deliveryNote?.id, saved.loaded == line.loaded
        else { throw SeparateError.timing }
    }
}
