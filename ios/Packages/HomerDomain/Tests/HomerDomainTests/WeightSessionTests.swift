import Foundation
import Testing

@testable import HomerDomain

@Suite struct WeightSessionTests {
    @Test func truckQuestionWithoutMoveStorageOrTicket() throws {
        var w = WeightSession(spanish: true)
        #expect(w.owner == nil && w.prompt == .ask && w.sources.isEmpty)
        w.choose(.us)
        w.choose(.origin)
        w.choose(.disclosed)
        w.reviewQuestion()
        #expect(w.preview == w.words[.demand])
        #expect(w.consent == .confirmDemand)
        #expect(throws: WeightProblem(.reviewFirst)) { try w.question(in: nil, owner: nil) }
        w.approve(true)
        #expect(try w.question(in: nil, owner: nil) == w.words[.demand])
        w.setLanguage()
        #expect(!w.approved && !w.spanish && w.preview == WeightWords()[.demand])
        w.approve(true)
        w.suspend()
        #expect(!w.approved)
        w.back()
        w.choose(.wa)
        #expect(w.guide.method == .unknown && w.guide.moment == .unknown)
        w.choose(.before)
        w.reviewQuestion()
        #expect(w.preview == w.words[.prices] && !w.approved)
        #expect(w.consent == .privateCopy)
        w.back()
        w.choose(.started)
        w.reviewQuestion()
        #expect(w.preview == w.words[.papers])
        w.reviewNote()
        #expect(w.step == .question && !w.canKeep)
        w.close()
        #expect(!w.approved && w.preview == nil && w.step == .stale)
    }
    @Test func noPastedNamesAndNoAutomaticTransfers() throws {
        let pasted = [
            "Example reference 12345\nGPS 47.600, −122.300\nDoor code 1234\nGross 13,120 lb\nTare 8,150 lb\nNet 5,970 lb"
        ]
        var w = WeightSession()
        w.enter()
        let old = w.revision
        w.write(.gross, "12,000")
        #expect(throws: WeightProblem(.changedReadings)) { try w.read(pasted, for: .first, revision: old) }
        #expect(throws: WeightProblem(.unusable)) { try w.read(pasted + pasted, for: .first, revision: w.revision) }
        #expect(throws: WeightProblem(.changedReadings)) { try w.read(pasted, for: .second, revision: w.revision) }
        w.confirmPairs(true)
        try w.read(pasted, for: .first, revision: w.revision)
        #expect(!w.confirmed && w.step == .lines && w.chosen.isEmpty && w.candidates.count == 3)
        w.select(.gross, true)
        #expect(throws: WeightProblem(.chooseNumber)) { try w.apply() }
        w.select(.tare, true)
        w.select(.printed, true)
        w.setLanguage()
        #expect(w.chosen.isEmpty)
        w.select(.tare, true)
        try w.apply()
        #expect(w.values == [.gross: "12,000", .tare: "8,150"] && w.candidates.isEmpty && w.target == nil)
        #expect(throws: WeightProblem(.confirmPairs)) { try w.compare() }
        w.reweigh(true)
        try w.read(pasted, for: .second, revision: w.revision)
        w.select(.againPrinted, true)
        try w.apply()
        #expect(w.values[.printed] == nil && w.values[.againPrinted] == "5,970")
        w.confirmPairs(true)
        try w.compare()
        #expect(w.result?.next?.net == 597000 && w.prompt == .papers)
        w.reviewQuestion()
        w.approve(true)
        w.includeFigures(true)
        #expect(!w.approved)
        let text = try #require(w.preview)
        for privateDetail in ["GPS", "Door", "1234", "reference", "Example", "47.600", "13,120"] {
            #expect(!text.contains(privateDetail))
        }
        w.approve(true)
        #expect(try w.question(in: nil, owner: nil) == text)
        w.back()
        #expect(!w.include && !w.approved)
        w.back()
        w.reweigh(false)
        #expect(!w.confirmed && w.values[.againPrinted] == nil && w.result == nil)
        w.confirmPairs(true)
        w.write(.tare, "12,500")
        #expect(!w.confirmed)
        #expect(throws: WeightProblem(.reversed, .gross)) { try w.compare() }
        w.write(.tare, "8500")
        w.confirmPairs(true)
        try w.compare()
        w.reviewNote()
        #expect(w.step == .result)
        w.reviewQuestion()
        #expect(w.include == false && !w.approved)
        w.restart()
        #expect(!w.changed && w.step == .guide && w.preview == nil)
    }
    @Test func pastedLinesDiscardedOnInterruptionOrBack() throws {
        var w = WeightSession()
        w.enter()
        let lines = ["NET 5990 lb"]
        try w.read(lines, for: .first, revision: w.revision)
        w.select(.printed, true)
        w.suspend()
        #expect(w.step == .readings && !w.changed && w.chosen.isEmpty)
        try w.read(lines, for: .first, revision: w.revision)
        w.back()
        #expect(w.candidates.isEmpty && w.values.isEmpty)
        w.write(.printed, String(repeating: "1", count: 100000))
        #expect(throws: WeightProblem(.invalid, .printed)) { try w.compare() }
        w.write(.printed, "59.00")
        w.confirmPairs(true)
        try w.compare()
        w.reviewQuestion()
        w.approve(true)
        w.observe(nil, owner: UUID())
        #expect(w.step == .stale && !w.changed && !w.approved)
    }
}
