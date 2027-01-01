import Foundation

extension BidPair {
    /// The two numbered records the reader actually saw. Keep these while
    /// a menu, draft or third-offer review is open. Appended versions are
    /// welcome. If a displayed number changes, ask for a new comparison.
    public struct Display: Hashable, Sendable {
        public let a: OfferIndex.Row
        public let b: OfferIndex.Row
        public var selection: Selection { Selection(a.id, b.id) }

        public init?(_ board: MoveBoard, _ pair: Selection) {
            guard pair.a != pair.b else { return nil }
            let rows = OfferIndex(board).rows
            guard let first = rows.first(where: { $0.id == pair.a }),
                let second = rows.first(where: { $0.id == pair.b })
            else { return nil }
            a = first
            b = second
        }

        public static func start(_ board: MoveBoard) -> Self? {
            BidPair.start(board).flatMap { Self(board, $0) }
        }

        public func current(_ board: MoveBoard) -> Bool {
            a.offer(on: board) != nil && b.offer(on: board) != nil
        }

        public func swapped(on board: MoveBoard) -> Self? {
            guard current(board) else { return nil }
            return Self(board, selection.swapped)
        }

        public func replacing(_ id: UUID, with candidate: OfferIndex.Row, on board: MoveBoard) -> Self? {
            guard current(board), candidate.offer(on: board) != nil, id == a.id || id == b.id else { return nil }
            return Self(board, id == a.id ? .init(candidate.id, b.id) : .init(a.id, candidate.id))
        }

        public func addingThird(on board: MoveBoard) -> BidTrio.Selection? {
            guard current(board) else { return nil }
            return BidTrio.start(board, addingTo: selection)
        }
    }
}

extension BidTrio.Selection {
    public func display(_ match: BidTrio.Comparison, on board: MoveBoard) -> BidPair.Display? {
        guard current(board), match.pair.a == ids[match.first.rawValue],
            match.pair.b == ids[match.second.rawValue]
        else { return nil }
        return BidPair.Display(board, match.pair)
    }
}
