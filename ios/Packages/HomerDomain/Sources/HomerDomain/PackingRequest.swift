import Foundation
import HomerContracts

public enum PackingPlanError: LocalizedError, Equatable {
    case tooMany, empty, stale, invalid, sizing, reviewFirst, role, date, inventory, handoff
    public var errorDescription: String? {
        switch self {
        case .role: "Choose who will pack for this request."
        case .date: "Record a single pickup window in the timeline or leave the date out."
        case .inventory: "Check the item count, category and room before asking for help."
        case .handoff: "Handoff has started. Use the on-device steps and check the items on the load list."
        case .tooMany:
            "Choose a smaller room. Online plans support up to 200 inventory lines and 64 rooms. The local planner works for larger inventories."
        case .empty: "No unassigned moving items in this selection."
        case .reviewFirst:
            "These items need a separate check. Open Check before packing or review their names in Rooms."
        case .sizing: "Review missing sizes in Rooms before asking for a packing plan."
        case .stale: "Your inventory, pickup or packing choice changed. Review a fresh plan."
        case .invalid: "This suggestion couldn’t be matched to your inventory. Use the local plan or try again."
        }
    }
}

/// Only the input value is sent. Move, room, item, home and household ids, address
/// fields and custom room names stay local. Each request uses fresh item aliases.
public struct PackingRequest: Identifiable, Sendable {
    public let value: PlanPackingInput
    public let id = UUID()
    public let lines: [PackingLine]
    public var count: Int { lines.count }
    public var moveID: UUID { selection.moveID }
    public var householdID: UUID { selection.householdID }
    let selection: PackingSelection
    public var checkFirst: [ItemProjection] { selection.review }
    let roomIDs: [UUID]
    let aliases: [UUID: ItemProjection]

    public init(
        _ board: MoveBoard, roomID: UUID? = nil, role: PlanPackingInputWhoPacks? = nil, includeNames: Set<UUID> = [],
        includePickup: Bool = false
    ) throws {
        let selection = PackingSelection(board, roomID: roomID)
        try selection.requireOnline(board)
        let items = selection.included
        let groups = Dictionary(grouping: items, by: \.roomId)
        guard items.count <= 200, groups.count <= 64 else { throw PackingPlanError.tooMany }
        guard !items.contains(where: \.needsSizing) else { throw PackingPlanError.sizing }
        guard includeNames.isSubset(of: Set(items.map(\.id))) else { throw PackingPlanError.stale }
        guard let role = role ?? board.boxPackingChoice, PlanPackingInputWhoPacks.allKnown.contains(role) else {
            throw PackingPlanError.role
        }
        var references: [UUID: ItemProjection] = [:]
        var rooms: [PackingRoomGroup] = []
        var localIDs: [UUID] = []
        var lines: [PackingLine] = []
        for room in selection.rooms {
            guard let contents = groups[room.id] else { continue }
            let mapped = try contents.map { item in
                let ref = UUID()
                references[ref] = item
                let line = try PackingLine(item, room: room, includeName: includeNames.contains(item.id))
                lines.append(line)
                return try line.inventory(ref)
            }
            localIDs.append(room.id)
            rooms.append(.init(roomKind: room.kind, roomName: "Room \(localIDs.count)", items: mapped))
        }
        guard references.count == items.count, localIDs.count == groups.count else { throw PackingPlanError.stale }
        value = .init(
            rooms: rooms, whoPacks: role, dateWindow: try selection.sharedWindow(board, include: includePickup))
        guard (try? value.validate()) != nil else { throw PackingPlanError.inventory }
        aliases = references
        self.selection = selection
        self.lines = lines
        roomIDs = localIDs
    }

    public func validate(against board: MoveBoard) throws {
        try selection.requireOnline(board)
    }

    public func matches(_ board: MoveBoard) -> Bool { (try? validate(against: board)) != nil }

    #if DEBUG || (SWIFT_PACKAGE && os(macOS))
    /// Fake-gateway walkthroughs use the caller's own aliases. No magic fixture item ids.
    public func demoResponse() -> PlanPackingResponse {
        var boxes: [PlanBoxAction] = []
        for (index, room) in value.rooms.enumerated() {
            for item in room.items where ![.appliance, .boxes, .furniture].contains(item.category) {
                let style: PlanBoxActionBoxType = item.fragile ? .dishPack : item.category == .books ? .small : .medium
                boxes.append(
                    .init(
                        ref: "box-\(boxes.count + 1)", roomIndex: index, boxType: style,
                        itemRefs: [item.itemId], looseDescriptions: [], estimatedWeight: item.weight,
                        fragile: item.fragile,
                        packingNotes: item.fragile ? "Pad and separate breakable pieces." : nil))
            }
        }
        let plan = PackingPlan(
            boxes: boxes, materials: [], questions: [], notes: [.init(text: "Sample plan for review.")])
        return .init(
            output: plan, verification: .init(structuralChecks: [], softFlags: []),
            attempts: [
                .init(
                    task: "plan_packing", taskVersion: "2", adapter: "fake", model: "scripted",
                    inputTokens: 0, outputTokens: 0, costMicroUsd: 0, latencyMs: 0, outcome: .valid)
            ])
    }
    #endif
}

public struct PackingSuggestion: Sendable {
    public let plan: BoxPlanner
    public let notes: [String]
    public let questions: [PackingAskUserAction]
    public let materials: [PackingMaterialsAction]
    public let unassignedDescriptions: [String]

    /// Re-check references independently of the service report. An omitted item stays
    /// visible as a loose line. Untracked prose cannot create phantom possessions.
    public init(response: PlanPackingResponse, request: PackingRequest, board: MoveBoard, runID: UUID) throws {
        try request.validate(against: board)
        guard PackingReview.valid(response, input: request.value), let last = response.attempts.last else {
            throw PackingPlanError.invalid
        }
        let output = response.output
        var seen = Set<UUID>()
        var cartons: [Carton] = []
        var loose: [String] = []
        for box in output.boxes {
            guard request.roomIDs.indices.contains(box.roomIndex) else { throw PackingPlanError.invalid }
            let roomID = request.roomIDs[box.roomIndex]
            let items = try box.itemRefs.map { ref in
                guard let item = request.aliases[ref], item.roomId == roomID, seen.insert(item.id).inserted else {
                    throw PackingPlanError.invalid
                }
                return item
            }
            loose.append(contentsOf: box.looseDescriptions.map(ClassERedaction.redactClassE))
            guard !items.isEmpty else { continue }
            let style: CartonStyle
            switch box.boxType {
            case .small: style = .small
            case .medium: style = .medium
            case .large: style = .large
            case .wardrobe: style = .wardrobe
            case .dishPack: style = .dish
            case .unrecognized: throw PackingPlanError.invalid
            }
            let note = box.packingNotes.map(ClassERedaction.redactClassE)
            let extraWarnings = response.verification.softFlags.filter { $0.boxRefs.contains(box.ref) && !$0.passed }
                .compactMap { $0.reason.map(ClassERedaction.redactClassE) }
            let hint = CartonHint(
                reference: box.ref, estimate: box.estimatedWeight, ids: Set(items.map(\.id)), style: style, note: note,
                fragile: box.fragile, flags: extraWarnings)
            cartons.append(Carton(id: UUID(), roomId: roomID, style: style, contents: items, hint: hint))
        }
        let provenance = Provenance(
            source: .init(kind: .derived, id: runID.uuidString, locator: nil),
            extractor: .init(
                kind: .model, task: "plan_packing", taskVersion: last.taskVersion, model: last.model,
                promptVersion: nil, runId: runID), confidence: nil)
        plan = BoxPlanner(cartons: cartons, request: request, source: provenance)
        notes = output.notes.map { ClassERedaction.redactClassE($0.text) }
        questions = output.questions
        materials = output.materials
        unassignedDescriptions = loose
    }
}

struct CartonHint: Sendable, Hashable {
    let reference: String
    let estimate: WeightRange
    let ids: Set<UUID>
    let style: CartonStyle
    let note: String?
    let fragile: Bool
    let flags: [String]
}
