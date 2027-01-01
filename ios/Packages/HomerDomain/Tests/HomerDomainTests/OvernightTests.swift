import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private let nightDay = CalendarDate(year: 2027, month: 1, day: 8)
private struct NightFile: Decodable {
    struct Example: Decodable {
        let name, from, to, method, stage, route, step, gap: String
        let pickup, delivery: [CalendarDate]?
        let elevator: CalendarDate?
        let nights: Int?
        let transport: [String]
    }
    let trips: [Example]
    let reminders: [String: Bool]
}

struct OvernightTrip {
    let move = MoveProjection(
        id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(), dateWindow: nil,
        captureIntent: nil)
    let device = UUID()
    let clock = HLCGenerator()
    let room = UUID()
    let item = UUID()
    var name = "Practice radio"
    var rooms: [RoomProjection] = []
    var homes: [HomeProjection] = []
    var records: [EventEnvelope] = []

    var board: MoveBoard {
        let estimate = InventoryLine(name)
        let radio = ItemProjection(
            id: item, householdId: move.householdId, homeId: move.originHomeId,
            roomId: room, label: name, category: .other, quantity: 1, quantityIsEstimate: false,
            volumeRange: estimate.volume, weightRange: estimate.weight, dimensionRange: nil, fragile: false,
            disassemblyNotes: nil, disposition: .move)
        return MoveBoard(
            move: move, homes: homes, rooms: rooms, items: [radio], events: Array(records.reversed()) + records)
    }
    func context() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }

    mutating func setHomes(_ from: String = "WA", _ to: String = "WA", pickup: String = "", delivery: String = "")
        throws
    {
        homes = [
            .init(
                id: move.originHomeId, householdId: move.householdId,
                address: try MoveAddress.locality(city: pickup, state: from), kind: nil),
            .init(
                id: move.destinationHomeId, householdId: move.householdId,
                address: try MoveAddress.locality(city: delivery, state: to), kind: nil),
        ]
    }
    mutating func addRoom(_ label: String, id: UUID = UUID()) {
        rooms.append(
            .init(id: id, householdId: move.householdId, homeId: move.originHomeId, name: label, kind: .office))
    }
    @discardableResult mutating func add(_ action: MoveAction) throws -> UUID {
        let event = try board.record(action, context: context())
        records.append(event)
        return event.streamId
    }
    @discardableResult mutating func book(
        _ kind: MoveBookingRecordedKind, _ day: CalendarDate, _ end: CalendarDate? = nil
    ) throws -> UUID {
        try add(.book(kind, "Test dates", day, end ?? day))
    }
    mutating func select(_ vendor: String = "First carrier", until day: CalendarDate = nightDay.shifted(1)) throws {
        let terms = MoveTerms(
            vendor: vendor, role: .carrier, carrier: nil, identifier: "555001", quoteType: .nonbinding,
            total: .init(amountCents: 12300, currency: "USD"), deposit: nil,
            pickup: .init(earliestOn: nightDay, latestOn: nightDay, flexibility: .unknown),
            delivery: .init(earliestOn: nightDay.shifted(1), latestOn: day, flexibility: .unknown),
            valuation: .fullValue, cancellationOn: nil, terms: "Private terms", written: true, surveyed: true,
            cashOnly: false, blankFields: false)
        let offer = try add(.offer(terms, kind: .agreed, baseline: nil, document: nil))
        try add(.plan(.professional, .household, .timing, offer: offer))
    }
    func task() throws -> MoveTask {
        try #require(board.schedule(today: nightDay).first { $0.id == "essentials" })
    }
    func ready() -> OvernightReview {
        var review = OvernightReview(in: board, step: .bag)
        for prompt in OvernightStep.bag.prompts {
            review.set(.question(prompt), checked: true)
        }
        return review
    }
    mutating func prepared() throws {
        try setHomes()
        addRoom("Back bedroom", id: room)
        try select()
        try add(.task("supplies", done: true))
    }
    mutating func legacy() throws {
        let command = context()
        let (actor, provenance) = EventEnvelopeBuilder.userActionProvenance(context: command)
        let value = MoveTaskChanged(type: "move.task_changed", moveId: move.id, key: "essentials", done: true)
        let event = try EventEnvelopeBuilder.makeEnvelope(
            index: 1, householdId: move.householdId, streamType: .moveEntry,
            streamId: UUID(), event: .moveTaskChanged(value), actor: actor, provenance: provenance, proposalId: nil,
            context: command)
        records.append(event)
    }
}

@Suite struct OvernightTests {
    private func scenarios() throws -> NightFile {
        try VectorFixtures.decode(NightFile.self, fromVector: "first-night.json")
    }
    private func setup(_ s: NightFile.Example) throws -> OvernightReview {
        guard !s.stage.isEmpty else { return .init() }
        var trip = OvernightTrip()
        try trip.setHomes(s.from, s.to)
        try trip.add(.plan(.init(rawValue: s.method), .household, .timing, offer: nil))
        if let days = s.pickup, let first = days.first { try trip.book(.pickup, first, days.last) }
        if let days = s.delivery, let first = days.first { try trip.book(.delivery, first, days.last) }
        if let elevator = s.elevator { try trip.book(.elevatorOrigin, elevator) }
        try trip.add(.stage(.init(rawValue: s.stage)))
        return .init(in: trip.board)
    }

    @Test func sameWindowsHouseholdAndRoutePromptsInBothClients() throws {
        let cases = try scenarios()
        #expect(cases.trips.count == 15)
        for example in cases.trips {
            let review = try setup(example)
            #expect(review.step.rawValue == example.step)
            #expect(review.method.rawValue == example.method)
            #expect(review.gap.title.rawValue == example.gap)
            #expect(review.gap.nights == example.nights)
            #expect(review.method.prompts.map(\.rawValue) == example.transport)
            let route: String =
                switch review.route {
                case .washington: "washington"
                case .interstate: "interstate"
                case .otherState: "state"
                case .unknown: "unknown"
                }
            #expect(route == example.route)
            if example.method == "professional" {
                let prompt = route == "washington" || route == "interstate" ? route : "unsure"
                #expect(review.guidance?.rawValue == prompt)
            } else {
                #expect(review.sources.isEmpty && review.guidance == nil)
            }
            if example.nights == nil {
                #expect(review.gap.first == nil && review.gap.last == nil)
            }
            #expect(!review.gap.heading(.init(spanish: true)).contains("#"))
        }
    }

    @Test func sharedChangesReopenOnlyTheApplicableTask() throws {
        let cases = try scenarios()
        #expect(cases.reminders.count == 12)
        for (edit, done) in cases.reminders {
            var trip = OvernightTrip()
            try trip.prepared()
            let key = try trip.task().completionKey
            try trip.add(.task(key, done: true))
            switch edit {
            case "unchanged": break
            case "pickup": try trip.book(.pickup, nightDay.shifted(-1))
            case "delivery": try trip.book(.delivery, nightDay.shifted(2))
            case "both":
                try trip.book(.pickup, nightDay.shifted(15))
                try trip.book(.delivery, nightDay.shifted(16))
            case "appointment": try trip.book(.reminder, nightDay)
            case "method": try trip.add(.plan(.container, .household, .timing, offer: nil))
            case "offer": try trip.select("Second carrier")
            case "origin": try trip.setHomes(pickup: "Renton")
            case "destination": try trip.setHomes(delivery: "Kent")
            case "clock": trip.records = trip.records.map { $0.withRecordedAt(Date(timeIntervalSince1970: 1000)) }
            case "rooms": trip.addRoom("Spare room")
            case "article": trip.name = "Other radio"
            default: Issue.record("Missing native test for \(edit)")
            }
            let item = try trip.task()
            #expect(item.done == done)
            #expect((key == item.completionKey) == done)
            #expect(trip.board.done.contains("supplies"))
        }
    }

    @Test func legacyTaskWorksOnceAndNewTaskCanReopenAndUndo() throws {
        var trip = OvernightTrip()
        try trip.prepared()
        try trip.legacy()
        let old = try trip.task()
        #expect(old.done)
        #expect(!OvernightReview(in: trip.board).canSave)
        let key = old.completionKey
        try trip.add(.task(key, done: false))
        #expect(try !trip.task().done)
        try trip.add(.task(key, done: true))
        let repeatAction = MoveAction.task(key, done: true)
        #expect(throws: OvernightError.stale) { try trip.board.record(repeatAction, context: trip.context()) }
        try trip.book(.pickup, nightDay.shifted(15))
        try trip.book(.delivery, nightDay.shifted(16))
        let new = try trip.task()
        #expect(!new.done && new.due == nightDay.shifted(14))
        #expect(throws: OvernightError.stale) { try trip.board.record(repeatAction, context: trip.context()) }
        let calendar = MoveCalendar(board: trip.board, today: nightDay, includeEarlier: true)
        let text = String(decoding: calendar.export(now: Date(timeIntervalSince1970: 1_800_000_000)), as: UTF8.self)
        #expect(text.contains("Set aside essentials"))
        #expect(!text.contains(key) && !text.contains("Back bedroom") && !text.contains("medicines"))
        try trip.book(.pickup, nightDay)
        try trip.book(.delivery, nightDay.shifted(1))
        #expect(try !trip.task().done)
        #expect(trip.board.done.contains("supplies"))
    }

    @Test func questionLifetimeIsIndependentOfTheTimelineAndTheCurrentLanguage() throws {
        var trip = OvernightTrip()
        try trip.prepared()
        var draft = OvernightReview(in: trip.board)
        #expect(!draft.ready && draft.progress(.bag).done == 0)
        #expect(throws: OvernightError.incomplete) { try draft.request() }
        draft.set(.question(.outside), checked: true)
        #expect(!draft.checked(.question(.outside)))
        for word in OvernightWords.bag {
            draft.set(.question(word), checked: true)
            draft.set(.question(word), checked: true)
        }
        #expect(draft.ready && draft.progress(.bag).done == 6)
        draft.set(.question(.health), checked: false)
        let next = draft.firstUnchecked()
        #expect(next == .question(.health))
        draft.step = .night
        draft.spanish = true
        draft.set(.question(.sleep), checked: true)
        #expect(!draft.ready && draft.progress(.night).done == 1 && draft.progress(.bag).done == 5)
        draft.step = .bag
        draft.set(.question(.health), checked: true)
        let request = try draft.request()
        let action = MoveAction.bagReady(request)
        let before = trip.board
        try trip.add(action)
        let stored = trip.board
        #expect(stored.entries.count == before.entries.count + 1)
        #expect(stored.items == before.items && stored.rooms == before.rooms)
        #expect(stored.charges == before.charges && stored.observations == before.observations)
        #expect(stored.plan == before.plan && stored.stage == before.stage && stored.phases == before.phases)
        #expect(stored.done.subtracting(before.done) == [OvernightReminder(before).completion])
        let event = try #require(stored.entries.last)
        let payload = String(decoding: try HomerJSON.encoder.encode(event.event), as: UTF8.self)
        for hidden in ["health", "phone", "sleep", "spanish", "Back bedroom", "Practice radio", trip.room.uuidString] {
            #expect(!payload.contains(hidden))
        }
        #expect(throws: OvernightError.stale) { try trip.board.record(action, context: trip.context()) }
        let again = OvernightReview(in: stored)
        #expect(again.progress(.bag).done == 0 && again.previouslyDone && !again.canSave)
    }

    @Test func previouslyReviewedBagCannotBeAttachedToAnotherTripOrADifferentRoom() throws {
        var trip = OvernightTrip()
        try trip.prepared()
        let request = try trip.ready().request()
        let action = MoveAction.bagReady(request)
        var updated = trip
        try updated.book(.reminder, nightDay)
        updated.records = updated.records.map { $0.withRecordedAt(Date(timeIntervalSince1970: 1230)) }
        try updated.add(action)
        #expect(try updated.task().done)
        var other = OvernightTrip()
        try other.prepared()
        for variation in 0..<7 {
            var changed = trip
            switch variation {
            case 0: changed = other
            case 1: changed.addRoom("Garage")
            case 2: try changed.book(.delivery, nightDay.shifted(5))
            case 3: try changed.add(.stage(.closed))
            case 4: try changed.add(.plan(.rental, .shared, .cost, offer: nil))
            case 5:
                let key = try changed.task().completionKey
                try changed.add(.task(key, done: true))
                try changed.add(.task(key, done: false))
            default: try changed.setHomes(delivery: "Shoreline")
            }
            #expect(throws: OvernightError.stale) { try changed.board.record(action, context: changed.context()) }
        }
        try trip.add(.stage(.closed))
        let closed = OvernightReview(in: trip.board)
        #expect(!closed.canSave && closed.step == .night)
        #expect(throws: OvernightError.stale) { try trip.ready().request() }
    }

    @Test func changingOrRemovingADateCannotRestoreAFormerCompletion() throws {
        var trip = OvernightTrip()
        try trip.prepared()
        let original = try trip.task()
        try trip.add(.task(original.completionKey, done: true))
        let changed = try trip.book(.delivery, nightDay.shifted(3))
        #expect(try !trip.task().done)
        let batch = try trip.board.batch(.delete(changed), context: trip.context(), custody: trip.context())
        #expect(batch.count == 2)
        trip.records.removeAll { $0.streamId == changed }
        trip.records.append(contentsOf: batch)
        let final = try trip.task()
        #expect(!final.done && final.completionKey != original.completionKey)
        #expect(final.due == original.due)
        let review = trip.ready()
        let action = MoveAction.bagReady(try review.request())
        try trip.add(action)
        try trip.add(.plan(.selfMove, .household, .timing, offer: nil))
        try trip.select("Updated offer", until: nightDay.shifted(7))
        #expect(try !trip.task().done)
        let gap = OvernightReview(in: trip.board).gap
        #expect(gap.nights == 7)
    }

    @Test func roomsRemainIndependentFilterOtherHomesAndSkipToAPageWithoutChangingTheMove() throws {
        var trip = OvernightTrip()
        try trip.prepared()
        for i in 1..<1000 { trip.addRoom("Practice room \(i)") }
        trip.rooms.append(
            .init(
                id: UUID(), householdId: trip.move.householdId, homeId: trip.move.destinationHomeId,
                name: "Private den", kind: .other))
        trip.rooms.append(
            .init(
                id: UUID(), householdId: UUID(), homeId: trip.move.originHomeId, name: "Wrong household", kind: .other))
        var review = OvernightReview(in: trip.board, step: .leave)
        #expect(review.rooms.count == 1000 && review.pageCount == 125)
        #expect(review.rooms.allSatisfy { $0.name != "Private den" && $0.name != "Wrong household" })
        let target = review.rooms[730].id
        review.set(.room(target), checked: true)
        #expect(!review.checked(.room(target)))
        for key in review.prompts(.leave) { review.set(.question(key), checked: true) }
        for page in 0..<review.pageCount {
            review.turn(page)
            #expect(review.visibleRooms.count == 8)
            for room in review.visibleRooms where room.id != target { review.set(.room(room.id), checked: true) }
        }
        let focus = review.firstUnchecked()
        #expect(focus == .room(target) && review.page == 91)
        #expect(review.progress(.leave).done == 1005)
        review.set(.room(target), checked: true)
        let after = review.firstUnchecked()
        #expect(after == nil && review.progress(.leave).done == review.progress(.leave).total)
        #expect(review.counts.first?.1 == 1 && review.checked(.room(target)))
        #expect(!review.ready)
    }

    @Test func householdWithoutAMoveCanUseEveryMethodAndLanguage() throws {
        var visit = OvernightReview(step: .leave, spanish: true)
        #expect(!visit.canSave && visit.gap.title == .openDays)
        visit.choose(.professional)
        visit.set(.question(.carrier), checked: true)
        visit.set(.question(.outside), checked: true)
        visit.choose(.rental)
        #expect(visit.progress(.leave).done == 1)
        #expect(!visit.checked(.question(.carrier)))
        #expect(visit.checked(.question(.outside)))
        #expect(visit.sources.isEmpty)
        #expect(visit.words(.title) == "La primera noche")
        visit.spanish = false
        #expect(visit.words(.title) == "The first night")
        let sections = OvernightStep.allCases.flatMap(\.prompts) + OvernightMethod.allCases.flatMap(\.prompts)
        #expect(Set(sections).count == sections.count)
        #expect(OvernightWords.bag.map(\.rawValue) == ["entryKeys", "documents", "health", "phone", "fresh", "trip"])
        #expect(OvernightWords.leave.map(\.rawValue) == ["storage", "outlets", "outside", "handover"])
        #expect(OvernightWords.night.map(\.rawValue) == ["sleep", "basics", "meals", "fallback"])
        for key in OvernightWords.Phrase.allCases {
            #expect(!OvernightWords(spanish: true)(key).isEmpty && !OvernightWords()(key).isEmpty)
        }
    }
}
