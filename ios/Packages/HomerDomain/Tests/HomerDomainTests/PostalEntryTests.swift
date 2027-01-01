import Foundation
import HomerContracts
import HomerDomain
import Testing

@Suite struct PostalEntryTests {
    @Test func countryOrStateCanBeAbsentInLocalizedSearchResults() throws {
        let other = PostalEntry(street: "123 Sample Road", city: "Vancouver", country: "CA",
            context: "Vancouver, BC", fullAddress: "123 Sample Road\nVancouver, BC V6B 1A1", latitude: nil, longitude: nil)
        let entered = try other.reviewed()
        #expect(entered.country == "CA" && entered.region == "")
        let partial = PostalEntry(street: "3 Example Place", city: "Tacoma", country: nil,
            context: "Tacoma, WA", fullAddress: nil, latitude: 47, longitude: -122)
        #expect(throws: MoveAddressError.address) { try partial.reviewed() }
        let noState = PostalEntry(street: "5 Pacific Way", city: "Seattle", country: "US",
            context: "Seattle", fullAddress: "5 Pacific Way\nSeattle", latitude: nil, longitude: nil)
        #expect(noState.state.isEmpty && noState.postal.isEmpty)
        #expect(throws: MoveAddressError.state) { try noState.reviewed() }
        let conflict = PostalEntry(street: "4 Test Place", city: "Portland", country: "US", context: "Portland, ME",
                                   fullAddress: "Portland, OR 97202", latitude: nil, longitude: nil)
        #expect(conflict.state.isEmpty && conflict.postal.isEmpty)
        #expect(throws: MoveAddressError.state) { try conflict.reviewed() }
    }

    @Test func editsNeverLeaveOldCoordinatesOnANewStreet() throws {
        var entry = PostalEntry(street: " 22 Sample Way ", city: "Seattle", country: "us",
            context: "Seattle, Washington", fullAddress: "22 Sample Way\nSeattle, WA 98101-4412", latitude: 47.11, longitude: -122.33)
        entry.unit = " Suite 12 "
        let result = try entry.reviewed()
        #expect(result.region == "WA" && result.city == "Seattle")
        #expect(result.postalCode == "98101-4412" && result.line2 == "Suite 12")
        #expect(result.latitude == 47.11 && result.longitude == -122.33)
        entry.street = "9 Fictional Way"
        let corrected = try entry.reviewed()
        #expect(corrected.latitude == nil && corrected.longitude == nil)
        entry.postal = "98A"
        #expect(throws: MoveAddressError.address) { try entry.reviewed() }
        entry.postal = ""
        entry.unit = "Gate code: 4412"
        #expect(throws: MoveAddressError.address) { try entry.reviewed() }
    }

    @Test func cityStatePasteIsExplicitAndConflictsNeedCorrection() throws {
        let a = try MoveAddress.locality(city: "Seattle, WA")
        let b = try MoveAddress.locality(city: "Bellevue, Washington", state: "wa")
        let c = try MoveAddress.locality(city: "Washington, D.C.")
        #expect(a.city == "Seattle" && a.region == "WA")
        #expect(MoveRoute(from: a, to: b) == .washington)
        #expect(MoveRoute(from: a, to: c) == .interstate)
        #expect(throws: MoveAddressError.state) { try MoveAddress.locality(city: "Seattle, WA", state: "OR") }
        #expect(throws: MoveAddressError.city) { try MoveAddress.locality(city: "Seattle 98103") }
        #expect(try MoveAddress.locality(city: "Portland").country == "ZZ")
        #expect(try MoveAddress.locality(city: "St. Louis", state: "Missouri").region == "MO")
    }

    @Test func noCodeOrUnitDetailsReachTheAutocompleteQuery() {
        for query in ["91 Example St, access 4455", "gate pin 331", "Door: 4", "Lockbox ５１４４",
                      "31 Example Pl Apt 14", "21 Sample Way #10", "parking code 1243", "Unit 9",
                      "47.6581, -122.3008", "a\u{202e}b", "one\ntwo", "address@example.com"] {
            #expect(PostalEntry.permittedSearch(query) == nil)
        }
        #expect(PostalEntry.permittedSearch("  8 Western Ave, Seattle WA ") == "8 Western Ave, Seattle WA")
    }
}
