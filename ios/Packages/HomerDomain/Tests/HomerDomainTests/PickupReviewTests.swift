import Foundation
import Testing

@testable import HomerDomain

private struct PickupExamples: Decodable {
    struct Path: Decodable {
        let path, options: [String]
        let title, note: String
        let script: String?
        let issues: [String]?
        let access, sheet: Bool?
    }
    struct Reading: Decodable {
        let left, wait, need, kind, advice: String
        let amount, after: Int?
    }
    struct Invalid: Decodable {
        let left, wait, need: String
        let errors: [String]
    }
    let paths: [Path]
    let blocked: [[String]]
    let cases: [Reading]
    let invalid: [Invalid]
    let bad: [String]
    static func load() throws -> Self {
        try VectorFixtures.decode(Self.self, fromVector: "pickup.json")
    }
}

@Suite struct PickupReviewTests {
    typealias Key = PickupWords.Phrase
    typealias Review = PickupReview

    @Test func onlyConfirmedCustodyAndAnOfficeAnswerCanLeadToScheduling() throws {
        let sample = try PickupExamples.load()
        #expect(sample.paths.count == 12)
        for row in sample.paths {
            let keys = row.path.compactMap(Key.init)
            #expect(keys.count == row.path.count)
            let page = try #require(Review.review(keys))
            #expect(page.title.rawValue == row.title && page.note.rawValue == row.note)
            #expect(page.script?.rawValue == row.script)
            #expect(page.options.map(\.rawValue) == row.options)
            #expect(page.issues.map(\.rawValue) == (row.issues ?? []))
            #expect(page.access == (row.access ?? false) && page.sheet == (row.sheet ?? false))
            if page.options.contains(.timing) || page.sheet { #expect(keys.first == .keepCare) }
            for option in Key.allCases {
                let valid = sample.paths.contains { $0.path == row.path + [option.rawValue] }
                if (Review.review(keys + [option]) != nil) != valid {
                    Issue.record("A path accepted the wrong option at \(row.path) with \(option)")
                }
            }
        }
        for row in sample.blocked {
            let keys = row.compactMap(Key.init)
            #expect(keys.count == row.count && Review.review(keys) == nil)
        }
        let en = PickupWords()
        let es = PickupWords(spanish: true)
        for key in Key.allCases {
            #expect(!en(key).isEmpty && !es(key).isEmpty && en(key) != es(key))
        }
        #expect(
            PickupWords.references.compactMap { $0.url?.host } == [
                "www.utc.wa.gov", "www.fmcsa.dot.gov", "www.seattle.gov",
            ])
        #expect(Key.allCases.compactMap(\.url).count == 3)
    }

    @Test func missingZeroOneAnEntireDayAndTimeShortfallsAgreeInBothLanguages() throws {
        let sample = try PickupExamples.load()
        #expect(Set(sample.cases.map(\.kind)).count == 9)
        for input in sample.cases {
            let out = Review.calculate(left: input.left, wait: input.wait, need: input.need)
            let value = try #require(out.result)
            #expect(out.errors.isEmpty)
            #expect(value.kind.rawValue == input.kind && value.advice.rawValue == input.advice)
            #expect(value.amount == input.amount && value.after == input.after)
            #expect(value.left == Int(input.left) && value.wait == Int(input.wait) && value.need == Int(input.need))
            for spanish in [false, true] {
                let words = PickupWords(spanish: spanish)
                let sentence = value.summary(words)
                #expect(!sentence.contains("{") && !sentence.contains("}"))
                if let amount = input.amount {
                    let unit = spanish ? "minuto" : "minute"
                    #expect(sentence.contains("\(amount) \(unit)"))
                    #expect(sentence.contains("\(amount) \(unit)s") == (amount != 1))
                }
                let rows = value.details(words)
                let count = 1 + (value.wait == nil ? 0 : 2) + (value.need == nil ? 0 : 1)
                #expect(rows.count == count)
                if let after = input.after {
                    let output = rows.first { $0.label == words(.afterWait) }
                    #expect(output?.duration.hasPrefix("\(after) ") == true)
                }
            }
        }
        for input in sample.invalid {
            let out = Review.calculate(left: input.left, wait: input.wait, need: input.need)
            #expect(out.errors.map(\.rawValue) == input.errors && out.result == nil)
        }
        #expect(sample.bad.count >= 51)
        for bad in sample.bad + [String(repeating: "8", count: 100_000)] {
            let left = Review.calculate(left: bad, wait: "40", need: "60")
            let wait = Review.calculate(left: "90", wait: bad, need: "60")
            let need = Review.calculate(left: "90", wait: "40", need: bad)
            #expect(left.result == nil && left.errors == [.badLeft])
            #expect(wait.result == nil && wait.errors == [.badWait])
            #expect(need.result == nil && need.errors == [.badNeed])
        }
    }

    @Test func checkAgainstIndependentFinishTimes() throws {
        var checked = 0
        for limit in 0...42 {
            for duration in 1...43 {
                let unknown = Review.calculate(left: String(limit), wait: "", need: String(duration))
                let target: Key =
                    limit == 0 ? .expired : duration > limit ? .tooLong : duration == limit ? .now : .latest
                let expectedAmount = limit == 0 || duration == limit ? nil : abs(limit - duration)
                if unknown.result?.kind != target || unknown.result?.amount != expectedAmount {
                    Issue.record("Unknown start with cutoff \(limit) and duration \(duration)")
                    return
                }
                for start in 0...43 {
                    let finish = start + duration
                    let reading = Review.calculate(left: String(limit), wait: String(start), need: String(duration))
                        .result
                    let expected: Key
                    if limit == 0 {
                        expected = .expired
                    } else if start >= limit {
                        expected = .noRoom
                    } else if finish == limit {
                        expected = .exact
                    } else if finish < limit {
                        expected = .margin
                    } else {
                        expected = .shortBy
                    }
                    let distance: Int? = start >= limit || finish == limit ? nil : abs(finish - limit)
                    if reading?.kind != expected || reading?.amount != distance {
                        Issue.record("With cutoff \(limit), start \(start) and finish \(finish)")
                        return
                    }
                    checked += 1
                }
            }
        }
        #expect(checked == 81356)
    }

    @Test func withdrawAnswersInputsAndButtonsAfterChangesOrLeaving() throws {
        for reply in [Key.waiting, .newWindow, .canceled, .substitute] {
            var flow = Review()
            let initial = flow.revision
            #expect(flow.apply(.choose(.waiting), from: initial) == false)
            #expect(flow.apply(.back, from: initial) == false)
            #expect(flow.edit(.left, "90", from: initial) == false)
            for step in [Key.keepCare, reply, .timing] {
                let old = flow.revision
                let prior = flow.page
                let oldPath = flow.path
                #expect(flow.apply(.switchLanguage, from: old) == true)
                #expect(flow.page == prior && flow.path == oldPath)
                #expect(flow.apply(.choose(step), from: old) == false)
                let presented = flow.revision
                #expect(flow.apply(.choose(step), from: presented) == true)
                #expect(flow.apply(.choose(step), from: presented) == false)
            }
            #expect(flow.spanish)
            let page = flow.revision
            let empty = flow.entry
            #expect(flow.edit(.left, "90", from: page) == true)
            #expect(flow.edit(.wait, "40\n", from: page) == true)
            #expect(flow.edit(.need, "60", from: page) == true)
            #expect(flow.apply(.calculate(empty), from: page) == false)
            let paste = flow.entry
            #expect(flow.apply(.calculate(paste), from: page) == true)
            #expect(flow.check?.result == nil && flow.check?.errors == [.badWait])
            #expect(flow.text(.wait) == "40\n")
            let corrected = flow.revision
            #expect(flow.edit(.wait, "40", from: page) == false)
            #expect(flow.edit(.wait, "40", from: corrected) == true)
            #expect(flow.check == nil)
            #expect(flow.apply(.calculate(paste), from: corrected) == false)
            let entry = flow.entry
            #expect(flow.apply(.calculate(entry), from: corrected) == true)
            #expect(flow.apply(.calculate(entry), from: corrected) == false)
            let ready = try #require(flow.check?.result)
            #expect(ready.kind == .shortBy && ready.amount == 10 && ready.after == 50)
            #expect(flow.apply(.switchLanguage, from: flow.revision) == true)
            #expect(flow.check?.result == ready && !flow.spanish && flow.text(.wait) == "40")
            #expect(flow.edit(.need, "50", from: flow.revision) == true)
            #expect(flow.check == nil)
            #expect(flow.apply(.calculate(flow.entry), from: flow.revision) == true)
            #expect(flow.check?.result?.kind == .exact)
            let old = flow.revision
            flow.hide()
            #expect(flow.revision != old && flow.check == nil && flow.page?.sheet == true)
            #expect(Review.Field.allCases.allSatisfy { flow.text($0).isEmpty })
            #expect(flow.edit(.wait, "40", from: old) == false)
            #expect(flow.edit(.wait, "30", from: flow.revision) == true)
            #expect(flow.apply(.back, from: flow.revision) == true)
            #expect(flow.text(.wait).isEmpty)
            #expect(flow.apply(.back, from: flow.revision) == true)
            #expect(flow.apply(.back, from: flow.revision) == true)
            #expect(flow.apply(.choose(.keepCare), from: initial) == false)
            #expect(flow.apply(.choose(.unclear), from: flow.revision) == true)
            #expect(flow.apply(.choose(.timing), from: flow.revision) == false)
            #expect(flow.apply(.issue(.crew), from: flow.revision) == false)
            #expect(flow.apply(.restart, from: flow.revision) == true)
            #expect(flow.path.isEmpty)
            #expect(flow.apply(.leave, from: flow.revision) == true)
            #expect(flow.page == nil && flow.path.isEmpty && flow.check == nil)
            #expect(flow.apply(.switchLanguage, from: flow.revision) == false)
        }
    }

    @Test func issuesRequireAnOfferedDestinationAndConsumeThePlan() throws {
        for sample in try PickupExamples.load().paths {
            for topic in TruckGuide.topics {
                var flow = Review(spanish: true)
                for key in sample.path.compactMap(Key.init) {
                    #expect(flow.apply(.choose(key), from: flow.revision) == true)
                }
                let shown = flow.revision
                let permitted = sample.issues?.contains(topic.rawValue) == true
                #expect(flow.apply(.issue(topic), from: shown) == permitted)
                if permitted {
                    #expect(flow.page == nil && flow.path.isEmpty)
                    #expect(flow.apply(.issue(topic), from: shown) == false)
                } else {
                    #expect(flow.revision == shown && flow.page != nil)
                }
            }
        }
    }
}
