import HomerContracts

extension CaptureIntent {
    var displayTitle: String {
        switch self {
        case .scanHome: return "Scan my home"
        case .haveInventory: return "I already have an inventory"
        case .quickEstimate: return "Help me estimate quickly"
        case .unrecognized: return "Capture method"
        }
    }

    var displayIcon: String {
        switch self {
        case .scanHome: return "camera.viewfinder"
        case .haveInventory: return "list.bullet.clipboard"
        case .quickEstimate: return "bolt"
        case .unrecognized: return "questionmark.circle"
        }
    }
}
