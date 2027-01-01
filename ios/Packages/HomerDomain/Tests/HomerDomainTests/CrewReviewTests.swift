import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct CrewReviewTests {
    private struct Examples: Decodable {
        struct Wall: Decodable {
            let local, zone: String
            let minute, offset: Int?
        }
        struct Sample: Decodable {
            struct Difference: Decodable {
                let direction: String
                let delta: [Int]
            }
            let name: String
            let times: [String: Int]
            let complete: Bool
            let bill: CrewBill
            let total, minutes, cents: [Int]?
            let timeDiff, priceDiff: Difference?
        }
        let walls: [Wall]
        let durations: [Duration]
        let bills: [Sample]
        struct Duration: Decodable {
            let text: String
            let minutes: Int?
            let valid: Bool
            enum CodingKeys: CodingKey { case text, minutes }
            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                text = try c.decode(String.self, forKey: .text)
                minutes = try c.decodeIfPresent(Int.self, forKey: .minutes)
                valid = c.contains(.minutes)
            }
        }
    }

    private func examples() throws -> Examples {
        try VectorFixtures.decode(Examples.self, fromVector: "crew-time.json")
    }

    @Test func wallClocksAndDurations() throws {
        let data = try examples()
        #expect(data.walls.count == 119)
        #expect(data.durations.count == 49)
        for item in data.walls {
            let reading = try? CrewMoment(local: item.local, zone: item.zone)
            #expect(reading?.minute == item.minute, "\(item.local) \(item.zone)")
            #expect(reading?.offset == item.offset, "\(item.local) \(item.zone)")
            if let reading {
                #expect(reading.local == item.local)
                #expect(try CrewMoment(local: item.local, zone: reading.zoneText) == reading)
            }
        }
        for item in data.durations {
            if item.valid {
                #expect(try CrewBillInput.duration(item.text) == item.minutes, "\(item.text)")
            } else {
                #expect(throws: CrewError.duration) { try CrewBillInput.duration(item.text) }
            }
        }
    }

    @Test func transitionsUseElapsedTime() throws {
        func elapsed(_ start: String, _ a: String, _ end: String, _ b: String) throws -> Int {
            let at = Date(timeIntervalSince1970: 1_900_000_000)
            let first = try CrewMoment(local: start, zone: a).mark(.work, source: .entered, now: at)
            let last = try CrewMoment(local: end, zone: b).mark(.end, source: .entered, now: at)
            return try CrewReview(CrewShift.start(first).applying(.mark(last))).observed.work
        }
        #expect(try elapsed("2027-03-14 01:55", "seattle", "2027-03-14 03:15", "seattle") == 20)
        #expect(try elapsed("2027-11-07 01:55", "earlier", "2027-11-07 01:15", "later") == 20)
        #expect(try elapsed("2028-02-29 23:55", "-08:00", "2028-03-01 01:15", "-07:00") == 20)
        #expect(throws: CrewError.gap) { try CrewMoment(local: "2027-03-14 02:05", zone: "seattle") }
        #expect(throws: CrewError.repeated) { try CrewMoment(local: "2027-11-07 01:05", zone: "seattle") }
    }

    private func tap(_ minute: Int, _ kind: CrewStampActivity) throws -> CrewStamp {
        try .capture(kind, now: Date(timeIntervalSince1970: 1_800_000_000 + Double(minute * 60) + 59.9999), zone: .gmt)
    }

    @Test func compareEveryIndependentBill() throws {
        let samples = try examples().bills
        #expect(samples.count == 157)
        func array(_ input: ClosedRange<Int>?) -> [Int]? { input.map { [$0.lowerBound, $0.upperBound] } }
        for row in samples {
            var marks = [CrewStamp]()
            var cursor = 0
            for kind in [CrewStampActivity.work, .drive, .pause, .wait, .unseen] {
                let value = try #require(row.times[kind.rawValue])
                if value > 0 {
                    marks.append(try tap(cursor, kind))
                    cursor += value
                }
            }
            marks.append(try tap(cursor, row.complete ? .end : .work))
            let terms = try CrewBillInput(row.bill).terms()
            #expect(terms == row.bill)
            let value = try CrewReview(.init(part: .wholeMove, offerId: nil, marks: marks, retired: [], bill: terms))
            #expect(value.observed.elapsed == cursor)
            #expect(array(value.time?.total) == row.total, "\(row.name)")
            #expect(array(value.time?.billed) == row.minutes, "\(row.name)")
            #expect(array(value.price?.cents) == row.cents, "\(row.name)")
            for (diff, expected) in [(value.timeDifference, row.timeDiff), (value.priceDifference, row.priceDiff)] {
                #expect(diff?.direction.rawValue == expected?.direction, "\(row.name)")
                #expect(array(diff?.delta) == expected?.delta, "\(row.name)")
            }
        }
    }

    @Test func missedRestartCorrectionAndOpenInterval() throws {
        var log = try CrewShift.start(tap(0, .work))
        let pause = try tap(77, .pause)
        let drive = try tap(122, .drive)
        log = try log.applying(.mark(pause)).applying(.mark(drive))
        let restart = try #require(tap(92, .work).moment).mark(.work, source: .entered, now: tap(123, .work).enteredAt)
        log = try log.applying(.mark(restart)).applying(.mark(tap(147, .wait))).applying(.mark(tap(159, .work)))
        let end = try tap(203, .end)
        let fixed = try #require(tap(205, .end).moment).mark(.end, source: .corrected, now: tap(209, .end).enteredAt)
        let bill = try #require(examples().bills.first?.bill)
        log = try log.applying(.mark(end)).applying(.details(.pickup, offer: nil, terms: bill))
        #expect(try CrewReview(log).observed.work == 151)
        log = try log.applying(.correct(end, with: fixed))
        let check = try CrewReview(log)
        #expect(log.retired == [end])
        #expect(check.observed.work == 153)
        #expect(check.observed.pause == 15)
        #expect(check.observed.wait == 12)
        #expect(check.observed.drive == 25)
        #expect(check.observed.elapsed == 205)
        #expect(check.timeDifference?.delta == 15...30)
        #expect(check.priceDifference?.delta == 4500...9000)
        #expect(throws: CrewError.stale) { try log.applying(.remove(end)) }
        let open = try CrewReview(log.applying(.remove(fixed)))
        #expect(open.observed.elapsed == 159)
        #expect(open.log.retired == [end, fixed])
        #expect(open.time == nil)
        #expect(open.price == nil)
    }

    @Test func joiningAnAccidentalIntervalRequiresBothReadings() throws {
        let start = try tap(0, .work)
        let pause = try tap(50, .pause)
        let restart = try tap(65, .work)
        let drive = try tap(68, .drive)
        let end = try tap(80, .end)
        let log = try CrewShift.start(start).applying(.mark(pause)).applying(.mark(restart))
            .applying(.mark(drive)).applying(.mark(end))
        #expect(log.restartAfterExcluding(pause) == restart)
        #expect(log.restartAfterExcluding(start) == nil)
        #expect(log.restartAfterExcluding(restart) == nil)
        #expect(log.restartAfterExcluding(end) == nil)
        #expect(throws: CrewError.sameActivity) { try log.applying(.remove(pause)) }
        #expect(throws: CrewError.stale) { try log.applying(.join(pause, restart: drive)) }
        #expect(throws: CrewError.stale) { try log.applying(.join(drive, restart: end)) }
        let after = try log.applying(.join(pause, restart: restart))
        #expect(after.marks == [start, drive, end])
        #expect(after.retired == [pause, restart])
        #expect(try CrewReview(after).observed.work == 68)
        #expect(try CrewReview(log).observed.work == 53)
        #expect(throws: CrewError.stale) { try after.applying(.join(pause, restart: restart)) }
    }

    @Test func invalidTransitionsAndTamperedPaperwork() throws {
        let initial = try tap(0, .work)
        let start = try CrewShift.start(initial)
        #expect(throws: CrewError.first) { try CrewShift.start(tap(0, .pause)) }
        #expect(throws: CrewError.first) { try start.applying(.remove(initial)) }
        #expect(throws: CrewError.sameTime) { try start.applying(.mark(tap(0, .end))) }
        #expect(throws: CrewError.sameTime) { try start.applying(.mark(tap(0, .drive))) }
        #expect(throws: CrewError.sameActivity) { try start.applying(.mark(tap(1, .work))) }
        #expect(throws: CrewError.order) { try start.applying(.mark(tap(-1, .drive))) }
        #expect(throws: CrewError.long) { try start.applying(.mark(tap(1441, .end))) }
        #expect(throws: CrewError.long) { try start.applying(.mark(tap(1440, .pause))) }
        #expect(try CrewReview(start.applying(.mark(tap(1440, .end)))).observed.work == 1440)
        #expect(throws: CrewError.ended) { try start.applying(.mark(tap(5, .end))).applying(.mark(tap(8, .work))) }
        #expect(throws: CrewError.future) {
            try CrewMoment(minute: initial.minute + 1, offset: 0).mark(.work, source: .entered, now: initial.enteredAt)
        }
        #expect(throws: CrewError.clock) {
            try CrewMoment(minute: initial.minute - 1, offset: 0).mark(.drive, source: .clock, now: initial.enteredAt)
        }
        #expect(throws: CrewError.date) { try CrewMoment(minute: .max, offset: 0) }
        #expect(throws: CrewError.offset) { try CrewMoment(minute: initial.minute, offset: .min) }
        var row = CrewBillInput()
        row.recording = .up
        row.increment = "15"
        row.minimum = "61"
        #expect(throws: CostError.minimum) { try row.terms() }
        row.recording = .minute
        #expect(row.increment.isEmpty)
        row.increment = "15"
        #expect(throws: CrewError.bill) { try row.terms() }
        row.increment = ""
        row.basis = .worker
        row.rate = "55"
        row.workers = "2"
        row.varies = true
        #expect(row.workers.isEmpty)
        row.basis = .crew
        #expect(!row.varies && row.rate.isEmpty)
        row.workers = "3"
        #expect(throws: CrewError.bill) { try row.terms() }
        row.workers = ""
        row.outside = "1441"
        #expect(throws: CrewError.bill) { try row.terms() }
    }
}
