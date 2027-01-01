import CryptoKit
import Foundation
import HomerContracts
import HomerDomain
import PDFKit
import ImageIO
import Testing

@testable import HomerData

private let saturday = CalendarDate(year: 2027, month: 4, day: 24)

@Suite struct SeattleLifecycleTests {
    @Test func inspectingContentsIsSeparateExplicitAndRejectsAStaleBatch() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Teacup\nBook\nLamp\nPhoto frame\nWallet")
        let first = try h.board
        let ids = first.items.map(\.id)
        let (box, add) = try BoxCommands.addBox(householdId: h.householdID, homeId: first.move.originHomeId,
            roomId: h.roomID, number: 16, contentsSummary: "Small things", fragile: true, captureIds: [],
            itemIds: ids, context: h.command())
        try h.store.append([add])
        try h.act(.stage(.pickup))
        try h.act(.condition(ids[4], .item, .withheld, detail: "With me", capture: nil))
        try h.act(.condition(box, .box, .loaded, detail: nil, capture: nil))
        let pickup = try BoxInspection(h.board, boxID: box)
        #expect(pickup.eligible.count == 4)
        #expect(try Reconciliation(h.board).loaded == 1)
        try h.store.saveInspection(pickup, checked: [ids[1],ids[2]], context: h.command())
        #expect(try Reconciliation(h.board).loaded == 3)
        #expect(try Reconciliation(h.board).received == 0)
        #expect(throws: InspectionError.stale) { try h.store.saveInspection(pickup, checked: [ids[1]], context: h.command()) }
        try h.act(.stage(.delivery))
        let arrival = try BoxInspection(h.board, boxID: box)
        #expect(arrival.eligible.count == 4)
        try h.act(.condition(ids[1], .item, .missing, detail: "Look again", capture: nil))
        #expect(throws: InspectionError.stale) {
            try h.store.saveInspection(arrival, checked: Set(arrival.eligible.map(\.id)), context: h.command())
        }
        #expect(try Reconciliation(h.board).received == 0)
        try h.act(.condition(ids[0], .item, .damaged, detail: "Chip", capture: nil))
        let current = try BoxInspection(h.board, boxID: box)
        #expect(current.eligible.count == 2)
        #expect(throws: InspectionError.invalid) {
            try h.store.saveInspection(current, checked: [ids[0],ids[2]], context: h.command())
        }
        #expect(throws: InspectionError.invalid) { try h.store.saveInspection(current, checked: [], context: h.command()) }
        try h.store.saveInspection(current, checked: Set(current.eligible.map(\.id)), context: h.command())
        let result = try Reconciliation(h.board)
        #expect(result.expected.count == 5)
        #expect(result.missing == 1 && result.damaged == 1 && result.received == 3 && result.unchecked == 1)
        #expect(result.lines.first(where: { $0.id == box })?.status == .unchecked)
        #expect(try h.board.openIncidents.count == 2)
        try h.act(.condition(box, .box, .received, detail: nil, capture: nil))
        #expect(try Reconciliation(h.board).received == 4)
        #expect(try h.board.openIncidents.count == 2)
    }

    @Test func inspectionProtectsAgainstSetAsideDuplicateAndBrokenMembership() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Mug\nLadle\nSpatula")
        let first = try h.board
        let ids = first.items.map(\.id)
        func carton(_ number: Int, _ contents: [UUID]) throws -> UUID {
            let result = try BoxCommands.addBox(householdId: h.householdID, homeId: first.move.originHomeId,
                roomId: h.roomID, number: number, contentsSummary: "Kitchen", fragile: false, captureIds: [],
                itemIds: contents, context: h.command())
            try h.store.append([result.envelope])
            return result.boxId
        }
        let box = try carton(1, ids + [UUID()])
        let review = try BoxInspection(h.board, boxID: box)
        #expect(review.unavailable == 1)
        _ = try carton(2, [ids[0]])
        try h.store.append([ItemCommands.setDisposition(householdId: h.householdID, itemId: ids[1], disposition: .donate, context: h.command())])
        #expect(throws: InspectionError.stale) { try h.store.saveInspection(review, checked: [ids[0]], context: h.command()) }
        let revised = try BoxInspection(h.board, boxID: box)
        #expect(revised.eligible.map(\.id) == [ids[2]])
        try h.store.append([BoxCommands.deleteBox(householdId: h.householdID, boxId: box, context: h.command())])
        #expect(throws: InspectionError.stale) { try h.store.saveInspection(revised, checked: [ids[2]], context: h.command()) }
        #expect(try h.board.observations.isEmpty)
    }

    @Test func onlinePlanUsesFreshAliasesAndCommitsWithHumanAndTaskLineage() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Plates\nMugs\nCoffee table")
        let before = try h.board
        let request = try PackingRequest(before, roomID: h.roomID, role: .household)
        let json = String(decoding: try JSONEncoder().encode(request.value), as: UTF8.self)
        let privateFields = [h.householdID, h.roomID, h.moveID, before.move.originHomeId] + before.items.map(\.id)
        #expect(!privateFields.contains { json.contains($0.uuidString) })
        #expect(!json.contains("123 Example Road"))
        #expect(!json.contains("Kitchen"))
        let second = try PackingRequest(before, roomID: h.roomID, role: .household)
        let reused = Set(second.value.rooms[0].items.map(\.itemId))
        #expect(reused.isDisjoint(with: request.value.rooms[0].items.map(\.itemId)))
        let response = request.demoResponse()
        let run = UUID()
        let suggested = try PackingSuggestion(response: response, request: request, board: before, runID: run)
        #expect(try h.board.boxes.isEmpty)
        #expect(suggested.plan.loose.map(\.label) == ["Coffee table"])
        var draft = suggested.plan
        let first = try #require(draft.cartons.first)
        #expect(first.packingNote != nil)
        draft.resize(first.id, to: .medium)
        #expect(draft.cartons.first?.packingNote == nil)
        let batch = try draft.commit(to: before, reviewedWarnings: true, context: h.command())
        for event in batch {
            #expect(event.provenance.contains { $0.extractor.runId == run && $0.extractor.task == "plan_packing" })
            #expect(event.provenance.count >= 2)
        }
        try h.store.append(batch + batch)
        #expect(try h.board.boxes.count == 2)
        #expect(try h.board.boxes.flatMap(\.itemIds).count == 2)
        #expect(throws: PackingPlanError.stale) { try request.validate(against: h.board) }
        #expect(try PackingRequest(h.board, role: .household).count == 1)
    }

    @Test func unknownAndDuplicateOnlineAssignmentsFailClosedAndEditsInvalidatePlan() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Mugs\nBooks")
        let b = try h.board, request = try PackingRequest(b, role: .household)
        let response = request.demoResponse()
        let first = try #require(response.output.boxes.first)
        func proposal(_ ids: [UUID], room: Int = 0) throws -> PackingSuggestion {
            let box = PlanBoxAction(ref: "one", roomIndex: room, boxType: .small, itemRefs: ids,
                looseDescriptions: ["Gold watch"], estimatedWeight: first.estimatedWeight, fragile: false, packingNotes: nil)
            let output = PackingPlan(boxes: [box], materials: [], questions: [], notes: [])
            let flags = [PackingCheck(description: "Check", passed: false, reason: "Double check padding.", boxRefs: ["one"])]
            let value = PlanPackingResponse(output: output, verification: .init(structuralChecks: [], softFlags: flags), attempts: response.attempts)
            return try PackingSuggestion(response: value, request: request, board: b, runID: UUID())
        }
        #expect(throws: PackingPlanError.invalid) { try proposal(first.itemRefs + first.itemRefs) }
        #expect(throws: PackingPlanError.invalid) { try proposal([UUID()]) }
        #expect(throws: PackingPlanError.invalid) { try proposal(first.itemRefs, room: 1) }
        let reviewed = try proposal(first.itemRefs)
        #expect(reviewed.plan.loose.count == 1)
        #expect(reviewed.unassignedDescriptions == ["Gold watch"])
        #expect(reviewed.plan.cartons.first?.warnings.contains("Double check padding.") == true)
        #expect(throws: MoveInputError.invalid) {
            try reviewed.plan.commit(to: b, reviewedWarnings: false, context: h.command())
        }
        let events = try reviewed.plan.commit(to: b, reviewedWarnings: true, context: h.command())
        #expect(!String(decoding: try JSONEncoder().encode(events), as: UTF8.self).contains("Gold watch"))
        try h.add("Radio")
        #expect(throws: PackingPlanError.stale) {
            try PackingSuggestion(response: response, request: request, board: h.board, runID: UUID())
        }
    }

    @Test func realInventoryReviewStalePlanAndAtomicPacking() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("2 x Plates\nMugs\nBooks\nSide table\nSofa")
        #expect(try h.board.route == .washington)
        #expect(try h.board.items.count == 5)
        #expect(throws: InventoryListError.duplicate) { try h.add("mugs\nDifferent") }
        #expect(try h.board.items.count == 5)
        var plan = try BoxPlanner(h.board)
        #expect(plan.loose.count == 2)
        #expect(plan.cartons.count == 2)
        let plate = try #require(h.board.items.first { $0.label == "Plates" })
        let mug = try #require(h.board.items.first { $0.label == "Mugs" })
        plan.assign(plate.id, to: nil, newStyle: .medium)
        #expect(plan.cartons.count == 3)
        let split = try #require(plan.cartons.last)
        let old = try #require(plan.cartons.first { $0.contents.contains(mug) })
        plan.merge(split.id, into: old.id)
        #expect(plan.cartons.count == 2)
        try h.store.append([ItemCommands.setDisposition(householdId: h.householdID, itemId: mug.id,
                                                           disposition: .donate, context: h.command())])
        #expect(throws: MoveInputError.reference) { try plan.commit(to: h.board, reviewedWarnings: true, context: h.command()) }
        #expect(try h.board.boxes.isEmpty)
        let revised = try BoxPlanner(h.board)
        let batch = try revised.commit(to: h.board, reviewedWarnings: false, context: h.command())
        try h.store.append(batch + batch)
        #expect(try h.board.boxes.map(\.number) == [1, 2])
        #expect(try h.board.boxes.flatMap(\.itemIds).count == 2)
        #expect(try !h.board.boxes.flatMap(\.itemIds).contains(mug.id))
        #expect(throws: MoveInputError.reference) { try revised.commit(to: h.board, reviewedWarnings: true, context: h.command()) }
        #expect(try BoxPlanner(h.board).cartons.isEmpty)
        try h.act(.stage(.pickup))
        #expect(try !Reconciliation(h.board).lines.contains { $0.id == mug.id })
        try h.add("Nightstand")
        #expect(try Reconciliation(h.board).lines.filter(\.addedLater).map(\.label) == ["Nightstand"])
    }

    @Test func explicitOverrideForHeavyOrBreakableLoad() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Plates\nTable")
        var plan = try BoxPlanner(h.board)
        let carton = try #require(plan.cartons.first)
        let table = try #require(plan.loose.first)
        plan.assign(table.id, to: carton.id)
        #expect(plan.cartons.first?.warnings.count == 3)
        #expect(throws: MoveInputError.invalid) { try plan.commit(to: h.board, reviewedWarnings: false, context: h.command()) }
        plan.assign(table.id, to: nil)
        #expect(try plan.commit(to: h.board, reviewedWarnings: false, context: h.command()).count == 1)
    }

    @Test func atTruckScanCorrectionNoPhantomDelivery() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Books")
        try h.store.append(BoxPlanner(h.board).commit(to: h.board, reviewedWarnings: false, context: h.command()))
        let box = try #require(h.board.boxes.first)
        try h.act(.stage(.pickup))
        try h.act(.condition(box.id, .box, .loaded, detail: nil, capture: nil))
        #expect(try h.board.boxes.first?.hasReached(.loaded) == true)
        #expect(try Reconciliation(h.board).received == 0)
        #expect(try Reconciliation(h.board).loaded == 1)
        try h.act(.stage(.delivery))
        let loss = try h.act(.condition(box.id, .box, .missing, detail: "Not on the truck", capture: nil))
        #expect(try h.board.openIncidents.map(\.id) == [loss])
        let scan = try BoxCommands.recordBoxCustody(householdId: h.householdID, boxId: box.id, custodyPoint: .delivered,
            who: .me, occurredAt: Date().addingTimeInterval(3), context: h.command())
        try h.store.append([scan, scan])
        #expect(try h.board.openIncidents.isEmpty)
        #expect(try Reconciliation(h.board).received == 1)
        #expect(try Reconciliation(h.board).unchecked == 1) // the book line still needs inspection
        #expect(try h.board.observations.contains { $0.id == loss })
        try h.act(.condition(box.id, .box, .damaged, detail: "Crushed corner", capture: nil))
        #expect(try Reconciliation(h.board).damaged == 1)
        try h.store.append([BoxCommands.deleteBox(householdId: h.householdID, boxId: box.id, context: h.command())])
        #expect(try h.board.openIncidents.isEmpty)
        #expect(try Reconciliation(h.board).expected.count == 1)
    }

    @Test func correctionsKeepEvidenceAndRemedyUntilAConditionActuallyChanges() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Lamp")
        let lamp = try #require(h.board.items.first)
        let pickup = try h.capture(Data("before".utf8), point: .pickup)
        let delivery = try h.capture(Data("after".utf8), point: .delivery)
        try h.act(.condition(lamp.id, .item, .loaded, detail: "Intact", capture: pickup))
        try h.act(.condition(lamp.id, .item, .loaded, detail: "Shade intact", capture: nil))
        let first = try h.act(.condition(lamp.id, .item, .damaged, detail: "Dent", capture: delivery))
        try h.act(.issue(first, .submitted, remedy: "Replace shade", amount: nil))
        let correction = try h.act(.condition(lamp.id, .item, .damaged, detail: "Shade dented", capture: nil))
        #expect(try h.board.incidents.count == 1)
        #expect(try h.board.openIncidents.first?.id == first)
        #expect(try h.board.issues[first]?.value.state == .submitted)
        let draft = try ClaimDraft(board: h.board, incidentID: first, includeNotes: true)
        #expect(draft.evidence.map(\.id) == [pickup, delivery])
        #expect(draft.text.contains("Shade intact"))
        #expect(draft.text.contains("Shade dented"))
        #expect(draft.text.contains("Replace shade"))
        #expect(throws: MoveInputError.reference) {
            try h.act(.issue(correction, .resolved, remedy: nil, amount: nil))
        }
        try h.act(.condition(lamp.id, .item, .received, detail: "Wrong lamp", capture: nil))
        #expect(try h.board.incidents.isEmpty)
        let second = try h.act(.condition(lamp.id, .item, .damaged, detail: "Other damage", capture: nil))
        let updated = try ClaimDraft(board: h.board, incidentID: second)
        #expect(!updated.text.contains("Replace shade"))
        #expect(updated.evidence.map(\.id) == [pickup])
        #expect(try h.board.issues[first]?.value.state == .submitted)
    }

    @Test func laterPickupScanClearsWithheldButNeverCountsAsDelivery() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Books")
        try h.store.append(BoxPlanner(h.board).commit(to: h.board, reviewedWarnings: true, context: h.command()))
        let box = try #require(h.board.boxes.first)
        try h.act(.condition(box.id, .box, .withheld, detail: nil, capture: nil))
        #expect(try Reconciliation(h.board).lines.first?.withheld == true)
        try h.store.append([BoxCommands.recordBoxCustody(householdId: h.householdID, boxId: box.id,
            custodyPoint: .loaded, who: .me, occurredAt: Date().addingTimeInterval(20), context: h.command())])
        let record = try Reconciliation(h.board)
        #expect(record.lines.first?.withheld == false)
        #expect(record.loaded == 1)
        #expect(record.received == 0)
    }

    @Test func beforeAfterPacketContainsOnlySelectedEvidenceAndRefusesTampering() throws {
        func jpeg(_ color: CGFloat) throws -> Data {
            let bytes = NSMutableData()
            let context = try #require(CGContext(data: nil, width: 3, height: 3, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.setFillColor(red: color, green: 0, blue: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 3, height: 3))
            let image = try #require(context.makeImage())
            let writer = try #require(CGImageDestinationCreateWithData(bytes, "public.jpeg" as CFString, 1, nil))
            CGImageDestinationAddImage(writer, image, nil)
            guard CGImageDestinationFinalize(writer) else { throw MoveInputError.invalid }
            return bytes as Data
        }
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Oak table\nFamily photos")
        let table = try #require(h.board.items.first { $0.label == "Oak table" })
        let before = try jpeg(0), after = try jpeg(1)
        let pickup = try h.capture(before, point: .pickup)
        let delivery = try h.capture(after, point: .delivery)
        let survey = try h.capture(after, point: .survey)
        try h.act(.condition(table.id, .item, .loaded, detail: "Unmarked", capture: pickup))
        let issue = try h.act(.condition(table.id, .item, .damaged, detail: "Front left chip", capture: delivery))
        try h.act(.issue(issue, .open, remedy: "Repair", amount: .init(amountCents: 9325, currency: "USD")))
        let board = try h.board
        #expect(CaptureSelection.select(from: board.captures, observedCaptureIds: []).map(\.id) == [survey])
        let draft = try ClaimDraft(board: board, incidentID: issue)
        #expect(!draft.text.contains("Example Road"))
        #expect(!draft.text.contains("Front left chip"))
        #expect(!draft.text.contains("Family photos"))
        #expect(draft.text.contains("Repair"))
        #expect(draft.text.contains("$93.25"))
        #expect(try ClaimDraft(board: board, incidentID: issue, includeNotes: true).text.contains("Front left chip"))
        #expect(draft.evidence.map(\.id) == [pickup, delivery])
        let photos = [pickup: before, delivery: after]
        let packet = try ClaimPacket.render(text: draft.text, selected: draft.evidence) { photos[$0] }
        let pdf = try #require(PDFDocument(data: packet))
        #expect(pdf.pageCount >= 3)
        #expect(pdf.string?.contains("Oak table") == true)
        #expect(pdf.string?.contains("Photo exhibit") == true)
        #expect(pdf.string?.contains("Family photos") == false)
        #expect(throws: MoveInputError.reference) { try ClaimPacket.render(text: draft.text, selected: draft.evidence) { _ in after } }
        #expect(throws: MoveInputError.reference) { try ClaimPacket.render(text: draft.text, selected: draft.evidence) { _ in nil } }
        try h.store.append(Commands.deleteCapture(householdId: h.householdID, captureId: pickup, context: h.command()))
        let revised = try ClaimDraft(board: h.board, incidentID: issue)
        #expect(revised.evidence.map(\.id) == [delivery])
        #expect(revised.missingEvidence.contains("Pickup photo unavailable"))
    }

    @Test func coldStartCalendarClosureAndReopen() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let path = root.appendingPathComponent("Homer.sqlite").path
        let id: UUID
        do {
            let h = try SeattleTestMove(HouseholdStore(path: path))
            id = h.moveID
            try h.act(.book(.elevatorOrigin, "Elevator", saturday, saturday))
            try h.act(.task("utilities", done: true))
            try h.act(.book(.pickup, "Moved pickup", saturday.shifted(1), saturday.shifted(1)))
            try h.act(.money(.extraRequested, .init(amountCents: 240000, currency: "USD"), reason: "Long carry"))
            try h.act(.stage(.closed))
        }
        let store = try HouseholdStore(path: path)
        let board = try #require(try store.moveBoard(id: id))
        #expect(board.done == ["utilities"])
        #expect(board.conflicts.count == 1)
        #expect(board.openIncidents.count == 1)
        #expect(board.nextStep(today: saturday).destination == .household)
        let ctx = CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator())
        try store.append([board.record(.stage(.delivery), context: ctx)])
        #expect(try store.moveBoard(id: id)?.stage == .delivery)
    }

    @Test func PDFToRevisedAgreementHasTruePageSourcesAndNoRawExcerptInHistory() async throws {
        let h = try SeattleTestMove(HouseholdStore())
        let first = try OfferReading(pasted: "Company: Mover Sample\nTotal: $350.00\nPickup: 4/24/2027")
        let baseline = try h.act(.offer(first.terms, kind: .estimate, baseline: nil, document: nil, anchors: first.anchors(for: first.terms)))
        try h.act(.plan(.professional, .household, .cost, offer: baseline))
        try h.act(.book(.elevatorOrigin, "Elevator", saturday, saturday))
        let text = "Company: Mover Sample\nTotal: $2,750.00\nPickup: 4/25/2027\nThis private memo should never enter the log."
        let bytes = TextPDFRenderer.render(title: "Revised agreement", bodyText: text)
        let doc = try DocumentCommands.recordDocumentReceived(householdId: h.householdID, moveId: h.moveID,
            sha256: DocumentBlobStore.sha256Hex(bytes), pageCount: 1, byteCount: bytes.count, channel: .fileImport,
            receivedAt: Date(), context: h.command())
        try h.store.append([doc])
        let reading = try await LocalAgreementReview.read(bytes)
        #expect(reading.terms.total?.amountCents == 275000)
        #expect(reading.terms.pickup?.earliestOn == saturday.shifted(1))
        let id = try h.act(.offer(reading.terms, kind: .proposed, baseline: baseline, document: doc.streamId, anchors: reading.anchors(for: reading.terms)))
        let saved = try #require(h.store.envelopes(streamId: id).first)
        let evidence = saved.provenance.filter { $0.source.kind == .document }
        #expect(evidence.count == 3)
        #expect(evidence.allSatisfy { $0.source.locator?.page == 1 && $0.source.locator?.quote == nil })
        #expect(evidence.contains { $0.source.locator?.section?.hasPrefix("Total") == true })
        let board = try h.board
        let revised = try #require(board.offers.last)
        #expect(OfferReview(board: board, offer: revised, now: Date()).changes.map(\.field) == ["Total", "Pickup"])
        #expect(board.conflicts.isEmpty)
        #expect(board.conflicts(pickup: revised.value.terms.pickup, delivery: nil).count == 1)
        #expect(board.selected?.id == baseline)
        #expect(try !h.store.allowsDocumentNetwork(householdID: h.householdID, documentID: doc.streamId))
        let encoded = try JSONEncoder().encode(saved)
        #expect(!String(decoding: encoded, as: UTF8.self).contains("private memo"))
    }

    @Test func packingSessionRejectsWrongBoxAndKeepsChoicesLocalUntilConfirmation() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Plates\nMugs\nBooks\nTable")
        try h.store.append(BoxPlanner(h.board).commit(to: h.board, reviewedWarnings: true, context: h.command()))
        let before = try h.board
        let box = try #require(before.boxes.first(where: { $0.fragile }))
        var scan = try BoxPackingSession(board: before, boxID: box.id).camera(includingPlan: true)
        let first = try #require(scan.planned.first)
        let photo = UUID(), run = UUID(), sessionID = scan.id
        let frame = WalkthroughFrame(index: 0, mediaType: .imageJpeg, data: "YWJj", respondingToGuidanceId: nil)
        let sent = try scan.request(frames: [frame])
        #expect(sent.planned.count == 2)
        #expect(sent.planned.map(\.ref) == [1, 2])
        #expect(!String(decoding: try JSONEncoder().encode(sent), as: UTF8.self).contains(first.id.uuidString))
        func finding(_ ref: Int?, boxNo: Int? = nil, frameIndex: Int = 0, label: String = "Mugs") -> BoxObservation {
            .init(boxNumber: boxNo ?? box.number, frameIndex: frameIndex, itemRef: ref, label: label, quantity: 1, confidence: 0.9)
        }
        let reply = BoxContentsStepResponse(output: .init(recordContents: [
            finding(1, boxNo: box.number+1), finding(1, frameIndex: 2), finding(80), finding(1, label: first.label), finding(1),
            finding(nil, label: "Loose cloth"), finding(nil, label: "Alarm code 1234")
        ], guides: ["Add paper.", "Read the keypad."],
        questions: [.init(question: "What is your PIN?", options: ["1","2"]), .init(question: "All packed?", options: ["Yes","No"])],
        notes: ["A glass item."], boxStatus: .init(boxNumber: box.number, frameIndex: 0, fullness: .halfFull, estimatedWeight: nil)),
        verification: .init(rejectedCount: 0, warnings: []),
        attempts: [.init(task: "box_contents_step", taskVersion: "1", adapter: "fake", model: "scripted",
                         inputTokens: 0, outputTokens: 0, costMicroUsd: 0, latencyMs: 0, outcome: .valid)])
        #expect(throws: BoxReviewError.response) { try scan.apply(reply, sessionID: UUID(), step: 0, frameIDs: [photo], runID: run) }
        try scan.apply(reply, sessionID: sessionID, step: 0, frameIDs: [photo], runID: run)
        #expect(throws: BoxReviewError.response) { try scan.apply(reply, sessionID: sessionID, step: 0, frameIDs: [photo], runID: run) }
        #expect(scan.findings.count == 2)
        #expect(scan.findings.first?.frameID == photo)
        #expect(scan.supportedIDs == [first.id])
        #expect(scan.unplanned.count == 1)
        #expect(scan.omitted == 5)
        #expect(scan.tips == ["Add paper."])
        #expect(scan.questions.count == 1)
        let tip = try #require(scan.currentTip)
        let prompt = try #require(scan.currentQuestion)
        scan.finish(tip, done: true)
        scan.reply(to: prompt, answer: "Unknown")
        #expect(scan.questions.count == 1)
        scan.reply(to: prompt, answer: "Yes")
        let next = try scan.request(frames: [frame])
        #expect(next.stepIndex == 1)
        #expect(next.answers.first?.answer == "Yes")
        #expect(next.guidanceHistory == ["Done · Add paper."])
        #expect(next.seenRefs == [1])
        #expect(next.looseDescriptions == ["Loose cloth"])
        #expect(try h.board.boxes == before.boxes)

        var choice = BoxReviewSelection(box: box)
        #expect(throws: BoxReviewError.noContents) { try scan.confirm(choice, on: before, reviewedWarnings: true, context: h.command()) }
        choice.itemIDs = [first.id]
        choice.sealed = true
        #expect(throws: BoxReviewError.review) { try scan.confirm(choice, on: before, reviewedWarnings: false, context: h.command()) }
        let events = try scan.confirm(choice, on: before, reviewedWarnings: true, context: h.command())
        #expect(events[0].provenance.contains { $0.extractor.runId == run && $0.source.kind == .derived })
        #expect(!String(decoding: try JSONEncoder().encode(events), as: UTF8.self).contains("Loose cloth"))
        try h.store.append(Array(events.reversed()) + events)
        let saved = try #require(try h.board.boxes.first { $0.id == box.id })
        #expect(saved.itemIds == [first.id])
        #expect(saved.contentsSummary == first.label)
        #expect(saved.hasReached(.packed))
        #expect(!saved.hasReached(.loaded))
        #expect(throws: BoxReviewError.stale) { try scan.validate(h.board) }
        #expect(try BoxPlanner(h.board).cartons.flatMap(\.contents).count == 1)
    }

    @Test func packingReviewPreservesBoxIdentityAndPhotoWithoutAddingInventory() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Books\nDesk")
        try h.store.append(BoxPlanner(h.board).commit(to: h.board, reviewedWarnings: true, context: h.command()))
        let board = try h.board, box = try #require(board.boxes.first)
        let review = try BoxPackingSession(board: board, boxID: box.id)
        var choice = review.startReview()
        #expect(choice.extra.isEmpty)
        choice.itemIDs = review.plannedIDs
        choice.extra = "Gate code: 1234"
        #expect(throws: MoveInputError.access) { try review.confirm(choice, on: board, reviewedWarnings: true, context: h.command()) }
        choice.extra = "One notebook"
        let capture = try Commands.addCapture(householdId: h.householdID, homeId: box.homeId, roomId: box.roomId, moveId: h.moveID,
            mediaType: .jpeg, widthPx: 4, heightPx: 4, byteCount: 240, sha256: String(repeating: "a", count: 64),
            takenAt: Date(), custodyPoint: .other, source: .camera, context: h.command())[0]
        #expect(throws: BoxReviewError.photo) {
            try review.confirm(choice, on: board, reviewedWarnings: true, photoID: capture.streamId, context: h.command())
        }
        let projection = try #require(CaptureProjector.reduce(nil, applying: capture))
        let batch = try review.confirm(choice, on: board.withPendingCapture(projection), reviewedWarnings: true,
                                       photoID: projection.id, context: h.command())
        try h.store.appendLocalMedia(capture, related: batch)
        let after = try h.board
        #expect(after.boxes.first?.id == box.id)
        #expect(after.boxes.first?.captureIds == [projection.id])
        #expect(after.boxes.first?.contentsSummary == "Books, One notebook")
        #expect(after.items.count == 2)
        let reopened = try BoxPackingSession(board: after, boxID: box.id)
        var editing = reopened.startReview()
        #expect(editing.extra == "One notebook")
        #expect(editing.itemIDs.isEmpty)
        editing.itemIDs = reopened.plannedIDs
        #expect(reopened.label(editing) == "Books, One notebook")
        #expect(CaptureSelection.select(from: after.captures, observedCaptureIds: []).isEmpty)
        try h.store.append([BoxCommands.deleteBox(householdId: h.householdID, boxId: box.id, context: h.command())])
        try h.store.append(batch)
        #expect(try h.board.boxes.isEmpty)
        #expect(try h.store.captureExists(captureId: projection.id))
    }

    @Test func encryptedEvidenceAndRelatedReportAreAtomicAndTombstoneSafe() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Antique dresser")
        let before = try h.board, object = try #require(before.items.first)
        let hash = String(repeating: "a", count: 64), time = Date()
        let commands = try Commands.addCapture(householdId: h.householdID, homeId: before.move.originHomeId,
            roomId: h.roomID, moveId: h.moveID, mediaType: .jpeg, widthPx: 14, heightPx: 15, byteCount: 40,
            sha256: hash, takenAt: time, custodyPoint: .delivery, source: .camera, context: h.command())
        let media = try #require(commands.first)
        let image = CaptureProjection(id: media.streamId, householdId: h.householdID, homeId: before.move.originHomeId,
            roomId: h.roomID, moveId: h.moveID, mediaType: .jpeg, widthPx: 14, heightPx: 15, byteCount: 40,
            sha256: hash, takenAt: time, custodyPoint: .delivery, source: .camera)
        let withPhoto = before.withPendingCapture(image)
        let report = try withPhoto.record(.condition(object.id, .item, .damaged, detail: "Back corner", capture: image.id), context: h.command())
        let wrong = try before.record(.journal(.crew, "Unrelated", capture: nil), context: h.command())
        #expect(throws: MoveInputError.reference) { try h.store.appendLocalMedia(media, related: [report, wrong]) }
        #expect(try h.board.captures.isEmpty)
        #expect(try h.board.incidents.isEmpty)
        #expect(try h.store.pendingBlobUploads().isEmpty)
        try h.store.appendLocalMedia(media, related: [report])
        try h.store.appendLocalMedia(media, related: [report])
        #expect(try h.board.captures.map(\.id) == [image.id])
        #expect(try h.store.pendingBlobUploads().map(\.captureId) == [image.id])
        let draft = try ClaimDraft(board: h.board, incidentID: report.streamId)
        #expect(draft.evidence.map(\.id) == [image.id])
        try h.store.append(Commands.deleteCapture(householdId: h.householdID, captureId: image.id, context: h.command()))
        #expect(throws: MoveInputError.reference) { try h.store.appendLocalMedia(media, related: [report]) }
        #expect(try h.board.captures.isEmpty)
        #expect(try h.store.pendingBlobUploads().isEmpty)
        #expect(try ClaimDraft(board: h.board, incidentID: report.streamId).evidence.isEmpty)
    }

    @Test func documentUploadAndProjectionShareOneTransactionAndIsolateMoves() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let digest = String(repeating: "b", count: 64)
        func id(_ move: UUID) throws -> UUID {
            try h.store.documentReceivedCommandId(sha256: digest, householdId: h.householdID, householdKey: nil, moveID: move)
        }
        #expect(try id(h.moveID) == id(h.moveID))
        let other = try Commands.createMove(householdId: h.householdID, originHomeId: h.board.move.originHomeId,
            destinationHomeId: h.board.move.destinationHomeId, dateWindow: nil, captureIntent: .quickEstimate, context: h.command())
        try h.store.append(other)
        let second = try #require(other.first?.streamId)
        #expect(try id(h.moveID) != id(second))
        func doc(_ moveID: UUID) throws -> EventEnvelope {
            try DocumentCommands.recordDocumentReceived(householdId: h.householdID, moveId: moveID,
                sha256: digest, pageCount: 1, byteCount: 123, channel: .fileImport, receivedAt: Date(),
                context: .init(commandId: id(moveID), deviceId: h.device, hlcGenerator: h.clock))
        }
        #expect(throws: MoveInputError.reference) { try h.store.appendLocalMedia(doc(UUID())) }
        #expect(try h.store.pendingDocumentBlobUploads().isEmpty)
        let firstDoc = try doc(h.moveID), secondDoc = try doc(second)
        try h.store.appendLocalMedia(firstDoc)
        try h.store.appendLocalMedia(firstDoc)
        try h.store.appendLocalMedia(secondDoc)
        #expect(try h.store.pendingDocumentBlobUploads().count == 2)
        #expect(try h.board.documents.map(\.id) == [firstDoc.streamId])
        try h.store.setDocumentNetwork(true, householdID: h.householdID, documentID: firstDoc.streamId)
        #expect(try !h.store.allowsDocumentNetwork(householdID: h.householdID, documentID: secondDoc.streamId))
        try h.store.append([DocumentCommands.deleteDocument(householdId: h.householdID, documentId: firstDoc.streamId, context: h.command())])
        #expect(throws: MoveInputError.reference) { try h.store.appendLocalMedia(firstDoc) }
        #expect(try h.store.pendingDocumentBlobUploads().map(\.documentId) == [secondDoc.streamId])
        #expect(try h.board.documents.isEmpty)
    }

    @Test func onlineProcessingIsPerDocumentAndLocalToThisDevice() throws {
        let h = try SeattleTestMove(HouseholdStore())
        func document(_ digit: String) throws -> UUID {
            let entry = try DocumentCommands.recordDocumentReceived(householdId: h.householdID, moveId: h.moveID,
                sha256: String(repeating: digit, count: 64), pageCount: 1, byteCount: 123, channel: .shareSheet,
                receivedAt: Date(), context: h.command())
            try h.store.append([entry])
            return entry.streamId
        }
        let id = try document("a")
        let other = try document("b")
        let local = h.store
        func allowed(_ doc: UUID) throws -> Bool { try local.allowsDocumentNetwork(householdID: h.householdID, documentID: doc) }
        #expect(try !allowed(id))
        _ = try local.beginProcessingAttempt(documentId: id, householdId: h.householdID)
        #expect(try !allowed(id))
        let before = try local.allEnvelopes(householdId: h.householdID)
        #expect(throws: MoveInputError.reference) { try local.setDocumentNetwork(true, householdID: UUID(), documentID: id) }
        try local.setDocumentNetwork(true, householdID: h.householdID, documentID: id)
        #expect(try allowed(id))
        #expect(try !allowed(other))
        #expect(try !local.allowsDocumentNetwork(householdID: UUID(), documentID: id))
        let after = try local.allEnvelopes(householdId: h.householdID)
        #expect(before.map(\.id) == after.map(\.id))
        let synced = try HouseholdStore()
        try synced.append(after)
        #expect(try !synced.allowsDocumentNetwork(householdID: h.householdID, documentID: id))
        try local.setDocumentNetwork(false, householdID: h.householdID, documentID: id)
        #expect(try !allowed(id))
        try local.setDocumentNetwork(true, householdID: h.householdID, documentID: id)
        try local.append([DocumentCommands.deleteDocument(householdId: h.householdID, documentId: id, context: h.command())])
        #expect(try !allowed(id))
        #expect(throws: MoveInputError.reference) { try local.setDocumentNetwork(true, householdID: h.householdID, documentID: id) }
    }

    @Test func tombstoneFirstOrLastPreventsResurrectionAndQueuesPurge() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let id = try h.act(.journal(.note, "Private throwaway note", capture: nil))
        let note = try #require(h.store.envelopes(streamId: id).first)
        let deletion = try h.board.record(.delete(id), context: h.command())
        try h.store.append([deletion, deletion, note])
        #expect(try h.board.journal.isEmpty)
        #expect(try h.store.envelopes(streamId: id).map(\.id) == [deletion.id])
        #expect(try h.store.pendingEventDeletions().map(\.eventId) == [note.id])
        let replica = try HouseholdStore()
        try replica.append([deletion, note, note])
        #expect(try replica.pendingEventDeletions().map(\.eventId) == [note.id])
        #expect(try replica.envelopes(streamId: id).map(\.id) == [deletion.id])
        #expect(try !replica.pendingEnvelopes().contains { $0.id == note.id })
    }

    @Test func twoOfflineDevicesConvergeAndPropagateRemoval() async throws {
        let cloud = InMemoryCloud()
        let a = try SeattleTestMove(HouseholdStore())
        let b = try HouseholdStore()
        func syncer(_ store: HouseholdStore) throws -> HouseholdSyncer {
            try HouseholdSyncer(store: store, transport: InMemorySyncTransport(cloud: cloud), keyStore: InMemoryHouseholdKeyStore(),
                blobStore: makeTestBlobStore(), documentBlobStore: makeTestDocumentBlobStore())
        }
        let left = try syncer(a.store), right = try syncer(b)
        try await left.syncOnce()
        try await right.syncOnce()
        let onB = try #require(try b.moveBoard(id: a.moveID))
        #expect(onB.route == .washington)
        try a.act(.task("utilities", done: true))
        let log = try onB.record(.journal(.note, "Call at noon", capture: nil),
                                 context: .init(deviceId: UUID(), hlcGenerator: HLCGenerator()))
        try b.append([log])
        try await right.syncOnce()
        try await left.syncOnce()
        try await right.syncOnce()
        let refreshed = try #require(try b.moveBoard(id: a.moveID))
        #expect(try a.board.entries.map(\.id) == refreshed.entries.map(\.id))
        #expect(refreshed.done == ["utilities"])
        #expect(try a.board.journal.first?.value.detail == "Call at noon")
        try a.act(.delete(log.streamId))
        try await left.syncOnce()
        try await right.syncOnce()
        #expect(try b.moveBoard(id: a.moveID)?.journal.isEmpty == true)
        #expect(try b.envelopes(streamId: log.streamId).allSatisfy { $0.id != log.id })
    }
}
