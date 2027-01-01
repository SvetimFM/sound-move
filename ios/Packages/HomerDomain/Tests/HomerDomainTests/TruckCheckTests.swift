import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private struct TruckExample: Decodable {
    let label: String
    let route: String?
    let vehicle: String?
    let fields: [String]?
    let changes: [String]?
    let independent: Bool?
    let changeAfter: String?
    let office: String?
    let pairs: [String]?
    let issues: [String]?
    let next: String
    let script: String?
    let noNote: Bool?
}

@Suite struct TruckCheckTests {
    private typealias Word = TruckCheck.Word
    private let move = MoveProjection(
        id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(), dateWindow: nil,
        captureIntent: nil)
    private var board: MoveBoard { .init(move: move) }

    @Test func sharedVehicleOfficeAndPaymentComparisons() throws {
        let rows = try VectorFixtures.decode([TruckExample].self, fromVector: "truck-checks.json")
        #expect(rows.count == 32)
        for c in rows {
            for privateMove in [false, true] {
                var d = TruckCheck(board: privateMove ? board : nil)
                var i = d.input
                i.vehicle = try #require(Word(rawValue: c.vehicle ?? "notSeen"))
                i.route = try #require(Word(rawValue: c.route ?? "unknown"))
                i.changes = Set(try (c.changes ?? []).map { try #require(Word(rawValue: $0)) })
                if let fields = c.fields {
                    #expect(fields.count == TruckWords.fields.count)
                    for (key, value) in zip(TruckWords.fields, fields) { i[key] = value }
                }
                let accepted = d.update(i)
                #expect(accepted, "\(c.label)")
                d.confirmSource(c.independent == true)
                if let earlier = c.changeAfter { d.answer(try #require(Word(rawValue: earlier))) }
                d.answer(try #require(Word(rawValue: c.office ?? "pending")))
                let r = d.result
                #expect(r.actions.first?.rawValue == c.next, "\(c.label)")
                #expect((1...3).contains(r.actions.count))
                if i.vehicle == .ownRental { #expect(!(r.actions + r.remaining).contains(.checkCompany)) }
                #expect(r.script.rawValue == (c.script ?? "script"))
                if let pairs = c.pairs { #expect(r.pairs.map(\.rawValue) == pairs, "\(c.label)") }
                #expect(r.issues.map(\.rawValue) == (c.issues ?? []), "\(c.label)")
                #expect(r.canNote == (privateMove && c.noNote != true), "\(c.label)")
                for spanish in [false, true] {
                    let note = d.note(spanish: spanish)
                    let words = TruckWords(spanish: spanish)
                    #expect((note != nil) == r.canNote)
                    #expect((note?.detail.utf16.count ?? 0) <= 500)
                    for phrase in [words[r.script], note?.detail ?? ""] {
                        for secret in [
                            "Fictional", "VX-", "123456", "PINE", "111", "490013", "206555", "@", "https://", "HG-",
                        ] {
                            #expect(!phrase.contains(secret))
                        }
                    }
                }
            }
        }
    }

    @Test func doNotPutASellerOrAnUnknownNumberOnATruck() {
        typealias R = TruckCheck.Reference
        let carrier = R(vendor: "Fictional Fir", role: .carrier, identifier: "USDOT 20550")
        #expect(carrier.paperName == "Fictional Fir" && carrier.paperRegistration == "USDOT 20550")
        for id in ["ME-123", "MC 3141", "DOT123", "44102", "USDOT 0000", "2065550111", "HG-12", "https://test.invalid"]
        {
            #expect(R(vendor: "Fir", role: .carrier, identifier: id).paperRegistration.isEmpty)
        }
        for role in [VendorRole.broker, .unknown] {
            let r = R(vendor: "Broker", role: role, identifier: "USDOT 125")
            #expect(r.paperName.isEmpty && r.paperRegistration.isEmpty && r.hint == .roleGap)
            let named = R(vendor: "Broker", role: role, carrier: "Fir Movers", identifier: "USDOT 125")
            #expect(named.sellerName == "Broker" && named.carrierName == "Fir Movers")
            #expect(named.paperName == "Fir Movers" && named.paperRegistration.isEmpty)
        }
        let dual = R(vendor: "Fir", role: .carrier, carrier: "Fir LLC", identifier: "HG-71234")
        #expect(dual.hint == .twoNames && dual.paperName.isEmpty && dual.paperRegistration.isEmpty)
        let one = R(vendor: "Fir", role: .carrier, carrier: " FIR ", identifier: "HG-71234")
        #expect(one.hint == nil && one.paperRegistration == "HG-71234")
    }

    @Test func aLaterReplyNeverRemovesAnEarlierDenialAndEveryChangeNeedsAFreshCall() throws {
        var review = TruckCheck(board: board)
        var input = review.input
        input.vehicle = .marked
        input[.truckName] = "Fictional Elm"
        input[.paperName] = "Fictional Cedar"
        review.update(input)
        review.answer(.confirmed)
        #expect(!review.result.answered && review.result.call == .notIndependent)
        review.confirmSource(true)
        #expect(review.office == .pending)
        review.answer(.confirmed)
        #expect(review.result.answered)
        review.update(input)
        #expect(review.result.answered)
        for k in TruckWords.fields + [.unknown, .vehicle, .newPrice] {
            var changed = review
            var form = input
            if k == .unknown {
                form.route = .interstate
            } else if k == .vehicle {
                form.vehicle = .rented
            } else if k == .newPrice {
                form.changes.insert(.newPrice)
            } else {
                form[k] = "ABC-3"
            }
            changed.update(form)
            #expect(!changed.result.answered && changed.result.call == .newCall)
            #expect(changed.result.earlier && !changed.independent && changed.office == .pending)
        }
        review.answer(.denied)
        input[.truckName] = "Fictional Cedar"
        review.update(input)
        review.confirmSource(true)
        review.answer(.confirmed)
        #expect(review.result.actions.first == .earlierDenial)
        let note = try #require(review.note(spanish: false))
        #expect(note.detail.contains("denied") && !note.detail.contains("Cedar"))
        review.reset()
        #expect(review.input[.truckName].isEmpty && review.office == .pending)
        #expect(!review.result.earlierDenial && !review.result.earlier && review.note(spanish: false) == nil)
        input.vehicle = .office
        let invalid = review.update(input)
        #expect(!invalid && !review.checked)
    }

    @Test func coverAllSimultaneousChangesWithoutLosingTheOriginalWarning() throws {
        let clock = HLCGenerator()
        let device = UUID()
        func context() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
        let terms = MoveTerms(
            vendor: "Fictional Cypress", role: .carrier, carrier: nil, identifier: "USDOT 550056",
            quoteType: .binding, total: nil, deposit: nil, pickup: nil, delivery: nil, valuation: .unknown,
            cancellationOn: nil, terms: nil, written: true, surveyed: false, cashOnly: false, blankFields: false)
        let row = try board.record(.offer(terms, kind: .agreed, baseline: nil, document: nil), context: context())
        let vendor = MoveBoard(move: move, events: [row])
        let use = try vendor.record(.plan(.professional, .household, .cost, offer: row.streamId), context: context())
        let alert = try vendor.record(.check(row.streamId, .discrepancy, name: nil, number: nil), context: context())
        let actual = MoveBoard(move: move, events: [row, use, alert])
        var d = TruckCheck(board: actual)
        #expect(d.input[.paperName] == "Fictional Cypress")
        #expect(d.input[.paperRegistration] == "USDOT 550056")
        #expect(d.result.concerns && d.result.actions.first == .older)
        var f = d.input
        f.vehicle = .rented
        f.route = .washington
        f[.paperName] = "Example"
        f[.truckName] = "Other"
        f[.truckRegistration] = "THG11009"
        f[.paperUnit] = "A7"
        f[.truckUnit] = "Z5"
        f.changes = Set(TruckWords.changes)
        d.update(f)
        d.answer(.denied)
        f[.paperName] = "Changed again"
        d.update(f)
        d.confirmSource(true)
        d.answer(.confirmed)
        let result = d.result
        #expect(result.issues.contains(.changedFromOffer))
        #expect(result.actions == [.earlierDenial, .older, .payment])
        #expect(result.remaining.contains(.documents) && result.remaining.contains(.inspect))
        for spanish in [true, false] {
            let note = try #require(d.note(spanish: spanish))
            #expect(note.detail.utf16.count <= 500)
            let text = TruckWords(spanish: spanish)
            for expected in [
                Word.logIssue, .logDenied, .logName, .logRegistration, .logUnit, .logOpen, .logOffer, .logPrevious,
                .logCopy, .logBlank, .logPayee, .logCost, .logLoaded, .logPressure,
            ] {
                #expect(note.detail.contains(text[expected]))
            }
            #expect(throws: MoveInputError.reference) { try note.event(on: vendor, context: context()) }
            let event = try note.event(on: actual, context: context())
            let after = MoveBoard(move: move, events: [row, use, alert, event])
            #expect(after.journal.count == 1 && after.checks == actual.checks)
            #expect(TruckCheck(board: after).result.concerns)
        }

        for vehicle in TruckWords.vehicle {
            f.vehicle = vehicle
            f.route = .unknown
            f.changes = []
            f[.paperName] = d.reference.paperName
            f[.truckName] = d.reference.paperName
            f[.truckRegistration] = f[.paperRegistration]
            f[.truckUnit] = f[.paperUnit]
            d.update(f)
            d.confirmSource(true)
            d.answer(.confirmed)
            for es in [true, false] {
                let text = TruckWords(spanish: es)
                let note = try #require(d.note(spanish: es)?.detail)
                #expect(note.utf16.count <= 500)
                let history = note.components(separatedBy: text[.logBefore])
                #expect(history.count == 2)
                #expect(history.last?.contains(text[.logPressure]) == true)
                #expect(history.last?.contains(text[.logName]) == true)
                #expect(history.last?.contains(text[.logRegistration]) == true)
                for key in TruckWords.history {
                    #expect(note.components(separatedBy: text[key]).count <= 2)
                }
            }
        }
        d.reset()
        #expect(d.result.previous.isEmpty)
    }
}
