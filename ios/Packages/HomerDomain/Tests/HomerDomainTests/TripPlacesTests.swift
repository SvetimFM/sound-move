import Foundation
import HomerContracts
import HomerDomain
import Testing

@Suite struct TripPlacesTests {
    private func home(
        _ line: String = "456 NW 45th St", _ town: String = "Seattle", _ area: String = "WA", _ nation: String = "US"
    ) -> Address {
        Address(
            line1: line, line2: "Apartment 12C", city: town, region: area, postalCode: "98103",
            country: nation, latitude: 47.6687, longitude: -122.39)
    }

    @Test func searchOnlyUsesReviewedFieldsAndNeverTheUnitOrAnOldPin() throws {
        let first = home()
        let last = home("15 King's Place", "Portland", "Oregon")
        let pair = try #require(TripPlaces(origin: first, destination: last))
        #expect(pair.hasDistinctStops && !pair.useStreets)
        #expect(pair.from.query == "Seattle, WA, USA")
        #expect(pair.to.query == "Portland, OR, USA")
        let full = try #require(TripPlaces(origin: first, destination: last, useStreets: true))
        #expect(full.from.query == "456 NW 45th St, Seattle, WA, USA")
        #expect(full.to.query == "15 King's Place, Portland, OR, USA")
        var manual = PostalEntry(first)
        #expect(manual.mapQuery == full.from.query)
        manual.unit = "Call 206-555-1234, gate 8888"
        manual.postal = "94944"
        #expect(manual.mapQuery == full.from.query)
        manual.street = "12345 126th Ave NE"
        #expect(manual.mapQuery == "12345 126th Ave NE, Seattle, WA, USA")
        manual.city = "Vancouver"
        manual.state = "BC"
        manual.country = "CA"
        #expect(manual.mapQuery == "12345 126th Ave NE, Vancouver, BC, CA")
    }

    @Test func incompleteAmbiguousPrivateOrContactQueriesRequireManualReview() throws {
        for line in [
            "", "No number", "15 Lake Rd #22", "22 Pine St Ste 4", "22 Pine St Apt.2", "22 Pine St aptD2",
            "456 N 1st St, U2", "456 N 1st St 511", "22 Pine St. Bldg B", "1 Pine St intercom 9090",
            "22 Pine St Unit10", "22 Pine Rd 2065550101", "33B Test Way, apt. 5", "42 Lake St correo",
            "42 Lake St email", "42 Lake St alex@example.com", "100 South St example.org", "33 Aquí St pin",
            "84 Queen Ave portería", "125 SW Lake Ave teléfono", "1 Name St\n1",
            "12 Main Ave\u{2060}NE", "47.22222 -122.65432", "22 Test Ave, Seattle",
        ] {
            #expect(TripPlaces(origin: home(line), destination: home(), useStreets: true) == nil, "\(line)")
            #expect(PostalEntry(home(line)).mapQuery == nil, "\(line)")
        }
        for bad in [
            nil, home("3 Pine St", ""), home("1 A St", "Seattle 98107"), home("1 A St", "Seattle", ""),
            home("1 A St", "Seattle", "WA", "ZZ"), home("1 A St", "Seattle", "WA", "CA"),
            home("1 A St", "42 South Ave"), home("1 A St", "seattle.test"), home("1 A St", "Keypad"),
            home("1 A St", "City Gate"), home("1 A St", "Unit One"),
        ] {
            #expect(TripPlaces(origin: bad, destination: home()) == nil)
            #expect(TripPlaces(origin: home(), destination: bad, useStreets: true) == nil)
        }
        let same = try #require(TripPlaces(origin: home(), destination: home("21 North St", "SEATTLE", "Washington")))
        #expect(!same.hasDistinctStops)
        let building = try #require(TripPlaces(origin: home(), destination: home("456 NW 45TH ST."), useStreets: true))
        #expect(!building.hasDistinctStops)
        let streets = try #require(TripPlaces(origin: home(), destination: home("21 North St"), useStreets: true))
        #expect(streets.hasDistinctStops)
    }

    @Test func checkPinAgainstCountryCityStateAndNumberBeforeHumanConfirmation() throws {
        let full = try #require(TripPlaces(origin: home(), destination: home("98 S 1st St"), useStreets: true))
        #expect(full.from.consistent(with: PostalEntry(home("456 Northwest 45th Street", "SEATTLE", "Washington"))))
        #expect(!full.from.consistent(with: PostalEntry(home("4569 Northwest 45th Street"))))
        #expect(!full.from.consistent(with: PostalEntry(home("45 Northwest 45th Street"))))
        #expect(!full.from.consistent(with: PostalEntry(home("456 North St", "Seattle", "OR"))))
        #expect(!full.from.consistent(with: PostalEntry(home("456 North St", "Seattle", "WA", "CA"))))
        #expect(!full.from.consistent(with: PostalEntry(home("456 North St", "Bellevue"))))
        #expect(!full.from.consistent(with: PostalEntry(home("456 North St", "Seattle", ""))))
        let city = try #require(TripPlaces(origin: home(), destination: home("", "Tacoma")))
        #expect(city.from.consistent(with: PostalEntry(home(""))))
        #expect(!city.from.consistent(with: PostalEntry(home("", "SeaTac"))))
    }

    @Test func concurrentRequestsCannotCompleteAfterAReplacementChangeOrDismissal() throws {
        let places = try #require(TripPlaces(origin: home(), destination: home("", "Tacoma")))
        let changed = try #require(TripPlaces(origin: home(), destination: home("", "Renton")))
        let same = try #require(TripPlaces(origin: home(), destination: home()))
        let car = try CarRoutes([(meters: 55, seconds: 30, tolls: false)])
        var flow = TripLookup()
        let duplicate = flow.start(same)
        #expect(duplicate == nil)
        let previous = flow.start(places)
        let old = try #require(previous)
        let second = flow.start(places)
        let current = try #require(second)
        #expect(flow.isFinding(current) && !flow.isFinding(old))
        let lateFailure = flow.fail(old)
        let lateAnswer = flow.found(old)
        #expect(!lateFailure && !lateAnswer)
        let early = flow.route(places, checked: true)
        #expect(early == nil)
        let match = flow.found(current)
        #expect(!flow.isFinding(current))
        let repeated = flow.found(current)
        #expect(match && !repeated)
        let wrong = flow.route(changed, checked: true)
        let unchecked = flow.route(places, checked: false)
        #expect(wrong == nil && unchecked == nil)
        let valid = flow.route(places, checked: true)
        let first = try #require(valid)
        let again = flow.route(places, checked: true)
        let wrongKey = flow.received(current, result: car)
        #expect(again == nil && !wrongKey)
        flow.cancel()
        let stale = flow.received(first, result: car)
        #expect(!stale && flow.stage == .idle && flow.places == nil)
        let alternative = flow.start(changed)
        let next = try #require(alternative)
        let chosen = flow.found(next)
        #expect(chosen)
        let authorized = flow.route(changed, checked: true)
        let key = try #require(authorized)
        let staleFailure = flow.fail(first)
        let received = flow.received(key, result: car)
        #expect(!staleFailure && received)
        #expect(flow.stage == .showing && flow.answer == car)
        let failedAgain = flow.fail(key)
        #expect(!failedAgain)
        let newRequest = flow.start(places)
        let later = try #require(newRequest)
        #expect(flow.answer == nil)
        let didFail = flow.fail(later)
        #expect(didFail)
        #expect(flow == TripLookup())
    }
}
