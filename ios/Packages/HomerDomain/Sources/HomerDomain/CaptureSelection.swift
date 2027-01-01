import Foundation

/// Fix round 1 item 8 ("which photos are scanned"): which of a room's captures `AppEnvironment.
/// findItems` sends on one run. Pure and testable without a database - the caller resolves
/// `observedCaptureIds` once (`HouseholdStore.observationsRecorded`, filtered to this room's own
/// captures) and passes every capture currently in the room.
public enum CaptureSelection {
    /// `InventoryFromCaptureInput.images`' own schema maximum (schemas/ai/
    /// InventoryFromCaptureInput.schema.json: "1 to 10 of them").
    public static let maxCapturesPerRun = 10

    /// Prefers captures with no `observation.recorded` yet (unscanned) - a capture already cited
    /// by a confirmed item's observation has already done its job - then newest first within
    /// each group (a room's most recent photos are the most likely to reflect its current state),
    /// capped at `maxCapturesPerRun`. RoomPlan 1: filters to photo captures first
    /// (`RoomPlanAvailability.photoCaptures`) - a room's RoomPlan summary capture has no pixels
    /// and must never be sent to `inventory_from_capture` as though it were one of its images.
    public static func select(from captures: [CaptureProjection], observedCaptureIds: Set<UUID>) -> [CaptureProjection] {
        let ordered = RoomPlanAvailability.photoCaptures(from: captures).filter { $0.custodyPoint == .survey }.sorted { a, b in
            let aUnscanned = !observedCaptureIds.contains(a.id)
            let bUnscanned = !observedCaptureIds.contains(b.id)
            if aUnscanned != bUnscanned { return aUnscanned }
            return a.takenAt > b.takenAt
        }
        return Array(ordered.prefix(maxCapturesPerRun))
    }
}
