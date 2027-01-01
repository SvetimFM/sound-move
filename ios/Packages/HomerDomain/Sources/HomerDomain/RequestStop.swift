import Foundation
import HomerContracts

/// A quick request can reuse reviewed city and state details without
/// acquiring an unfinished street address, building notes or coordinates.
public struct RequestStop: Sendable, Equatable {
    public let city: String
    public let state: String
    public let omitted: Bool

    public init(city: String, state: String) {
        if let valid = try? MoveAddress.locality(city: city, state: state) {
            self.city = valid.city
            self.state = valid.region
            omitted = false
        } else {
            // Don't hide a conflict by picking one of two different states.
            self.city = ""
            self.state = city.contains(",") ? "" : MoveRoute.stateCode(state) ?? ""
            omitted = true
        }
    }

    public init(reviewed address: Address?) {
        if let address, address.country == "US" {
            self.init(city: address.city, state: address.region)
        } else {
            self.init(omitted: true)
        }
    }

    private init(omitted: Bool) {
        city = ""
        state = ""
        self.omitted = omitted
    }

    public var label: String {
        let parts = [city, state].filter { !$0.isEmpty }
        return parts.isEmpty ? "Open" : parts.joined(separator: ", ")
    }

    public func address() throws -> Address { try MoveAddress.locality(city: city, state: state) }
}

extension MoveBoard {
    /// An open demand outranks routine planning even if a move already has
    /// belongings or a selected provider. Submitted issues stay in follow-up.
    public var firstRequest: Charge? {
        guard stage == .planning, pendingRelease == nil else { return nil }
        return charges.last {
            $0.value.kind == .extraRequested && (issues[$0.id]?.value.state ?? .open) == .open
        }
    }
}
