import Foundation
import HomerContracts
import HomerDomain
import Testing
@testable import HomerData

/// The browser and Swift read precisely the same fixture. No special in-test adapter.
@Suite struct SeattleFileTests {
    private func bytes() throws -> Data {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { root.deleteLastPathComponent() }
        return try Data(contentsOf: root.appendingPathComponent(
            "HomerContracts/Tests/HomerContractsTests/Fixtures/SeattleBook/example.json"))
    }

    private func change(_ original: String, _ replacement: String) throws -> Data {
        let contents = String(decoding: try bytes(), as: UTF8.self)
        try #require(contents.contains(original))
        return Data(contents.replacingOccurrences(of: original, with: replacement).utf8)
    }

    private let generator = HLCGenerator()
    private let device = UUID()
    private func command() -> CommandContext { .init(deviceId: device, hlcGenerator: generator) }

    @Test func exactRoundTripRejectsUnknownFieldsVersionsAndGuideExamples() throws {
        _ = try SeattleFile(data: bytes())
        #expect(throws: SeattleFileError.demo) { try SeattleFile(data: change("\"demo\": false", "\"demo\": true")) }
        #expect(throws: SeattleFileError.size) { try SeattleFile(data: Data(repeating: 1, count: SeattleFile.limit + 1)) }
        for pair in [
            ("homer.seattle/1", "homer.seattle/2"), ("\"demo\": false", "\"demo\": false, \"householdId\": \"surprise\""),
            ("\"startOn\":", "\"customField\": 27, \"startOn\":"), ("\"method\": \"professional\"","\"method\": \"walking\""),
            ("2027-01-09","2027-02-30"), ("\"carrier\": \"Sample carrier\",",""), ("\"number\": 1,", "\"number\": 10000,")
        ] {
            let modified = try change(pair.0, pair.1)
            #expect(throws: SeattleFileError.format) { try SeattleFile(data: modified) }
        }
    }

    @Test func rejectForeignReferencesSensitiveTextAndInconsistentMoney() throws {
        for (find,replace) in [
            ("Sample broker","Door code 4321"), ("Sample carrier","Keypad: 8765"), ("Mugs","Passcode is 1058"),
            ("Seattle","123 Main St"), ("Example truck","Door code ８８２２"), ("Bellevue","Bell\u{202e}vue"),
            ("\"fromState\": \"WA\"", "\"fromState\": \"XX\""), ("\"registration\": \"UTC 42\"", "\"registration\": \"UTC 88\""),
            ("2027-01-09","2027-01-01"), ("\"number\": 1,", "\"number\": 2,"), ("\"currency\": \"USD\"", "\"currency\": \"EUR\""),
            ("\"amountCents\": 30000", "\"amountCents\": 0"), ("\"amountCents\": 30000", "\"amountCents\": 1000000000"),
            ("\"access\"","\"task-not-in-the-guide\""), ("\"kind\": \"agreed\"","\"kind\": \"proposed\""),
            ("\"state\": \"submitted\"", "\"state\": \"unknown\""), ("\"type\": \"box\"", "\"type\": \"household\""),
            ("\"disposition\": \"move\"", "\"disposition\": \"donate\""), ("000000000001", "000000000002"),
            ("\"subjectId\": \"a0300000-5254-427a-8230-000000000007\"","\"subjectId\": \"a0300000-5254-427a-8230-000000000009\"")
        ] {
            let modified = try change(find,replace)
            #expect(throws: SeattleFileError.self) { try SeattleFile(data: modified) }
        }
    }

    @Test func confirmedCopyRemapsIDsAndReplaysOneIsolatedMove() throws {
        let file = try SeattleFile(data: bytes())
        #expect(file.route == .washington)
        #expect(file.requestedCents == 240000)
        #expect(file.paidCents == 30000)
        #expect(file.moving.count == 2)
        let store = try HouseholdStore()
        let initial = try Commands.createHousehold(context: command())
        try store.append(initial)
        let home = initial[0].streamId
        let context = command()
        let imported = try file.prepare(in: home, context: context)
        let retry = try file.prepare(in: home, context: context)
        #expect(imported.events.map(\.id) == retry.events.map(\.id))
        #expect(imported.events.map(\.event) == retry.events.map(\.event))
        #expect(Set(imported.events.map(\.id)).count == imported.events.count)
        #expect(Set(imported.events.map(\.hlc)).count == imported.events.count)
        #expect(imported.events.allSatisfy { $0.householdId == home && $0.deviceId == device && $0.recordedAt == nil })
        let encoded = String(decoding: try HomerJSON.encoder.encode(imported.events), as: UTF8.self)
        #expect(!encoded.lowercased().contains("a0300000-5254-427a-8230"))
        #expect(encoded.contains("seattle_import"))
        #expect(try store.moveBoard(id: imported.moveID) == nil)
        try store.append(Array(imported.events.reversed()))
        try store.append(retry.events)
        let b = try #require(try store.moveBoard(id: imported.moveID))
        let selected = try #require(b.selected)
        #expect(b.offers.count == 2)
        #expect(selected.id != file.book.selected)
        #expect(selected.value.baselineId == b.offers[0].id)
        #expect(b.plan?.method == .professional)
        #expect(b.stage == .delivery)
        #expect(b.checks[selected.id]?.value.result == .matched)
        #expect(b.carrierChecks[selected.id]?.value.result == .discrepancy)
        #expect(b.conflicts.count == 1)
        #expect(b.done.count == 3)
        #expect(b.schedule(today: .civil(Date())).filter(\.done).count == 3)
        #expect(b.rooms.count == 2)
        #expect(b.origin?.address.line1 == "")
        #expect(b.destination?.address.city == "Bellevue")
        #expect(b.pickup?.earliestOn == file.book.profile.pickupOn)
        #expect(b.items.count == 2)
        #expect(b.moving.count == 1)
        #expect(b.moving.first?.label == "Item 02 · Oak table")
        #expect(b.items.contains { $0.disposition == .donate })
        let box = try #require(b.boxes.first)
        #expect(box.contentsSummary == "Mugs")
        #expect(box.hasReached(.packed))
        #expect(box.hasReached(.loaded))
        #expect(!box.hasReached(.delivered))
        let count = Reconciliation(b)
        #expect(count.received == 1 && count.missing == 1 && count.damaged == 1 && count.unchecked == 0)
        #expect(b.observations.first?.value.offerId == b.offers[0].id)
        #expect(b.observations.first?.occurredAt == file.book.conditions[0].occurredAt)
        #expect(b.issues.count == 2)
        #expect(b.openIncidents.count == 3)
        #expect(b.journal.count == 1)
        #expect(b.charges.count == 2)
        #expect(MoveBalance(b).differenceCents == 140015)
        #expect(MoveBalance(b).requestedCents == 240000)
        let report = try #require(b.observations.last)
        let draft = try ClaimDraft(board: b, incidentID: report.id)
        #expect(draft.text.contains("Reported in saved guide"))
        #expect(draft.text.contains("Repair") && draft.text.contains("$321.00"))
        #expect(!draft.text.contains("Mugs") && !draft.text.contains("Stool"))
        let another = try file.prepare(in: home, context: command())
        #expect(another.moveID != imported.moveID)
        try store.append(another.events)
        let second = try #require(try store.moveBoard(id: another.moveID))
        #expect(second.items.count == 2 && second.boxes.count == 1 && second.charges.count == 2)
        #expect(second.move.originHomeId != b.move.originHomeId)
        #expect(Set(b.entries.map(\.id)).isDisjoint(with: Set(second.entries.map(\.id))))
        try store.append(b.batch(.condition(box.id, .box, .received, detail: "Found", capture: nil),
                                context: command(), custody: command()))
        let found = try #require(try store.moveBoard(id: b.move.id))
        #expect(found.openIncidents.count == 2 && Reconciliation(found).missing == 0)
        #expect(try store.moveBoard(id: second.move.id)?.openIncidents.count == 3)
    }

    @Test func savingThePreviewRequiresTheOriginalActiveHousehold() throws {
        let store = try HouseholdStore()
        let original = try Commands.createHousehold(context: command())
        let file = try SeattleFile(data: bytes())
        let proposal = try file.prepare(in: original[0].streamId, context: command(), packing: .mover, priority: .timing)
        #expect(throws: SeattleFileError.account) { try store.saveSeattleImport(proposal) }
        #expect(try store.homes().isEmpty)
        try store.append(original)
        let wrong = try file.prepare(in: UUID(), context: command())
        #expect(throws: SeattleFileError.account) { try store.saveSeattleImport(wrong) }
        #expect(try store.homes().isEmpty)
        try store.saveSeattleImport(proposal)
        try store.saveSeattleImport(proposal)
        #expect(try store.homes().count == 2)
        #expect(try store.moves().count == 1)
        let b = try #require(try store.moveBoard(id: proposal.moveID))
        #expect(b.plan?.priority == .timing && b.plan?.packing == .mover)
        #expect(b.observations.count == file.book.conditions.count)
    }

    @Test func sameStateCheckCannotBeReusedAfterChangingTheRoute() throws {
        let file = try SeattleFile(data: change("\"toState\": \"WA\"", "\"toState\": \"IL\""))
        #expect(file.route == .interstate)
        let store = try HouseholdStore()
        let initial = try Commands.createHousehold(context: command())
        let imported = try file.prepare(in: initial[0].streamId, context: command())
        try store.append(initial + imported.events)
        let b = try #require(try store.moveBoard(id: imported.moveID))
        let selected = try #require(b.selected)
        #expect(b.checks[selected.id]?.value.source == .waUtc)
        let review = OfferReview(board: b, offer: selected, now: file.book.checks[1].occurredAt)
        #expect(review.checkLabel.contains("Recheck"))
        #expect(b.route == .interstate)
        let unknown = try SeattleFile(data: change("\"toState\": \"WA\"", "\"toState\": \"\""))
        #expect(unknown.route == .unknown)
    }

    @Test func packedLoosePiecesStaySeparateAndCanBeReopened() throws {
        let store = try HouseholdStore()
        let initial = try Commands.createHousehold(context: command())
        var copy = try #require(JSONSerialization.jsonObject(with: bytes()) as? [String:Any])
        var items = try #require(copy["items"] as? [[String:Any]])
        items[1]["label"] = "Lamp"
        items[1]["packed"] = true
        copy["items"] = items
        let file = try SeattleFile(data: JSONSerialization.data(withJSONObject: copy))
        let imported = try file.prepare(in: initial[0].streamId, context: command())
        try store.append(initial + imported.events)
        let b = try #require(try store.moveBoard(id: imported.moveID))
        let piece = try #require(b.moving.first)
        #expect(b.needsPacking.isEmpty)
        #expect(BoxPlanner(b).cartons.isEmpty)
        #expect(b.stage == .delivery)
        #expect(throws: PackingPlanError.handoff) { try PackingRequest(b, role: .household) }
        let beforePickup = MoveBoard(move: b.move, rooms: b.rooms, items: b.items, boxes: b.boxes,
            events: [try b.record(.task(MoveBoard.packedKey(piece.id),done:true),context:command())])
        #expect(throws: PackingPlanError.empty) { try PackingRequest(beforePickup, role: .household) }
        try store.append([b.record(.task(MoveBoard.packedKey(piece.id), done:false), context: command())])
        let reopened = try #require(try store.moveBoard(id: imported.moveID))
        #expect(reopened.needsPacking.map(\.id) == [piece.id])
        // Changing a local packed check after delivery never reopens online packing.
        #expect(throws: PackingPlanError.handoff) { try PackingRequest(reopened, role: .household) }
        let planning = MoveBoard(move: reopened.move, rooms: reopened.rooms, items: reopened.items, boxes: reopened.boxes)
        #expect(try PackingRequest(planning, role: .household).count == 1)
    }
}
