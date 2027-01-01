import Foundation
import HomerContracts

/// Legacy formatting entry point for callers with untracked inventory.
/// Live moves use CrewList(board), which also checks custody and phase.
public enum CrewBriefing {
    public static let heavyWeightThresholdLb: Double = 50

    public struct Input: Sendable {
        public let items: [ItemProjection]
        public let boxes: [BoxProjection]
        public let roomsById: [UUID: RoomProjection]
        public let destinationAddress: Address?
        let defaults: CrewChoices
        public var includeStreetAddress: Bool { defaults.includeDestination }

        public init(
            items: [ItemProjection], boxes: [BoxProjection], roomsById: [UUID: RoomProjection],
            destinationAddress: Address?, includeStreetAddress: Bool = false, includeNames: Bool = false,
            includeRooms: Bool = false, includeNotes: Bool = false
        ) {
            self.items = items
            self.boxes = boxes
            self.roomsById = roomsById
            self.destinationAddress = destinationAddress
            var options = CrewChoices()
            options.includeDestination = includeStreetAddress
            options.includeNotes = includeNotes
            options.includeNames = includeNames
            options.includeRooms = includeRooms
            self.defaults = options
        }
    }

    public static func text(_ input: Input) -> String {
        CrewList(input).copy(input.defaults).text
    }

    /// Private inventory summaries. Never hand these labels to other people.
    public static func heavyItems(_ items: [ItemProjection]) -> [ItemProjection] {
        LoadOrderHeuristic.byWeight(InventoryTotals.movingItems(items))
            .filter { ($0.currentWeight?.highLb ?? 0) >= heavyWeightThresholdLb || $0.fragile }
    }

    public static func boxCountsByRoomName(_ boxes: [BoxProjection], roomsById: [UUID: RoomProjection]) -> [(
        roomName: String, count: Int
    )] {
        let counts = Dictionary(grouping: boxes, by: { roomsById[$0.roomId]?.name ?? "Unassigned" })
            .mapValues(\.count)
        return counts.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }
}
