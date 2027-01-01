#if DEBUG
import Foundation
import GRDB
import HomerContracts
import HomerDomain
import PDFKit
import Testing
@testable import HomerData

@Suite struct SeattleProspectTests {
    private let device = UUID()
    private let clock = HLCGenerator()
    private let day = CalendarDate(year: 2028, month: 2, day: 8)
    private func command() -> CommandContext { .init(deviceId: device, hlcGenerator: clock, occurredAt: day.noon()) }

    private func seed(_ db: HouseholdStore) throws -> UUID {
        try db.append(Commands.createHousehold(context: command()))
        return try SeattleDemo.seed(.shortlist, store: db, today: day, context: command)
    }

    @discardableResult
    private func save(_ db: HouseholdStore, _ board: MoveBoard, _ action: MoveAction, lead: LeadSnapshot? = nil,
                      measure: ShipmentReading? = nil) throws -> MoveBoard {
        try db.saveMoveAction(action, moveID: board.move.id, householdID: board.move.householdId,
                              context: command(), custody: command(), measurement: measure, prospect: lead)
        return try #require(try db.moveBoard(id: board.move.id))
    }

    private func offer(_ prospect: Prospect, price: Int, prior: UUID? = nil) throws -> MoveAction {
        let profile = try #require(prospect.profile)
        let terms = MoveTerms(vendor: profile.name, role: profile.role.offeredRole,
                              carrier: profile.role == .broker ? "Sample East Transfer" : nil,
                              identifier: profile.offeredIdentifier(.interstate), quoteType: .binding,
                              total: .init(amountCents: price, currency: "USD"), deposit: nil, pickup: nil,
                              delivery: nil, valuation: .fullValue, cancellationOn: nil,
                              terms: "Synthetic estimate", written: true, surveyed: true, cashOnly: false, blankFields: false)
        return .offer(terms, kind: prior == nil ? .estimate : .agreed, baseline: prior, document: nil)
    }

    private func start(_ path: String) throws -> UUID {
        let db = try HouseholdStore(path: path)
        let id = try seed(db)
        var b = try #require(try db.moveBoard(id: id))
        #expect(b.shortlist.count == 3 && b.offers.isEmpty && b.charges.isEmpty)
        for p in b.shortlist {
            let action = try offer(p, price: p.profile?.role == .broker ? 110_000 : 340_000)
            b = try save(db, b, action, lead: LeadSnapshot(b, p), measure: ShipmentReading.parse(volume: "540", weight: ""))
        }
        #expect(BidComparison(b).groups.count == 3)
        let first = try #require(b.offers.first)
        let row = try #require(b.prospects(for: first).first)
        b = try save(db, b, offer(row, price: 345_000, prior: first.id))
        let revision = try #require(b.offers.last)
        b = try save(db, b, offer(row, price: 353_011, prior: revision.id))
        let chosen = try #require(b.offers.last)
        b = try save(db, b, .plan(.professional, .household, .timing, offer: chosen.id))
        b = try save(db, b, .money(.payment, Money(amountCents: 10_000, currency: "USD"), reason: "Deposit"))
        return id
    }

    private func inspect(_ board: MoveBoard) throws {
        #expect(board.selected?.value.terms.total?.amountCents == 353_011)
        #expect(board.charges.count == 1 && board.charges[0].value.offerId == board.selected?.id)
        let bids = BidComparison(board)
        #expect(bids.groups.count == 3 && bids.repeated == 2)
        #expect(board.shortlist.count == 3 && board.offers.count == 5 && board.measurements.count == 3)
        #expect(board.shortlist[0].links.count == 3 && board.shortlist[1].links.count == 1)
        let broker = try #require(board.offers.first { $0.value.terms.role == .broker })
        let review = HandoffCheck(board: board, offer: broker, now: day.noon())
        #expect(review.concerns.contains { $0.contains("phone") })
        #expect(board.shortlist[2].latest?.value.kind == .requested)
        #expect(!board.shortlist[2].requestChanged(on: board))
        #expect(board.schedule(today: day).contains { $0.id.hasPrefix("lead-follow-") && $0.due == day.shifted(2) })
    }

    @Test func threeBidsTwoChangesColdRestartThenReverseReplayAndIndependentMove() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: url) }
        let path = url.appendingPathComponent("owner.sqlite").path
        let id = try start(path)
        let db = try HouseholdStore(path: path)
        let b = try #require(try db.moveBoard(id: id))
        try inspect(b)
        let peer = try HouseholdStore()
        let events = try db.pendingEnvelopes()
        try peer.append(Array(events.reversed()))
        try peer.append(events)
        let replicated = try #require(try peer.moveBoard(id: id))
        try inspect(replicated)
        #expect(replicated.shortlist == b.shortlist)
        #expect(try peer.eventCount() == events.count)
        let new = try MoveOpening(household: b.move.householdId, origin: MoveAddress.locality(city: "Seattle", state: "WA"),
            destination: MoveAddress.locality(city: "Tacoma", state: "WA"), date: nil,
            start: .inventory(.quickEstimate), context: command())
        try db.append(new.events)
        let unrelated = try #require(try db.moveBoard(id: new.id))
        #expect(unrelated.offers.isEmpty && unrelated.shortlist.isEmpty)
        let wrongMove = LeadSnapshot(b, b.shortlist[0])
        #expect(throws: ProspectError.erased) { try save(db, unrelated, .prospect(.erase(wrongMove))) }
        #expect(throws: MoveInputError.reference) {
            try db.saveMoveAction(.prospect(.erase(wrongMove)), moveID: id, householdID: UUID(), context: command(), custody: command())
        }
        try inspect(try #require(try db.moveBoard(id: id)))
    }

    @Test func erasedCompanyCannotBeRebuiltFromADeviceThatWasOffline() throws {
        let db = try HouseholdStore()
        let id = try seed(db)
        var b = try #require(try db.moveBoard(id: id))
        let target = b.shortlist[2]
        b = try save(db, b, offer(target, price: 220_000), lead: LeadSnapshot(b, target))
        let written = try #require(b.offers.last)
        b = try save(db, b, .money(.payment, Money(amountCents: 29_500, currency: "USD"), reason: "Expense", link: .specified(written.id)))
        let first = LeadSnapshot(b, b.shortlist[2])
        var correction = MoverProfileReview(b, editing: b.shortlist[2])
        correction.fields.name = "Before Erasure LLC"
        correction.confirmed = true
        b = try save(db, b, .prospect(.record(correction)))
        #expect(throws: ProspectError.erased) { try save(db, b, .prospect(.erase(first))) }
        let key = try #require(b.schedule(today: day).first { $0.id.hasPrefix("lead-follow-") }?.id)
        b = try save(db, b, .task(key, done: true))
        let old = try db.pendingEnvelopes()
        let lead = b.shortlist[2]
        var check = LeadCheckReview(b, lead)
        check.confirmed = true
        check.phone = .different
        let late = try b.record(.prospect(.check(check)), context: command())
        let result = try save(db, b, .prospect(.erase(LeadSnapshot(b, lead))))
        #expect(result.shortlist.count == 2 && result.offers.count == 1 && result.charges.count == 1)
        #expect(!result.done.contains(key))
        let tombstone = try #require(try db.pendingEnvelopes().first { e in
            if case .subjectDeleted = e.event { return e.streamId == lead.id }; return false
        })
        let peer = try HouseholdStore()
        try peer.append([tombstone])
        let children = Set(lead.profiles.map(\.id) + lead.updates.map(\.id) + lead.links.map(\.id) + [late.streamId])
        for store in [db, peer] {
            try store.append([late] + Array(old.reversed()))
            try store.append(old + [late])
            let after = try #require(try store.moveBoard(id: id))
            #expect(after.shortlist == result.shortlist && after.offers == result.offers && after.charges == result.charges)
            #expect(after.entries.allSatisfy { !children.contains($0.streamId) })
            let log = try store.allEnvelopes(householdId: b.move.householdId)
            #expect(!String(decoding: try HomerJSON.encoder.encode(log), as: UTF8.self).contains("Before Erasure"))
            #expect(!after.done.contains(key))
            let pending = Set(try store.pendingEventDeletions().map(\.subjectId))
            #expect(children.isSubset(of: pending))
            for child in children {
                let rows = log.filter { $0.streamId == child }
                #expect(rows.count == 1)
                guard case .subjectDeleted? = rows.first?.event else { Issue.record("Retained a deleted child"); continue }
            }
        }
    }

    @Test func linkedOfferAndMeasurementAreAtomicAndRefuseAStaleSnapshot() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: url) }
        let path = url.appendingPathComponent("main.sqlite").path
        let db = try HouseholdStore(path: path)
        let id = try seed(db)
        let b = try #require(try db.moveBoard(id: id))
        let old = LeadSnapshot(b, b.shortlist[0])
        let action = try offer(b.shortlist[0], price: 120_000)
        let size = try #require(try ShipmentReading.parse(volume: "700", weight: ""))
        let queue = try DatabaseQueue(path: path)
        try queue.write { db in
            try db.execute(sql: """
                CREATE TRIGGER stopLast BEFORE INSERT ON events WHEN NEW.type = 'move.measurement_recorded'
                BEGIN SELECT RAISE(ABORT, 'simulated interruption'); END;
                """)
        }
        let count = try db.eventCount()
        #expect(throws: (any Error).self) { try save(db, b, action, lead: old, measure: size) }
        #expect(try db.eventCount() == count)
        let check = try #require(try db.moveBoard(id: id))
        #expect(check.shortlist[0].links.isEmpty && check.measurements.isEmpty && check.offers.isEmpty)
        try queue.write { db in try db.execute(sql: "DROP TRIGGER stopLast") }
        var note = ContactReview(b, b.shortlist[0])
        note.confirmed = true
        let newer = try save(db, b, .prospect(.update(note)))
        #expect(throws: ProspectError.stale) { try save(db, b, action, lead: old, measure: size) }
        #expect(try db.moveBoard(id: id)?.offers.isEmpty == true)
        let good = try save(db, newer, action, lead: LeadSnapshot(newer, newer.shortlist[0]), measure: size)
        #expect(good.measurements.count == 1 && good.offers.count == 1 && good.shortlist[0].links.count == 1)
    }

    @Test func twoSidesOfRequestUseOnlyChosenScopeWithNoPersonalOrCompetitorContent() throws {
        let db = try HouseholdStore()
        let id = try seed(db)
        let base = try #require(try db.moveBoard(id: id))
        var options = RequirementsDraft(base)
        options.selected = Set(MovingService.allKnown)
        options.pickup.stairs = "100"
        options.delivery.stairs = "200"
        options.pickup.carry = "100000"
        options.delivery.carry = "100000"
        options.pickup.elevator = false
        options.pickup.truck = .limited
        options.delivery.truck = .suitable
        var b = try save(db, base, .requirements(options))
        b = try save(db, b, .book(.delivery, "Private", day.shifted(29), day.shifted(30)))
        b = try save(db, b, .offer(try offerTerms(b.shortlist[1]), kind: .estimate, baseline: nil, document: nil))
        let homes = [(b.move.originHomeId, "WA"), (b.move.destinationHomeId, "OR")].map {
            HomeProjection(id: $0.0, householdId: b.move.householdId, address: .init(line1: "77 Hidden Blvd",
                line2: nil, city: String(repeating: "Wide ", count: 15) + "Quay", region: $0.1, postalCode: "98123",
                country: "US", latitude: 47.6, longitude: -122.3), kind: nil)
        }
        let large = MoveBoard(move: b.move, homes: homes, rooms: b.rooms, items: b.items, events: b.entries)
        let full = EstimateRequest(large, lead: large.shortlist[0], include: Set(MoverLeadUpdateIncluded.allKnown))
        let none = EstimateRequest(large, lead: large.shortlist[0])
        #expect(full.included.count == 5)
        for request in [full, none] {
            let data = try EstimateWorksheet.render(request)
            let doc = try #require(PDFDocument(data: data))
            #expect(doc.pageCount == 2)
            let first = try #require(doc.page(at: 0)?.string)
            let second = try #require(doc.page(at: 1)?.string)
            #expect(first.contains("written") && first.contains("Thank you."))
            #expect(second.contains("Response notes") && second.contains("Questions and follow-up"))
            for secret in ["Private", "Smith", "Dispatch", "77 Hidden", "98123", "Personal papers", "Reading chair", "Deposit already paid"] {
                #expect(!first.contains(secret) && !second.contains(secret))
            }
            #expect(first.contains("Quay") == !request.included.isEmpty)
            #expect(first.contains("100000 ft") == !request.included.isEmpty)
            for page in 0..<2 {
                let sheet = try #require(doc.page(at: page))
                #expect(sheet.bounds(for: .mediaBox).size == CGSize(width: 612, height: 792))
                #expect(sheet.annotations.isEmpty)
                for line in sheet.selection(for: sheet.bounds(for: .mediaBox))?.selectionsByLine() ?? [] {
                    let bounds = line.bounds(for: sheet)
                    #expect(bounds.minX > 30 && bounds.maxX < 582 && bounds.minY > 32 && bounds.maxY < 760)
                }
            }
            if let path = ProcessInfo.processInfo.environment["HOMER_TEST_WORKSHEETS"] {
                let name = request.included.isEmpty ? "blank.pdf" : "selected.pdf"
                try data.write(to: URL(fileURLWithPath: path).appendingPathComponent(name))
            }
        }
    }

    private func offerTerms(_ p: Prospect) throws -> MoveTerms {
        guard case .offer(let terms, _, _, _, _) = try offer(p, price: 765_432) else { throw MoveInputError.invalid }
        return terms
    }
}
#endif
