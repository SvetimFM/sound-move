import Foundation
import HomerContracts

/// Custody-state queries over a move's boxes (docs/briefs/phase-2d-diy-and-container-moves.md
/// part 2d-2 "Scanning": "Room totals and the box manifest show what's still unaccounted for at
/// each custody point ('3 boxes not yet unloaded')"). Pure functions over already-projected
/// `BoxProjection`s - no storage, no I/O - so `HomerData` (which owns *which* boxes belong to a
/// move/room) is the only caller that needs to know this type exists.
public enum BoxManifest {
    /// How many boxes have **not** reached `point` yet - the complement `BoxProjection.
    /// hasReached` checks, summed over a set of boxes. `0` for an empty list (nothing to account
    /// for, not a misleading count).
    public static func unaccountedCount(_ boxes: [BoxProjection], at point: BoxCustodyPoint) -> Int {
        boxes.count { !$0.hasReached(point) }
    }

    /// The same count, scoped to one room - what a room's own card shows ("3 boxes in the
    /// kitchen not yet unloaded").
    public static func unaccountedCount(_ boxes: [BoxProjection], roomId: UUID, at point: BoxCustodyPoint) -> Int {
        unaccountedCount(boxes.filter { $0.roomId == roomId }, at: point)
    }

    /// Every room with at least one box not yet at `point`, with its count - what the box
    /// manifest screen lists, room by room.
    public static func unaccountedCountsByRoom(_ boxes: [BoxProjection], at point: BoxCustodyPoint) -> [UUID: Int] {
        let notYetThere = boxes.filter { !$0.hasReached(point) }
        return Dictionary(grouping: notYetThere, by: \.roomId).mapValues(\.count)
    }

    /// How many boxes **have** reached `point` - the complement of `unaccountedCount`, for a
    /// progress readout ("5 of 8 boxes unloaded").
    public static func accountedCount(_ boxes: [BoxProjection], at point: BoxCustodyPoint) -> Int {
        boxes.count { $0.hasReached(point) }
    }

    /// Boxes grouped by room, each room's boxes in ascending `number` order - what the box
    /// manifest screen renders as its list.
    public static func byRoom(_ boxes: [BoxProjection]) -> [UUID: [BoxProjection]] {
        Dictionary(grouping: boxes, by: \.roomId).mapValues { $0.sorted { $0.number < $1.number } }
    }

    /// Prefer fresh, consecutive numbers above the highest printed tag.
    /// At the end of the supported range use free numbers from the start.
    /// Never offer a partial set or an out-of-range tag.
    public static func numbers(_ boxes: [BoxProjection], count: Int) -> [Int]? {
        guard (0...9999).contains(count) else { return nil }
        if count == 0 { return [] }
        let used = Set(boxes.lazy.map(\.number).filter { (1...9999).contains($0) })
        guard count <= 9999 - used.count else { return nil }
        let highest = used.max() ?? 0
        let last = min(9999, highest + count)
        var offered = Array((highest + 1)..<(last + 1))
        if offered.count < count {
            for n in 1...highest where !used.contains(n) {
                offered.append(n)
                if offered.count == count { break }
            }
        }
        return offered
    }

    public static func nextNumber(_ boxes: [BoxProjection]) -> Int? {
        numbers(boxes, count: 1)?.first
    }

    /// Fix round 1 finding 2: box numbers are picked locally (`nextNumber`, above) with no
    /// reservation scheme coordinating across devices - two phones packing the same home offline
    /// can both read the same "highest number so far" and both mint "Box 14" before either one's
    /// `box.added` ever reaches the other. Rather than add a reservation scheme (the brief:
    /// "No reservation scheme is needed"), this detects the collision after the fact: every
    /// number shared by two or more of `boxes` becomes one group here, keyed by that shared
    /// number, each sorted by `id` for a stable, deterministic order (`boxToRenumber` relies on
    /// this). A number only one box has is never included - that's not a collision.
    public static func duplicateNumberGroups(_ boxes: [BoxProjection]) -> [[BoxProjection]] {
        Dictionary(grouping: boxes, by: \.number)
            .values
            .filter { $0.count > 1 }
            .map { $0.sorted { $0.id.uuidString < $1.id.uuidString } }
    }

    /// Stable suggestion retained for older clients. The current
    /// manifest asks the resident to identify the physical carton.
    public static func boxToRenumber(inGroup group: [BoxProjection]) -> BoxProjection? {
        group.max { $0.id.uuidString < $1.id.uuidString }
    }
}
