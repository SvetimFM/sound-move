import Foundation

/// The device-check decisions for RoomPlan 1 (docs/briefs/roomplan-1-capture-per-room.md: "check
/// `RoomCaptureSession.isSupported`... a room offers Scan with RoomPlan next to the photos").
/// `RoomCaptureSession.isSupported` itself only exists on a device with the real RoomPlan
/// framework, so it cannot be called or tested here; what *can* be pure and tested outside the
/// view is everything a room screen decides once it already knows that one boolean - which this
/// type owns, so `RoomCaptureGridView` has no decision left to make, only that single device
/// query plus rendering what comes back from here.
public enum RoomPlanAvailability {
    /// Legacy photos without a move can still be read in their own room.
    /// A capture naming another move never belongs in this gallery.
    public static func includes(_ file: CaptureProjection, room: RoomProjection, move: UUID) -> Bool {
        file.roomId == room.id && file.householdId == room.householdId && file.homeId == room.homeId
            && (file.moveId == nil || file.moveId == move)
    }

    public static func survey(_ file: CaptureProjection, room: RoomProjection, move: UUID) -> Bool {
        file.custodyPoint == .survey && includes(file, room: room, move: move)
    }

    /// Whether this room's toolbar should offer "Scan with RoomPlan" at all - exactly
    /// `isSupported` today, named and tested on its own so a future refinement (for example,
    /// hiding it mid-scan) has one obvious place to grow into, and so the view never inlines
    /// `RoomCaptureSession.isSupported` itself into a view-level `if`.
    public static func shouldOfferScan(isSupported: Bool) -> Bool {
        isSupported
    }

    /// This room's RoomPlan capture, if it has one - the most recent `roomplan_summary` capture
    /// among `captures` (newest `takenAt` first), mirroring `inventoryProposal(roomId:)`'s own
    /// "newest wins" rule in HomerData. A room can be rescanned (the toolbar then reads "Scan
    /// again"), but only ever has one *current* RoomPlan capture for `findItems` to read.
    public static func currentRoomPlanCapture(in captures: [CaptureProjection]) -> CaptureProjection? {
        captures
            .filter { $0.mediaType == .roomplanSummary }
            .max { ($0.takenAt, $0.id.uuidString) < ($1.takenAt, $1.id.uuidString) }
    }

    /// Everything a room's photo pipeline (`CaptureSelection.select`, `InventoryImagePrep.
    /// prepareInput`) must never see - a RoomPlan summary capture has no pixels and was never a
    /// photo at all, so it is filtered out before photo selection even runs, the same way
    /// `shouldOfferScan`'s own device check keeps RoomPlan off non-LiDAR devices without the
    /// photo flow changing at all ("the photo flow is unchanged on unsupported devices" - this
    /// brief's own exit criterion).
    ///
    /// Security review fix round 1, L4: an *allowlist* of the known image media types, not a
    /// denylist of `.roomplanSummary` - `mediaType != .roomplanSummary` would have let a future
    /// capture media type (`.unrecognized(_)`, written by a newer app version on another
    /// household device and synced in through CloudKit) through as though it were a photo.
    /// SECURITY_BAR item 6 ("fail closed"): an unknown media type is excluded, not admitted.
    public static func photoCaptures(from captures: [CaptureProjection]) -> [CaptureProjection] {
        captures.filter { $0.mediaType == .heic || $0.mediaType == .jpeg }
    }
}
