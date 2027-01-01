import Foundation

/// A plain, Codable mirror of Apple's RoomPlan `CapturedRoom` (docs/briefs/
/// roomplan-1-capture-per-room.md: "Map `CapturedRoom` into a plain, Codable mirror struct in a
/// thin iOS-only adapter... Put the mirror -> `RoomPlanSummary` mapping in HomerDomain, with JSON
/// fixtures"). `swift test` runs on macOS, which has no RoomPlan framework, so this type -
/// and `RoomPlanSummaryMapper`, which consumes it - stays free of any RoomPlan import; only the
/// app-target adapter that builds one from a real `CapturedRoom` (`#if canImport(RoomPlan)`)
/// touches Apple's framework at all.
///
/// Every length here is in meters, matching RoomPlan's own `simd_float3` dimensions exactly as
/// the framework reports them - the meters-to-feet conversion happens once, in
/// `RoomPlanUnitConversion`, not here.
public struct CapturedRoomMirror: Codable, Equatable, Sendable {
    /// Outer bounds of one detected floor. They may include unusable space.
    public struct Floor: Codable, Equatable, Sendable {
        /// The floor polygon's bounding width, in meters.
        public let widthM: Double
        /// The floor polygon's bounding length, in meters.
        public let lengthM: Double

        public init(widthM: Double, lengthM: Double) {
            self.widthM = widthM
            self.lengthM = lengthM
        }
    }

    /// One wall, door, window or opening surface RoomPlan found.
    public struct Surface: Codable, Equatable, Sendable {
        public enum Kind: String, Codable, Sendable {
            case wall
            case door
            case window
            case opening
        }

        public let kind: Kind
        public let widthM: Double
        public let heightM: Double

        public init(kind: Kind, widthM: Double, heightM: Double) {
            self.kind = kind
            self.widthM = widthM
            self.heightM = heightM
        }
    }

    /// One piece of furniture or fixed appliance RoomPlan recognized and measured.
    public struct Object: Codable, Equatable, Sendable {
        public enum Confidence: String, Codable, Sendable {
            case low
            case medium
            case high
        }

        /// RoomPlan's own category name, exactly as `CapturedRoom.Object.Category` names it
        /// (lower_snake_case, e.g. "washer_dryer") - never pre-mapped to `ItemCategory` or to
        /// `RoomPlanObjectCategory` here, so `RoomPlanSummaryMapper` is the one place a category
        /// this app version doesn't recognize gets handled (mapped to "other"), including a
        /// value a future RoomPlan SDK might add.
        public let category: String
        public let widthM: Double
        public let lengthM: Double
        public let heightM: Double
        public let confidence: Confidence

        public init(category: String, widthM: Double, lengthM: Double, heightM: Double, confidence: Confidence) {
            self.category = category
            self.widthM = widthM
            self.lengthM = lengthM
            self.heightM = heightM
            self.confidence = confidence
        }
    }

    public let floor: Floor?
    public let surfaces: [Surface]
    public let objects: [Object]

    /// Two floor sections can be offset, disjoint or overlapping. This
    /// summary has no polygons or transforms, so a single size is unknown.
    /// The adapter needs at most two sections to make this decision.
    public init(floors: [Floor], surfaces: [Surface], objects: [Object]) {
        self.init(floor: floors.count == 1 ? floors[0] : nil, surfaces: surfaces, objects: objects)
    }

    public init(floor: Floor?, surfaces: [Surface], objects: [Object]) {
        self.floor = floor
        self.surfaces = surfaces
        self.objects = objects
    }
}
