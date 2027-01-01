import Foundation

/// "Keep the last N frames" (docs/briefs/core-1-guided-walkthrough.md W2 "Keyframes"): the
/// walkthrough's own in-memory, never-persisted-until-confirmed ring buffer of recent keyframes,
/// so a guidance card or an inventory candidate can show a thumbnail for a frame it referenced.
///
/// Finishing transfers referenced samples into a GuidedReview, clearing
/// this buffer. GuidedWrite handles a later, explicit selection. Camera
/// and UI access to the buffer are isolated by the actor.
public actor WalkthroughKeyframeBuffer {
    public struct Keyframe: Sendable, Hashable {
        public let id: UUID
        public let jpegData: Data
        public let takenAt: Date

        public init(id: UUID, jpegData: Data, takenAt: Date) {
            self.id = id
            self.jpegData = jpegData
            self.takenAt = takenAt
        }
    }

    /// The normal eviction target: once the buffer is over this, the oldest *unreferenced*
    /// frames go first (Core 1 fix round 1, finding 2 - "never evict a keyframe still referenced
    /// by a live item").
    private let capacity: Int
    /// A documented hard cap on top of `capacity`: if referenced frames alone already exceed
    /// `capacity` (a long walkthrough with many `basis: seen` items still live), the buffer is
    /// still allowed to grow past it rather than evict something a live item needs - but only up
    /// to this bound, past which the oldest frame is evicted regardless of whether it's
    /// referenced, so memory stays bounded even in that worst case. Defaults to twice `capacity`.
    /// A candidate whose keyframe is lost this way is never silently shown as "seen" with empty
    /// evidence - `WalkthroughSessionEngine.buildInventoryProposal`'s `missingKeyframeIds`
    /// parameter flags it "Check this: no photo" instead (the caller checks `contains(_:)`
    /// against this buffer before building the room's proposal).
    private let hardCapacity: Int
    private var keyframes: [Keyframe] = []

    public init(capacity: Int = 24, hardCapacity: Int? = nil) {
        self.capacity = max(1, capacity)
        self.hardCapacity = max(self.capacity, hardCapacity ?? self.capacity * 2)
    }

    /// Adds a freshly-captured keyframe, then evicts past `capacity` - oldest *unreferenced*
    /// frame first (`referencedIds`: the caller's `WalkthroughSession.referencedKeyframeIds` as
    /// of this call), so a frame a live item still points to is never dropped by ordinary
    /// eviction. Only past `hardCapacity` - the documented worst case - does eviction fall back
    /// to oldest-regardless-of-reference, to keep memory bounded.
    ///
    /// The frame this very call just added is never itself a soft-eviction candidate, even though
    /// it's necessarily "unreferenced" (nothing has had the chance to propose from it yet) -
    /// without that exception, a buffer already full of nothing but referenced frames would evict
    /// the brand-new frame on arrival instead of letting the buffer grow past `capacity` the way
    /// it's meant to in that case, which would mean a fresh keyframe could never even reach a
    /// step. It can still be evicted on a *later* call once it's no longer the newest and still
    /// unreferenced, same as any other frame.
    @discardableResult
    public func add(jpegData: Data, takenAt: Date = Date(), referencedIds: Set<UUID> = []) -> Keyframe {
        let keyframe = Keyframe(id: UUID(), jpegData: jpegData, takenAt: takenAt)
        keyframes.append(keyframe)
        while keyframes.count > capacity, let index = keyframes.firstIndex(where: { $0.id != keyframe.id && !referencedIds.contains($0.id) }) {
            keyframes.remove(at: index)
        }
        while keyframes.count > hardCapacity {
            keyframes.removeFirst()
        }
        return keyframe
    }

    public func data(for id: UUID) -> Data? {
        keyframes.first { $0.id == id }?.jpegData
    }

    public func contains(_ id: UUID) -> Bool {
        keyframes.contains { $0.id == id }
    }

    /// Transfer just the final proposals' stills to review. There can
    /// be no in-flight request at this point.
    public func take(for ids: Set<UUID>) -> [UUID: Keyframe] {
        defer { keyframes.removeAll() }
        return Dictionary(uniqueKeysWithValues: keyframes.filter { ids.contains($0.id) }.map { ($0.id, $0) })
    }

    public var count: Int {
        keyframes.count
    }
}
