import Foundation
import HomerContracts

/// Maps a RoomPlan object category to the `ItemCategory` its weight prior is looked up under
/// (docs/briefs/roomplan-1-capture-per-room.md: "weight ranges from category priors"). RoomPlan's
/// own categories are furniture- and appliance-shaped; a few (toilet, bathtub, sink, fireplace,
/// stairs) are really fixed features of the room rather than things a household moves, but still
/// need *some* `ItemCategory` to build a reviewable candidate from - mapped to the closest
/// available bucket (`ItemCategory`'s own schema doc: "pick the closest fit").
public enum RoomPlanCategoryMapping {
    public static func itemCategory(for category: RoomPlanObjectCategory) -> ItemCategory {
        switch category {
        case .storage, .bed, .table, .sofa, .chair: return .furniture
        case .refrigerator, .stove, .washerDryer, .toilet, .bathtub, .oven, .dishwasher, .sink: return .appliance
        case .television: return .electronics
        case .fireplace: return .decor
        case .stairs: return .other
        case .other: return .other
        case .unrecognized: return .other
        }
    }
}

/// A per-`ItemCategory` density range (pounds per cubic foot), used to turn a RoomPlan object's
/// *measured* volume into a weight range (docs/briefs/roomplan-1-capture-per-room.md: "RoomPlan
/// objects become inventory candidates with measured volume... and weight ranges from category
/// priors"). Unlike `packages/ai`'s `inventory-priors.json` (a volume *and* weight range per
/// item keyword, used to judge a model's photo-based guess), this only ever supplies weight -
/// RoomPlan already measured the volume directly, so there is nothing to look up for it.
///
/// Every `ItemCategory` has an entry (checked by `RoomPlanWeightPriorsTests`), the same
/// completeness guarantee `packages/ai/src/inventory-priors.ts`'s `validatePriorsFile` enforces
/// for its own table, so a new `ItemCategory` added later can't silently fall through with no
/// prior at all.
public enum RoomPlanWeightPriors {
    public struct Density: Hashable, Sendable {
        public let lowLbPerCuFt: Double
        public let highLbPerCuFt: Double

        public init(lowLbPerCuFt: Double, highLbPerCuFt: Double) {
            self.lowLbPerCuFt = lowLbPerCuFt
            self.highLbPerCuFt = highLbPerCuFt
        }
    }

    static let byCategory: [ItemCategory: Density] = [
        .furniture: Density(lowLbPerCuFt: 3, highLbPerCuFt: 8),
        .appliance: Density(lowLbPerCuFt: 5, highLbPerCuFt: 12),
        .electronics: Density(lowLbPerCuFt: 4, highLbPerCuFt: 10),
        .boxes: Density(lowLbPerCuFt: 3, highLbPerCuFt: 7),
        .decor: Density(lowLbPerCuFt: 2, highLbPerCuFt: 6),
        .kitchenware: Density(lowLbPerCuFt: 4, highLbPerCuFt: 9),
        .books: Density(lowLbPerCuFt: 20, highLbPerCuFt: 35),
        .clothing: Density(lowLbPerCuFt: 2, highLbPerCuFt: 5),
        .outdoor: Density(lowLbPerCuFt: 3, highLbPerCuFt: 7),
        .fitness: Density(lowLbPerCuFt: 6, highLbPerCuFt: 15),
        .tools: Density(lowLbPerCuFt: 8, highLbPerCuFt: 20),
        .other: Density(lowLbPerCuFt: 3, highLbPerCuFt: 8),
    ]

    /// `nil` only for `.unrecognized` (schemas/README.md: an older app's `ItemCategory` reads an
    /// unrecognized value from a newer one; `byCategory` is keyed on every *known* case, so this
    /// has nothing to return for one it has never heard of). Every known case always has an
    /// entry - enforced by `RoomPlanWeightPriorsTests`.
    public static func density(for category: ItemCategory) -> Density? {
        byCategory[category]
    }
}
