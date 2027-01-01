import Foundation
import HomerContracts
import Testing
@testable import HomerDomain

@Suite struct PieceCountTests {
    private struct Run {
        let clock = HLCGenerator()
        let device = UUID()
        let move = MoveProjection(id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
                                  dateWindow: nil, captureIntent: nil)
        let itemID = UUID(), cartonID = UUID()
        var roomID = UUID()
        var quantity = 6
        var estimated = false
        var priority = false
        var hasBox = true
        var events = [EventEnvelope]()
        var photos = [CaptureProjection]()
        func context() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
        var board: MoveBoard {
            let l = InventoryLine("Chair", quantity: quantity)
            let item = ItemProjection(id: itemID, householdId: move.householdId, homeId: move.originHomeId,
                                      roomId: roomID, label: "Chair", category: .furniture, quantity: quantity,
                                      quantityIsEstimate: estimated, volumeRange: l.volume, weightRange: l.weight,
                                      dimensionRange: nil, fragile: false, disassemblyNotes: nil, disposition: .move,
                                      highValue: priority)
            let box = BoxProjection(id: cartonID, householdId: move.householdId, homeId: move.originHomeId,
                                    roomId: roomID, number: 1, contentsSummary: "Parts", fragile: true,
                                    captureIds: [], itemIds: [itemID], custodyByPoint: [:])
            return .init(move: move, items: [item], boxes: hasBox ? [box] : [], captures: photos,
                         events: events.reversed() + events)
        }
        var cargo: Reconciliation { Reconciliation(board) }
        var line: LoadLine { cargo.lines.first { $0.id == itemID }! }
        var edit: ConditionEdit { ConditionEdit(ConditionReview(line, on: board)) }
        @discardableResult mutating func record(_ action: MoveAction) throws -> UUID {
            let event = try board.record(action, context: context())
            events.append(event)
            return event.streamId
        }
        @discardableResult mutating func observe(_ present: Int, _ damage: Int = 0, _ missing: Int = 0,
                                                note: String? = nil, photo: UUID? = nil) throws -> UUID {
            let tally = PieceTally(expected: quantity, present: present, damaged: damage, missing: missing)
            let status: MoveConditionRecordedStatus = board.stage.isArrival ? .countedDelivery : .countedPickup
            return try record(.condition(itemID, .item, status, detail: note, capture: photo, tally: tally))
        }
        mutating func photo(_ point: CustodyPoint, _ source: CaptureAddedSource = .camera) -> UUID {
            let id = UUID()
            photos.append(.init(id: id, householdId: move.householdId, homeId: move.originHomeId, roomId: roomID,
                                moveId: move.id, mediaType: .jpeg, widthPx: 12, heightPx: 13, byteCount: 300,
                                sha256: String(repeating: "a", count: 64), takenAt: Date(), custodyPoint: point, source: source))
            return id
        }
    }

    @Test func sixChairsWithBothKindsOfLoss() throws {
        var run = Run()
        try run.record(.stage(.pickup))
        try run.observe(5)
        #expect(run.line.pickupUnits == 5 && !run.line.loaded)
        #expect(run.cargo.pickupSummary.contains("5 of 6 loaded"))
        #expect(run.cargo.needsReceiptReview)
        #expect(run.cargo.filtered("chair", arrival: false, pendingOnly: true).count == 1)
        try run.observe(6)
        #expect(run.line.loaded && !run.cargo.needsReceiptReview)
        try run.record(.stage(.delivery))
        try run.record(.condition(run.cartonID, .box, .received, detail: nil, capture: nil))
        #expect(run.cargo.itemCount.received == 0 && run.cargo.boxCount.received == 1)
        let lost = try run.observe(4, 1, 1, note: "Private description")
        let counts = run.cargo.itemCount
        #expect(counts.total == 6 && counts.received == 4 && counts.unchecked == 1)
        #expect(counts.damaged == 1 && counts.missing == 1)
        #expect(run.cargo.received == 1 && run.cargo.unchecked == 1)
        #expect(run.cargo.missing == 1 && run.cargo.damaged == 1)
        #expect(run.cargo.deliverySummary.contains("Boxes · 1 of 1 received"))
        #expect(run.cargo.filtered("", arrival: true, pendingOnly: true).map(\.id) == [run.itemID])
        #expect(run.cargo.pendingGroups.map(\.id) == [run.itemID])
        #expect(run.board.openIncidents.map(\.id) == [lost])
        let draft = try ClaimDraft(board: run.board, incidentID: lost)
        #expect(draft.text.contains("2 affected") && draft.text.contains("1 unchecked"))
        #expect(draft.text.contains("4 of 6 received") && !draft.text.contains("Private description"))
        try run.record(.stage(.closed))
        #expect(run.board.settledRooms.flatMap(\.items).isEmpty)
        #expect(run.board.settledRooms.flatMap(\.boxes).count == 1)
        #expect(NextMoveReview(run.board).lines.isEmpty)
        try run.observe(6)
        #expect(run.board.openIncidents.isEmpty)
        #expect(run.board.settledRooms.flatMap(\.items).map(\.quantity) == [6])
        #expect(NextMoveReview(run.board).lines.map(\.quantity) == [6])
        #expect(run.cargo.pendingGroups.isEmpty)
        #expect(throws: ClaimReviewError.stale) { try ClaimReview(board: run.board, incidentID: lost) }
    }

    @Test func reportsCarryValuesAcrossNotesButNotRecoveryOrNewDamage() throws {
        var run = Run()
        try run.record(.stage(.delivery))
        let first = try run.observe(4, 1, 1)
        try run.record(.lossValues(first, declared: nil, replacement: .init(amountCents: 22500, currency: "USD"), repair: nil))
        try run.record(.issue(first, .submitted, remedy: "Earlier request", amount: nil))
        let old = try ClaimReview(board: run.board, incidentID: first)
        try run.observe(5, 1, 1, note: "Rechecked five")
        let updated = try ClaimReview(board: run.board, incidentID: first)
        #expect(updated.draft.text.contains("Earlier request"))
        #expect(updated.draft.text.contains("5 of 6") && old.draft != updated.draft)
        #expect(updated.records.contains { $0.detail.contains("$225.00") })
        let remembered = run.edit
        try run.record(.issue(first, .resolved, remedy: "No longer seeking repair", amount: nil))
        #expect(throws: CountError.stale) { try remembered.events(on: run.board, context: run.context()) }
        #expect(run.board.openIncidents.isEmpty)
        var changes = run.edit
        #expect(!changes.changesLoss && !changes.correctionConfirmed)
        changes.counts.allPresent()
        #expect(changes.changesLoss)
        #expect(throws: CountError.correction) { try changes.events(on: run.board, context: run.context()) }
        changes.correctionConfirmed = true
        changes.counts.damaged = "2"
        #expect(!changes.correctionConfirmed)
        changes.correctionConfirmed = true
        run.events += try changes.events(on: run.board, context: run.context())
        let current = try #require(run.board.openIncidents.first?.id)
        #expect(current != first && run.board.issues[current] == nil && run.board.lossValues[current] == nil)
        #expect(run.cargo.damaged == 1 && run.cargo.itemCount.damaged == 2)
        #expect(NextMoveReview(run.board).lines.isEmpty)
        try run.record(.issue(current, .resolved, remedy: nil, amount: nil))
        #expect(NextMoveReview(run.board).lines.first?.recheckDamage == true)
        try run.observe(6)
        let later = try run.observe(6, 2)
        #expect(later != current && run.board.openIncidents.first?.id == later)
        #expect(run.board.activity.contains { $0.id == first })
    }

    @Test func mismatchedQuantitiesStayUncheckedUntilRecount() throws {
        var run = Run()
        run.estimated = true
        try run.record(.condition(run.itemID, .item, .loaded, detail: nil, capture: nil))
        try run.record(.stage(.delivery))
        let previous = try run.observe(6, 2)
        #expect(run.line.received && run.line.loaded)
        #expect(run.cargo.deliverySummary.contains("estimated count"))
        let prior = run.edit
        run.estimated = false
        #expect(throws: CountError.stale) { try prior.events(on: run.board, context: run.context()) }
        for changed in [9, 4, 1] {
            run.quantity = changed
            #expect(run.line.deliveryRecount && run.line.pickupRecount)
            #expect(!run.line.received && !run.line.loaded)
            #expect(run.line.damagedUnits == 0 && run.line.uncheckedUnits == changed)
            #expect(run.line.deliveryText.contains("Recount") && run.line.deliveryText.contains("6 of 6"))
            #expect(run.cargo.needsReceiptReview && run.cargo.pendingGroups.count == 1)
            #expect(run.board.openIncidents.first?.id == previous)
            #expect(throws: CountError.recount) { try ClaimDraft(board: run.board, incidentID: previous) }
            #expect(NextMoveReview(run.board).lines.isEmpty)
        }
        var one = run.edit
        #expect(!one.usesCounts && one.status == .unchecked && one.review.quickAction == nil)
        one.status = .received
        one.correctionConfirmed = true
        run.events += try one.events(on: run.board, context: run.context())
        #expect(run.line.received && !run.line.deliveryRecount && run.line.pickupRecount)
        run.quantity = 2
        #expect(run.line.deliveryRecount && !run.line.received)
    }

    @Test func boxContentsOnlyAfterExplicitAllPiecesCheck() throws {
        var run = Run()
        try run.record(.stage(.delivery))
        try run.record(.condition(run.cartonID, .box, .received, detail: nil, capture: nil))
        let review = try BoxInspection(run.board, boxID: run.cartonID)
        #expect(review.eligible.first?.label.contains("× 6") == true)
        #expect(throws: InspectionError.invalid) { try review.checked([], in: run.board, context: run.context()) }
        run.events += try review.checked([run.itemID], in: run.board, context: run.context())
        #expect(run.line.deliveryNote?.value.tally?.present == 6)
        #expect(run.cargo.itemCount.received == 6 && run.cargo.boxCount.received == 1)
        #expect(throws: InspectionError.stale) { try review.checked([run.itemID], in: run.board, context: run.context()) }
        try run.observe(3)
        #expect(run.cargo.itemCount.received == 3 && run.cargo.boxCount.received == 1)
        #expect(try BoxInspection(run.board, boxID: run.cartonID).eligible.isEmpty)
        #expect(NextMoveReview(run.board).lines.isEmpty)
    }

    @Test func noImpossibleOrImplicitCounts() throws {
        var run = Run()
        let start = run.edit
        #expect(start.review.quickAction == nil)
        #expect(try start.counts.checked().leftToCheck == 6)
        for invalid in ["", "-1", "1.0", "+1", "2e0", "0010", "٣", " 1 1", "7"] {
            var draft = start.counts
            draft.present = invalid
            #expect(throws: CountError.count) { try draft.checked() }
        }
        #expect(throws: CountError.past) { try run.observe(3, 1) }
        try run.record(.stage(.delivery))
        #expect(throws: CountError.damaged) { try run.observe(2, 3) }
        #expect(throws: CountError.count) { try run.observe(5, 0, 2) }
        #expect(throws: CountError.count) { try run.observe(-1) }
        let invalid = PieceTally(expected: 1, present: 1, damaged: 0, missing: 0)
        for (id, subject) in [(run.cartonID, MoveConditionRecordedSubject.box), (run.itemID, .item)] {
            #expect(throws: CountError.subject) {
                try run.record(.condition(id, subject, .countedDelivery, detail: nil, capture: nil, tally: invalid))
            }
            #expect(throws: CountError.subject) {
                try run.record(.condition(id, subject, .countedDelivery, detail: nil, capture: nil))
            }
        }
        #expect(run.board.observations.isEmpty && run.line.uncheckedUnits == 6)
    }

    @Test func beforeIsNotLoadedAndSourcesStayDistinct() throws {
        var run = Run()
        run.priority = true
        #expect(run.cargo.needsBeforePhotos.count == 2)
        func before(_ note: String? = nil, _ capture: UUID? = nil) -> MoveAction {
            .condition(run.itemID, .item, .beforeLoading, detail: note, capture: capture)
        }
        #expect(throws: CountError.note) { try run.record(before()) }
        try run.record(before("Old private note"))
        let prepare = run.photo(.pickup, .photoLibrary)
        try run.record(before(nil, prepare))
        try run.record(before("Private finish"))
        #expect(run.line.beforePhotoID == prepare && run.line.pickupPhotoID == prepare)
        #expect(!run.line.loaded && run.line.pickupNote == nil && run.line.pickupUnits == 0)
        #expect(!run.line.priorityPhoto && run.line.pickupText.contains("loading unchecked"))
        let wrong = run.photo(.survey)
        #expect(throws: MoveInputError.reference) { try run.record(before(nil, wrong)) }
        #expect(throws: MoveInputError.reference) { try run.observe(6, photo: prepare) }
        let load = run.photo(.pickup)
        try run.observe(6, note: "Private pickup", photo: load)
        #expect(throws: CountError.stale) { try run.record(before("Too late")) }
        try run.record(.stage(.delivery))
        let arrival = run.photo(.delivery)
        let report = try run.observe(5, 0, 1, note: "Private delivery", photo: arrival)
        let claim = try ClaimReview(board: run.board, incidentID: report)
        #expect(claim.draft.evidence.map(\.id) == [prepare, load, arrival])
        #expect(claim.draft.evidence.first?.caption.contains("Selected photo") == true)
        #expect(!claim.draft.text.contains("Private"))
        #expect(claim.records.count == 3 && !claim.records.contains { $0.detail == "Old private note" })
        let editing = run.edit
        run.photos.removeAll { $0.id == prepare }
        #expect(throws: CountError.stale) { try editing.events(on: run.board, context: run.context()) }
        let changed = try ClaimDraft(board: run.board, incidentID: report)
        #expect(changed.missingEvidence.contains("Before loading photo unavailable"))
        #expect(changed.evidence.map(\.id) == [load, arrival])
        run.roomID = UUID()
        let moved = try ClaimDraft(board: run.board, incidentID: report)
        #expect(moved.evidence.isEmpty)
    }

    @Test func aReviewCannotCrossStagesUpdatesOrCarriers() throws {
        var run = Run()
        run.quantity = 1
        let first = run.edit
        #expect(first.status == .beforeLoading && first.review.quickAction == .loaded)
        try run.record(.journal(.crew, "Other", capture: nil))
        try first.review.check(on: run.board)
        try run.record(.plan(.professional, .shared, .cost, offer: nil))
        #expect(throws: CountError.stale) { try first.review.check(on: run.board) }
        let pickup = run.edit
        try run.record(.stage(.pickup))
        #expect(throws: CountError.stale) { try pickup.review.check(on: run.board) }
        try run.record(.stage(.delivery))
        var arrival = run.edit
        #expect(arrival.review.quickAction == .received && arrival.status == .unchecked)
        arrival.status = .received
        try run.record(.condition(run.itemID, .item, .damaged, detail: "Other device", capture: nil))
        #expect(throws: CountError.stale) { try arrival.events(on: run.board, context: run.context()) }
        let damaged = run.edit
        #expect(damaged.review.quickAction == nil)
        try run.record(.stage(.closed))
        try run.record(.stage(.delivery))
        #expect(throws: CountError.stale) { try damaged.review.check(on: run.board) }
    }
}

extension PieceCountTests {
    @Test func compareTheTwoActualPhotosAndKeepASelectionSeparate() throws {
        var r = Run()
        let first = r.photo(.pickup, .photoLibrary)
        try r.record(.condition(r.itemID, .item, .beforeLoading, detail: nil, capture: first))
        let atTruck = r.photo(.pickup)
        try r.observe(6, photo: atTruck)
        let new = InspectionSource.unsaved(selection: UUID(), source: .camera)
        #expect(ConditionPair.available(for: r.edit.review, on: r.board, draft: new).isEmpty)
        try r.record(.stage(.delivery))
        #expect(ConditionPair.available(for: r.edit.review, on: r.board).isEmpty)
        let drafts = ConditionPair.available(for: r.edit.review, on: r.board, draft: new)
        #expect(drafts.map(\.earlier) == [.before, .pickup])
        #expect(drafts.first?.first.sourceLabel == "Selected photo")
        #expect(drafts.first?.second == new && drafts.first?.second.savedAt == nil)
        let draft = try #require(drafts.last)
        #expect(draft.reminder.contains("6 pieces"))
        #expect(throws: CountError.stale) { try draft.check(on: r.board, draft: nil) }
        #expect(throws: CountError.stale) {
            try draft.check(on: r.board, draft: .unsaved(selection: UUID(), source: .camera))
        }
        let delivery = r.photo(.delivery)
        try r.observe(4, 1, 1, photo: delivery)
        #expect(throws: CountError.stale) { try draft.check(on: r.board, draft: new) }
        let stored = ConditionPair.available(for: r.edit.review, on: r.board)
        #expect(stored.count == 2)
        let pickup = try #require(stored.last)
        #expect(pickup.first == .saved(r.photos[1]) && pickup.second == .saved(r.photos[2]))
        #expect(pickup.second.savedAt != nil)
        try pickup.check(on: r.board, draft: nil)
        #expect(ConditionPair.available(for: r.edit.review, on: r.board, draft: pickup.second).isEmpty)
        try r.observe(6, 0, 0)
        #expect(ConditionPair.available(for: r.edit.review, on: r.board).isEmpty)
        #expect(throws: CountError.stale) { try pickup.check(on: r.board, draft: nil) }
    }

    @Test func competingBoxUseExcludesBothInAClaimAndANewCommand() throws {
        var r = Run()
        r.quantity = 1
        let atTruck = r.photo(.pickup)
        try r.record(.condition(r.itemID, .item, .loaded, detail: nil, capture: atTruck))
        try r.record(.stage(.delivery))
        let delivery = r.photo(.delivery)
        let first = try r.record(.condition(r.itemID, .item, .damaged, detail: nil, capture: delivery))
        let other = MoveAction.condition(r.cartonID, .box, .damaged, detail: nil, capture: delivery)
        #expect(throws: MoveInputError.reference) { try r.record(other) }
        let pair = try #require(ConditionPair.available(for: r.edit.review, on: r.board).first)
        var replica = r
        replica.events.removeLast()
        let second = try replica.board.record(other, context: replica.context())
        r.events.append(second)
        #expect(r.cargo.lines.allSatisfy { $0.deliveryPhotoID == nil })
        #expect(throws: CountError.stale) { try pair.check(on: r.board, draft: nil) }
        let itemDraft = try ClaimDraft(board: r.board, incidentID: first)
        let boxDraft = try ClaimDraft(board: r.board, incidentID: second.streamId)
        #expect(itemDraft.evidence.map(\.id) == [atTruck])
        #expect(boxDraft.evidence.isEmpty)
    }

    @Test func noPairFromAnotherMoveUnscopedMediaAnEditedRoomOrDroppedSource() throws {
        var r = Run()
        r.quantity = 1
        let atTruck = r.photo(.pickup)
        try r.record(.condition(r.itemID, .item, .loaded, detail: nil, capture: atTruck))
        try r.record(.stage(.delivery))
        let delivery = r.photo(.delivery)
        try r.record(.condition(r.itemID, .item, .unchecked, detail: nil, capture: delivery))
        let pair = try #require(ConditionPair.available(for: r.edit.review, on: r.board).first)
        for move: UUID? in [nil, UUID()] {
            var other = r
            let photo = r.photos[1]
            other.photos[1] = .init(
                id: photo.id, householdId: photo.householdId, homeId: photo.homeId, roomId: photo.roomId,
                moveId: move, mediaType: photo.mediaType, widthPx: photo.widthPx, heightPx: photo.heightPx,
                byteCount: photo.byteCount, sha256: photo.sha256, takenAt: photo.takenAt,
                custodyPoint: photo.custodyPoint, source: photo.source)
            #expect(other.line.deliveryPhotoID == nil)
            #expect(throws: CountError.stale) { try pair.check(on: other.board, draft: nil) }
            #expect(throws: MoveInputError.reference) {
                try other.record(.condition(other.itemID, .item, .damaged, detail: nil, capture: delivery))
            }
        }
        let original = r.roomID
        r.roomID = UUID()
        #expect(ConditionPair.available(for: r.edit.review, on: r.board).isEmpty)
        r.roomID = original
        r.photos.removeFirst()
        #expect(ConditionPair.available(for: r.edit.review, on: r.board).isEmpty)
    }

    @Test func reusingACurrentPhotoForAChangedReportIsAnExplicitChoice() throws {
        var r = Run()
        try r.record(.stage(.delivery))
        let delivery = r.photo(.delivery)
        try r.observe(4, 0, 0, photo: delivery)
        var edit = r.edit
        #expect(!edit.canKeepDeliveryPhoto)
        edit.counts.damaged = "1"
        #expect(edit.canKeepDeliveryPhoto && !edit.keepDeliveryPhoto)
        let without = try edit.events(on: r.board, context: r.context())
        guard case .moveConditionRecorded(let fresh) = without.first?.event else { Issue.record("No correction"); return }
        #expect(fresh.captureId == nil)
        edit.keepDeliveryPhoto = true
        #expect(throws: CountError.stale) {
            try edit.events(on: r.board, captureID: UUID(), context: r.context())
        }
        edit.counts.present = "5"
        #expect(!edit.keepDeliveryPhoto)
        edit.keepDeliveryPhoto = true
        let accepted = try edit.events(on: r.board, context: r.context())
        r.events += accepted
        let issue = try #require(r.line.issue)
        let draft = try ClaimReview(board: r.board, incidentID: issue.id)
        #expect(draft.draft.evidence.map(\.id) == [delivery])
        #expect(r.board.captures.count == 1)
        #expect(throws: CountError.stale) { try edit.events(on: r.board, context: r.context()) }
        var another = r.edit
        another.counts.damaged = "2"
        another.keepDeliveryPhoto = true
        #expect(another.keepDeliveryPhoto && another.changesLoss)
        #expect(throws: CountError.correction) { try another.events(on: r.board, context: r.context()) }
    }
}
