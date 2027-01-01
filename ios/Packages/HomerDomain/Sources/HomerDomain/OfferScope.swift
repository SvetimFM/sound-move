import Foundation
import HomerContracts

public extension MoveScopeRecordedBoxBasis {
    var label: String {
        switch self {
        case .numbered: "Numbered boxes"
        case .inventory: "Box lines in inventory"
        case .manual: "My planned total"
        default: "Use one available count"
        }
    }
}
public extension OfferServiceTermTreatment {
    var label: String {
        switch self {
        case .included: "Included"
        case .extra: "Extra charge"
        case .excluded: "Excluded"
        default: "Unclear"
        }
    }
}
public extension OfferServiceTerm {
    var summary: String {
        if treatment == .extra {
            guard let low, let high else { return "Extra charge · price missing" }
            return "Extra · " + (low == high ? MoveMoney.display(low) : "\(MoveMoney.display(low))–\(MoveMoney.display(high))")
        }
        return treatment.label
    }

    var consistent: Bool {
        guard MovingService.allKnown.contains(service), OfferServiceTermTreatment.allKnown.contains(treatment) else { return false }
        if low == nil && high == nil { return true }
        guard treatment == .extra, let low, let high,
              MoveMoney.isValid(low), MoveMoney.isValid(high), low.amountCents <= high.amountCents else { return false }
        return true
    }
}

extension MoveScopeRecorded {
    var consistent: Bool {
        guard (try? validate()) != nil, Set(counts.map(\.itemId)).count == counts.count,
              Set(terms.map(\.service)).count == terms.count, terms.allSatisfy(\.consistent),
              MoveScopeRecordedBoxBasis.allKnown.contains(boxBasis),
              (plannedBoxes != nil) == (boxBasis == .manual) else { return false }
        return true
    }
}

public struct ScopePiece: Equatable, Identifiable, Sendable {
    public let id: UUID
    public let label: String
    public let room: String
    public let quantity: Int
    public let approximate: Bool
    public let delicate: Bool
    public var summary: String {
        (approximate ? "About " : "") + "\(quantity) × \(label)" + (room.isEmpty ? "" : " · \(room)")
    }
}

/// Numbered cartons can represent the same objects as a planned inventory line.
/// Never add them together or infer the number of packages from their contents.
public struct ScopeInventory: Equatable, Sendable {
    public let loose: [ScopePiece]
    public let insideBoxes: Int
    public let numbered: Int
    public let listed: Int

    public init(_ board: MoveBoard) {
        let contents = Set(board.boxes.flatMap(\.itemIds))
        let rooms = Dictionary(board.rooms.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let moving = board.moving
        insideBoxes = moving.filter { contents.contains($0.id) }.count
        numbered = board.boxes.count
        var listed = 0
        var loose: [ScopePiece] = []
        for item in moving where !contents.contains(item.id) {
            if item.category == .boxes { listed += item.quantity; continue }
            loose.append(.init(id: item.id, label: item.label, room: rooms[item.roomId] ?? "", quantity: item.quantity,
                               approximate: item.quantityIsEstimate, delicate: item.fragile || item.highValue))
        }
        self.listed = listed
        self.loose = loose.sorted { ($0.room, $0.label, $0.id.uuidString) < ($1.room, $1.label, $1.id.uuidString) }
    }

    public var ambiguous: Bool { listed > 0 && numbered > 0 }
    public func planned(_ basis: MoveScopeRecordedBoxBasis, manual: Int?) -> Int? {
        switch basis {
        case .manual: return manual
        case .inventory: return listed > 0 ? listed : nil
        case .numbered: return numbered > 0 ? numbered : nil
        case .automatic:
            if ambiguous { return nil }
            return max(numbered, listed) > 0 ? max(numbered, listed) : nil
        default: return nil
        }
    }
}

public struct ServiceAnswer: Identifiable, Sendable {
    public let id: MovingService
    public var treatment: OfferServiceTermTreatment
    public var low: String
    public var high: String

    public init(_ service: MovingService, record: OfferServiceTerm? = nil) {
        id = service
        treatment = record?.treatment ?? .unclear
        low = MoveMoney.input(record?.low)
        high = MoveMoney.input(record?.high)
    }

    public func value() throws -> OfferServiceTerm {
        let entry = OfferServiceTerm(service: id, treatment: treatment, low: treatment == .extra ? try MoveMoney.parse(low) : nil,
                                     high: treatment == .extra ? try MoveMoney.parse(high) : nil)
        guard entry.consistent else { throw ScopeInputError.range }
        return entry
    }
}

public struct OfferScopeDraft: Sendable {
    let version: OfferListVersion
    private let moveID: UUID
    private let previous: UUID?
    private let needs: UUID?
    public let offerID: UUID
    public let inventory: ScopeInventory
    public var answers: [ServiceAnswer]
    public var counts: [UUID: String]
    public var quotedBoxes: String
    public var basis: MoveScopeRecordedBoxBasis
    public var planned: String

    public init(_ board: MoveBoard, offer: Offer) {
        version = OfferListVersion(board, offer: offer)
        moveID = board.move.id
        offerID = offer.id
        inventory = .init(board)
        previous = board.scopes[offer.id]?.id
        needs = board.requirements?.id
        let prior = board.scopes[offer.id]?.value
        let live = Set(inventory.loose.map(\.id))
        counts = Dictionary((prior?.counts ?? []).filter { live.contains($0.itemId) }.map { ($0.itemId, String($0.quantity)) },
                            uniquingKeysWith: { first, _ in first })
        quotedBoxes = prior?.quotedBoxes.map(String.init) ?? ""
        basis = prior?.boxBasis ?? .automatic
        planned = prior?.plannedBoxes.map(String.init) ?? ""
        answers = board.serviceTopics.map { service in
            .init(service, record: prior?.terms.first { $0.service == service })
        }
    }

    public mutating func markUncheckedLinesListed() {
        for piece in inventory.loose where (counts[piece.id] ?? "").isEmpty {
            counts[piece.id] = String(piece.quantity)
        }
    }

    public mutating func apply(_ suggestion: ScopeSuggestions) {
        guard suggestion.review.matches(self) else { return }
        for (id, count) in suggestion.counts where (counts[id] ?? "").isEmpty { counts[id] = String(count) }
        if quotedBoxes.isEmpty, let boxes = suggestion.boxes { quotedBoxes = String(boxes) }
    }

    public func reviewed(_ board: MoveBoard) throws -> MoveScopeRecorded {
        guard moveID == board.move.id, version.current(board),
              board.scopes[offerID]?.id == previous, board.requirements?.id == needs,
              inventory == ScopeInventory(board), answers.map(\.id) == board.serviceTopics,
              Set(counts.keys).isSubset(of: Set(inventory.loose.map(\.id))) else { throw MoveInputError.reference }
        var rows: [OfferPieceCount] = []
        for piece in inventory.loose {
            if let amount = try scopeNumber(counts[piece.id] ?? "", maximum: 10_000) {
                rows.append(.init(itemId: piece.id, quantity: amount))
            }
        }
        let expected = basis == .manual ? try scopeNumber(planned, maximum: 100_000) : nil
        // A portable worksheet can select "Use my numbered boxes"
        // even before the first box exists. Keep that count unknown.
        let pendingLabels = basis == .numbered && inventory.numbered == 0 && inventory.listed == 0
        if basis != .automatic && !pendingLabels && inventory.planned(basis, manual: expected) == nil {
            throw ScopeInputError.boxes
        }
        let result = MoveScopeRecorded(type: "move.scope_recorded", moveId: moveID, offerId: offerID,
            counts: rows, quotedBoxes: try scopeNumber(quotedBoxes, maximum: 100_000), boxBasis: basis,
            plannedBoxes: expected, terms: try answers.map { try $0.value() })
        guard result.consistent else { throw MoveInputError.invalid }
        return result
    }
}

/// Convenience projection for a simple paste. Only explicit counts and unambiguous matches
/// can fill empty fields, and only when the user taps Apply then Save. No fuzzy
/// matches, implicit quantities, addresses or pasted text travel with the event.
public struct ScopeSuggestions: Sendable, Identifiable {
    public let id = UUID()
    public let counts: [UUID: Int]
    public let boxes: Int?
    public let unmatched: [String]
    public let summaries: [String]

    let review: OfferListReview
    public init(_ input: String, draft: OfferScopeDraft) throws {
        do {
            review = try OfferListReview(input, draft: draft)
        } catch let error as OfferRowError where error.problem == .privacy {
            throw MoveInputError.access
        }
        let summary = review.summary
        var counts = [UUID: Int](), boxes: Int?, summaries = [String]()
        for edit in summary.changes {
            if let id = edit.target.itemID { counts[id] = edit.quantity } else { boxes = edit.quantity }
            summaries.append(edit.title)
        }
        self.counts = counts
        self.boxes = boxes
        unmatched = summary.unused.map(\.row.text)
        self.summaries = summaries
    }
}
