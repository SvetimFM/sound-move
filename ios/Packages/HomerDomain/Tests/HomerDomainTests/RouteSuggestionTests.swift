import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct RouteSuggestionTests {
    private struct Row: Decodable {
        let fromCity, fromState, toCity, toState: String
        let pair: [String]?
        let direct: [String]?
        let route: String?
    }

    @Test func completeCityPairsRequireASeparateDecision() throws {
        let cases = try VectorFixtures.decode([Row].self, fromVector: "setup-routes.json")
        #expect(cases.count >= 125)
        for (index, r) in cases.enumerated() {
            let pair = RouteSuggestion(from: r.fromCity, state: r.fromState, to: r.toCity, destinationState: r.toState)
            let suggested = pair.map { [$0.from.city, $0.from.state, $0.to.city, $0.to.state] }
            #expect(suggested == r.pair, "suggestion \(index)")
            let a = try? MoveAddress.locality(city: r.fromCity, state: r.fromState)
            let b = try? MoveAddress.locality(city: r.toCity, state: r.toState)
            if let direct = r.direct {
                #expect([a?.city, a?.region, b?.city, b?.region] == direct, "direct \(index)")
            } else {
                #expect(a == nil || b == nil, "direct \(index)")
            }
            let stops: MoveRoute?
            if let pair {
                #expect(a == nil)
                stops = try .init(from: pair.from.address(), to: pair.to.address())
            } else if a != nil && b != nil {
                stops = .init(from: a, to: b)
            } else {
                stops = nil
            }
            let key: String? =
                switch stops {
                case .unknown: "unknown"
                case .washington: "washington"
                case .interstate: "interstate"
                case .otherState: "state"
                case nil: nil
                }
            #expect(key == r.route, "route \(index)")
        }
    }
}
