import Foundation
import HomerContracts

/// An in-memory choice of belongings. Keep only the rounded, allowlisted
/// measurements here. Never keep a raw mesh, image, transform or object ID.
public struct RoomSurvey: Equatable, Sendable {
    public struct Line: Equatable, Identifiable, Sendable {
        public let id: Int
        public let object: RoomPlanObject
        public let label: String
        public let reason: Reason

        public enum Reason: Equatable, Sendable { case furniture, checkOwnership, uncertain }

        fileprivate init(id: Int, object: RoomPlanObject) {
            self.id = id
            self.object = object
            label = InventoryCandidateFactory.measuredLabel(for: object.category)
            if object.confidence == .low || object.category == .other {
                reason = .uncertain
            } else {
                switch object.category {
                case .chair, .sofa, .table, .bed, .television: reason = .furniture
                default: reason = .checkOwnership
                }
            }
        }
    }

    public let lines: [Line]
    public let fixtures: Int
    public let unusable: Int
    public let overLimit: Int
    public let omittedLayout: Int
    public let dimensions: RoomPlanDimensions?
    public let surfaces: [RoomPlanSurface]
    public private(set) var selected: Set<Int>
    public private(set) var includeLayout = false
    public var hasLayout: Bool { dimensions != nil || !surfaces.isEmpty }

    private static func usable(_ meters: Double, maximum: Double) -> Bool {
        let feet = RoomPlanUnitConversion.feet(fromMeters: meters)
        return feet.isFinite && (0.05...maximum).contains(feet)
    }

    public init(_ mirror: CapturedRoomMirror) {
        let limit = RoomPlanSummaryMapper.maxArrayItems
        let surfaces = mirror.surfaces.lazy.filter {
            Self.usable($0.widthM, maximum: 200) && Self.usable($0.heightM, maximum: 60)
        }.prefix(limit)
        let floor = mirror.floor.flatMap {
            Self.usable($0.widthM, maximum: 200) && Self.usable($0.lengthM, maximum: 200) ? $0 : nil
        }
        let layout = RoomPlanSummaryMapper.summary(
            from: .init(floor: floor, surfaces: Array(surfaces), objects: []))
        dimensions = layout.dimensions
        self.surfaces = layout.surfaces
        omittedLayout = mirror.surfaces.count - layout.surfaces.count + (mirror.floor != nil && floor == nil ? 1 : 0)

        var lines: [Line] = []
        var fixtures = 0
        var unusable = 0
        var extra = 0
        for raw in mirror.objects {
            let object = RoomPlanSummaryMapper.object(raw)
            switch object.category {
            case .stairs, .sink, .toilet, .bathtub, .fireplace:
                fixtures += 1
                continue
            default: break
            }
            // A valid summary may still exceed the weight, volume or
            // dimension limits of a confirmable inventory entry.
            guard [raw.widthM, raw.lengthM, raw.heightM].allSatisfy({ Self.usable($0, maximum: 100) }),
                Self.confirmable(object)
            else {
                unusable += 1
                continue
            }
            guard lines.count < limit else {
                extra += 1
                continue
            }
            lines.append(Line(id: lines.count, object: object))
        }
        self.lines = lines
        self.fixtures = fixtures
        self.unusable = unusable
        overLimit = extra
        selected = Set(lines.filter { $0.reason == .furniture }.map(\.id))
    }

    private static func confirmable(_ object: RoomPlanObject) -> Bool {
        do {
            let entry = InventoryCandidateFactory.buildMeasured(id: UUID(), object: object, sourceCaptureId: UUID())
            try GuidedInventory.validate(entry)
            try entry.dimensionRange?.validate()
            return true
        } catch {
            return false
        }
    }

    public func name(of line: Line) -> String {
        let matches = lines.filter { $0.label == line.label }
        guard matches.count > 1, let index = matches.firstIndex(of: line) else { return line.label }
        return "\(line.label) \(index + 1) of \(matches.count)"
    }

    public mutating func select(_ id: Line.ID, included: Bool) {
        guard lines.indices.contains(id) else { return }
        if included { selected.insert(id) } else { selected.remove(id) }
    }

    public mutating func keepLayout(_ included: Bool) {
        includeLayout = hasLayout && included
    }

    /// Match the order of the measured objects in the summary. A choice
    /// among equal chairs keeps its original ordinal on the review screen.
    public var selectedLines: [Line] {
        lines.filter { selected.contains($0.id) }
    }

    public var chosenSummary: RoomPlanSummary? {
        guard !selected.isEmpty else { return nil }
        return RoomPlanSummary(
            dimensions: includeLayout ? dimensions : nil, surfaces: includeLayout ? surfaces : [],
            objects: selectedLines.map(\.object))
    }

    /// A later item edit must change duplicate advice. Compare against the
    /// live inventory, never permanently flag a label from an old review.
    public func proposal(
        source: UUID, room: RoomProjection, move: UUID, existing: [ItemProjection], photos: Int,
        createdAt: Date
    ) throws -> InventoryProposal {
        guard let summary = chosenSummary else { throw GuidedIssue.selection }
        try summary.validate()
        let inventory = existing.map {
            InventoryDuplicateDetection.ConfirmedInventoryRecord(category: $0.category, label: $0.label, seenIn: [])
        }
        let candidates = summary.objects.map { object in
            let match = InventoryDuplicateDetection.isAlreadyInInventory(
                label: InventoryCandidateFactory.measuredLabel(for: object.category),
                category: RoomPlanCategoryMapping.itemCategory(for: object.category), seenIn: [], existing: inventory)
            return InventoryCandidateFactory.buildMeasured(
                id: UUID(), object: object, sourceCaptureId: source, alreadyInInventory: match)
        }
        return InventoryProposal(
            id: UUID(), householdId: room.householdId, homeId: room.homeId, roomId: room.id, task: "roomplan_scan",
            model: "roomplan", runId: UUID(), roomNotes: nil, images: [], candidates: candidates,
            createdAt: createdAt, totalCapturesInRoom: photos, roomPlanCaptureId: source, moveId: move)
    }
}
