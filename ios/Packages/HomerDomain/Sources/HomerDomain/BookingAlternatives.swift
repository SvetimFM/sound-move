import Foundation
import HomerContracts

/// A single date slot can have more than one surviving tip after disconnected
/// edits. The timeline displays the latest for planning and surfaces the other
/// options. A decision hides only the specific alternatives the person saw.
public struct BookingAlternatives: Identifiable, Sendable {
    public let id: UUID
    public let kind: MoveBookingRecordedKind
    public let options: [Booking]
    public var ids: [UUID] { options.map(\.id) }
    public var concern: String {
        "\(kind.label) has \(options.count) competing dates. Check which one to use. The latest update is shown for planning."
    }

    func decision(on board: MoveBoard, keeping: UUID) throws -> MoveBookingChosen {
        guard ids.contains(keeping), let found = board.competingDates.first(where: { $0.id == id }),
              found.ids == ids, found.kind == kind else { throw MoveInputError.reference }
        return .init(type: "move.booking_chosen", moveId: board.move.id, keepId: keeping, choices: ids)
    }
}

struct BookingProjection {
    let active: [Booking]
    let competing: [BookingAlternatives]

    init(history: [Booking], decisions: [MoveBookingChosen]) {
        let records = Dictionary(history.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var roots: [UUID: UUID] = [:]
        var replaced = Set<UUID>()
        // A plan has one pickup, delivery and utility day per home. Two
        // devices may independently enter the first date for the same slot.
        var mainSlots: [MoveBookingRecordedKind: UUID] = [:]
        for record in history {
            let kind = record.value.kind
            if let parent = record.value.supersedesId, let original = records[parent],
               original.value.kind == kind, parent != record.id { replaced.insert(parent) }
            if kind == .pickup || kind == .delivery || kind.utilityHome != nil {
                let slot = mainSlots[kind] ?? record.id
                mainSlots[kind] = slot
                roots[record.id] = slot
            } else if roots[record.id] == nil {
                var key = record.id, visited = Set<UUID>()
                while let current = records[key], let parent = current.value.supersedesId, visited.insert(key).inserted {
                    // A sync batch can deliver both children before their common parent.
                    // Keep siblings together even if the parent was later erased.
                    if let prior = records[parent], prior.value.kind != kind { break }
                    key = parent
                    if let root = roots[key] { key = root; break }
                }
                for item in visited { roots[item] = key }
                roots[record.id] = key
            }
        }
        var ignored = Set<UUID>()
        for choice in decisions {
            guard let selected = records[choice.keepId], let root = roots[choice.keepId],
                  choice.choices.contains(choice.keepId), Set(choice.choices).count == choice.choices.count else { continue }
            for id in choice.choices where id != choice.keepId {
                guard records[id]?.value.kind == selected.value.kind, roots[id] == root else { continue }
                ignored.insert(id)
            }
            // Two devices may also have resolved the same conflict differently.
            // Total event order decides the latest selection of these exact tips.
            ignored.remove(choice.keepId)
        }
        let active = history.filter { !replaced.contains($0.id) && !ignored.contains($0.id) }
        self.active = active
        struct Slot: Hashable {
            let kind: MoveBookingRecordedKind
            let root: UUID
        }
        let groups = Dictionary(grouping: active) { Slot(kind: $0.value.kind, root: roots[$0.id] ?? $0.id) }
        competing = groups.compactMap { _, rows -> BookingAlternatives? in
            guard rows.count > 1, let first = rows.first else { return nil }
            return .init(id: first.id, kind: first.value.kind, options: rows)
        }.sorted { ($0.kind.rawValue, $0.id.uuidString) < ($1.kind.rawValue, $1.id.uuidString) }
    }
}
