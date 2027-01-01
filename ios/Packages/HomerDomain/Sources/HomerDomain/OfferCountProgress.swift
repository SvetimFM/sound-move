import Foundation

/// Preview only what a scope edit means for loose inventory. Invalid
/// entries stay actionable and cannot masquerade as confirmed matches.
public struct OfferCountProgress: Sendable {
    public enum Filter: String, CaseIterable, Sendable {
        case all = "All items"
        case open = "Unchecked"
        case different = "Different"
        case invalid = "Check entry"
    }
    public let all: [ScopePiece]
    public let open: [ScopePiece]
    public let different: [ScopePiece]
    public let invalid: [ScopePiece]
    public var available: [Filter] { invalid.isEmpty ? [.all, .open, .different] : Filter.allCases }
    public var checked: Int { all.count - open.count - invalid.count }

    public init(_ draft: OfferScopeDraft) {
        all = draft.inventory.loose
        var open = [ScopePiece]()
        var different = [ScopePiece]()
        var invalid = [ScopePiece]()
        for piece in all {
            do {
                if let amount = try scopeNumber(draft.counts[piece.id] ?? "", maximum: 10_000) {
                    if amount != piece.quantity { different.append(piece) }
                } else {
                    open.append(piece)
                }
            } catch {
                invalid.append(piece)
            }
        }
        self.open = open
        self.invalid = invalid
        self.different = different
    }
    public func rows(_ filter: Filter, matching text: String = "") -> [ScopePiece] {
        let group =
            switch filter {
            case .all: all
            case .open: open
            case .different: different
            case .invalid: invalid
            }
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty ? group : group.filter { $0.summary.localizedStandardContains(query) }
    }
}
