import HomerContracts

extension RoomKind {
    var displayName: String {
        switch self {
        case .living: return "Living room"
        case .kitchen: return "Kitchen"
        case .dining: return "Dining room"
        case .bedroom: return "Bedroom"
        case .bathroom: return "Bathroom"
        case .office: return "Office"
        case .garage: return "Garage"
        case .storage: return "Storage"
        case .outdoor: return "Outdoor"
        case .other: return "Other"
        case .unrecognized: return "Room"
        }
    }

    var displayIcon: String {
        switch self {
        case .living: return "sofa"
        case .kitchen: return "fork.knife"
        case .dining: return "wineglass"
        case .bedroom: return "bed.double"
        case .bathroom: return "shower"
        case .office: return "desktopcomputer"
        case .garage: return "car"
        case .storage: return "archivebox"
        case .outdoor: return "tree"
        case .other, .unrecognized: return "square.on.square"
        }
    }
}
