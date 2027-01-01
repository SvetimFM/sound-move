import Foundation

/// The decision to unlock a writable move and the decision to construct
/// automatic cloud transport have different preconditions on a new device.
public enum HouseholdLaunch: Equatable, Sendable {
    case empty
    case localOnly(UUID)
    case established(UUID)

    public enum Failure: Error, Equatable {
        case unclear
        case changed
    }

    public var id: UUID? {
        switch self {
        case .empty: nil
        case .localOnly(let id), .established(let id): id
        }
    }

    public enum Action: Equatable, Sendable {
        /// Ready to work. An established household can sync in the background.
        case openLocally
        /// No household row has arrived for the selected zone yet.
        case restore
        /// This device's records must not connect to any remote transport.
        case stayOffline
    }

    public func action(for selected: UUID) throws -> Action {
        if let id, id != selected { throw Failure.changed }
        switch self {
        case .empty: return .restore
        case .localOnly: return .stayOffline
        case .established: return .openLocally
        }
    }
}
