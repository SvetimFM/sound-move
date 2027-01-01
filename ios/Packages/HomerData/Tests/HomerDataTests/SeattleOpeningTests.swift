import Foundation
import HomerContracts
import HomerDomain
import Testing
@testable import HomerData

@Suite struct SeattleOpeningTests {
    let clock = HLCGenerator()
    let device = UUID()
    func next() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }

    @Test func urgentHelpReusesOnlyReviewedCitiesAndStatesAndIgnoresPrivateDrafts() throws {
        let home = Address(line1: "419 Fictional Lane", line2: "Apt P", city: "Seattle", region: "Washington",
                           postalCode: "98107", country: "US", latitude: 47.6, longitude: -122.3)
        let from = RequestStop(reviewed: home)
        #expect(!from.omitted && from.label == "Seattle, WA")
        let incomplete = RequestStop(reviewed: nil)
        #expect(incomplete.omitted && incomplete.label == "Open")
        let conflict = RequestStop(city: "Portland, OR", state: "WA")
        #expect(conflict.omitted && conflict.label == "Open")
        let other = RequestStop(city: "Unit 8 · gate code 2300", state: "Oregon")
        #expect(other.omitted && other.label == "OR")
        #expect(RequestStop(city: "Seattle", state: "??").omitted)
        #expect(RequestStop(city: "Tacoma, WA", state: "").label == "Tacoma, WA")
        let foreign = Address(line1: "", line2: nil, city: "Vancouver", region: "WA",
                              postalCode: "", country: "CA", latitude: nil, longitude: nil)
        #expect(RequestStop(reviewed: foreign).label == "Open")
        let store = try HouseholdStore()
        let h = try Commands.createHousehold(context: next())
        try store.append(h)
        let opening = try MoveOpening(household: h[0].householdId, origin: from.address(), destination: other.address(),
            date: nil, start: .extra(.init(amountCents: 240055, currency: "USD"), reason: nil), context: next())
        let data = String(decoding: try JSONEncoder().encode(opening.events), as: UTF8.self)
        for privateValue in ["Fictional", "Apt P", "\"98107\"", "-122.3", "47.6", "Unit 8", "gate code"] {
            #expect(!data.contains(privateValue))
        }
        try store.saveOpening(opening)
        try store.saveOpening(opening)
        let board = try #require(try store.moveBoard(id: opening.id))
        let charge = try #require(board.firstRequest)
        #expect(board.charges.count == 1)
        #expect(board.route == .interstate)
        #expect(board.nextStep(today: .civil(Date())).title.contains("2,400.55"))
        #expect(board.itemizationRequest(charge).contains("2,400.55"))
        #expect(MoveBalance(board).paidCents == 0)
        #expect(try store.eventCount() == 5)
    }

    @Test func staleOpeningCannotLeaveAnOrphanHomeOrAReceipt() throws {
        let store = try HouseholdStore()
        let original = try Commands.createHousehold(context: next())
        try store.append(original)
        let stale = try MoveOpening(household: UUID(), origin: MoveAddress.locality(), destination: MoveAddress.locality(),
            date: nil, start: .extra(.init(amountCents: 123, currency: "USD"), reason: nil), context: next())
        #expect(throws: MoveInputError.reference) { try store.saveOpening(stale) }
        #expect(try store.homes().isEmpty)
        #expect(try store.moves().isEmpty)
        #expect(try store.eventCount() == 1)
    }

    @Test func chargeAtTheTruckNeedsNoDateAddressOrAgreement() throws {
        let household = try Commands.createHousehold(context: next())
        let store = try HouseholdStore()
        let context = next()
        let h = household[0].streamId
        func make(_ note: String? = nil, amount: Int = 240000) throws -> MoveOpening {
            try MoveOpening(household: h, origin: MoveAddress.locality(), destination: MoveAddress.locality(), date: nil,
                start: .extra(.init(amountCents: amount, currency: "USD"), reason: note), context: context)
        }
        #expect(throws: MoveInputError.noAmount) { try make(amount: 0) }
        #expect(throws: MoveInputError.access) { try make("Door code is 4477") }
        let fresh = try make()
        #expect(fresh.events.count == 4)
        #expect(Set(fresh.events.map(\.id)).count == 4)
        #expect(Set(fresh.events.map(\.hlc)).count == 4)
        try store.append(household + fresh.events)
        try store.append(make().events)
        #expect(try store.moves().count == 1)
        #expect(try store.homes().count == 2)
        let b = try #require(try store.moveBoard(id: fresh.id))
        #expect(b.charges.count == 1)
        #expect(b.plan == nil && b.pickup == nil && b.delivery == nil)
        #expect(b.route == .unknown && b.route.phone == nil)
        #expect(b.nextStep(today: .civil(Date())).destination == .money)
        #expect(b.charges.first?.occurredAt == context.occurredAt || abs((b.charges.first?.occurredAt.timeIntervalSince(context.occurredAt) ?? 1)) < 0.001)
        #expect(MoveBalance(b).requestedCents == 240000)
        #expect(MoveBalance(b).paidCents == 0)
        #expect(MoveBalance(b).differenceCents == nil)
        #expect(b.openIncidents.count == 1)
        #expect(b.schedule(today: .civil(Date())).allSatisfy { $0.due == nil && $0.link == nil })
    }

    @Test func routeCorrectionUpdatesTheSameHomesAndSurvivesUnorderedSync() throws {
        let household = try Commands.createHousehold(context: next())
        let h = household[0].streamId
        let store = try HouseholdStore()
        let from = try MoveAddress.locality(city: " Seattle ", state: "wa")
        let to = try MoveAddress.locality(city: "Bellevue", state: "WA")
        let day = CalendarDate(year: 2027, month: 3, day: 15)
        let window = DateWindow(earliestOn: day, latestOn: day, flexibility: .flexible)
        let start = try MoveOpening(household: h, origin: from, destination: to, date: window, start: .reviewMover, context: next())
        try store.append(household + start.events)
        let b = try #require(try store.moveBoard(id: start.id))
        #expect(b.nextStep(today: day.shifted(-2)).destination == .movers)
        #expect(b.route == .washington && b.route.source == .waUtc)
        #expect(b.origin?.address.city == "Seattle")
        let tasks = b.schedule(today: day)
        #expect(tasks.contains { $0.link == MoveRoute.kingCountyReuse && $0.id == "reuse" })
        #expect(tasks.contains { $0.link == MoveRoute.seattleUtilities })
        #expect(tasks.contains { $0.link == MoveRoute.mailForwarding && $0.due == day.shifted(-14) })
        let mail = try #require(tasks.first { $0.id == MailReminder.task })
        #expect(mail.link == MailWords.Phrase.forwardSite.url)
        #expect(mail.mail == MailReminder(b))
        let size = try Commands.setHomeSize(householdId: h, homeId: b.move.destinationHomeId, bedrooms: 2,
            floorArea: .init(lowSqFt: 700, highSqFt: 900, confidence: 0.5, method: "estimate"),
            hasGarage: false, hasBasement: false, hasStorageUnit: false, context: next())
        let new = try MoveAddress.locality(city: "Chicago", state: "IL")
        let updates = try b.changeRoute(from: from, to: new, wasOrigin: from, wasDestination: to, context: next())
        #expect(updates.count == 1)
        try store.append(size + updates)
        let updated = try #require(try store.moveBoard(id: start.id))
        #expect(updated.destination?.size?.bedrooms == 2)
        #expect(updated.destination?.address.city == "Chicago")
        #expect(updated.route == .interstate && updated.route.source == .fmcsa)
        #expect(updated.move.originHomeId == b.move.originHomeId)
        #expect(updated.move.destinationHomeId == b.move.destinationHomeId)
        #expect(try store.homes().count == 2)
        #expect(throws: MoveInputError.reference) {
            try updated.changeRoute(from: from, to: new, wasOrigin: from, wasDestination: to, context: next())
        }
        #expect(try updated.changeRoute(from: from, to: new, wasOrigin: from, wasDestination: new, context: next()).isEmpty)
        let events = household + start.events + size + updates
        let replay = try HouseholdStore()
        try replay.append(Array(events.reversed()))
        let copy = try #require(try replay.moveBoard(id: start.id))
        #expect(copy.destination == updated.destination)
        #expect(copy.route == updated.route)
        #expect(HouseholdSummaryBuilder.build(householdId: h, from: Array(events.reversed())).destinationCity == "Chicago")
    }

    @Test func localityEntryHasNoGeocodingOrGuessAboutAnUnknownRoute() throws {
        let a = try MoveAddress.locality(city: "Seattle", state: "WA")
        let b = try MoveAddress.locality(city: "Portland")
        #expect(a.latitude == nil && a.longitude == nil)
        #expect(a.line1.isEmpty && b.country == "ZZ")
        #expect(MoveRoute(from: a, to: b) == .unknown)
        #expect(throws: MoveAddressError.state) { try MoveAddress.locality(city: "London", state: "XX") }
        #expect(throws: MoveAddressError.city) { try MoveAddress.locality(city: "123 Pine St", state: "WA") }
        let unsafe = Address(line1: "Example St. Door code １９７６", line2: nil, city: "Seattle", region: "WA",
                             postalCode: "", country: "US", latitude: nil, longitude: nil)
        #expect(throws: MoveAddressError.address) { try MoveAddress.validate(unsafe) }
    }
}
