import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// A short-lived undo handle for this particular confirmation. Nothing
/// outside the original item streams is persisted or uploaded.
public struct MovingListReceipt: Sendable {
    let review: MovingListReview
    private let ids: [String: String]
    public var count: MovingListReview.Count { review.selectedCount }
    public var moveID: UUID { review.moveID }
    public var householdID: UUID { review.householdID }

    init(_ review: MovingListReview, entries: [EventEnvelope]) {
        self.review = review
        ids = Dictionary(uniqueKeysWithValues: entries.map { ($0.streamId.uuidString, $0.id.uuidString) })
    }

    /// A later identical-looking choice is still someone else's choice.
    /// Read identities in canonical event order rather than comparing only
    /// the visible projections. Avoid an unbounded SQLite IN list.
    func isLatest(_ db: Database) throws -> Bool {
        let latest = try ItemDecisionHistory.latest(db, householdID: householdID, ids: Set(ids.keys))
        return !ids.isEmpty && latest == ids
    }

    /// If a tombstone, clock conflict or identity collision prevents even
    /// one projected change, reject the entire write while rollback is possible.
    func commit(_ entries: [EventEnvelope], expected: ItemDisposition, db: Database) throws {
        let error: MovingListError = expected == .move ? .changed : .undo
        guard entries.count == review.selected.count else { throw error }
        for entry in entries {
            guard review.selected.contains(entry.streamId),
                entry.householdId == householdID, entry.streamType == .item,
                case .itemDispositionSet(let value) = entry.event, value.disposition == expected,
                value.itemId == entry.streamId
            else { throw error }
            try HouseholdStore.appendOne(entry, db: db)
            guard try ItemRow.fetchOne(db, key: entry.streamId.uuidString)?.toProjection()?.disposition == expected
            else { throw error }
        }
        let result = MovingListReceipt(review, entries: entries)
        guard try result.isLatest(db) else { throw error }
    }
}
