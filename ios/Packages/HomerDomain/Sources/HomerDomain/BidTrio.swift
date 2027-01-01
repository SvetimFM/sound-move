import Foundation
import HomerContracts

/// Temporary, read-only evidence for three recorded versions. Never use
/// letter order, apparent overlap or a subtotal to infer trust or choose a mover.
public struct BidTrio: Sendable {
    public enum Position: Int, CaseIterable, Sendable, Identifiable {
        case a, b, c
        public var id: Self { self }
        public var letter: String {
            switch self {
            case .a: "A"
            case .b: "B"
            case .c: "C"
            }
        }
    }

    public struct Selection: Hashable, Sendable {
        public let rows: [OfferIndex.Row]
        public var ids: [UUID] { rows.map(\.id) }

        fileprivate init?(_ board: MoveBoard, ids: [UUID]) {
            guard ids.count == 3, Set(ids).count == 3 else { return nil }
            let list = OfferIndex(board).rows
            let found = ids.compactMap { id in list.first { $0.id == id } }
            guard found.count == 3 else { return nil }
            rows = found
        }

        /// A new offer can appear without disturbing the three in view.
        /// Renumbered or missing records require an explicit new choice.
        public func current(_ board: MoveBoard) -> Bool {
            rows.allSatisfy { $0.offer(on: board) != nil }
        }

        public func replacing(_ position: Position, with candidate: OfferIndex.Row, on board: MoveBoard) -> Self? {
            guard current(board), candidate.offer(on: board) != nil else { return nil }
            var changed = ids
            changed[position.rawValue] = candidate.id
            return Self(board, ids: changed)
        }

        public func alternatives(_ position: Position, on board: MoveBoard) -> [OfferIndex.Row] {
            guard current(board) else { return [] }
            let existing = ids
            return OfferIndex(board).rows.filter { row in
                row.id == existing[position.rawValue] || !existing.contains(row.id)
            }.sorted { $0.number < $1.number }
        }

        public func explanation(for pair: BidPair) -> String? {
            let notes = [pair.a, pair.b].compactMap { side -> String? in
                guard let index = ids.firstIndex(of: side.id), let position = Position(rawValue: index) else {
                    return "Offer #\(side.number) is outside your three-offer review."
                }
                guard position.letter != side.letter else { return nil }
                return "Offer #\(side.number) is \(side.letter) here and \(position.letter) in the three-offer review."
            }
            return notes.isEmpty ? nil : notes.joined(separator: " ")
        }
    }

    public static func start(_ board: MoveBoard, addingTo pair: BidPair.Selection? = nil) -> Selection? {
        guard board.offers.count >= 3 else { return nil }
        let providers = BidComparison(board)
        let ids = opening(
            board.offers.map(\.id), plan: board.selected?.id, pair: pair.map { [$0.a, $0.b] } ?? [],
            common: { providers.common($0, $1) != nil }, eligible: { providers.omission($0) == nil })
        return Selection(board, ids: ids)
    }

    static func opening<ID: Hashable>(
        _ ids: [ID], plan: ID?, pair: [ID],
        common: (ID, ID) -> Bool, eligible: (ID) -> Bool
    ) -> [ID] {
        guard ids.count >= 3, Set(ids).count == ids.count,
            plan.map(ids.contains) ?? true, pair.isEmpty || pair.count == 2
        else { return [] }
        let first = pair.isEmpty ? BidPair.initial(ids, plan: plan, common: common, eligible: eligible) : pair
        guard first.count == 2, first[0] != first[1], first.allSatisfy(ids.contains) else { return [] }
        let rest = ids.filter { !first.contains($0) }
        let separate = rest.filter { candidate in first.allSatisfy { !common($0, candidate) } }
        guard let third = separate.first(where: eligible) ?? separate.first ?? rest.first(where: eligible) ?? rest.first
        else { return [] }
        return first + [third]
    }

    /// Keep each material finding with its issuing record. Several later
    /// revisions can point to the same original telephone check.
    public struct Notice: Sendable, Identifiable {
        public let alert: CompanyAlert
        public let number: Int
        public fileprivate(set) var positions: [Position]
        public var id: CompanyAlert { alert }
        public var context: String {
            positions.isEmpty ? "Possibly related · #\(number)" : positions.map(\.letter).joined(separator: " and ")
        }
    }

    public let selection: Selection
    public let versions: [Version]
    public let notices: [Notice]
    public let comparisons: [Comparison]
    public let applicable: Int
    public let coverage: Coverage
    public let cartons: Cartons
    public let services: [Service]
    public let summary: String
    public let method: String
    public let accessConcern: String?

    public var providerCount: String {
        "\(applicable) apparent \(applicable == 1 ? "provider" : "providers") with a written total among these three."
    }

    public init?(_ board: MoveBoard, _ choice: Selection, now: Date) {
        guard choice.current(board), board.offers.count >= 3 else { return nil }
        let providers = BidComparison(board)
        let ids = choice.ids
        let sides = Position.allCases.map { slot in
            BidSide(
                board, index: choice.rows[slot.rawValue].number - 1, letter: slot.letter, providers: providers, now: now
            )
        }
        selection = choice
        versions = sides.map { Version(board, side: $0) }
        comparisons = Comparison.all(sides, providers: providers)
        notices = Self.issues(board, sides: sides, providers: providers, now: now)
        applicable = providers.groups.filter { !$0.isDisjoint(with: ids) }.count
        let inventory = ScopeInventory(board)
        let answers = ids.map { id in
            Dictionary(
                (board.scopes[id]?.value.counts ?? []).map { ($0.itemId, $0.quantity) }, uniquingKeysWith: { x, _ in x }
            )
        }
        coverage = Coverage(
            inventory.loose.map { piece in
                (piece.quantity, answers.map { $0[piece.id] })
            })
        cartons = Cartons.check(
            sides.map { ($0.scope.plannedBoxes, $0.scope.quotedBoxes) },
            caution: sides.contains { side in
                guard let plan = side.scope.plannedBoxes else { return false }
                return plan < inventory.numbered || (side.scope.boxQuestion != nil && side.scope.quotedBoxes == plan)
            })
        services = Service.rows(sides)
        method = sides[0].scope.method
        let plan = board.selected.flatMap { selected in board.offers.firstIndex { $0.id == selected.id } }
        let selectionText = plan.map { "Offer #\($0+1) stays in your plan." } ?? "No offer selected for planning."
        summary = "Showing 3 of \(board.offers.count). " + selectionText
        let conflicts = sides.filter { !$0.access.isEmpty }.map(\.letter)
        accessConcern =
            conflicts.isEmpty
            ? nil : "Check booked access against the full dates on \(conflicts.joined(separator:", "))."
    }

    private static func issues(_ board: MoveBoard, sides: [BidSide], providers: BidComparison, now: Date) -> [Notice] {
        var result = [Notice]()
        let ids = sides.map(\.id)
        func include(_ alert: CompanyAlert?, number: Int, position: Position?) {
            guard let alert else { return }
            if let prior = result.firstIndex(where: {
                $0.alert.offerID == alert.offerID && $0.alert.source == alert.source
            }) {
                if let position { result[prior].positions.append(position) }
            } else {
                result.append(Notice(alert: alert, number: number, positions: position.map { [$0] } ?? []))
            }
        }
        for slot in Position.allCases {
            let side = sides[slot.rawValue]
            include(side.handoff.alerts.first, number: side.number, position: slot)
        }
        for (index, offer) in board.offers.enumerated() where !ids.contains(offer.id) {
            guard ids.contains(where: { providers.common($0, offer.id) != nil }) else { continue }
            let check = HandoffCheck(board: board, offer: offer, now: now)
            include(check.alerts.first, number: index + 1, position: nil)
        }
        return result.sorted { $0.alert.priority < $1.alert.priority }
    }
}
