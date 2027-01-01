import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct PhotoTallyTests {
    let h = UUID(), move = UUID(), home = UUID(), end = UUID(), room = UUID()
    private func place(_ id: UUID? = nil, _ name: String = "Dining") -> RoomProjection {
        .init(id: id ?? room, householdId: h, homeId: home, name: name, kind: .dining)
    }
    private func board(_ rooms: [RoomProjection]? = nil, id: UUID? = nil) throws -> MoveBoard {
        let plan = MoveProjection(
            id: id ?? move, householdId: h, originHomeId: home, destinationHomeId: end, dateWindow: nil,
            captureIntent: .quickEstimate)
        let origin = HomeProjection(
            id: home, householdId: h, address: try MoveAddress.locality(city: "Seattle", state: "WA"), kind: nil)
        return .init(move: plan, homes: [origin], rooms: rooms ?? [place()], items: [], boxes: [])
    }
    private func pick(_ id: String) throws -> QuickPick { try #require(QuickPick.catalog[id]) }
    private func tally(_ draft: QuickRoom? = nil) throws -> PhotoTally {
        try PhotoTally(draft ?? QuickRoom(place()), on: board(), kind: .dining, language: .es)
    }

    @Test func B2572AndB2573RequireAnExplicitKindAndCount() throws {
        var count = try tally()
        let first = try board()
        #expect(count.selected == nil && count.marks.isEmpty && count.changes.isEmpty)
        #expect(count.choices == QuickPick.suggestions(for: .dining))
        #expect(throws: PhotoTallyError.noSelection) { try count.addOne(on: first) }
        #expect(throws: PhotoTallyError.noSelection) { try count.choose(pick("sofa")) }
        try count.choose(pick("chair"))
        #expect(count.status == "0 pieces counted")
        #expect(throws: PhotoTallyError.empty) {
            try count.checked(on: first, owner: h, current: count.original, revision: count.revision)
        }
        try count.addOne(on: first)
        #expect(count.marks.first?.spot == nil && count.marks.first?.name == "Silla")
        #expect(count.changes.first?.summary == "Silla · 0 + 1 = 1")
        #expect(count.original.lines.isEmpty)
    }

    @Test func B2574ToB2577KeepTheUprightPositionAfterResizingAndRejectRepeatedTaps() throws {
        var count = try tally()
        let first = try board()
        try count.choose(pick("chair"))
        for (x, y, w, h): (Double, Double, Double, Double) in [
            (0, 0, 0, 1), (0, 0, 1, 0), (0, 0, -1, 1), (0, 0, 5, .nan), (1, 1, .infinity, 5),
            (-1, 12, 50, 100), (101, 23, 100, 100), (0, -0.1, 100, 100), (0, 100.1, 100, 100),
            (.nan, 2, 3, 4), (.infinity, 0, 3, 4), (0, -.infinity, 3, 4),
        ] {
            #expect(throws: PhotoTallyError.outside) { try count.tap(x: x, y: y, width: w, height: h, on: first) }
        }
        try count.tap(x: 80, y: 120, width: 320, height: 240, on: first)
        let saved = try #require(count.marks.first?.spot)
        #expect(saved.x == 0.25 && saved.y == 0.5)
        let revision = count.revision
        try count.choose(pick("table"))
        for x in [160.0, 164, 135] {
            #expect(throws: PhotoTallyError.overlap(1)) {
                try count.tap(x: x, y: 240, width: 640, height: 480, on: first)
            }
        }
        #expect(count.revision == revision && count.marks.count == 1)
        try count.addOne(on: first)
        try count.tap(x: 0, y: 0, width: 320, height: 240, on: first)
        try count.tap(x: 320, y: 240, width: 320, height: 240, on: first)
        #expect(count.marks.map { $0.spot?.x } == [0.25, nil, 0, 1])
        #expect(count.marks.map { $0.id } == [1, 2, 3, 4])
        #expect(count.changes.first { $0.pick.id == "table" }?.result == 3)
    }

    @Test func B2578ToB2582OnlyRemovePiecesAddedHereAndPreserveEditedFields() throws {
        let first = try board()
        var draft = QuickRoom(place())
        let chair = try pick("chair")
        draft.set(chair, language: .en, count: "001")
        var previous = try #require(draft.line(for: chair))
        previous.fragile = true
        previous.size = .small
        try draft.change(previous)
        try draft.add(.init("Console", count: "2"))
        var count = try tally(draft)
        try count.choose(chair)
        try count.addOne(on: first)
        try count.choose(pick("carton"))
        try count.addOne(on: first)
        try count.choose(chair)
        try count.addOne(on: first)
        #expect(count.changes.first { $0.pick.id == "chair" }?.summary == "Chair · 1 + 2 = 3")
        #expect(count.summary == "5 loose · 1 box")
        let checked = try count.checked(on: first, owner: h, current: draft, revision: count.revision)
        #expect(checked.line(for: chair)?.fragile == true && checked.line(for: chair)?.size == .small)
        #expect(checked.line(for: chair)?.id == previous.id)
        let box = try pick("carton")
        #expect(checked.line(for: box)?.label == "Caja de mudanza")
        #expect(checked.lines[1] == draft.lines[1])
        try count.remove(1)
        #expect(throws: PhotoTallyError.missing) { try count.remove(1) }
        try count.undo()
        #expect(count.marks.map(\.id) == [2])
        let after = try count.checked(on: first, owner: h, current: draft, revision: count.revision)
        #expect(after.line(for: chair) == previous)
        try count.addOne(on: first)
        #expect(count.marks.map(\.id) == [2, 4])
        try count.undo()
        try count.undo()
        #expect(throws: PhotoTallyError.empty) { try count.undo() }
        #expect(count.original == draft && count.changes.isEmpty)
    }

    @Test func B2581LimitWithoutPartialChanges() throws {
        let first = try board()
        let carton = try pick("carton")
        var count = try tally()
        try count.choose(carton)
        for _ in 1...PhotoTally.limit { try count.addOne(on: first) }
        let last = count.revision
        #expect(throws: PhotoTallyError.limit) { try count.addOne(on: first) }
        #expect(count.revision == last && count.summary == "0 loose · 96 boxes")
        try count.remove(12)
        try count.addOne(on: first)
        #expect(count.marks.last?.id == 97 && count.marks.count == 96)
        var draft = QuickRoom(place())
        draft.set(carton, language: .es, count: "300")
        var full = try tally(draft)
        try full.choose(carton)
        #expect(throws: PhotoTallyError.invalid) { try full.addOne(on: first) }
        #expect(full.marks.isEmpty && full.original == draft)
        draft.set(carton, language: .es, count: "?")
        #expect(throws: PhotoTallyError.invalid) { try tally(draft) }
    }

    @Test func B2584AndB2587HandOffToOneCurrentDraftOnly() throws {
        var count = try tally()
        let first = try board()
        let old = count.revision
        try count.choose(pick("chair"))
        try count.addOne(on: first)
        let current = count.revision
        var changed = count.original
        try changed.add(.init("Lamp"))
        for (board, owner, original, token): (MoveBoard, UUID?, QuickRoom, UUID) in [
            (first, h, count.original, old), (first, h, changed, current), (first, nil, count.original, current),
            (first, UUID(), count.original, current), (try board(id: UUID()), h, count.original, current),
            (try board([place(UUID())]), h, count.original, current),
            (try board([place(room, "Patio")]), h, count.original, current),
        ] {
            #expect(throws: PhotoTallyError.changed) {
                try count.checked(on: board, owner: owner, current: original, revision: token)
            }
        }
        #expect(throws: PhotoTallyError.changed) { try count.addOne(on: board(id: UUID())) }
        let draft = try count.checked(on: first, owner: h, current: count.original, revision: current)
        #expect(draft.summary == "1 loose · 0 boxes")
        #expect(!count.accepts(first, owner: h, current: draft))
    }
}
