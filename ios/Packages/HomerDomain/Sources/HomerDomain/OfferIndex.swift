import Foundation
import HomerContracts

/// Read-only index for returning to a particular piece of paperwork.
/// Match only the displayed party names and the printed reference. The
/// result is never a company check, selection or accounting link.
public struct OfferIndex: Sendable {
    public struct Row: Identifiable, Hashable, Sendable {
        public let id: UUID
        public let number: Int
        public let selected: Bool
        public let reference: String
        public let role: VendorRole
        public let carrier: String?
        public let registration: String?
        private let household: UUID
        private let move: UUID
        fileprivate let names: [String]
        fileprivate let printed: String

        fileprivate init(_ board: MoveBoard, _ offer: Offer, at index: Int, plan: UUID?) {
            id = offer.id
            number = index + 1
            selected = plan == offer.id
            household = board.move.householdId
            move = board.move.id
            let t = offer.value.terms
            reference = "#\(index+1) · \(t.vendor) · \(offer.value.kind.label) · \(MoveMoney.display(t.total))"
            role = t.role
            carrier = t.carrier
            registration = t.identifier
            names = [t.vendor, t.carrier].compactMap { $0.map(OfferIndex.fold) }
            printed = OfferIndex.compact(OfferIndex.fold(t.identifier ?? ""))
        }

        public func offer(on board: MoveBoard) -> Offer? {
            guard board.move.householdId == household, board.move.id == move,
                board.offers.indices.contains(number - 1), board.offers[number - 1].id == id
            else { return nil }
            return board.offers[number - 1]
        }
    }
    public let rows: [Row]
    public init(_ board: MoveBoard) {
        let pick = board.selected?.id
        let all = board.offers.enumerated().map { Row(board, $0.element, at: $0.offset, plan: pick) }
        var ordered = [Row]()
        if let current = all.first(where: { $0.selected }) { ordered.append(current) }
        ordered.append(contentsOf: all.reversed().filter { !$0.selected })
        rows = ordered
    }
    public func matches(_ raw: String) -> [Row] {
        guard raw.utf16.count <= 120,
            raw.unicodeScalars.allSatisfy({
                ![.control, .format, .lineSeparator, .paragraphSeparator].contains($0.properties.generalCategory)
            })
        else { return [] }
        let text = Self.fold(raw)
        if text.isEmpty { return rows }
        if text.contains("#") {
            let prefix = text.hasPrefix("offer #") ? "offer #" : "#"
            guard text.hasPrefix(prefix) else { return [] }
            let value = text.dropFirst(prefix.count).drop(while: { $0 == " " })
            guard (1...5).contains(value.utf8.count), value.utf8.allSatisfy({ (48...57).contains($0) }),
                let n = Int(value), n > 0
            else { return [] }
            return rows.filter { $0.number == n }
        }
        let words = text.split(separator: " ").map { (String($0), Self.compact(String($0))) }
        return rows.filter { row in
            words.allSatisfy { word, code in
                row.names.contains { $0.contains(word) } || (!code.isEmpty && row.printed.contains(code))
            }
        }
    }

    private static func compact(_ s: String) -> String { s.filter { $0 != " " && $0 != "-" } }
    private static let latinMarks = try! NSRegularExpression(pattern: #"(\p{script=Latin})\p{M}+"#)
    private static func fold(_ s: String) -> String {
        let text = s.decomposedStringWithCanonicalMapping.lowercased()
        let plain = latinMarks.stringByReplacingMatches(
            in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "$1")
        return plain.precomposedStringWithCanonicalMapping.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
