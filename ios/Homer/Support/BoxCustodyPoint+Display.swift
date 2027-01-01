import HomerContracts

/// Display text for a box's custody point (docs/briefs/phase-2d-diy-and-container-moves.md part
/// 2d-2), the same `<Type>+Display` convention as `RoomKind+Display`/`ItemDisposition+Display`.
extension BoxCustodyPoint {
    var displayName: String {
        switch self {
        case .packed: return "Packed"
        case .loaded: return "Loaded"
        case .unloaded: return "Unloaded"
        case .delivered: return "Delivered"
        case .opened: return "Opened"
        case .unrecognized: return "Unknown"
        }
    }

    var displayIcon: String {
        switch self {
        case .packed: return "shippingbox"
        case .loaded: return "truck.box"
        case .unloaded: return "truck.box.badge.clock"
        case .delivered: return "house"
        case .opened: return "shippingbox.and.arrow.backward"
        case .unrecognized: return "questionmark.circle"
        }
    }
}
