import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct RentalAdviceTests {
    private struct Case: Decodable {
        let home: RentalWalkHome
        let region: RentalWalkRegion
        let deposit: RentalWalkDeposit
        let checklist: RentalWalkChecklist
        let keys: RentalWalkKeys
        let steps: [String]
        let script: String
    }
    private func file() throws -> SeattleFile {
        try SeattleFile(data: VectorFixtures.load("schemas/fixtures/SeattleRentalFile/apartment.json"))
    }

    @Test func directQuestionsInBothLanguagesBeforeAnythingIsSaved() throws {
        let cases = try VectorFixtures.decode([Case].self, fromVector: "rental-guidance.json")
        #expect(cases.count == 16)
        for row in cases {
            var draft = RentalDraft(home: row.home)
            draft.region = row.region
            draft.deposit = row.deposit
            draft.checklist = row.checklist
            draft.keys = row.keys
            #expect(draft.walk.issue == .pickArea)
            let guide = RentalAdvice(draft.walk)
            #expect(guide.steps.map(\.rawValue) == row.steps)
            #expect(guide.script.rawValue == row.script)
            for spanish in [false, true] {
                let words = RentalWords(spanish: spanish)
                let question = words[guide.script]
                #expect(question.count < 161)
                let includesNumber = question.contains(where: \.isNumber)
                #expect(!includesNumber)
                #expect(!question.contains("http"))
                #expect(question.hasSuffix("?"))
            }
        }
    }

    @Test func eachHomeHasItsOwnScopeAndNoLocationIsInferred() throws {
        var count = 0
        for home in RentalWalkHome.allKnown {
            var draft = RentalDraft(home: home)
            for region in RentalWalkRegion.allKnown {
                draft.region = region
                let local = region == .seattle || region == .washington
                for deposit in RentalWalkDeposit.allKnown {
                    draft.deposit = deposit
                    for sheet in RentalWalkChecklist.allKnown {
                        draft.checklist = sheet
                        for key in RentalWalkKeys.allKnown {
                            draft.keys = key
                            let guidance = RentalAdvice(draft.walk)
                            #expect(guidance.context.contains(.helpCity) == (region == .seattle))
                            #expect(
                                guidance.context.contains(.waReturn) == (local && deposit != .no && home == .leaving))
                            #expect(guidance.context.contains(.waChecklist) == (local && deposit != .no))
                            #expect(guidance.sources.contains(.sourceCity) == (region == .seattle))
                            #expect(guidance.sources.isEmpty == !local)
                            #expect(
                                guidance.sources.allSatisfy { RentalWords.links[$0]?.hasPrefix("https://") == true })
                            #expect(guidance.steps.count == 3 && Set(guidance.steps).count == 3)
                            #expect(
                                guidance.steps.contains(.needFreeCopy) == (local && sheet == .lost && deposit != .no))
                            count += 1
                        }
                    }
                }
            }
        }
        #expect(count == 480)
    }

    @Test func everyCopyIsExactAndSeparateFromThePrivatePreview() throws {
        let parsed = try file()
        let values = try VectorFixtures.decode([String].self, fromVector: "rental-reports.json")
        let previews = SeattlePreview(parsed)
        #expect(previews.rentals.count == 2)
        var reports = [String]()
        for (i, row) in parsed.walks.enumerated() {
            let walk = row.walk
            let preview = previews.rentals[i]
            let text = preview.lines.map(\.detail).joined(separator: "\n")
            #expect(preview.title.contains("Bedroom 2"))
            #expect(text.contains(RentalWords().label(walk.checklist)))
            for area in walk.areas {
                if let detail = area.detail { #expect(text.contains(detail)) }
            }
            for spanish in [false, true] {
                let words = RentalWords(spanish: spanish)
                let marked = try #require(words.report(walk, demo: true))
                #expect(marked.hasPrefix(words[.demoWarning]))
                for include in [false, true] {
                    let report = try #require(words.report(walk, include: include))
                    #expect(!report.contains("Seattle") && !report.contains("Bellevue"))
                    #expect(!report.contains(words[.depositName]) && !report.contains(words[.keyStatus]))
                    for area in walk.areas {
                        if let detail = area.detail { #expect(report.contains(detail) == include) }
                    }
                    reports.append(report)
                }
            }
        }
        #expect(reports == values)
    }

    @Test func editingAFindingCannotSilentlyDropAnyDetailsOrChangeAnotherVisit() throws {
        var d = RentalDraft(home: .entering)
        d.room = .bedroom
        d.number = 2
        d.keys = .receipt
        d.region = .washington
        d.day = CalendarDate(year: 2026, month: 12, day: 25)
        var floor = d.open(.floor)
        #expect(throws: RentalIssue.pickStatus) { try d.apply(floor) }
        let chosen = floor.choose(.concern)
        #expect(chosen)
        #expect(throws: RentalIssue.pickConcern) { try d.apply(floor) }
        floor.concerns = [.mark, .other]
        #expect(throws: RentalIssue.describe) { try d.apply(floor) }
        floor.detail = "Access code 234"
        #expect(throws: RentalIssue.privateText) { try d.apply(floor) }
        #expect(d.areas.isEmpty && RentalWords().report(d.walk) == nil)
        floor.detail = "Raised edge by the window"
        floor.hasPhoto = true
        try d.apply(floor)
        let saved = d.walk
        #expect(d.open(.floor) == floor)
        let refused = floor.choose(.clear)
        #expect(!refused)
        #expect(d.open(.floor) == floor)
        let cleared = floor.choose(.clear, discard: true)
        #expect(cleared)
        #expect(!floor.hasPhoto && floor.detail.isEmpty && floor.concerns.isEmpty)
        var wall = d.open(.walls)
        wall.choose(.blocked)
        try d.apply(wall)
        try d.apply(floor)
        #expect(d.areas.map(\.part) == [.floor, .walls])
        #expect(saved.areas.map(\.condition) == [.concern])
        d.clear(.floor)
        #expect(d.areas.map(\.part) == [.walls])
        let repeatCheck = RentalDraft(after: saved, sameRoom: true)
        #expect(repeatCheck.home == d.home && repeatCheck.room == d.room && repeatCheck.number == 2)
        #expect(repeatCheck.areas.isEmpty && repeatCheck.day == nil && repeatCheck.region == d.region)
        let other = RentalDraft(after: saved, sameRoom: false)
        #expect(other.areas.isEmpty && other.number == 1 && other.day == nil)
        let fresh = RentalDraft(home: .leaving)
        #expect(fresh.keys == .unsure && fresh.region == .unsure && fresh.deposit == .unsure)
    }
}
