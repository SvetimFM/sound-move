import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct ListedCheckStoreTests {
    private struct Samples: Decodable { let raw: [String: String] }
    private func source(_ key: String = "wa") throws -> String {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { root.deleteLastPathComponent() }
        let data = try Data(contentsOf: root.appendingPathComponent("schemas/vectors/mover-listing.json"))
        let samples = try JSONDecoder().decode(Samples.self, from: data)
        return try #require(samples.raw[key])
    }
    private let name = "Río Example Moving LLC"
    private let number = "HG000719"

    private func start(_ h: SeattleTestMove, carrier: Bool = false) throws -> UUID {
        let terms = MoveTerms(
            vendor: carrier ? "Fictional Cedar" : name, role: carrier ? .broker : .carrier,
            carrier: carrier ? name : nil, identifier: carrier ? "MC 0041230" : number,
            quoteType: .binding, total: nil, deposit: nil, pickup: nil, delivery: nil,
            valuation: .fullValue, cancellationOn: nil, terms: nil, written: true, surveyed: true, cashOnly: false,
            blankFields: false)
        return try h.act(.offer(terms, kind: .estimate, baseline: nil, document: nil))
    }
    private func check(_ h: SeattleTestMove, _ id: UUID, carrier: Bool = false) throws -> CompanyCheckDraft {
        let board = try h.board
        let offer = try #require(board.offers.first { $0.id == id })
        return CompanyCheckDraft(board, offer: offer, subject: carrier ? .carrier : .company)
    }
    private func write(_ h: SeattleTestMove, _ d: CompanyCheckDraft) throws {
        try h.store.saveMoveAction(
            d.action(), moveID: h.moveID, householdID: h.householdID,
            context: h.command(), custody: h.command())
    }

    @Test func noClipboardBlockPhoneOrCarrierPaperEverReachesTheSavedRecord() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let id = try start(h, carrier: true)
        let before = try h.board
        var d = try check(h, id, carrier: true)
        d.carrierPaper = "HG #000719"
        d.offeredPhone = "+1 (206) 555-0138"
        d.authority = .carrierActive
        d.callback = .confirmed
        d.result = .matched
        d.resolve = true
        let text = try source()
        #expect(d.pasteListing(text) == true)
        let selection = try #require(d.listing)
        #expect(d.name.isEmpty && d.number.isEmpty && d.officialPhone.isEmpty)
        #expect(d.authority == .unclear && d.callback == .unanswered && d.result == .unresolved && !d.resolve)
        #expect(d.blocker != nil && d.includeListedPhone)
        #expect(d.listedReview?.fields == "name, registration and office phone")
        #expect(throws: MoveInputError.registration) { try write(h, d) }
        #expect(d.pasteListing("different") == false)
        #expect(d.fillListing(id: UUID()) == nil)
        #expect(d.fillListing(id: selection.id) == 3)
        #expect(d.fillListing(id: selection.id) == nil && d.listing == nil)
        #expect(d.carrierPaper == "HG #000719" && d.name == name && d.number == number)
        #expect(d.offeredPhone == "+1 (206) 555-0138" && d.inquiry.phone == .same)
        #expect(d.comparison.carrierNumberMatched == true)
        #expect(d.result == .unresolved && d.authority == .unclear && d.callback == .unanswered)
        #expect(try h.board.entries.count == before.entries.count)
        try write(h, d)
        let board = try h.board
        #expect(board.entries.count == before.entries.count + 1)
        #expect(board.selected == nil && board.checks[id] == nil && board.charges.isEmpty)
        let event = try #require(board.carrierChecks[id])
        #expect(event.value.registeredName == name && event.value.registration == number)
        #expect(event.value.result == .unresolved && event.value.inquiry?.phone == .same)
        #expect(event.value.carrierNumberMatched == true && event.value.resolvedCheckIds == nil)
        let wire = String(decoding: try HomerJSON.encoder.encode(board.entries), as: UTF8.self).lowercased()
        for marker in [
            "marker two", "example way", "@example.invalid", "555-0138", "2065550138", "555-0119",
            "company contacts", "hg #000719", "brisa example", selection.id.uuidString.lowercased(),
            d.sessionID.uuidString.lowercased(),
        ] {
            #expect(!wire.contains(marker))
        }
        let fresh = try check(h, id, carrier: true)
        #expect(fresh.listing == nil && fresh.name.isEmpty && fresh.number.isEmpty && fresh.carrierPaper.isEmpty)
        #expect(fresh.offeredPhone.isEmpty && fresh.officialPhone.isEmpty)
        #expect(fresh.sessionID != d.sessionID)
        var noNumbers = fresh
        noNumbers.pasteListing(text)
        #expect(noNumbers.listedReview?.fields == "name and registration")
        let copy = try #require(noNumbers.listing)
        noNumbers.includeListedPhone = true
        #expect(noNumbers.fillListing(id: copy.id) == 3)
        #expect(noNumbers.filledNotice(3).contains("own document"))
        #expect(noNumbers.filledNotice(3).contains("Enter the phone on the offer"))
        #expect(noNumbers.incompletePhone && noNumbers.blocker != nil)
        noNumbers.offeredPhone = "2065550138"
        #expect(!noNumbers.incompletePhone)
        #expect(!noNumbers.filledNotice(3).contains("Enter the phone"))
    }

    @Test func doNotSuppressAnAdverseReadingWithAnotherPasteOrEdit() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let id = try start(h)
        var d = try check(h, id)
        let valid = try source()
        let blocked = valid.replacingOccurrences(of: "(207)|Active", with: "(207)|Inactive")
        d.name = "RÍO  Example Moving LLC"
        d.result = .discrepancy
        d.authority = .restricted
        d.callback = .denied
        #expect(d.pasteListing(blocked) == true)
        let old = try #require(d.listing)
        #expect(d.listedReview?.stop == .inactive)
        #expect(d.pasteListing(valid) == false)
        #expect(d.listedReview?.stop == .inactive)
        #expect(d.fillListing(id: old.id) == nil && d.number.isEmpty)
        #expect(d.discardListing(id: UUID()) == false)
        #expect(d.discardListing(id: old.id) == true)
        #expect(d.pasteListing(valid) == true)
        let next = try #require(d.listing)
        #expect(d.fillListing(id: old.id) == nil)
        d.number = "HG00719"
        #expect(d.fillListing(id: next.id) == nil)
        #expect(d.number == "HG00719" && d.listedReview?.stop == .number)
        d.number = ""
        #expect(d.fillListing(id: next.id) == 1)
        #expect(d.name == "RÍO  Example Moving LLC" && d.number == number)
        #expect(d.officialPhone.isEmpty && d.offeredPhone.isEmpty)
        #expect(d.result == .discrepancy && d.callback == .denied && d.authority == .restricted)
        try write(h, d)
        let saved = try #require(try h.board.checks[id])
        #expect(saved.value.inquiry?.callback == .denied && saved.value.result == .discrepancy)
    }

    @Test func disputedPayeeStillNeedsAnExplicitRecheckAndAnyEditReopensIt() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let id = try start(h)
        let prior = try h.act(
            .check(
                id, .discrepancy, name: name, number: number,
                inquiry: .init(authority: .carrierActive, phone: .same, callback: .denied)))
        var d = try check(h, id)
        let text = try source()
        d.offeredPhone = "206-555-0181"
        #expect(d.pasteListing(text) == true)
        let candidate = try #require(d.listing)
        #expect(d.listedReview?.notes.contains(.different) == true)
        d.includeListedPhone = false
        #expect(d.fillListing(id: candidate.id) == nil)
        d.includeListedPhone = true
        #expect(d.fillListing(id: candidate.id) == 3)
        #expect(d.inquiry.phone == .different && d.offeredPhone == "206-555-0181")
        d.result = .matched
        d.authority = .carrierActive
        d.callback = .confirmed
        d.resolve = true
        #expect(d.blocker != nil)
        d.resolve = false
        try write(h, d)
        let evidence = try #require(try h.board.checks[id])
        #expect(evidence.value.inquiry?.phone == .different && evidence.value.result == .discrepancy)
        #expect(evidence.value.resolvedCheckIds == nil)
        var retry = try check(h, id)
        #expect(retry.snapshot.concerns.count == 2)
        retry.offeredPhone = "206-555-0138"
        #expect(retry.pasteListing(text) == true)
        let second = try #require(retry.listing)
        #expect(retry.fillListing(id: second.id) == 3)
        retry.result = .matched
        retry.authority = .carrierActive
        retry.resolve = true
        #expect(retry.blocker != nil)
        retry.callback = .confirmed
        #expect(!retry.resolve)
        retry.resolve = true
        #expect(retry.blocker == nil)
        retry.number = "HG000720"
        retry.number = number
        #expect(
            retry.authority == .unclear && retry.callback == .unanswered && retry.result == .unresolved
                && !retry.resolve)
        retry.authority = .carrierActive
        retry.result = .matched
        retry.callback = .confirmed
        retry.resolve = true
        try write(h, retry)
        let current = try #require(try h.board.checks[id])
        #expect(Set(current.value.resolvedCheckIds ?? []) == Set([prior, evidence.id]))
        let next = try check(h, id)
        #expect(next.snapshot.concerns.isEmpty)
    }

    @Test func reviewSurvivesAChairButNotALateCheckAddressRoundTripOrDeletion() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let id = try start(h)
        func preview() throws -> CompanyCheckDraft {
            var d = try check(h, id)
            let copy = try source()
            #expect(d.pasteListing(copy) == true)
            let row = try #require(d.listing)
            #expect(d.fillListing(id: row.id) == 2)
            return d
        }
        let initial = try preview()
        try h.add("Chair")
        let packed = try h.board
        #expect(initial.isCurrent(on: packed))
        try write(h, initial)
        let pending = try preview()
        try h.act(.check(id, .discrepancy, name: name, number: number))
        let corrected = try h.board
        #expect(!pending.isCurrent(on: corrected))
        #expect(throws: MoveInputError.reference) { try write(h, pending) }
        let stale = try preview()
        let destination = try #require(try h.board.destination)
        let changed = try MoveAddress.locality(city: "Portland", state: "OR")
        try h.store.append([try Commands.setAddress(for: destination, address: changed, context: h.command())])
        #expect(throws: MoveInputError.reference) { try write(h, stale) }
        try h.store.append([
            try Commands.setAddress(for: destination, address: destination.address, context: h.command())
        ])
        #expect(try h.board.route == .washington)
        let restored = try h.board
        #expect(!stale.isCurrent(on: restored))
        #expect(throws: MoveInputError.reference) { try write(h, stale) }
        let deleted = try preview()
        try h.act(.delete(id))
        #expect(throws: MoveInputError.reference) { try write(h, deleted) }
    }
}
