import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct SpaceReviewTests {
    let home = SpaceHome()
    private func studio() -> [ItemProjection] {
        [
            home.item("Sectional", 95, 125, plan: .move),
            home.item("Garage shelf", 38, 50, room: home.garage),
            home.item("Guest mattress", 48, 60, room: home.bedroom),
            home.item("Private tools", 110, 130, count: 12, valuable: true, notes: "Private instructions"),
        ]
    }

    @Test func aTrialIsNotADestinationAndTheSavedChoicesAreTheOnlyChanges() throws {
        let items = studio()
        let board = home.board(items)
        var check = SpaceReview(board)
        let opening = check.comparison
        #expect(check.ready && !check.canSave && !opening.trial)
        #expect(check.bedrooms == 0 && opening.home.contains("Studio"))
        #expect(opening.current.quantity == 15 && opening.current.lines == 4)
        #expect(opening.current.volume == "291–365 ft³")
        #expect(opening.after?.verdict == .over)
        #expect(opening.capacity?.contains("150–250 ft³") == true)
        #expect(opening.capacity?.contains("50%") == true)
        #expect(opening.coverage.hasPrefix("3 of 3"))
        #expect(check.rows.filter { $0.room == "Front" }.count == 3)
        #expect(check.suggestion.map(\.id) == [items[0].id, items[2].id, items[1].id])
        check.trySuggestion()
        let report = check.comparison
        #expect(check.selected.count == 3 && check.unanswered == 3 && !check.canSave)
        #expect(report.leaving.volume == "181–235 ft³")
        #expect(report.remaining.volume == "110–130 ft³")
        #expect(report.remaining.quantity == 12 && report.returning.lines == 0)
        #expect(report.before == opening.before && report.after?.verdict == .comfortable)
        #expect(report.current == opening.current && report.current.confidence == 0.6)
        #expect(throws: SpaceReviewError.choices) { try check.commands(on: board, context: home.context) }
        check.choose(.storage, for: items[0].id)
        check.choose(.donate, for: items[1].id)
        for bad in [ItemDisposition.move, .undecided, .unrecognized("elsewhere")] {
            check.choose(bad, for: items[2].id)
            #expect(!check.canSave && check.unanswered == 1)
        }
        check.choose(.sell, for: items[2].id)
        check.choose(.discard, for: items[3].id)
        #expect(check.canSave && check.answers.count == 3 && check.answers[items[3].id] == nil)
        let events = try check.commands(on: home.board(items.reversed()), context: home.context)
        #expect(events.count == 3 && Set(events.map(\.streamId)) == check.selected)
        for event in events {
            guard case .itemDispositionSet(let choice) = event.event else {
                Issue.record("Unexpected write")
                continue
            }
            #expect(event.streamType == .item && choice.itemId == event.streamId)
            #expect(check.answers[choice.itemId] == choice.disposition)
            #expect(event.householdId == home.owner && event.proposalId == nil)
        }
        #expect(board.entries.isEmpty && board.moving.count == 4)
        for word in ["Private", "121", "Garage", "Sectional", "mattress", "storage"] {
            #expect(!SpaceReview.followUp.contains(word))
            #expect(!String(reflecting: report).contains(word))
        }
        check.include(items[0].id, inTrial: false)
        #expect(check.canSave && check.answers.count == 2)
        check.include(items[0].id, inTrial: true)
        #expect(!check.canSave && check.unanswered == 1)
        check.clear()
        #expect(check.comparison == opening)
    }

    @Test func allSubsetsKeepTheirOwnAccurateCountsAndVolumes() throws {
        let sample = try SpaceExamples.load()
        var outcomes = 0
        for series in sample.lists {
            let n = series.counts.count
            let groups = series.bands.enumerated().map {
                home.item("Same label", $0.element[0], $0.element[1], count: series.counts[$0.offset])
            }
            let board = home.board(groups)
            for mask in 0..<(1 << n) {
                var scenario = SpaceReview(board)
                var pieces = 0
                var lines = 0
                var low = 0
                var high = 0
                for i in 0..<n {
                    if mask & (1 << i) != 0 {
                        scenario.include(groups[i].id, inTrial: true)
                    } else {
                        pieces += series.counts[i]
                        lines += 1
                        low += Int((series.bands[i][0] * 100).rounded())
                        high += Int((series.bands[i][1] * 100).rounded())
                    }
                }
                let result = scenario.comparison
                let remaining = result.remaining
                #expect(remaining.lines == lines && remaining.quantity == pieces)
                #expect(remaining.quantity + result.leaving.quantity == result.current.quantity)
                #expect(result.current.lines == n && remaining.unknown == 0)
                if lines == 0 {
                    #expect(result.after == nil && remaining.bounds == nil && remaining.volume == "No items")
                } else {
                    #expect(remaining.bounds?.lowCuFt == Double(low) / 100)
                    #expect(remaining.bounds?.highCuFt == Double(high) / 100)
                    #expect(result.after?.belongings == remaining.bounds)
                }
                #expect(!scenario.canSave)
                outcomes += 1
            }
        }
        #expect(outcomes == 208)
    }

    @Test func suggestionsAreOptionalAndCanNeverEmptyAList() {
        let items = studio()
        var empty = SpaceReview(home.board(items, band: nil))
        #expect(empty.capacity == nil && empty.comparison.after == nil && empty.suggestion.isEmpty)
        empty.trySize(.studio)
        #expect(empty.suggestion.count == 3 && empty.comparison.home == "Trying · Studio")
        empty.trySize(.threeBedroom)
        #expect(empty.suggestion.isEmpty)
        empty.trySize(nil)
        #expect(empty.bedrooms == nil && empty.selected.isEmpty)
        let sofa = home.item("Sofa", 180, 210)
        #expect(SpaceReview(home.board([sofa])).suggestion.isEmpty)
        let pair = [sofa, home.item("Small chair", 30, 44)]
        let single = SpaceReview(home.board(pair))
        #expect(single.suggestion.map(\.id) == [sofa.id])
        let long = SpaceReview(home.board((1...12).map { _ in home.item("Chair", 60, 120) }))
        #expect(long.suggestion.count == 3)
        var check = SpaceReview(home.board(items))
        check.include(items[3].id, inTrial: true)
        check.trySuggestion()
        #expect(check.selected == [items[3].id])
    }

    @Test func aProtectedGroupNeverAppearsInAnAutomaticTrial() throws {
        let safe = home.item("Bench", 20, 30)
        let packed = home.item("Shelf", 110, 150)
        let linked = home.item("Lamp", 54, 58)
        let tagged = home.item("Mattress", 80, 110)
        let items = [
            safe, packed, linked, tagged, home.item("Mirror", 100, 120, fragile: true),
            home.item("Painting", 200, 220, valuable: true), home.item("Battery", 90, 100, notes: "lithium battery"),
            home.item("Dining chairs", 40, 70, count: 6, approximate: true),
            home.item("Cartons", 30, 60, count: 12, category: .boxes),
            home.item("Cabinet", 250, 280, weightMissing: true), home.item("Storage rack", 55, 65, room: UUID()),
        ]
        let boxes = [home.box(1, [linked]), home.box(2, [linked])]
        let before = home.board(items, boxes: boxes)
        let index = StickerIndex(before)
        let line = try #require(index.lines.first { $0.id.id == tagged.id })
        var draft = StickerReview(line, index: index)
        draft.text = "001"
        draft.checked = true
        let events = [
            try before.record(.stickers(draft), context: home.context),
            try before.record(.task(MoveBoard.packedKey(packed.id), done: true), context: home.context),
        ]
        let board = home.board(items, boxes: boxes, events: events)
        var check = SpaceReview(board)
        #expect(check.comparison.current.lines == items.count && check.boxCaution != nil)
        #expect(check.comparison.current.quantity == items.count + 16)
        #expect(check.comparison.current.estimates == 1)
        #expect(check.suggestion.map(\.id) == [safe.id])
        for id in [linked.id, packed.id, tagged.id, UUID(), items.last!.id] { check.include(id, inTrial: true) }
        #expect(check.selected.isEmpty)
        #expect(check.rows.first { $0.id == linked.id }?.blocked?.contains("carton links") == true)
        #expect(check.rows.first { $0.id == tagged.id }?.blocked?.contains("sticker") == true)
        #expect(check.rows.first { $0.id == packed.id }?.blocked?.contains("packed") == true)
        check.trySuggestion()
        check.choose(.storage, for: safe.id)
        #expect(try check.commands(on: board, context: home.context).map(\.streamId) == [safe.id])
    }

    @Test func restoringTheLastLineAndDealingWithMissingSizes() throws {
        let setAside = home.item("Lamp", 1.35, 1.77, count: 4, plan: .donate)
        let unknown = home.item("Shelf", 0, 0, plan: .storage)
        let board = home.board([setAside, unknown])
        var review = SpaceReview(board)
        let first = review.comparison
        #expect(first.current.quantity == 0 && first.after == nil && first.setAside.unknown == 1)
        #expect(first.setAside.bounds == nil && first.setAside.volume == "1 size to review")
        review.include(unknown.id, inTrial: true)
        #expect(review.selected.isEmpty)
        review.include(setAside.id, inTrial: true)
        review.choose(.discard, for: setAside.id)
        #expect(review.answers == [setAside.id: .move])
        let trial = review.comparison
        #expect(trial.remaining.quantity == 4 && trial.returning.quantity == 4 && trial.leaving.lines == 0)
        #expect(trial.after?.verdict == .comfortable && trial.remaining.volume == "1.35–1.77 ft³")
        #expect(try review.commands(on: board, context: home.context).map(\.streamId) == [setAside.id])
        let unsized = home.item("Shelf", 0, 0)
        let open = SpaceReview(home.board(studio() + [unsized]))
        #expect(open.suggestion.isEmpty && open.comparison.current.bounds == nil)
        #expect(open.comparison.after == nil && open.comparison.remaining.unknown == 1)
    }

    @Test func aStoredSizeOrChangedInventoryStopsTheOldChoice() throws {
        let items = studio()
        let board = home.board(items)
        var preview = SpaceReview(board)
        preview.include(items[1].id, inTrial: true)
        preview.choose(.storage, for: items[1].id)
        let original = items[1]
        let live = items.map { $0.id == original.id ? $0.withDisposition(.sell) : $0 }
        let another = home.item(original.label, 38, 50, room: home.garage)
        var situations = [
            home.board(items, band: .twoBedroom), home.board(items, id: UUID()), home.board(items, band: nil),
            home.board(items, boxes: [home.box(1, [original])]),
            home.board(items + [another]), home.board(live), home.board(items.filter { $0.id != original.id }),
            home.board(
                items,
                events: [try board.record(.task(MoveBoard.packedKey(original.id), done: true), context: home.context)]),
        ]
        for version in [
            another,
            home.item("Changed", 38, 50, id: original.id, room: home.garage),
            home.item(original.label, 38, 50, id: original.id, room: home.bedroom),
            home.item(original.label, 38, 50, id: original.id, room: home.garage, count: 2),
            home.item(original.label, 38, 51, id: original.id, room: home.garage),
        ] {
            situations.append(home.board(items.map { $0.id == original.id ? version : $0 }))
        }
        let foreign = SpaceHome()
        situations.append(foreign.board([foreign.item(original.label, 38, 50, id: original.id)]))
        for changed in situations {
            #expect(!preview.current(changed))
            #expect(throws: SpaceReviewError.changed) { try preview.commands(on: changed, context: home.context) }
        }
        let twice = SpaceReview(home.board(items + [original]))
        #expect(!twice.ready && twice.suggestion.isEmpty)
        let unrelated = try board.record(.task("set-up-lamp", done: true), context: home.context)
        #expect(preview.current(home.board(items, events: [unrelated])))
        #expect(preview.current(board) && preview.canSave)
    }

    @Test func aReturnToPlanningDoesNotReleaseTheHandoffRecord() throws {
        let items = studio()
        let board = home.board(items)
        let pickup = try board.record(.stage(.pickup), context: home.context)
        let dock = home.board(items, events: [pickup])
        let off = try dock.record(
            .condition(items[0].id, .item, .withheld, detail: nil, capture: nil), context: home.context)
        let arrived = try dock.record(.stage(.delivery), context: home.context)
        let next = home.board(items, events: [pickup, off, arrived])
        let line = try #require(Reconciliation(next).lines.first { $0.id == items[0].id })
        var count = SeparateReview(line, on: next)
        count.choice = .here
        count.confirmed = true
        let saved = try next.record(.separate(count), context: home.context)
        let back = try next.record(.stage(.planning), context: home.context)
        for phase in [dock, next] {
            var trial = SpaceReview(phase)
            trial.trySuggestion()
            #expect(!trial.ready && trial.selected.isEmpty)
            #expect(throws: SpaceReviewError.closed) { try trial.commands(on: phase, context: home.context) }
        }
        let again = home.board(items, events: [pickup, off, arrived, saved, back])
        #expect(again.stage == .planning && again.observations.count == 1 && again.separateRecords.count == 1)
        var trial = SpaceReview(again)
        for item in items { trial.include(item.id, inTrial: true) }
        #expect(trial.selected.isEmpty)
        #expect(trial.suggestion.isEmpty && trial.comparison.current.lines == items.count)
    }
}
