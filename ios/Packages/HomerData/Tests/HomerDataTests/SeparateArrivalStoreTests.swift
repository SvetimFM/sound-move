import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct SeparateArrivalStoreTests {
    private let device = UUID()
    private let clock = HLCGenerator()
    private func command() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }

    private func bytes(_ name: String = "fixtures/SeattleSeparateFile/example") throws -> Data {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { root.deleteLastPathComponent() }
        return try Data(contentsOf: root.appendingPathComponent("schemas/\(name).json"))
    }
    private func held(_ store: HouseholdStore) throws -> (SeattleTestMove, UUID) {
        let h = try SeattleTestMove(store)
        try h.add("Camera\nDesk")
        let id = try #require(try h.board.items.first { $0.label == "Camera" }?.id)
        try h.act(.stage(.pickup))
        try h.act(.condition(id, .item, .withheld, detail: "With household", capture: nil))
        try h.act(.stage(.delivery))
        return (h, id)
    }
    private func choice(_ board: MoveBoard, _ id: UUID, _ choice: SeparateChoice) throws -> SeparateReview {
        let line = try #require(Reconciliation(board).lines.first { $0.id == id })
        var draft = SeparateReview(line, on: board)
        draft.choice = choice
        if draft.needsCount { draft.count = String(line.quantity) }
        draft.confirmed = true
        return draft
    }

    @Test func sameDecisionSurvivesRestartButCannotSaveTwiceOrMoveToAnotherHousehold() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("replay.sqlite").path
        let store = try HouseholdStore(path: path)
        let (h, id) = try held(store)
        let first = try h.board
        let review = try choice(first, id, .here)
        let old = try choice(first, id, .shipment)
        let context = h.command()
        let count = try store.eventCount()
        let trail = try store.custodyTrail(move: h.moveID, household: h.householdID)
        let foreign = try SeattleTestMove(HouseholdStore())
        #expect(throws: SeparateError.changed) { try foreign.store.saveSeparate(review, context: context) }
        let decision = try store.saveSeparate(review, context: context)
        #expect(try store.eventCount() == count + 1)
        let disk = try HouseholdStore(path: path)
        let after = try #require(try disk.moveBoard(id: h.moveID))
        let record = try #require(after.separateRecords.first)
        #expect(record.id == decision && record.value.subjectId == id && !record.fromGuide)
        #expect(record.value.pickupId == first.observations.first?.id)
        #expect(record.recordedAt == nil && record.value.previousIds.isEmpty)
        let row = try #require(after.entries.first { $0.streamId == decision })
        #expect(row.custodyLink == nil && row.custodySubject == nil)
        #expect(try disk.custodyTrail(move: h.moveID, household: h.householdID) == trail)
        #expect(first.observations == after.observations && first.charges == after.charges && first.plan == after.plan)
        #expect(after.settledRooms.first?.items.map(\.id) == [id])
        #expect(throws: (any Error).self) { try disk.saveSeparate(review, context: context) }
        #expect(throws: (any Error).self) { try disk.saveSeparate(old, context: h.command()) }
        let remove = try choice(after, id, .apart)
        #expect(throws: SeparateError.changed) { try disk.saveSeparate(remove, context: context) }
        #expect(try disk.eventCount() == count + 1)
        try disk.append([row.withRecordedAt(Date().addingTimeInterval(20))])
        try h.act(.journal(.note, "Spare blanket", capture: nil))
        let change = try disk.saveMoveAction(
            .separate(remove), moveID: h.moveID, householdID: h.householdID,
            context: h.command(), custody: h.command())
        let latest = try h.board
        #expect(latest.separateRecords.last?.id == change)
        #expect(latest.separateRecords.last?.value.previousIds == [decision])
        #expect(latest.settledRooms.isEmpty)
        #expect(Reconciliation(latest).itemCount.total == 1)
        #expect(Reconciliation(latest).itemCount.withheld == 1)
    }

    @Test func ignoredInsertCannotReturnAConfirmationOrLeaveAPartialImport() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("interrupted.sqlite").path
        let store = try HouseholdStore(path: path)
        let (h, id) = try held(store)
        let review = try choice(h.board, id, .here)
        let context = h.command()
        let count = try store.eventCount()
        let queue = try DatabaseQueue(path: path)
        try queue.write { db in
            try db.execute(
                sql: """
                    CREATE TRIGGER omitChoice BEFORE INSERT ON events WHEN NEW.type='move.separate_recorded'
                    BEGIN SELECT RAISE(IGNORE); END
                    """)
        }
        #expect(throws: SeparateError.timing) { try store.saveSeparate(review, context: context) }
        #expect(try store.eventCount() == count)
        #expect(try h.board.settledRooms.isEmpty)
        let file = try SeattleFile(data: bytes())
        let batch = try file.prepare(in: h.householdID, context: h.command())
        #expect(throws: SeattleFileError.incomplete) { try store.saveSeattleImport(batch) }
        #expect(try store.eventCount() == count)
        #expect(try store.moves().count == 1)
        #expect(try store.homes().count == 2)
        #expect(try store.moveBoard(id: batch.moveID) == nil)
        try queue.write { db in try db.execute(sql: "DROP TRIGGER omitChoice") }
        try store.saveSeparate(review, context: context)
        try store.saveSeattleImport(batch)
        #expect(try store.moveBoard(id: batch.moveID)?.separateRecords.count == 4)
        #expect(try store.moves().count == 2)
    }

    @Test func anIgnoredDeletionRollsBackThePickupAndEveryDependentRecord() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("erase.sqlite").path
        let store = try HouseholdStore(path: path)
        let (h, id) = try held(store)
        let pickup = try #require(try h.board.observations.first?.id)
        let first = try store.saveSeparate(choice(h.board, id, .here), context: h.command())
        let second = try store.saveSeparate(choice(h.board, id, .apart), context: h.command())
        let queue = try DatabaseQueue(path: path)
        let original = try store.eventCount()
        let pending = try store.pendingEventDeletions().count
        for interrupted in [pickup, first, second] {
            try queue.write { db in
                try db.execute(
                    sql: """
                        CREATE TRIGGER omitErasure BEFORE INSERT ON events
                        WHEN NEW.type='subject.deleted' AND NEW.streamId='\(interrupted.uuidString)'
                        BEGIN SELECT RAISE(IGNORE); END
                        """)
            }
            #expect(throws: MoveErasureError.incomplete) { try h.act(.delete(pickup)) }
            let same = try h.board
            #expect(same.observations.first?.id == pickup)
            #expect(same.separateRecords.map(\.id) == [first, second])
            #expect(try store.eventCount() == original)
            #expect(try store.pendingEventDeletions().count == pending)
            try queue.write { db in try db.execute(sql: "DROP TRIGGER omitErasure") }
        }
        try h.act(.delete(pickup))
        let erased = try h.board
        #expect(erased.separateRecords.isEmpty && erased.observations.isEmpty)
        #expect(try store.pendingEventDeletions().count == pending + 3)
    }

    @Test func oneErasureHandlesHundredsOfCorrectionsAndTheirOutOfOrderReturn() throws {
        let store = try HouseholdStore()
        let (h, camera) = try held(store)
        let board = try h.board
        let pickup = try #require(board.observations.first?.id)
        let other = try #require(board.items.first { $0.id != camera }?.id)
        try h.act(.condition(other, .item, .withheld, detail: nil, capture: nil))
        let desk = try store.saveSeparate(choice(h.board, other, .here), context: h.command())
        var changes = [EventEnvelope]()
        for position in 0..<360 {
            let value = MoveSeparateRecorded(
                type: "move.separate_recorded", moveId: h.moveID, subject: .item,
                subjectId: camera, pickupId: pickup, expected: 1,
                choice: position.isMultiple(of: 2) ? .here : .apart,
                previousIds: changes.last.map { [$0.streamId] } ?? [])
            let context = h.command()
            let (actor, sources) = EventEnvelopeBuilder.userActionProvenance(context: context)
            let event = try EventEnvelopeBuilder.makeEnvelope(
                index: 1, householdId: h.householdID, streamType: .moveEntry, streamId: UUID(),
                event: .moveSeparateRecorded(value), actor: actor, provenance: sources, proposalId: nil,
                context: context)
            changes.append(event)
        }
        try store.append(Array(changes.reversed()))
        let before = try h.board
        #expect(before.separateRecords.count == changes.count + 1)
        let targets = Set(changes.map(\.streamId) + [pickup])
        try h.act(.delete(pickup))
        let after = try h.board
        #expect(after.separateRecords.map(\.id) == [desk])
        #expect(Reconciliation(after).itemCount.personal == 1)
        let removed = try store.pendingEventDeletions()
        #expect(Set(removed.map(\.subjectId)).isSuperset(of: targets))
        #expect(!removed.contains { $0.subjectId == desk })
        try store.append(Array(changes.prefix(8)))
        #expect(try h.board.separateRecords.map(\.id) == [desk])
    }

    @Test func latePickupAndItemDecisionsAreRemovedWithoutLosingOtherLines() throws {
        for erasePickup in [true, false] {
            let store = try HouseholdStore()
            let (h, id) = try held(store)
            let first = try h.board
            let camera = try #require(first.items.first { $0.id == id })
            let desk = try #require(first.items.first { $0.id != id })
            let late = try first.record(.separate(choice(first, id, .shipment)), context: h.command())
            let before = try store.reviewRemoval(of: camera)
            try store.saveSeparate(choice(first, id, .here), context: h.command())
            try store.saveSeparate(choice(h.board, id, .apart), context: h.command())
            try h.act(.condition(desk.id, .item, .missing, detail: "Trace", capture: nil))
            let prior = try h.board
            let checks = prior.separateRecords
            let review = try store.reviewRemoval(of: camera)
            #expect(review.separateRecords == 2)
            #expect(throws: MoveInputError.reference) {
                try store.removeItem(before, including: [], context: h.command())
            }
            let stale = try choice(prior, id, .here)
            if erasePickup {
                let pickup = try #require(prior.observations.first { $0.value.subjectId == id })
                try store.saveMoveAction(
                    .delete(pickup.id), moveID: h.moveID, householdID: h.householdID,
                    context: h.command(), custody: h.command())
            } else {
                try store.removeItem(review, including: [], context: h.command())
            }
            try store.append([late])
            let targets = Set(checks.map(\.id) + [late.streamId])
            let old = prior.entries.filter { targets.contains($0.streamId) }
            try store.append(old + [late])
            let remaining = try h.board
            #expect(remaining.separateRecords.isEmpty)
            #expect(remaining.items.contains(camera) == erasePickup)
            #expect(remaining.items.contains(desk) && remaining.openIncidents.count == 1)
            #expect(remaining.observations.map(\.value.subjectId) == [desk.id])
            #expect(throws: (any Error).self) { try store.saveSeparate(stale, context: h.command()) }
            let pending = try store.pendingEventDeletions()
            #expect(Set(pending.map(\.subjectId)).isSuperset(of: targets))
            #expect(
                try store.pendingEnvelopes().allSatisfy { entry in
                    if case .moveSeparateRecorded = entry.event { return false }
                    return true
                })
        }
    }

    @Test func boxRemovalKeepsIndependentConditionReportsButErasesPrivateDecisions() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let added = try BoxCommands.addBox(
            householdId: h.householdID, homeId: h.board.move.originHomeId,
            roomId: h.roomID, number: 7, contentsSummary: "Desk lamp", fragile: true, captureIds: [], itemIds: [],
            context: h.command())
        try h.store.appendNative([added.envelope])
        let id = added.boxId
        let held = try h.act(.condition(id, .box, .withheld, detail: "Keep apart", capture: nil))
        try h.act(.stage(.delivery))
        let b = try h.board
        let carton = try #require(b.boxes.first)
        let stale = try h.store.reviewBoxRemoval(carton, in: h.moveID)
        let late = try b.record(.separate(choice(b, id, .shipment)), context: h.command())
        let eventID = try h.store.saveSeparate(choice(b, id, .here), context: h.command())
        #expect(throws: BoxRemoval.Error.changed) { try h.store.removeBox(stale, context: h.command()) }
        let current = try h.store.reviewBoxRemoval(carton, in: h.moveID)
        #expect(current.separateRecords == 1 && current.custodyRecords == 0)
        #expect(throws: BoxHandoffError.held) {
            try h.store.recordBoxCustody(
                householdId: h.householdID, boxId: id, custodyPoint: .delivered,
                who: .me, occurredAt: Date(), context: h.command())
        }
        #expect(try h.board.boxes.first?.custodyByPoint.isEmpty == true)
        try h.store.removeBox(current, context: h.command())
        try h.store.append([late])
        let after = try h.board
        #expect(after.separateRecords.isEmpty && after.boxes.isEmpty)
        #expect(after.observations.map(\.id) == [held])
        let removals = try h.store.pendingEventDeletions()
        #expect(Set(removals.map(\.subjectId)).isSuperset(of: [eventID, late.streamId]))
    }

    @Test func staleMoveRemovalAndHouseholdWipeProtectAgainstAnOfflineDecision() throws {
        for entireHousehold in [true, false] {
            let (h, id) = try held(HouseholdStore())
            let early = try h.board
            let preview = try h.store.reviewMoveRemoval(h.moveID, in: h.householdID)
            let late = try early.record(.separate(choice(early, id, .shipment)), context: h.command())
            try h.store.saveSeparate(choice(early, id, .here), context: h.command())
            let edit = try choice(h.board, id, .apart)
            if entireHousehold {
                try h.store.wipeLocalHouseholdCompletely(
                    householdId: h.householdID, captureBlobStore: makeTestBlobStore(),
                    documentBlobStore: makeTestDocumentBlobStore(), keyStore: InMemoryHouseholdKeyStore())
            } else {
                #expect(throws: MoveErasureError.changed) { try h.store.removeMove(preview, context: h.command()) }
                let current = try h.store.reviewMoveRemoval(h.moveID, in: h.householdID)
                try h.store.removeMove(current, context: h.command())
            }
            #expect(throws: SeparateError.changed) { try h.store.saveSeparate(edit, context: h.command()) }
            try h.store.append([late])
            #expect(try h.store.moveBoard(id: h.moveID) == nil)
            #expect(
                try h.store.pendingEnvelopes().allSatisfy { entry in
                    if case .moveSeparateRecorded = entry.event { return false }
                    return true
                })
        }
    }

    @Test func ordinaryAndProtectedCopiesKeepRealReportsPrivatePlacementsAndWholeGroups() throws {
        let plain = try SeattleCopyReader(data: bytes("vectors/seattle-off-load"))
        let protected = try SeattleCopyReader(data: bytes("vectors/seattle-off-load-locked"))
        #expect(protected.plain == nil)
        let file = try #require(plain.plain)
        let unlocked = try protected.unlock("Test only - lamps in the reading room")
        #expect(file.version == "9" && file.walks.isEmpty && file.separate.count == 6)
        #expect(
            file.separate == unlocked.separate && file.book == unlocked.book && file.worksheets == unlocked.worksheets)
        let preview = SeattlePreview(file)
        let notices = try #require(preview.records.first { $0.title == "Review pickup" })
        #expect(notices.lines.count == 1 && notices.lines[0].title.contains("Rug"))
        let places = try #require(preview.records.first { $0.title == "New rooms and care" })
        #expect(places.lines.contains { $0.detail.hasPrefix("History") && $0.detail.contains("Photo studio") })
        #expect(
            places.lines.contains {
                $0.detail.hasPrefix("Current · Brought home separately") && $0.detail.contains("Reading room")
            })
        let household = try Commands.createHousehold(context: command())
        let owner = household[0].streamId
        let context = command()
        let first = try file.prepare(in: owner, context: context)
        let retry = try unlocked.prepare(in: owner, context: context)
        let other = try unlocked.prepare(in: owner, context: command())
        #expect(first.moveID == retry.moveID && first.moveID != other.moveID)
        #expect(first.events.map(\.id) == retry.events.map(\.id))
        #expect(first.events.map(\.event) == retry.events.map(\.event))
        #expect(
            first.events.allSatisfy { row in
                row.provenance.contains {
                    $0.extractor.task == "seattle_import" && $0.extractor.taskVersion == "9"
                }
            })
        let json = String(decoding: try HomerJSON.encoder.encode(first.events), as: UTF8.self).lowercased()
        #expect(!json.contains("d45c8a9c-0470-4ba7-a227-"))
        let store = try HouseholdStore()
        let peer = try HouseholdStore()
        try store.append(household)
        try store.saveSeattleImport(first)
        let count = try store.eventCount()
        try store.saveSeattleImport(retry)
        #expect(try store.eventCount() == count)
        try peer.append(household)
        try peer.append(Array(first.events.reversed()))
        try peer.append(first.events)
        try store.saveSeattleImport(other)
        let independent = try #require(try store.moveBoard(id: other.moveID))
        for db in [store, peer] {
            let board = try #require(try db.moveBoard(id: first.moveID))
            let cargo = Reconciliation(board)
            let units = cargo.itemCount
            let day = CalendarDate(year: 2027, month: 4, day: 22)
            let home = HomeScreenIndex(board, today: day)
            #expect(board.stage == .closed && board.separateRecords.count == 6)
            for stop in UtilityHome.allCases {
                let state = UtilityStop(board, home: stop)
                #expect(state.date?.description == (stop == .old ? "2027-04-22" : "2027-04-19"))
                #expect(board.done.contains(state.completion) && board.done.contains(state.dayCompletion))
                #expect(!board.done.contains(stop == .old ? "services-old" : "services-new"))
                let otherStop = UtilityStop(independent, home: stop)
                #expect(otherStop.completion != state.completion && otherStop.bookingID != state.bookingID)
                #expect(independent.done.contains(otherStop.completion))
                #expect(independent.done.contains(otherStop.dayCompletion))
            }
            #expect(Set(independent.separateRecords.map(\.id)).isDisjoint(with: board.separateRecords.map(\.id)))
            #expect(Set(independent.observations.map(\.id)).isDisjoint(with: board.observations.map(\.id)))
            #expect(Set(independent.items.map(\.id)).isDisjoint(with: board.items.map(\.id)))
            #expect(board.separateRecords.allSatisfy { $0.fromGuide })
            let actual = [
                units.total, units.loaded, units.received, units.damaged, units.missing, units.unchecked,
                units.withheld, units.personal, units.separateConflicts,
            ]
            #expect(actual == [6, 4, 3, 2, 2, 1, 3, 2, 1])
            #expect(cargo.boxCount.total == 0 && cargo.boxCount.personal == 1 && cargo.boxCount.withheld == 1)
            #expect(board.boxes.count == 1 && board.boxes[0].custodyByPoint.isEmpty)
            #expect(home.overview.delivered == 0 && home.overview.personal == 2 && home.overview.personalBoxes == 1)
            #expect(home.overview.privateReviews.first?.label.contains("Camera") == true)
            #expect(home.overview.carePlans == 1)
            #expect(home.directory.matching("Reading room").first?.pieces == 2)
            #expect(home.directory.matching("Photo studio").isEmpty)
            #expect(home.unpacking.find("B-003", filter: .separate, sticker: true).rows.first?.personal == true)
            #expect(home.unpacking.find("B03", filter: .separate, sticker: true).rows.isEmpty)
            #expect(board.schedule(today: day).filter { $0.id.hasPrefix("care-") }.count == 1)
            #expect(NextMoveReview(board).lines.map(\.quantity) == [2])
            #expect(board.incidents.count == 3)
            let conflict = try #require(cargo.lines.first { $0.separateConflict })
            #expect(conflict.label.contains("Rug") && conflict.damagedUnits == 1)
            let report = try #require(conflict.issue)
            #expect(board.issues[report.id]?.value.state == .submitted)
            #expect(board.issues[report.id]?.value.amount?.amountCents == 9432)
            #expect(throws: (any Error).self) { try ClaimDraft(board: board, incidentID: report.id) }
            for (old, local) in zip(file.separate, board.separateRecords) {
                #expect(local.value.choice == old.choice && local.occurredAt == old.occurredAt)
                #expect(
                    board.observations.contains {
                        $0.id == local.value.pickupId && $0.value.status == .withheld
                            && $0.value.subjectId == local.value.subjectId
                            && $0.value.subject.rawValue == local.value.subject.rawValue
                    })
            }
            let camera = try #require(cargo.lines.first { $0.label.contains("Camera") })
            #expect(camera.separate.records.count == 2 && camera.separate.versions.first?.value.choice == .apart)
            let history = camera.separate.records
            #expect(history[1].value.previousIds == [history[0].id])
            let chairs = try #require(cargo.lines.first { $0.label.contains("Chairs") })
            #expect(chairs.separate.records.allSatisfy { $0.value.previousIds.isEmpty })
            #expect(Set(chairs.separate.records.map(\.value.pickupId)).count == 2)
            #expect(chairs.pickupUnits == 3 && chairs.arrivedUnits == 2)
            #expect(board.captures.isEmpty)
        }
    }

    @Test func malformedReferencesAndIncorrectVersionsAreRejectedBeforeImport() throws {
        let source = try bytes()
        let good = try SeattleFile(data: source)
        #expect(good.version == "9" && !good.walks.isEmpty)
        let raw = try #require(try JSONSerialization.jsonObject(with: source) as? [String: Any])
        let records = try #require(raw["separate"] as? [[String: Any]])
        for (row, field, input): (Int, String, Any) in [
            (0, "choice", "apart"), (1, "choice", "here"), (1, "choice", "shipment"),
            (2, "expected", 2), (0, "expected", true), (0, "expected", 1.5), (0, "expected", 0),
            (0, "expected", 501), (0, "extra", "unknown"), (0, "choice", "other"),
            (1, "id", records[0]["id"] ?? ""), (1, "subjectId", records[3]["subjectId"] ?? ""),
            (1, "pickupId", records[3]["pickupId"] ?? ""), (0, "pickupId", UUID().uuidString),
            (0, "id", records[0]["pickupId"] ?? ""), (0, "occurredAt", "1800-01-01T00:00:00.000Z"),
        ] {
            var data = raw
            var rows = records
            rows[row][field] = input
            data["separate"] = rows
            let wire = try JSONSerialization.data(withJSONObject: data)
            #expect(throws: SeattleFileError.self, "\(field) \(input)") { try SeattleFile(data: wire) }
        }
        for (key, input): (String, Any) in [
            ("format", "homer.seattle/8"), ("format", "homer.seattle/10"),
            ("walks", NSNull()), ("separate", [] as [Int]),
            ("separate", [records[1], records[0], records[2], records[3]]),
            ("another", true),
        ] {
            var data = raw
            data[key] = input
            let wire = try JSONSerialization.data(withJSONObject: data)
            #expect(throws: SeattleFileError.self, "\(key)") { try SeattleFile(data: wire) }
        }
        var previous = raw
        previous.removeValue(forKey: "separate")
        previous["format"] = "homer.seattle/8"
        let legacy = try SeattleFile(data: JSONSerialization.data(withJSONObject: previous))
        let h = try SeattleTestMove(HouseholdStore())
        let batch = try legacy.prepare(in: h.householdID, context: h.command())
        try h.store.saveSeattleImport(batch)
        let older = try #require(try h.store.moveBoard(id: batch.moveID))
        #expect(older.separateRecords.isEmpty && Reconciliation(older).itemCount.personal == 0)
        #expect(!older.settledRooms.flatMap(\.items).contains { $0.label.contains("Camera") })
    }

}
