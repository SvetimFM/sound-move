import HomerContracts

/// The canonical order events are applied in: (`hlc`, `deviceId`, `id`), all compared as plain
/// strings (docs/architecture/domain-model.md "Ordering and concurrent edits"). `hlc`'s fixed-
/// width zero-padded encoding makes string comparison agree with numeric (millis, counter)
/// comparison; `deviceId`/`id` only need to be a *consistent* tie-breaker across devices, and
/// their canonical lowercase `uuidString` form already is one.
///
/// Reducers and projectors (`HouseholdProjector`, `HomeProjector`, `MoveProjector`) are pure
/// folds that must see events in this order to be deterministic; this type is the one place that
/// order is defined, shared by HomerDomain's own tests and by HomerData's append/rebuild.
public enum EventOrder {
    /// The string-level comparison, usable directly on raw `hlc`/`deviceId`/`id` columns without
    /// decoding a full envelope (what HomerData's append path does to decide whether a newly
    /// inserted event is the new tail of its stream or requires a rebuild).
    public static func isOrderedBefore(
        hlc lhsHLC: String, deviceId lhsDeviceId: String, id lhsId: String,
        hlc rhsHLC: String, deviceId rhsDeviceId: String, id rhsId: String,
    ) -> Bool {
        if lhsHLC != rhsHLC { return lhsHLC < rhsHLC }
        if lhsDeviceId != rhsDeviceId { return lhsDeviceId < rhsDeviceId }
        return lhsId < rhsId
    }

    public static func isOrderedBefore(_ lhs: EventEnvelope, _ rhs: EventEnvelope) -> Bool {
        isOrderedBefore(
            hlc: lhs.hlc, deviceId: lhs.deviceId.uuidString, id: lhs.id.uuidString,
            hlc: rhs.hlc, deviceId: rhs.deviceId.uuidString, id: rhs.id.uuidString,
        )
    }

    /// Sorts envelopes into the canonical order. Stable with respect to equal keys (there are
    /// none in practice: `id` is unique), so this is safe to call repeatedly while rebuilding.
    public static func sorted(_ envelopes: [EventEnvelope]) -> [EventEnvelope] {
        envelopes.sorted(by: isOrderedBefore)
    }
}
