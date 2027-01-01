import Foundation
import HomerContracts

/// The complete outbound text, constructed before any Maps request.
/// Excludes apartment, postal code, live location and historical coordinates.
/// This is a pair of public city names unless the resident chooses streets.
public struct TripPlaces: Equatable, Sendable {
    public struct Stop: Equatable, Sendable {
        public let city: String
        public let state: String
        public let street: String?
        public var query: String {
            [street, city, state, "USA"].compactMap { $0 }.joined(separator: ", ")
        }
        init?(_ address: Address?, useStreet: Bool) {
            guard let address, address.country == "US", let state = MoveRoute.stateCode(address.region),
                MoveTextPrivacy.city(address.city)
            else { return nil }
            city = address.city
            self.state = state
            if useStreet {
                guard let checked = PostalEntry.searchStreet(address.line1) else { return nil }
                street = checked
            } else {
                street = nil
            }
            guard PostalEntry.permittedSearch(query) == query else { return nil }
        }

        /// An address hint can be incomplete. Never silently route to a
        /// different city, state, house number or country. The user still
        /// reviews the name and location of each eligible result.
        public func consistent(with hint: PostalEntry) -> Bool {
            guard hint.country == "US", MoveRoute.stateCode(hint.state) == state,
                Self.fold(hint.city) == Self.fold(city)
            else { return false }
            if let street {
                let number = street.prefix(while: \.isNumber)
                guard !number.isEmpty, hint.street.prefix(while: \.isNumber) == number else { return false }
            }
            return true
        }

        fileprivate static func fold(_ text: String) -> String {
            text.folding(
                options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                locale: Locale(identifier: "en_US_POSIX")
            )
            .filter { $0.isLetter || $0.isNumber }
        }
    }
    public let from: Stop
    public let to: Stop
    public let useStreets: Bool
    public var hasDistinctStops: Bool { Stop.fold(from.query) != Stop.fold(to.query) }

    public init?(origin: Address?, destination: Address?, useStreets: Bool = false) {
        guard let a = Stop(origin, useStreet: useStreets), let b = Stop(destination, useStreet: useStreets)
        else { return nil }
        from = a
        to = b
        self.useStreets = useStreets
    }
    public init?(_ board: MoveBoard, useStreets: Bool = false) {
        self.init(origin: board.origin?.address, destination: board.destination?.address, useStreets: useStreets)
    }
}

/// Request identity is per action, even if someone searches for the same
/// places twice. No previous completion can complete a new request.
public struct TripLookup: Equatable, Sendable {
    public enum Stage: Equatable, Sendable { case idle, finding, selecting, routing, showing }
    public private(set) var stage = Stage.idle
    public private(set) var places: TripPlaces?
    private var active: UUID?
    public private(set) var answer: CarRoutes?
    public init() {}
    public mutating func start(_ input: TripPlaces) -> UUID? {
        cancel()
        guard input.hasDistinctStops else { return nil }
        places = input
        return begin(.finding)
    }
    public func isFinding(_ key: UUID) -> Bool { active == key && stage == .finding }
    public mutating func found(_ key: UUID) -> Bool {
        guard active == key, stage == .finding else { return false }
        stage = .selecting
        active = nil
        return true
    }
    public mutating func route(_ current: TripPlaces, checked: Bool) -> UUID? {
        guard current == places, stage == .selecting, checked else { return nil }
        return begin(.routing)
    }
    public mutating func received(_ key: UUID, result: CarRoutes) -> Bool {
        guard key == active, stage == .routing else { return false }
        stage = .showing
        active = nil
        answer = result
        return true
    }
    public mutating func fail(_ key: UUID) -> Bool {
        guard key == active else { return false }
        cancel()
        return true
    }
    public mutating func cancel() { self = .init() }
    private mutating func begin(_ state: Stage) -> UUID {
        stage = state
        let key = UUID()
        active = key
        return key
    }
}
