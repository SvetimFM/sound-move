import Foundation

/// Two fixed references, even with no route. Nothing from a seller or an
/// inbound file is used to construct a URL. Endpoints are only an ordering hint.
public struct TruckLine: Hashable, Identifiable, Sendable {
    public let id: TruckGuide.Phrase
    public let name: TruckGuide.Phrase
    public let hours: TruckGuide.Phrase
    public let clock: TruckGuide.Phrase
    public let number: String
    public let forRoute: Bool

    public var call: URL? { URL(string: "tel:" + number) }

    public static func both(for route: MoveRoute? = nil) -> [Self] {
        let state = Self(
            id: .washington, name: .waName, hours: .waHours, clock: .waClock,
            number: TruckGuide.washington, forRoute: route == .washington)
        let federal = Self(
            id: .interstate, name: .federalName, hours: .federalHours, clock: .federalClock,
            number: TruckGuide.interstate, forRoute: route == .interstate)
        return federal.forRoute ? [federal, state] : [state, federal]
    }
}
