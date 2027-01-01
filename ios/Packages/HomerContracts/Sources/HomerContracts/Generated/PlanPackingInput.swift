// GENERATED FILE - do not edit.
// Source: schemas/ai/PlanPackingInput.schema.json

import Foundation

/// The input to the plan_packing task: a household's moving inventory grouped by room, who is doing the packing, and the move's date window. Box types (typical sizes and weight limits, with sources) are not part of this input - they go to the model as reference hints the harness equips, the same way inventory_from_capture's category priors do (ADR-0009).
public struct PlanPackingInput: Codable, Hashable, Sendable {
    /// The moving inventory, grouped by room. A PlanBoxAction's `roomIndex` refers to a position in this array.
    public let rooms: [PackingRoomGroup]
    /// Who is doing the packing for this move - changes how cautious the plan's notes should be (a mover crew needs less hand-holding than someone packing for the first time).
    public let whoPacks: PlanPackingInputWhoPacks
    /// The move's date window, when known. Null when the move has no date window set yet.
    public let dateWindow: DateWindow?

    public init(rooms: [PackingRoomGroup], whoPacks: PlanPackingInputWhoPacks, dateWindow: DateWindow?) {
        self.rooms = rooms
        self.whoPacks = whoPacks
        self.dateWindow = dateWindow
    }

    private enum CodingKeys: String, CodingKey {
        case rooms
        case whoPacks
        case dateWindow
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.rooms = try container.decode([PackingRoomGroup].self, forKey: .rooms)
        self.whoPacks = try container.decode(PlanPackingInputWhoPacks.self, forKey: .whoPacks)
        self.dateWindow = try container.decodeIfPresent(DateWindow.self, forKey: .dateWindow)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(rooms, forKey: .rooms)
        try container.encode(whoPacks, forKey: .whoPacks)
        try container.encode(dateWindow, forKey: .dateWindow)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.rooms
            if v0.count < 1 {
                throw ValidationError(pointer: "/rooms", keyword: "minItems", message: "expected at least 1 item(s), got \(v0.count)")
            }
            if v0.count > 64 {
                throw ValidationError(pointer: "/rooms", keyword: "maxItems", message: "expected at most 64 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/rooms" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.whoPacks
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/whoPacks")
            }
        }
        if let v0 = self.dateWindow {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/dateWindow")
            }
        }
    }
}
