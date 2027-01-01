import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct QuickRoomTests {
    let h = UUID(), move = UUID(), home = UUID(), end = UUID(), room = UUID()
    private func place(_ id: UUID? = nil, _ name: String = "Reading room") -> RoomProjection {
        .init(id: id ?? room, householdId: h, homeId: home, name: name, kind: .living)
    }
    private func board(_ rooms: [RoomProjection]? = nil, items: [ItemProjection] = [], boxes: [BoxProjection] = [])
        throws -> MoveBoard
    {
        let plan = MoveProjection(
            id: move, householdId: h, originHomeId: home, destinationHomeId: end, dateWindow: nil,
            captureIntent: .quickEstimate)
        let origin = HomeProjection(
            id: home, householdId: h, address: try MoveAddress.locality(city: "Seattle", state: "WA"), kind: nil)
        return .init(move: plan, homes: [origin], rooms: rooms ?? [place()], items: items, boxes: boxes)
    }
    private func cmd() -> CommandContext { .init(deviceId: UUID(), hlcGenerator: HLCGenerator()) }

    @Test func everySuggestionStartsAtZeroAndTheDisplayedLanguageSurvivesReview() throws {
        let initial = try board()
        var used = Set<String>()
        for kind in RoomKind.allKnown {
            let catalog = QuickPick.suggestions(for: kind)
            #expect(catalog.last?.id == "carton")
            #expect(Set(catalog.map(\.id)).count == catalog.count)
            #expect(QuickPick.title(kind, .en) != QuickPick.title(kind, .es))
            used.formUnion(catalog.map(\.id))
            for language in QuickPick.Language.allCases {
                var draft = QuickRoom(place())
                #expect(draft.lines.isEmpty)
                for suggestion in catalog {
                    try draft.step(suggestion, language: language, by: 1)
                    let row = try #require(draft.line(for: suggestion))
                    #expect(row.label == suggestion.name(language) && row.quantity == 1)
                    #expect(row.fragile == suggestion.fragile && row.size == suggestion.size)
                    #expect(
                        QuickPick.duplicateKey(suggestion.name(.es)) == QuickPick.duplicateKey(suggestion.name(.en)))
                }
                var review = try QuickRoomReview(draft, on: initial)
                #expect(review.pieces == catalog.count - 1 && review.boxes == 1)
                #expect(!review.ready && review.duplicates.isEmpty)
                #expect(throws: RoomListError(.approval)) { try review.events(on: initial, context: cmd()) }
                review.confirmCounts(true)
                let entries = try review.events(on: initial, context: cmd())
                #expect(Set(entries.map(\.id)).count == catalog.count)
                #expect(Set(entries.map(\.streamId)).count == catalog.count)
                for entry in entries {
                    try entry.validate()
                    #expect(entry.actor.kind == .user)
                }
            }
        }
        #expect(used.count == 50)
        #expect(QuickPick.suggestions(for: .unrecognized("loft")) == QuickPick.suggestions(for: .other))
    }

    @Test func repeatedTapsKeepTheChoiceAndDoNotOverwriteRenamedGroups() throws {
        let chair = try #require(QuickPick.catalog["chair"])
        var draft = QuickRoom(place())
        for _ in 0..<6 { try draft.step(chair, language: .es, by: 1) }
        var selected = try #require(draft.lines.first)
        #expect(draft.lines.count == 1 && selected.label == "Silla" && selected.quantity == 6)
        selected.fragile = true
        selected.size = .large
        try draft.change(selected)
        try draft.step(chair, language: .en, by: -1)
        #expect(draft.lines[0].id == selected.id && draft.lines[0].fragile && draft.lines[0].size == .large)
        selected = draft.lines[0]
        selected.label = "Blue chair"
        try draft.change(selected)
        #expect(draft.line(for: chair) == nil && selected.quantity == 5)
        draft.set(chair, language: .en, count: "3")
        try draft.add(.init("Spare chair", count: "2", size: .chair))
        #expect(draft.lines.map(\.label) == ["Blue chair", "Chair", "Spare chair"])
        selected.label = "Silla"
        try draft.change(selected)
        #expect(draft.lines[0].id == selected.id)
        #expect(draft.line(for: chair)?.quantity == 3)
        let b = try board()
        var review = try QuickRoomReview(draft, on: b)
        #expect(review.duplicates == Set(draft.lines.prefix(2).map(\.id)))
        review.confirmCounts(true)
        #expect(throws: RoomListError(.duplicate)) { try review.events(on: b, context: cmd()) }
        review.confirmDuplicates(true)
        #expect(try review.events(on: b, context: cmd()).count == 3)
        draft.remove(selected.id)
        draft.set(chair, language: .es, count: "")
        #expect(draft.summary == "2 loose · 0 boxes")
        #expect(try !QuickRoomReview(draft, on: b).ready)
        #expect(throws: RoomListError(.stale)) { try draft.change(selected) }
        draft.set(chair, language: .en, count: "1")
        try draft.step(chair, language: .es, by: -1)
        #expect(draft.line(for: chair) == nil)
    }

    @Test func fourSeparateCartonsAndGroupedBooksHaveDifferentCommands() throws {
        let carton = try #require(QuickPick.catalog["carton"])
        let books = try #require(QuickPick.catalog["book"])
        let other = place(UUID())
        let last = BoxProjection(
            id: UUID(), householdId: h, homeId: home, roomId: other.id, number: 9999,
            contentsSummary: "Moving box", fragile: false, captureIds: [], itemIds: [])
        let b = try board([place(), other], boxes: [last])
        var draft = QuickRoom(place())
        draft.set(carton, language: .en, count: "4")
        draft.set(books, language: .es, count: "247")
        var review = try QuickRoomReview(draft, on: b)
        #expect(review.summary == "247 loose · 4 boxes" && review.existing.isEmpty)
        #expect(review.numbers[draft.lines[0].id] == [1, 2, 3, 4])
        review.confirmCounts(true)
        let entries = try review.events(on: b, context: cmd())
        #expect(entries.count == 5)
        var printed = [Int]()
        for entry in entries {
            switch entry.event {
            case .boxAdded(let value):
                #expect(value.itemIds.isEmpty && value.captureIds.isEmpty)
                #expect(value.roomId == room && value.contentsSummary == "Moving box")
                printed.append(value.number)
            case .itemAdded(let value):
                #expect(value.roomId == room && value.quantity == 247 && !value.quantityIsEstimate)
                #expect(value.label == "Libro" && value.category == .books)
                #expect(value.volume.lowCuFt == 0.03 * 247 && value.volume.highCuFt == 0.14 * 247)
                #expect(value.weight.lowLb == 0.4 * 247 && value.weight.highLb == 3 * 247)
                #expect(value.volume.method == "packed_size_v1" && value.weight.confidence == 0.3)
                #expect(entry.provenance.contains { $0.extractor.task == "packed_size_v1" && $0.confidence == 0.3 })
            default: Issue.record("Only a label or an undecided item belongs in a quick estimate")
            }
        }
        #expect(printed == [1, 2, 3, 4])
        let changed = try board([place(), other])
        #expect(throws: RoomListError(.stale)) { try review.events(on: changed, context: cmd()) }
    }

    @Test func aBadLastInputKeepsTheDraftAndNeverTruncatesOrDefaults() throws {
        let b = try board()
        var draft = QuickRoom(place())
        let book = try #require(QuickPick.catalog["book"])
        try draft.add(.init("Hammock"))
        for raw in ["-1", "05.5", "1 2", "1e2", "0.1", "501", "1,000", "１２", "2477"] {
            draft.set(book, language: .es, count: raw)
            #expect(throws: RoomListError(.quantity, 2)) { try QuickRoomReview(draft, on: b) }
            #expect(throws: RoomListError(.quantity)) { try draft.step(book, language: .en, by: 1) }
            #expect(draft.line(for: book)?.count == raw && draft.lines.count == 2)
        }
        draft.set(book, language: .en, count: "500")
        #expect(throws: RoomListError(.quantity)) { try draft.step(book, language: .es, by: 1) }
        #expect(try QuickRoomReview(draft, on: b).pieces == 501)
        draft.set(book, language: .en, count: "0")
        for bad in ["gate code: 7294", "=A5", "Cup\u{202e}"] {
            var test = draft
            try test.add(.init(bad))
            #expect(throws: RoomListError(.privateText, 2)) { try QuickRoomReview(test, on: b) }
        }
        var long = draft
        try long.add(.init(String(repeating: "z", count: 201)))
        #expect(throws: QuickRoomProblem.name(2)) { try QuickRoomReview(long, on: b) }
        var big = draft
        try big.add(.init("Furniture", count: "90", size: .sofa))
        #expect(throws: QuickRoomProblem.size(2)) { try QuickRoomReview(big, on: b) }
        var split = draft
        try split.add(.init("Boxes", count: "300", size: .carton))
        #expect(throws: RoomListError(.rows, 2)) { try QuickRoomReview(split, on: b) }
        split.remove(draft.lines[0].id)
        #expect(try QuickRoomReview(split, on: b).boxes == 300)
    }

    @Test func firstReviewUsesTheSelectedRoomEvenForLongAndMatchingNames() throws {
        let name = String(repeating: "x", count: 150)
        let a = place(room, name)
        let other = place(UUID(), name)
        let b = try board([other, a])
        var draft = QuickRoom(a)
        try draft.add(.init(name))
        var review = try QuickRoomReview(draft, on: b)
        review.confirmCounts(true)
        let entries = try review.events(on: b, context: cmd())
        guard case .itemAdded(let item) = entries[0].event else {
            Issue.record("Expected piece")
            return
        }
        #expect(item.label == name && item.roomId == a.id)
        let changed = try board([other, place(room, "New name")])
        #expect(throws: RoomListError(.stale)) { try QuickRoomReview(draft, on: changed) }
        #expect(throws: RoomListError(.stale)) { try review.events(on: changed, context: cmd()) }
    }
}
