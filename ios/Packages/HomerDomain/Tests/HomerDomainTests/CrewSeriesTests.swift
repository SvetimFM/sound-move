import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct CrewSeriesTests {
    private let move = MoveProjection(
        id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(), dateWindow: nil,
        captureIntent: nil)
    private let device = UUID()
    private let clock = HLCGenerator()
    private func context() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
    private func tap(_ minute: Int, _ kind: CrewStampActivity) throws -> CrewStamp {
        try .capture(kind, now: Date(timeIntervalSince1970: 1_800_000_000 + Double(minute * 60)), zone: .gmt)
    }
    private func board(_ events: [EventEnvelope]) -> MoveBoard { .init(move: move, events: events) }
    private func version(_ id: UUID, _ root: UUID?, _ parents: [UUID], _ shift: CrewShift) throws -> EventEnvelope {
        let c = context()
        let (actor, sources) = EventEnvelopeBuilder.userActionProvenance(context: c)
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 1, householdId: move.householdId, streamType: .moveEntry,
            streamId: id,
            event: .moveShiftRecorded(
                .init(type: "move.shift_recorded", moveId: move.id, seriesId: root, previousIds: parents, shift: shift)),
            actor: actor, provenance: sources, proposalId: nil, context: c)
    }

    @Test func childFirstMissingCyclesAndUnresolvedLogs() throws {
        let root = UUID()
        let a = UUID()
        let b = UUID()
        let log = try CrewShift.start(tap(0, .work))
        let finish = try log.applying(.mark(tap(123, .end)))
        let first = try version(root, nil, [], log)
        let child = try version(a, root, [root], finish)
        let last = try version(b, root, [a], log)
        let broken = CrewShift(part: .packing, offerId: nil, marks: [try tap(20, .end)], retired: [], bill: .blank)
        let scenarios = try [
            [last], [child], [first, last], [first, version(a, root, [a], log)],
            [first, version(a, root, [b], log), last], [first, version(a, root, [], log)],
            [first, version(a, root, [UUID()], finish)],
            [first, version(a, root, [root], broken)], [version(root, nil, [a], log), child],
        ]
        for rows in scenarios {
            let scope = board(rows)
            let series = try #require(scope.crewLogs.first)
            #expect(series.incomplete && series.current == nil)
            #expect(throws: CrewError.incomplete) {
                try scope.record(.crew(.edit(series, .mark(tap(55, .drive)))), context: context())
            }
            if !series.hasRoot {
                #expect(throws: CrewError.incomplete) { try scope.record(.crew(.erase(series)), context: context()) }
            }
        }
        let replay = board([last, child, child, first])
        #expect(replay.crewLogs.first?.current?.id == b)
        #expect(replay.crewLogs.first?.versions.count == 3)
        for key in [a, b, root] {
            #expect(replay.crewID(for: key) == root)
            #expect(throws: CrewError.stale) { try replay.record(.delete(key), context: context()) }
        }
        let snapshot = try #require(replay.crewLogs.first)
        let erased = try replay.record(.crew(.erase(snapshot)), context: context())
        #expect(board([child, erased, first, last, first]).crewLogs.isEmpty)
        #expect(board([last, erased]).crewLogs.isEmpty)
        #expect(replay.activity.count == 3)
    }

    @Test func requireReviewOfDifferentBillsAndLinksEvenForIdenticalTimes() throws {
        let root = UUID()
        let a = UUID()
        let b = UUID()
        let raw = try VectorFixtures.load("schemas/fixtures/CrewShift/seattle.json")
        let record = try HomerJSON.decoder.decode(CrewShift.self, from: raw)
        let other = try record.applying(.details(.unpacking, offer: UUID(), terms: .blank))
        let start = try version(root, nil, [], record)
        let left = try version(a, root, [root], record)
        let right = try version(b, root, [root], other)
        let board = board([left, start, right])
        let fork = try #require(board.crewLogs.first)
        var comparison = CrewResolution(fork, in: board)
        let titles = comparison.differences
        for word in [
            "Linked offer", "Part of the job", "Minimum", "Hourly rate", "Time on bill", "Base charge on bill",
        ] {
            #expect(titles.contains(word), "\(word)")
        }
        #expect(!titles.contains("Time marks"))
        #expect(!titles.contains("Earlier readings"))
        for id in [a, b] { comparison.acknowledge(id, true) }
        #expect(comparison.ready)
        comparison.acknowledge(a, false)
        #expect(!comparison.ready)
        #expect(throws: CrewError.conflicting) {
            try board.record(.crew(.choose(comparison, version: b)), context: context())
        }
        comparison.acknowledge(a, true)
        #expect(throws: CrewError.stale) {
            try board.record(.crew(.choose(comparison, version: root)), context: context())
        }
        let choice = try board.record(.crew(.choose(comparison, version: a)), context: context())
        let final = try #require(self.board([choice, right, left, start]).crewLogs.first)
        #expect(final.current?.value.shift == record)
        #expect(Set(final.current?.value.previousIds ?? []) == [a, b])
        #expect(!CrewResolution(final, in: board).ready)
    }

    @Test func logLimitAndExactOfferLink() throws {
        var stream = [EventEnvelope]()
        for n in 0..<30 {
            stream.append(try board(stream).record(.crew(.start(tap(n, .work))), context: context()))
        }
        let full = board(stream)
        #expect(throws: CrewError.shifts) { try full.record(.crew(.start(tap(60, .drive))), context: context()) }
        let review = try #require(full.crewLogs.first)
        let details = CrewChange.details(.packing, offer: UUID(), terms: .blank)
        #expect(throws: CrewError.offer) { try full.record(.crew(.edit(review, details)), context: context()) }
        let entry = try full.record(.crew(.edit(review, .mark(tap(90, .end)))), context: context())
        #expect(entry.privacyParent?.id == review.id)
        #expect(board([entry] + stream).crewLogs.filter(\.open).count == 29)
        let original = try #require(full.crewLogs.last)
        let erase = try full.record(.crew(.erase(original)), context: context())
        #expect(board([entry, erase] + stream).crewLogs.count == 29)
    }

    @Test func disclosureMatrixOneReportOnly() throws {
        let raw = try VectorFixtures.load("schemas/fixtures/CrewShift/seattle.json")
        let record = try HomerJSON.decoder.decode(CrewShift.self, from: raw)
        let review = try CrewReview(record)
        let copy = review.privateFields.map { $0.title + " " + $0.value }.joined(separator: "\n")
        for text in [
            "Earlier 1", "12:28", "12:30", "Corrected", "Entered later", "153 min", "$630.00", "$540.00", "$45.00",
            "15–30 min",
        ] {
            #expect(copy.contains(text), "\(text)")
        }
        let hasFigure = review.request().contains(where: \.isNumber)
        #expect(!hasFigure)
        for n in 0..<8 {
            var selection = CrewDisclosure()
            selection.observed = n & 1 != 0
            selection.billed = n & 2 != 0
            selection.comparison = n & 4 != 0
            let request = review.request(selection)
            #expect(request.contains("153 min") == selection.observed)
            #expect(request.contains("$630.00") == selection.billed)
            #expect(request.contains("$540.00") == selection.comparison)
            #expect(request.contains("$180.00") == selection.comparison)
            #expect(request.contains("I get 180–195 min.") == selection.comparison)
            #expect(request.contains("210 min") == selection.billed)
            #expect(!request.contains("billed min"))
            #expect(!request.contains("09:05") && !request.contains("Earlier") && !request.contains("12:28"))
        }
    }
}
