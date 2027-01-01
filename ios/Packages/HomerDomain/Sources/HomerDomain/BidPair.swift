import Foundation
import HomerContracts

/// Reading two versions is independent of selecting a mover for the plan.
public struct BidPair: Sendable {
    public struct Selection: Sendable, Equatable {
        public let a: UUID
        public let b: UUID
        public init(_ a: UUID, _ b: UUID) {
            self.a = a
            self.b = b
        }
        public var swapped: Self { .init(b, a) }
    }

    public struct Line: Identifiable, Sendable {
        public let piece: ScopePiece
        public let a: Int?
        public let b: Int?
        public var id: UUID { piece.id }
        public var detail: String {
            let first = a.map(String.init) ?? "Unchecked"
            let second = b.map(String.init) ?? "Unchecked"
            return "A · \(first)   B · \(second)   Your list · \(piece.quantity)"
        }
    }

    public let selection: Selection
    public let providers: BidComparison
    public let a: BidSide
    public let b: BidSide
    public let common: BidComparison.Overlap?
    public let difference: BidDifference
    public let changes: [TermChange]
    public let lines: [Line]
    public let related: [BidPrompt]
    public let next: [BidPrompt]
    public var disputed: Bool { next.first?.disputed == true }

    static func initial<ID: Hashable>(_ ids: [ID], plan: ID?, common: (ID, ID) -> Bool, eligible: (ID) -> Bool) -> [ID]
    {
        guard let first = plan ?? ids.first else { return [] }
        let rest = ids.filter { $0 != first }
        let separate = rest.filter { !common(first, $0) }
        guard let second = separate.first(where: eligible) ?? separate.first ?? rest.first else { return [] }
        return [first, second]
    }

    public static func start(_ board: MoveBoard) -> Selection? {
        guard board.offers.count >= 2 else { return nil }
        let providers = BidComparison(board)
        let ids = initial(
            board.offers.map(\.id), plan: board.selected?.id,
            common: { providers.common($0, $1) != nil }, eligible: { providers.omission($0) == nil })
        return ids.count == 2 ? .init(ids[0], ids[1]) : nil
    }

    public init?(_ board: MoveBoard, _ requested: Selection, now: Date) {
        guard requested.a != requested.b,
            let i = board.offers.firstIndex(where: { $0.id == requested.a }),
            let j = board.offers.firstIndex(where: { $0.id == requested.b })
        else { return nil }
        selection = requested
        let providers = BidComparison(board)
        self.providers = providers
        let a = BidSide(board, index: i, letter: "A", providers: providers, now: now)
        let b = BidSide(board, index: j, letter: "B", providers: providers, now: now)
        self.a = a
        self.b = b
        common = providers.common(a.id, b.id)
        difference = BidDifference(a.price, b.price)
        changes = b.offer.value.terms.changes(
            from: a.offer.value.terms, priorSize: board.reading(for: a.id), updatedSize: board.reading(for: b.id))
        func counts(_ id: UUID) -> [UUID: Int] {
            Dictionary(
                (board.scopes[id]?.value.counts ?? []).map { ($0.itemId, $0.quantity) }, uniquingKeysWith: { x, _ in x }
            )
        }
        let left = counts(a.id)
        let right = counts(b.id)
        lines = ScopeInventory(board).loose.compactMap { piece in
            guard left[piece.id] != right[piece.id] else { return nil }
            return Line(piece: piece, a: left[piece.id], b: right[piece.id])
        }

        // A connection is a reason to revisit a finding at its source,
        // never evidence against a company on another piece of paperwork.
        let ancestors = board.offerAncestors(a.offer).union(board.offerAncestors(b.offer))
        var related = [BidPrompt]()
        for (index, record) in board.offers.enumerated() where index != i && index != j {
            guard providers.common(a.id, record.id) != nil || providers.common(b.id, record.id) != nil else { continue }
            var issues = board.reportOnOffer(record)
            if !board.shortlist.isEmpty {
                issues += board.prospectWarnings(record, now: now).concerns
            }
            let whereFound = ancestors.contains(record.id) ? "Earlier" : "Possibly related"
            for issue in issues {
                related.append(
                    .init(
                        kind: .related, source: record.id, label: "\(whereFound) · #\(index + 1)", detail: issue,
                        question: nil))
            }
        }
        self.related = related
        let ordered = (a.prompts + b.prompts + related).sorted { $0.kind.rawValue < $1.kind.rawValue }
        // Prefer one action per record while keeping every dispute ahead
        // of lower priorities. Details keep all findings available.
        var featured = [BidPrompt]()
        for priority in [true, false] {
            var seen = Set<UUID>()
            let available = ordered.filter { $0.disputed == priority }
            for action in available where seen.insert(action.source).inserted { featured.append(action) }
            for action in available where !featured.contains(action) && featured.count < 3 { featured.append(action) }
            if featured.count >= 3 { break }
        }
        next = Array(featured.prefix(3))
    }
}

/// Keep an editable preview tied to both exact sources and the current
/// load. Nothing here is saved to the ledger, transmitted or exported.
public struct BidPreview: Sendable, Identifiable {
    private let selection: BidPair.Selection
    private let events: [UUID]
    private let inventory: ScopeInventory
    private let route: MoveRoute
    private let routeRevision: RouteRevision
    private let first: OfferListVersion
    private let second: OfferListVersion
    private let handoffs: [HandoffCheck]
    public let id: UUID
    public let text: String
    public let label: String

    public init?(_ board: MoveBoard, selection: BidPair.Selection, id: UUID, now: Date) {
        guard let pair = BidPair(board, selection, now: now), id == selection.a || id == selection.b else { return nil }
        self.selection = selection
        self.id = id
        let side = id == selection.a ? pair.a : pair.b
        text = side.draft
        label = side.label
        inventory = ScopeInventory(board)
        route = board.route
        routeRevision = board.routeRevision
        events = board.entries.map(\.id)
        first = OfferListVersion(board, offer: pair.a.offer)
        second = OfferListVersion(board, offer: pair.b.offer)
        handoffs = [pair.a.handoff, pair.b.handoff]
    }

    public func current(_ board: MoveBoard, selection: BidPair.Selection?, now: Date) -> Bool {
        guard selection == self.selection, route == board.route, routeRevision == board.routeRevision,
            events == board.entries.map(\.id), first.current(board), second.current(board),
            inventory == ScopeInventory(board),
            let pair = BidPair(board, self.selection, now: now)
        else { return false }
        return handoffs == [pair.a.handoff, pair.b.handoff] && text == (id == pair.a.id ? pair.a.draft : pair.b.draft)
    }
}
