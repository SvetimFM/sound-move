import Foundation
import HomerContracts
import Testing
@testable import HomerDomain

@Suite struct IncomingMessageTests {
    private func open(_ input: String) throws -> IncomingMessage {
        let read = try IncomingMessage(sharedText: Data(input.utf8))
        let fromDisk = try IncomingMessage(temporaryCopy: read.temporaryCopy())
        #expect(fromDisk == read)
        return fromDisk
    }

    private func board() -> MoveBoard {
        let date = CalendarDate(year: 2028, month: 2, day: 22)
        return .init(move: .init(id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
            dateWindow: .init(earliestOn: date, latestOn: date, flexibility: .exact), captureIntent: .quickEstimate))
    }
    private func context() -> CommandContext { .init(deviceId: UUID(), hlcGenerator: HLCGenerator()) }

    @Test func onlyRecognizedTermsKept() throws {
        let result = try open("""
        Hey Morgan, a first estimate for the move!
        Company: Emerald Sample LLC
        Role: Broker
        Carrier: Example Trucking Inc.
        USDOT#: 002497
        Estimated total: $4,850.00
        Deposit: USD 200
        Pickup: 2028-02-28
        Delivery window: 2028-02-29 to 2028-03-02
        Payment method: cash only
        Cancel by: 2/15/2028
        Cancellation policy: pay at https://example.invalid/path
        Estimate type: Non-binding
        --
        Signed by Mary
        Text 206-555-0189.
        Updated total: $600
        """)
        let read = try #require(result.offer)
        let terms = read.terms
        #expect(terms.vendor == "Emerald Sample LLC" && terms.role == .broker)
        #expect(terms.carrier == "Example Trucking Inc." && terms.identifier == "USDOT 002497")
        #expect(terms.total?.amountCents == 485000 && terms.deposit?.amountCents == 20000)
        #expect(terms.pickup?.latestOn.description == "2028-02-28")
        #expect(terms.delivery?.latestOn.description == "2028-03-02")
        #expect(terms.cashOnly && !terms.written && !terms.surveyed)
        #expect(terms.cancellationOn?.description == "2028-02-15")
        #expect(terms.quoteType == .nonbinding && terms.terms == nil)
        #expect(read.unresolved == [.terms])
        #expect(result.topics == [.cash, .deposit])
        #expect(result.stoppedAtEarlierMessage && result.skipped == 1)
        #expect(result.extra == nil)
        let anchors = read.anchors(for: terms, message: result.source)
        let event = try board().record(.offer(terms, kind: .estimate, baseline: nil, document: nil,
                                               anchors: anchors), context: context())
        let sources = event.provenance.compactMap { $0.source.locator }
        #expect(sources.contains { $0.section == "Shared text · Total · line 6" })
        #expect(sources.allSatisfy { $0.quote == nil && $0.page == nil })
        let edited = try OfferReading(pasted: "Company: Other\nTotal: $5,000").terms
        #expect(!read.anchors(for: edited, message: result.source).contains { $0.field == .total })
        let json = String(decoding: try result.temporaryCopy(), as: UTF8.self)
        for marker in ["Morgan", "Mary", "0189", "invalid", "Signed", "path", "https", "600"] {
            #expect(!json.contains(marker))
        }
    }

    @Test func privacyAndTopicKeys() throws {
        let result = try open("""
        Legal name: Morgan Reader
        Address: 111 Example Street 98109
        Pickup city: 222 Hidden Ave
        Company: site.example
        Carrier: https://malicious.example
        Gate code:
        3456
        Company: Gate code 1234
        Cancellation terms: enter using the passcode
        7586
        Vendor: 47.603, -122.330
        Equipment: mary@example.invalid
        Coverage: 425-555-0177
        Protection: OTP 159753
        USDOT: 4255550123
        We won’t unload until you pay the driver. New account, Zelle only. Pay now.
        Do not share your verification code.
        👀🧾
        On Wednesday, Alice wrote:
        Pay via Bitcoin
        """)
        #expect(result.terms.allSatisfy { $0.value == nil })
        #expect(result.topics == [.hold, .code, .recipient, .transfer, .hurry])
        #expect(result.offer?.terms.vendor == "")
        let json = String(decoding: try result.temporaryCopy(), as: UTF8.self)
        for word in ["3456","1234","7586","159753","47.603","111","222","98109","https","example","verification",
                     "Hidden","Bitcoin","425","invalid","👀","Alice","driver","Zelle","Reader"] {
            #expect(!json.contains(word))
        }
        let pasted = try IncomingMessage(pasted: "Do NOT pay by wire.")
        #expect(pasted.topics == [.transfer])
        #expect(pasted.terms.isEmpty && pasted.offer == nil)
        #expect(throws: MessageInputError.format) { try pasted.temporaryCopy() }
    }

    @Test(arguments: ["-----Original Message-----", "---------- Forwarded message ---------", " On Jan 1, Sam wrote:",
                      "On Tuesday, Pat <pat@example.invalid>", "From: someone", "> Deposit: $300", "Sent from my iPhone", "--"])
    func historyAndSignaturesCannotCreateConflicts(_ barrier: String) throws {
        let result = try open("Company: Sample\n\nTotal: $2,450\n\(barrier)\nTotal: $3,000\nGift cards only")
        #expect(result.offer?.terms.total?.amountCents == 245000)
        #expect(result.offer?.hints.last?.anchor.line == 3)
        #expect(result.topics.isEmpty)
        #expect(result.stoppedAtEarlierMessage)
    }

    @Test(arguments: ["Total: $40 per hour", "Total $1", "Revised total: $2,900", "Total: $450 to $900", "Total: CAD 230",
                      "Total: 20%", "Total: \u{202e}$100", "To\u{200b}tal: $10", "Total: €600", "Total: $²", "Total: See link"])
    func aSecondUnsafeOrConflictingLineDeniesBothSuggestions(_ conflict: String) throws {
        let message = try open("Total: $1,850\n\(conflict)")
        #expect(message.offer?.terms.total == nil)
        #expect(message.offer?.unresolved.contains(.total) == true)
        #expect(message.reservation?.terms.total == nil)
        #expect(message.reservation?.unresolved.contains(.total) == true)
        #expect(message.extra == nil)
    }

    @Test func offersBookingsAndNewDatesRemainSeparate() throws {
        let msg = try open("""
        Rental company: Example
        Service: rental truck
        Equipment: 15-foot truck
        Pickup city: Seattle
        Return city: SeaTac
        Pickup date: 2028-02-29
        Return date: 2028-03-02
        Coverage: Safemove Plus
        Reservation total: $318.09
        """)
        let booking = try #require(msg.reservation)
        #expect(msg.containsRentalTerms)
        #expect(booking.terms.kind == .truck)
        #expect(booking.terms.vendor == "Example" && booking.terms.total?.amountCents == 31809)
        #expect(booking.terms.fromCity == "Seattle" && booking.terms.toCity == "SeaTac")
        #expect(booking.terms.equipment == "15-foot truck" && booking.terms.coverage == "Safemove Plus")
        #expect(booking.terms.startWindow?.earliestOn.description == "2028-02-29")
        #expect(msg.offer?.terms.total == nil && msg.extra == nil)
        let event = try board().record(.reservation(booking.terms, supersedes: nil, document: nil,
            anchors: booking.anchors(for: booking.terms, message: msg.source)), context: context())
        let lines = event.provenance.compactMap { $0.source.locator?.section }
        #expect(lines.contains("Shared text · total · line 9"))
        let changed = try open("Pickup February 29\nDelivery 2028-03-03")
        let plan = board()
        #expect(changed.dates(on: nil)?.hints.count == 1)
        let dates = try #require(changed.dates(on: plan))
        #expect(dates.hints.first?.inferredYear == true)
        var edit = DateChange(plan)
        edit.use(dates)
        #expect(try edit.preview(plan).changes.count == 2)
        #expect(plan.pickup?.earliestOn.description == "2028-02-22")
        let ambiguous = try open("Pickup: 2028-02-29\nNew Pickup: 2/3/2028\nDelivery: 2028-02-30")
        #expect(ambiguous.dates(on: plan)?.hints.isEmpty == true)
        #expect(ambiguous.offer?.terms.pickup == nil)
        #expect(ambiguous.reservation?.terms.startWindow == nil)
        #expect(try open("Provider: Helpers\nService: Labor\nHours: 3.5\nWorkers: 2").reservation?.terms.workers == 2)
    }

    @Test func extraOnlyAndCorrection() throws {
        let message = try open("""
        Extra requested: USD 2,400.00
        New volume: 1700 ft³
        New weight: 2,400 lbs
        Total: $7,250
        Paid: $200.00
        Wire now.
        """)
        let extra = try #require(message.extra)
        #expect(extra.amount.amountCents == 240000 && extra.line == 1)
        #expect(extra.volume == "1,700" && extra.weight == "2,400")
        let b = board()
        let size = try #require(try ShipmentReading.parse(volume: extra.volume, weight: "2600"))
        let review = extra.decision(on: b, amount: extra.amount, offerID: nil, measurement: size)
        #expect(review.similar.isEmpty)
        #expect(throws: MessageInputError.stale) { try b.batch(review.action, context: context(), custody: context()) }
        let entries = try b.batch(review.action, context: context(), custody: context(), measurement: size)
        let revised = MoveBoard(move: b.move, events: entries.reversed())
        let balance = MoveBalance(revised)
        #expect(balance.paidCents == 0 && balance.requestedCents == 240000)
        #expect(revised.openIncidents.count == 1)
        #expect(revised.measurements.values.first?.value.weightLb == 2600)
        let locators = entries.flatMap { $0.provenance.compactMap { $0.source.locator?.section } }
        #expect(locators == ["Shared text · Extra requested · line 1", "Shared text · Volume · line 2"])
        #expect(throws: MessageInputError.stale) { try revised.batch(review.action, context: context(), custody: context(), measurement: size) }
        #expect(throws: MessageInputError.stale) { try board().batch(review.action, context: context(), custody: context(), measurement: size) }
        let recheck = extra.decision(on: revised, amount: extra.amount, offerID: nil, measurement: size)
        #expect(recheck.similar == revised.charges.map(\.id))
        let corrected = extra.decision(on: b, amount: .init(amountCents: 12300, currency: "USD"), offerID: nil, measurement: nil)
        let changed = try b.record(corrected.action, context: context())
        #expect(!changed.provenance.contains { $0.extractor.task == "message_extra" })
        #expect(throws: MoveInputError.invalid) {
            try b.record(.money(.payment, extra.amount, reason: "Paid", message: review), context: context())
        }
    }

    @Test(arguments: ["Fee: $300", "Balance: $300", "Deposit: $300", "Paid: $300", "Extra requested: $250–$400",
                      "Total: $300", "Additional charge: $100 each", "Extra charge: 200", "Extra charge: $0",
                      "Extra charge: $30\nAdditional charge: USD 100"])
    func neverConfusesARequestWithAPayment(_ input: String) throws {
        #expect(try open(input).extra == nil)
    }

    @Test func malformedStagedDataIsNeverTrusted() throws {
        let good = try open("Company: Sample\nDeposit: $240").temporaryCopy()
        let text = String(decoding: good, as: UTF8.self)
        for (from, to) in [("Sample", "https://host.invalid"), ("Sample", "Gate code 4242"), ("Sample", "Sample\\nTotal: $8"),
                           ("\"line\":2", "\"line\":1"), ("\"version\":3", "\"version\":4"),
                           ("{", "{\"extra\":1,"), ("\"deposit\"", "\"hidden\""), ("selected", "pasted")] {
            let bad = text.replacingOccurrences(of: from, with: to)
            #expect(bad != text)
            #expect(throws: (any Error).self) { try IncomingMessage(temporaryCopy: Data(bad.utf8)) }
        }
    }
}
