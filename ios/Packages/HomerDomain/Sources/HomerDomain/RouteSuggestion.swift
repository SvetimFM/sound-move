import Foundation
import HomerContracts

/// A paste can suggest two stops. It never fills the second city without
/// the resident choosing both and never replaces a conflicting selection.
public struct RouteSuggestion: Equatable, Sendable {
    public let from: RequestStop
    public let to: RequestStop

    public init?(from city: String, state: String, to destination: String, destinationState: String) {
        guard city.utf16.count <= 240,
            destination.trimmingCharacters(in: .whitespaces).isEmpty,
            ![city, state, destination, destinationState].contains(where: MoveAddress.forbiddenCharacter)
        else { return nil }
        let parts = city.replacingOccurrences(of: #"(?i) +to +|->"#, with: "→", options: .regularExpression)
            .components(separatedBy: "→")
        guard parts.count == 2, parts.allSatisfy({ $0.contains(",") }) else { return nil }
        let a = RequestStop(city: parts[0], state: state)
        let b = RequestStop(city: parts[1], state: destinationState)
        guard !a.omitted, !b.omitted, !a.city.isEmpty, !b.city.isEmpty,
            !a.state.isEmpty, !b.state.isEmpty
        else { return nil }
        from = a
        to = b
    }
}

extension MoveRoute {
    /// Before starting a move only the entered stops are known. Confirm
    /// jurisdiction for the complete shipment with the appropriate office.
    public var firstCheck: String {
        switch self {
        case .washington: "Entire move in Washington? Check the mover’s household goods permit with UTC."
        case .interstate: "Moving between US states? Check the mover and any broker separately with FMCSA."
        case .otherState: "If the move stays in one state, check that state’s moving rules."
        case .unknown: "Use both states to see which mover check may apply. You can leave them open."
        }
    }
}
