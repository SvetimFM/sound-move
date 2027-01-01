import Foundation
import HomerContracts

public enum CountError: LocalizedError, Equatable {
    case count, damaged, past, subject, note, stale, recount, correction, timing
    public var errorDescription: String? {
        switch self {
        case .count: "Enter whole counts. The number here plus the number missing can’t exceed the group size."
        case .damaged: "Damaged pieces must be included in the number received."
        case .past: "At pickup, enter only what’s on the truck. Add damage and loss counts at delivery."
        case .subject: "Count an inventory group here. Each numbered box has a separate check."
        case .note: "Add a photo or describe the condition before loading."
        case .stale: "The item, crew agreement or status has changed. Close and check the current line."
        case .timing: "This check would be hidden by another record. Check the device time and the latest report or scan before trying again."
        case .recount: "The group size changed. Check the item at the truck again before preparing a claim."
        case .correction: "Confirm the change to the reported damage or loss first."
        }
    }
}

public extension PieceTally {
    func check(delivery: Bool) throws {
        guard (1...500).contains(expected), (0...expected).contains(present),
              (0...(expected - present)).contains(missing) else { throw CountError.count }
        guard (0...present).contains(damaged) else { throw CountError.damaged }
        guard delivery || (damaged == 0 && missing == 0) else { throw CountError.past }
    }
    var leftToCheck: Int {
        guard (try? check(delivery: true)) != nil else { return 0 }
        return expected - present - missing
    }
    var hasIssue: Bool { damaged > 0 || missing > 0 }

    var arrivalLabel: String {
        "\(present) of \(expected) received · \(damaged) damaged · \(missing) missing · \(leftToCheck) unchecked"
    }
    var loadingLabel: String { "\(present) of \(expected) loaded · \(leftToCheck) unchecked" }
}

public extension MoveConditionRecordedStatus {
    var point: CustodyPoint {
        [.loaded, .withheld, .beforeLoading, .countedPickup].contains(self) ? .pickup : .delivery
    }
}

public extension MoveConditionRecorded {
    var consistentCount: Bool {
        let counted = status == .countedPickup || status == .countedDelivery
        guard counted else { return tally == nil }
        guard subject == .item, let tally else { return false }
        return (try? tally.check(delivery: status == .countedDelivery)) != nil
    }

    /// Used for legacy single-line consumers. Counts and report identity
    /// remain separate when loss and damage occur on the same line.
    var observed: MoveConditionRecordedStatus {
        guard consistentCount else { return .unchecked }
        guard let tally else { return status }
        if status == .countedPickup { return tally.present == tally.expected ? .loaded : .countedPickup }
        if tally.missing > 0 { return .missing }
        if tally.damaged > 0 { return .damaged }
        return tally.present == tally.expected ? .received : .unchecked
    }

    var reportedLoss: Bool { observed == .missing || observed == .damaged }

    var summary: String {
        guard consistentCount else { return "Review the piece count" }
        guard let tally else { return status.label }
        return status == .countedPickup ? tally.loadingLabel : tally.arrivalLabel
    }

    func sameReport(as other: Self) -> Bool {
        guard status == other.status, consistentCount && other.consistentCount else { return false }
        guard let tally, let prior = other.tally else { return true }
        return tally.expected == prior.expected && tally.damaged == prior.damaged && tally.missing == prior.missing
    }
}

public extension LoadLine {
    var isGroup: Bool { subject == .item && quantity > 1 }
    var pickupRecount: Bool { stale(pickupNote) }
    var deliveryRecount: Bool { stale(deliveryNote) }
    private func stale(_ row: Condition?) -> Bool {
        guard let observation = row?.value else { return false }
        if !observation.consistentCount { return true }
        if let count = observation.tally { return count.expected != quantity }
        return isGroup && observation.status != .withheld && observation.status != .unchecked
    }
    var pickupUnits: Int {
        if pickupRecount { return 0 }
        return pickupNote?.value.tally?.present ?? (loaded ? quantity : 0)
    }
    var arrivedUnits: Int {
        if deliveryRecount { return 0 }
        return deliveryNote?.value.tally?.present ?? (status == .received || status == .damaged ? quantity : 0)
    }
    var damagedUnits: Int {
        if deliveryRecount { return 0 }
        return deliveryNote?.value.tally?.damaged ?? (status == .damaged ? quantity : 0)
    }
    var missingUnits: Int {
        if deliveryRecount { return 0 }
        return deliveryNote?.value.tally?.missing ?? (status == .missing ? quantity : 0)
    }
    var uncheckedUnits: Int { quantity - arrivedUnits - missingUnits }
    var partlyHere: Bool { arrivedUnits > 0 && arrivedUnits < quantity }
    var canRecordBefore: Bool {
        !reviewSeparate && !loaded && pickupUnits == 0 && !pickupRecount && deliveryNote == nil && scanAt == nil
    }
    var priorityPhoto: Bool {
        canRecordBefore && pickupPhotoID == nil && (fragile || highValue)
    }
}

public struct CargoCount: Sendable, Equatable {
    public let total, loaded, received, damaged, missing, withheld, personal, separateConflicts: Int
    public var unchecked: Int { total - received - missing }

    init(_ lines: [LoadLine]) {
        let expected = lines.filter { !$0.withheld }
        total = expected.reduce(0) { $0 + $1.quantity }
        loaded = expected.reduce(0) { $0 + $1.pickupUnits }
        received = expected.reduce(0) { $0 + $1.arrivedUnits }
        damaged = expected.reduce(0) { $0 + $1.damagedUnits }
        missing = expected.reduce(0) { $0 + $1.missingUnits }
        withheld = lines.filter(\.withheld).reduce(0) { $0 + $1.quantity }
        personal = lines.filter(\.personal).reduce(0) { $0 + $1.quantity }
        separateConflicts = lines.filter(\.separateConflict).count
    }

    var arrivalSummary: String { "\(received) of \(total) received · \(unchecked) unchecked · \(missing) missing · \(damaged) damaged" }
    var separateSummary: String {
        var parts = ""
        if withheld > 0 { parts += " · \(withheld) off the load" }
        if personal > 0 { parts += " (\(personal) confirmed at home)" }
        if separateConflicts > 0 { parts += " · \(separateConflicts) pickup \(separateConflicts == 1 ? "conflict" : "conflicts")" }
        return parts
    }
    var pickupSummary: String { "\(loaded) of \(total) loaded" + separateSummary }
}

public extension Reconciliation {
    var itemCount: CargoCount { CargoCount(lines.filter { $0.subject == .item }) }
    var boxCount: CargoCount { CargoCount(lines.filter { $0.subject == .box }) }
    var includesGroups: Bool { lines.contains { $0.isGroup || $0.pickupRecount || $0.deliveryRecount } }
    var pendingGroups: [LoadLine] { lines.filter { !$0.withheld && ($0.partlyHere || $0.deliveryRecount || ($0.isGroup && $0.uncheckedUnits > 0 && $0.deliveryNote != nil)) } }
    var needsReceiptReview: Bool {
        lines.contains { $0.separateConflict || $0.partlyHere || $0.deliveryRecount || $0.pickupRecount || ($0.pickupUnits > 0 && !$0.loaded) }
    }
    var needsBeforePhotos: [LoadLine] { lines.filter(\.priorityPhoto) }

    func unitSummary(delivery: Bool) -> String {
        let items = itemCount
        let boxes = boxCount
        let prefix = lines.contains { $0.approximate } ? "Items against estimated count" : "Items"
        var result = [prefix + " · " + (delivery ? items.unpackingSummary : items.pickupSummary)]
        if boxes.total + boxes.withheld > 0 {
            result.append("Boxes · " + (delivery ? boxes.unpackingSummary : boxes.pickupSummary))
        }
        return result.joined(separator: "\n")
    }
}

/// Count fields start at the most recent observation of the same size, or
/// zero. Unknown pieces are counted only after a person checks them.
public struct CountDraft: Equatable, Sendable {
    public var present: String
    public var damaged: String
    public var missing: String
    public let expected: Int
    public let delivery: Bool

    public init(_ line: LoadLine, delivery: Bool) {
        expected = line.quantity
        self.delivery = delivery
        present = String(delivery ? line.arrivedUnits : line.pickupUnits)
        damaged = String(delivery ? line.damagedUnits : 0)
        missing = String(delivery ? line.missingUnits : 0)
    }

    public mutating func allPresent() {
        present = String(expected)
        missing = "0"
    }

    public func checked() throws -> PieceTally {
        func parse(_ s: String) throws -> Int {
            let v = s.trimmingCharacters(in: .whitespacesAndNewlines)
            guard (1...3).contains(v.utf8.count), v.utf8.allSatisfy({ (48...57).contains($0) }),
                  let count = Int(v) else { throw CountError.count }
            return count
        }
        let value = PieceTally(expected: expected, present: try parse(present), damaged: try parse(damaged), missing: try parse(missing))
        try value.check(delivery: delivery)
        return value
    }
}
