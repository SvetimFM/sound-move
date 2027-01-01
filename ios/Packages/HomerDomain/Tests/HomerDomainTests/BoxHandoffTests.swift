import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct BoxHandoffTests {
    let move = MoveProjection(
        id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
        dateWindow: nil, captureIntent: nil)
    let room = UUID()
    let fixed = Date(timeIntervalSince1970: 1_803_421_576)
    private func command() -> CommandContext {
        .init(deviceId: UUID(), hlcGenerator: HLCGenerator(), occurredAt: fixed)
    }
    private func carton(_ n: Int, id: UUID = UUID(), status: BoxCustodyPoint? = nil, home: UUID? = nil,
                        summary: String = "Cups") -> BoxProjection
    {
        var custody = [BoxCustodyPoint: BoxCustodyRecord]()
        if let status { custody[status] = .init(occurredAt: fixed.addingTimeInterval(-10), who: .me) }
        return .init(
            id: id, householdId: move.householdId, homeId: home ?? move.originHomeId, roomId: room, number: n,
            contentsSummary: summary, fragile: true, captureIds: [], itemIds: [], custodyByPoint: custody)
    }
    private func board(_ boxes: [BoxProjection], name: String = "Kitchen", events: [EventEnvelope] = []) -> MoveBoard {
        let kitchen = RoomProjection(
            id: room, householdId: move.householdId, homeId: move.originHomeId, name: name, kind: .kitchen)
        return MoveBoard(move: move, rooms: [kitchen], boxes: boxes, events: events)
    }

    @Test func oneTapAndReviewedBatchUseExactQRIdentityAndNeverInferEarlierSteps() throws {
        let first = carton(7)
        let second = carton(7)
        let foreign = carton(7, home: move.destinationHomeId)
        let live = board([first, second, foreign])
        let index = BoxHandoffIndex(live)
        #expect(throws: BoxHandoffError.invalid) {
            try BoxHandoffs(in: index, point: .unrecognized("later"), who: .crew)
        }
        #expect(throws: BoxHandoffError.invalid) {
            try BoxHandoffs(in: index, point: .loaded, who: .unrecognized("other"))
        }
        var list = try BoxHandoffs(in: index, point: .delivered, who: .crew)
        let qr = BoxQRCode.encode(boxId: first.id)
        #expect(throws: BoxHandoffError.foreign) { try list.collect("B-003", in: index) }
        #expect(throws: BoxHandoffError.foreign) { try list.collect(qr + " ", in: index) }
        #expect(throws: BoxHandoffError.unknown) { try list.collect(BoxQRCode.encode(boxId: foreign.id), in: index) }
        #expect(throws: BoxLabelError.confirm) { try list.byHand(first.id, matched: false, in: index) }
        #expect(throws: BoxHandoffError.empty) { try list.events(on: live, context: command()) }
        let scanned = try list.collect(qr, in: index)
        #expect(scanned?.id == first.id && scanned?.repeatedNumber == true)
        #expect(try list.collect(qr, in: index) == nil)
        let single = try list.events(on: live, context: command())
        #expect(single.count == 1 && single.first?.streamId == first.id)
        try list.collect(BoxQRCode.encode(boxId: second.id), in: index)
        let both = try list.events(on: live, context: command())
        #expect(both.map(\.streamId) == [first.id, second.id])
        #expect(Set(both.map(\.id)).count == 2)
        #expect(live.boxes.allSatisfy { $0.custodyByPoint.isEmpty })
        for event in both {
            guard case .boxCustodyRecorded(let scan) = event.event else {
                Issue.record("Unexpected event")
                return
            }
            #expect(scan.boxId == event.streamId && scan.custodyPoint == .delivered)
            #expect(scan.who == .crew && scan.occurredAt == fixed)
            #expect(event.actor.kind == .user && event.proposalId == nil)
        }
        list.remove(first.id)
        #expect(list.rows.map(\.id) == [second.id])
        try list.byHand(first.id, matched: true, in: index)
        #expect(list.rows.map(\.id) == [second.id, first.id])
    }

    @Test func rejectEarlierOrRepeatedChecksButDoNotRequireAnUnrecordedPickup() throws {
        let loaded = carton(1, status: .loaded)
        let received = carton(2, status: .delivered)
        let opened = carton(3, status: .opened)
        let fresh = carton(4)
        let index = BoxHandoffIndex(board([loaded, received, opened, fresh]))
        #expect(index[loaded.id]?.problem(at: .loaded) == .duplicate)
        #expect(index[loaded.id]?.problem(at: .packed) == .later)
        #expect(index[received.id]?.problem(at: .unloaded) == .later)
        #expect(index[received.id]?.problem(at: .opened) == nil)
        #expect(index[opened.id]?.problem(at: .delivered) == .later)
        #expect(index[fresh.id]?.problem(at: .delivered) == nil)
        var list = try BoxHandoffs(in: index, point: .loaded, who: .me)
        #expect(throws: BoxHandoffError.duplicate) { try list.collect(BoxQRCode.encode(boxId: loaded.id), in: index) }
        #expect(list.isEmpty)
    }

    @Test func aNewPhaseAnEditedLabelOrAHiddenRemovalRejectsAllRows() throws {
        let originals = (1...21).map { carton($0) }
        let live = board(originals)
        let index = BoxHandoffIndex(live)
        var batch = try BoxHandoffs(in: index, point: .loaded, who: .me)
        for box in originals { try batch.collect(BoxQRCode.encode(boxId: box.id), in: index) }
        let replaced = Array(originals.dropLast()) + [carton(27, id: originals[20].id)]
        let checked = Array(originals.dropLast()) + [carton(21, id: originals[20].id, status: .delivered)]
        let next = try live.record(.stage(.delivery), context: command())
        let newStage = board(originals, events: [next])
        for changed in [
            board(replaced), board(checked), board(Array(originals.dropLast())),
            board(originals, name: "Pantry"), board(originals + [carton(10)]), newStage,
        ] {
            #expect(!batch.isCurrent(in: BoxHandoffIndex(changed)))
            #expect(throws: BoxHandoffError.stale) { try batch.events(on: changed, context: command()) }
        }
        #expect(throws: BoxHandoffError.stale) {
            try batch.collect(BoxQRCode.encode(boxId: originals[0].id), in: BoxHandoffIndex(newStage))
        }
        #expect(try batch.events(on: board(originals + [carton(9999)]), context: command()).count == 21)
    }

    @Test func B2619AndB2620OnlyAWholePrintedNumberInTheOriginMove() throws {
        let first = carton(7)
        let second = carton(70)
        let index = BoxHandoffIndex(board([first, second, carton(7, home: move.destinationHomeId), carton(9999)]))
        for value in ["0", "07", " 7", "7 ", "7\n", "7.0", "７", "007", "70000", "-7", "7,70", "A-7",
                      BoxQRCode.encode(boxId: first.id), String(repeating: "9", count: 1024)] {
            let search = CartonNumberMatch(value, in: index)
            #expect(search.rows.isEmpty && search.prompt != nil)
        }
        #expect(CartonNumberMatch("", in: index).prompt == nil)
        #expect(CartonNumberMatch("8", in: index).prompt == "No carton in this move has that number.")
        #expect(CartonNumberMatch("7", in: index).rows.map(\.id) == [first.id])
        #expect(CartonNumberMatch("70", in: index).rows.map(\.id) == [second.id])
        #expect(CartonNumberMatch("9999", in: index).rows.count == 1)
    }

    @Test func B2621ThroughB2624TheDisplayedComparisonMustStillBeTrueAtSaveTime() throws {
        let blue = carton(7, summary: "Blue   tape")
        let green = carton(7, summary: "Green tape")
        let house = board([blue, green])
        let index = BoxHandoffIndex(house)
        let review = CartonNumberMatch("7", in: index)
        #expect(review.rows.map { $0.line.collision?.position } == [1, 2])
        let pick = try #require(review.rows.first { $0.id == blue.id })
        #expect(review.distinguishable(pick))
        var draft = try BoxHandoffs(in: index, point: .loaded, who: .me)
        #expect(throws: BoxLabelError.confirm) {
            try draft.byNumber(pick, from: review, matched: false, in: index)
        }
        #expect(throws: BoxHandoffError.stale) {
            try draft.byNumber(pick, from: CartonNumberMatch("8", in: index), matched: true, in: index)
        }
        #expect(draft.isEmpty)
        try draft.byNumber(pick, from: review, matched: true, in: index)
        #expect(draft.contains(blue.id) && !draft.contains(green.id))
        #expect(try draft.collect(BoxQRCode.encode(boxId: blue.id), in: index) == nil)
        #expect(try draft.events(on: house, context: command()).count == 1)

        let late = board([blue, carton(7, id: green.id, summary: " BLUE tape ")])
        let changed = BoxHandoffIndex(late)
        #expect(!draft.isCurrent(in: changed))
        #expect(throws: BoxHandoffError.stale) { try draft.events(on: late, context: command()) }
        draft.remove(blue.id)
        #expect(draft.isCurrent(in: changed) && draft.isEmpty)
        #expect(throws: BoxHandoffError.stale) {
            try draft.byNumber(pick, from: review, matched: true, in: changed)
        }
        let ambiguity = CartonNumberMatch("7", in: changed)
        let duplicate = try #require(ambiguity.rows.first { $0.id == blue.id })
        #expect(!ambiguity.distinguishable(duplicate))
        #expect(throws: BoxLabelError.confirm) {
            try draft.byNumber(duplicate, from: ambiguity, matched: true, in: changed)
        }
        try draft.collect(BoxQRCode.encode(boxId: blue.id), in: changed)
        #expect(draft.rows.map(\.id) == [blue.id])
    }

    @Test func B2625TheListUnifiesPaperAndQRCodeWithoutRecountingEarlierHandoffs() throws {
        let a = carton(1), b = carton(2), c = carton(3, status: .loaded), d = carton(4, status: .opened)
        let house = board([a, b, c, d])
        let index = BoxHandoffIndex(house)
        var draft = try BoxHandoffs(in: index, point: .loaded, who: .crew)
        try draft.collect(BoxQRCode.encode(boxId: a.id), in: index)
        for value in ["1", "2", "2"] {
            let match = CartonNumberMatch(value, in: index)
            let row = try #require(match.rows.first)
            try draft.byNumber(row, from: match, matched: false, in: index)
        }
        for (value, expected) in [("3", BoxHandoffError.duplicate), ("4", .later)] {
            let match = CartonNumberMatch(value, in: index)
            let row = try #require(match.rows.first)
            #expect(throws: expected) { try draft.byNumber(row, from: match, matched: false, in: index) }
        }
        #expect(draft.rows.map(\.id) == [a.id, b.id])
        draft.remove(a.id)
        #expect(!draft.contains(a.id))
        #expect(try draft.events(on: house, context: command()).count == 1)
    }
}

extension BoxHandoffTests {
    private func start(_ reader: inout BoxHandoffReader) -> UUID {
        reader.flow.start()
        let token = reader.flow.attempt
        reader.flow.permission(nil, for: token, active: true)
        return token
    }

    @Test func B3105AFrameCannotTurnIntoATap() throws {
        let box = carton(7)
        let index = BoxHandoffIndex(board([box]))
        let qr = BoxQRCode.encode(boxId: box.id)
        let sources: [LabelScanFlow.Input] = [.batch, .tapQR, .sticker]
        for collecting in [true, false] {
            for person: BoxCustodyRecordedWho in [.me, .crew] {
                for point in BoxCustodyPoint.allKnown {
                    var reader = BoxHandoffReader(point: point)
                    let replaced = reader.refresh(index)
                    #expect(!replaced)
                    reader.collecting = collecting
                    reader.who = person
                    let token = start(&reader)
                    for source in sources {
                        let result = try reader.read(qr, from: source, attempt: token, addingTo: nil)
                        switch result {
                        case .record(let item):
                            #expect(!collecting && source == .tapQR)
                            #expect(item.point == point && item.who == person)
                            #expect(item.rows.map(\.id) == [box.id])
                        case .review(let draft, let name):
                            #expect(collecting && source == .batch)
                            #expect(draft.point == point && draft.who == person)
                            #expect(draft.rows.map(\.id) == [box.id])
                            #expect(draft.rows.first?.name == name)
                        case nil:
                            #expect(source != reader.input)
                        }
                    }
                }
            }
        }
    }

    @Test func B3106EvenAnEmptyReaderStopsForAChangedMoveOrPlan() throws {
        let box = carton(2)
        let live = board([box])
        let original = BoxHandoffIndex(live)
        let qr = BoxQRCode.encode(boxId: box.id)
        let changes: [MoveAction] = [
            .stage(.delivery), .stage(.closed), .plan(.professional, .household, .cost, offer: nil),
        ]
        for action in changes {
            let event = try live.record(action, context: command())
            let next = BoxHandoffIndex(board([box], events: [event]))
            for collecting in [true, false] {
                for step in 0..<3 {
                    var reader = BoxHandoffReader(point: .loaded)
                    reader.refresh(original)
                    reader.collecting = collecting
                    let source = reader.input
                    reader.flow.start()
                    let token = reader.flow.attempt
                    if step > 0 { reader.flow.permission(nil, for: token, active: step == 2) }
                    let changed = reader.refresh(next)
                    #expect(changed)
                    #expect(reader.flow.phase == .paused)
                    reader.flow.permission(nil, for: token, active: true)
                    reader.flow.activated()
                    #expect(try reader.read(qr, from: source, attempt: token, addingTo: nil) == nil)
                    let returned = reader.refresh(original)
                    #expect(returned)
                    let restarted = start(&reader)
                    #expect(restarted != token)
                    #expect(try reader.read(qr, from: source, attempt: token, addingTo: nil) == nil)
                    #expect(try reader.read(qr, from: source, attempt: restarted, addingTo: nil) != nil)
                }
            }
        }
    }

    @Test func B3107AChangeAndImmediateReturnCannotReviveOldDetections() throws {
        let box = carton(9)
        let index = BoxHandoffIndex(board([box]))
        let qr = BoxQRCode.encode(boxId: box.id)
        for collecting in [true, false] {
            for choice in 0..<4 {
                var reader = BoxHandoffReader(point: .loaded)
                reader.refresh(index)
                reader.collecting = collecting
                let input = reader.input
                let token = start(&reader)
                switch choice {
                case 0:
                    reader.who = .crew
                    reader.who = .me
                case 1:
                    reader.point = .delivered
                    reader.point = .loaded
                case 2:
                    reader.collecting.toggle()
                    reader.collecting.toggle()
                default:
                    let unavailable = reader.refresh(nil)
                    #expect(unavailable)
                    reader.refresh(index)
                }
                #expect(reader.flow.phase == .paused)
                let next = start(&reader)
                #expect(try reader.read(qr, from: input, attempt: token, addingTo: nil) == nil)
                #expect(try reader.read(qr, from: input, attempt: next, addingTo: nil) != nil)
            }
        }
    }

    @Test func B3108AnUnrelatedUpdateKeepsTheReaderAndRejectsTheChangedSelection() throws {
        let first = carton(1)
        let qr = BoxQRCode.encode(boxId: first.id)
        var reader = BoxHandoffReader(point: .loaded)
        reader.collecting = true
        reader.refresh(BoxHandoffIndex(board([first])))
        let token = start(&reader)
        reader.collecting = true
        reader.point = .loaded
        reader.who = .me
        guard case .review(let single, _) = try reader.read(qr, from: .batch, attempt: token, addingTo: nil) else {
            Issue.record("Expected a review before any write.")
            return
        }
        let other = carton(2)
        let different = BoxQRCode.encode(boxId: other.id)
        let unrelated = reader.refresh(BoxHandoffIndex(board([other, first])))
        #expect(!unrelated)
        #expect(reader.flow.accepts(token))
        #expect(try reader.read(qr, from: .batch, attempt: token, addingTo: single) == nil)
        guard case .review(let both, _) = try reader.read(different, from: .batch, attempt: token, addingTo: single) else {
            Issue.record("A different carton should still be available.")
            return
        }
        #expect(both.rows.map(\.id) == [first.id, other.id])
        reader.refresh(BoxHandoffIndex(board([carton(3, id: first.id), other])))
        #expect(throws: BoxHandoffError.stale) {
            try reader.read(different, from: .batch, attempt: token, addingTo: single)
        }
        reader.collecting = false
        let restarted = start(&reader)
        #expect(throws: BoxHandoffError.stale) {
            try reader.read(different, from: .tapQR, attempt: restarted, addingTo: single)
        }
    }
}
