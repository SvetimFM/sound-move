import HomerContracts

/// Display text for an item's disposition (docs/briefs/phase-2b-make-everything-fit.md "Make
/// everything fit"), the same `<Type>+Display` convention as `RoomKind+Display`/
/// `ItemCategory+Display`.
extension ItemDisposition {
    var displayName: String {
        switch self {
        case .move: return "Moving"
        case .sell: return "Sell"
        case .donate: return "Donate"
        case .storage: return "Storage"
        case .discard: return "Discard"
        case .undecided: return "Undecided"
        case .unrecognized: return "Undecided"
        }
    }

    var displayIcon: String {
        switch self {
        case .move: return "shippingbox"
        case .sell: return "tag"
        case .donate: return "heart"
        case .storage: return "archivebox"
        case .discard: return "trash"
        case .undecided, .unrecognized: return "questionmark.circle"
        }
    }
}
