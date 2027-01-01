import Foundation
import HomerContracts

/// A scope is about one version and one physical load. A payment or a
/// message is independent. A revised quote, a changed PDF or a repack
/// must not inherit what was on the screen.
struct OfferListVersion: Equatable, Sendable {
    let householdID: UUID
    let moveID: UUID
    let offerID: UUID
    let terms: MoveOfferRecorded
    let children: Set<UUID>
    let prior: UUID?
    let needs: UUID?
    let source: OfferListSource?
    let membership: [UUID: [UUID]]
    let rooms: [UUID: UUID]
    let cartons: [UUID: Int]

    init(_ board: MoveBoard, offer: Offer) {
        householdID = board.move.householdId
        moveID = board.move.id
        offerID = offer.id
        terms = offer.value
        children = Set(board.offers.filter { $0.value.baselineId == offer.id }.map(\.id))
        prior = board.scopes[offer.id]?.id
        needs = board.requirements?.id
        source = board.documents.first(where: { $0.id == offer.value.documentId }).map(OfferListSource.init)
        membership = Dictionary(board.boxes.map { ($0.id, $0.itemIds) }, uniquingKeysWith: { a, _ in a })
        let moving = board.moving
        rooms = Dictionary(moving.map { ($0.id, $0.roomId) }, uniquingKeysWith: { a, _ in a })
        cartons = Dictionary(
            moving.filter { $0.category == .boxes }.map { ($0.id, $0.quantity) }, uniquingKeysWith: { a, _ in a })
    }

    func current(_ board: MoveBoard) -> Bool {
        guard let record = board.offers.first(where: { $0.id == offerID }) else { return false }
        return self == Self(board, offer: record)
    }
}

public struct OfferListSource: Equatable, Sendable {
    public let id: UUID
    public let digest: String
    public let pageCount: Int
    public let byteCount: Int
    let kind: DocumentKind?
    let extraction: QuoteExtraction?
    let checked: Int?
    public let verified: [InventorySourceRow]
    public let caution: String?

    init(_ doc: DocumentProjection) {
        id = doc.id
        digest = doc.sha256
        pageCount = doc.pageCount
        byteCount = doc.byteCount
        kind = doc.kind
        extraction = doc.quoteExtraction
        checked = doc.inventoryRowsChecked
        let evidence = InventoryEvidence(doc)
        verified = evidence.rows
        caution = evidence.question
    }
}

extension OfferScopeDraft {
    public var originalList: OfferListSource? { version.source }
    public func isCurrent(_ board: MoveBoard) -> Bool {
        version.current(board) && inventory == ScopeInventory(board)
    }
    /// A temporary page belongs to this version and these comparison
    /// fields. Service answers stay in the form and are never replaced.
    public func sameCountForm(as other: OfferScopeDraft) -> Bool {
        version == other.version && inventory == other.inventory &&
        counts == other.counts && quotedBoxes == other.quotedBoxes &&
        basis == other.basis && planned == other.planned
    }

    var listTargets: [OfferListTarget] {
        let rows = inventory.loose.enumerated().map { index, piece in
            OfferListTarget(
                id: piece.id.uuidString, label: CountLine.householdLabel(piece.label), room: piece.room,
                expected: piece.quantity, filled: counts[piece.id] ?? "", approximate: piece.approximate,
                display: piece.label, number: index + 1)
        }
        let total = try? scopeNumber(planned, maximum: 100_000)
        return rows + [
            .init(
                id: OfferListTarget.cartons, label: "Boxes", room: "",
                expected: inventory.planned(basis, manual: total), filled: quotedBoxes)
        ]
    }
}

public struct OfferListTarget: Equatable, Identifiable, Sendable {
    static let cartons = "quotedBoxes"
    public let id: String
    public let label: String
    public let room: String
    public let expected: Int?
    public let filled: String
    var approximate = false
    var display: String?
    var number: Int? = nil
    public var isCartonTotal: Bool { id == Self.cartons }
    var itemID: UUID? { UUID(uuidString: id) }
    var available: Bool { filled.isEmpty }
    public var name: String {
        [display ?? label, number.map { "#\($0)" }, room.isEmpty ? nil : room].compactMap { $0 }.joined(separator: " · ")
    }
    public var plan: String {
        guard let expected else { return "Plan unchecked" }
        return "\(approximate ? "About " : "")\(expected) planned"
    }
}

public struct OfferListChange: Identifiable, Equatable, Sendable {
    public let target: OfferListTarget
    public let lines: [OfferRow]
    public let absent: Bool
    public let quantity: Int
    public var id: String { target.id }
    public var title: String { "\(target.name) · \(quantity) on offer, \(target.plan)" }
}

public struct OfferListRemainder: Identifiable, Equatable, Sendable {
    public let row: OfferRow
    public let reason: OfferRowNote
    public var id: Int { row.id }
}
public struct OfferListSummary: Equatable, Sendable {
    public fileprivate(set) var changes = [OfferListChange]()
    public fileprivate(set) var open = [OfferListTarget]()
    public fileprivate(set) var unused = [OfferListRemainder]()
    public var gaps: [OfferListChange] { changes.filter { $0.absent || $0.quantity != $0.target.expected } }
    public var same: [OfferListChange] { changes.filter { !$0.absent && $0.quantity == $0.target.expected } }
    public var cartonLines: Int { changes.first(where: { $0.target.isCartonTotal })?.lines.count ?? 0 }

    init(_ review: OfferListReview) {
        var grouped = [String: [OfferRow]]()
        for row in review.rows {
            if let id = review.links[row.id] {
                grouped[id, default: []].append(row)
            } else {
                unused.append(.init(row: row, reason: review.reason(row)))
            }
        }
        for t in review.targets where t.available {
            let selected = grouped[t.id] ?? []
            let omitted = review.omissions.contains(t.id)
            if selected.isEmpty && !omitted {
                if !t.isCartonTotal || t.expected != nil { open.append(t) }
                continue
            }
            let quantity = selected.reduce(0) { $0 + ($1.count ?? 0) }
            changes.append(.init(target: t, lines: selected, absent: omitted, quantity: quantity))
        }
    }
}
