import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct CartonDecisionTests {
    let home = UUID()
    let room = UUID()
    let owner = UUID()
    let move = UUID()
    let box = UUID()
    var frame: WalkthroughFrame { .init(index: 0, mediaType: .imageJpeg, data: "YQ==", respondingToGuidanceId: nil) }
    var time: CommandContext { .init(deviceId: UUID(), hlcGenerator: HLCGenerator()) }

    func line(_ label: String, _ count: Int = 1) -> ItemProjection {
        let value = InventoryLine(label, quantity: count)
        return .init(
            id: UUID(), householdId: owner, homeId: home, roomId: room, label: label,
            category: .other, quantity: count, quantityIsEstimate: false, volumeRange: value.volume,
            weightRange: value.weight, dimensionRange: nil, fragile: false, disassemblyNotes: nil, disposition: .move)
    }
    func board(_ items: [ItemProjection], omit: Set<UUID> = []) -> MoveBoard {
        MoveBoard(
            move: .init(
                id: move, householdId: owner, originHomeId: home, destinationHomeId: UUID(), dateWindow: nil,
                captureIntent: nil),
            rooms: [.init(id: room, householdId: owner, homeId: home, name: "A private room", kind: .kitchen)],
            items: items,
            boxes: [
                .init(
                    id: box, householdId: owner, homeId: home, roomId: room, number: 8,
                    contentsSummary: "Teal tape", fragile: false, captureIds: [],
                    itemIds: items.map(\.id).filter { !omit.contains($0) })
            ])
    }
    func attempt(
        _ model: String = "sample", task: String = "box_contents_step", version: String = "2", cost: Int = 321,
        outcome: GatewayAttemptOutcome = .valid
    ) -> GatewayAttempt {
        .init(
            task: task, taskVersion: version, adapter: "fake", model: model, inputTokens: 22, outputTokens: 12,
            costMicroUsd: cost, latencyMs: 50, outcome: outcome)
    }
    func content(
        _ text: String = "Mugs", _ count: Int = 6, ref: Int? = 1, carton: Int = 8, view: Int = 0,
        confidence: Double = 0.8
    ) -> BoxObservation {
        .init(boxNumber: carton, frameIndex: view, itemRef: ref, label: text, quantity: count, confidence: confidence)
    }
    func response(
        _ items: [BoxObservation] = [], tips: [String] = [], questions: [BoxPackingQuestion] = [], notes: [String] = [],
        status: BoxPackingStatus? = nil, attempts: [GatewayAttempt]? = nil, rejected: Int = 0
    ) -> BoxContentsStepResponse {
        .init(
            output: .init(recordContents: items, guides: tips, questions: questions, notes: notes, boxStatus: status),
            verification: .init(rejectedCount: rejected, warnings: []), attempts: attempts ?? [attempt()])
    }
    func next(_ current: BoxPackingSession, _ reply: BoxContentsStepResponse, view: UUID = UUID(), run: UUID = UUID())
        throws -> BoxPackingSession
    {
        var updated = current
        try updated.apply(reply, sessionID: current.id, step: current.stepIndex, frameIDs: [view], runID: run)
        return updated
    }

    @Test func automaticChecksStopButPeopleCanRecordWhatActuallyHappened() throws {
        let plant = line("Plant")
        let cup = line("Mug")
        for label in ["Gas can", "Batería caliente", "Passport", "Medication", "Coins"] {
            let recorded = line(label)
            let state = board([recorded, cup])
            let opening = try BoxPackingSession(board: state, boxID: box)
            #expect(!opening.canRequest && !opening.reviewReasons.isEmpty)
            #expect(throws: BoxReviewError.separateCheck) { try opening.camera(includingPlan: false) }
            #expect(throws: BoxReviewError.separateCheck) { try opening.camera(includingPlan: true) }
            #expect(throws: BoxReviewError.separateCheck) { try opening.request(frames: [frame]) }
            var actual = opening.startReview()
            actual.itemIDs = [cup.id, recorded.id]
            #expect(!opening.reviewWarnings(actual).isEmpty)
            #expect(throws: BoxReviewError.review) {
                try opening.confirm(actual, on: state, reviewedWarnings: false, context: time)
            }
            let events = try opening.confirm(actual, on: state, reviewedWarnings: true, context: time)
            #expect(!events.isEmpty && opening.label(actual).contains(label))
            let wire = String(decoding: try JSONEncoder().encode(events), as: UTF8.self)
            #expect(!wire.contains("reviewReasons") && !wire.contains("Check before packing"))
        }
        let opening = try BoxPackingSession(board: board([plant, cup], omit: [plant.id]), boxID: box)
        var draft = opening.startReview()
        #expect(opening.canRequest && opening.reasons(for: draft).isEmpty)
        draft.itemIDs = [plant.id]
        #expect(opening.reasons(for: draft) == [.plant])
        draft.extra = "Hissing battery"
        #expect(opening.reasons(for: draft) == [.urgent, .power, .plant])
        draft.itemIDs = [cup.id]
        draft.extra = "Painted chair"
        #expect(opening.reasons(for: draft).isEmpty)
        let first = try next(opening, response(tips: ["Look closer"], questions: [
            .init(question: "Is the label correct?", options: ["Yes", "No"])
        ]))
        let stop = try next(first, response([content("Propane tank", 1, ref: nil)], tips: ["Hold it up"]))
        #expect(stop.reviewReasons == [.chemical] && !stop.canRequest)
        #expect(stop.currentTip == nil && stop.currentQuestion == nil && stop.status == nil)
        #expect(throws: BoxReviewError.separateCheck) { try stop.request(frames: [frame]) }
        let other = try next(opening, response([content("Lamp", 1, ref: nil)], tips: ["Show the passport"]))
        #expect(other.currentTip == nil && other.canRequest)
    }

    @Test func outgoingPlanMustBeExplicitAndIncludesOnlyTheVisibleSubset() throws {
        let mug = line("Cups", 4)
        let other = line("Desk lamp")
        let privateNames = [
            "lee@example.invalid", "Llave 1034", "Reader 2 0 6 5 5 5 0 1 1 2", "Gate PIN 1234",
            "Show the keypad", String(repeating: "A", count: 201),
        ]
        let state = board(privateNames.map { line($0) } + [mug, other])
        let opening = try BoxPackingSession(board: state, boxID: box)
        let noPlan = try opening.camera(includingPlan: false)
        #expect(try noPlan.request(frames: [frame]).planned.isEmpty)
        let sharing = try opening.camera(includingPlan: true)
        #expect(sharing.id != noPlan.id)
        #expect(sharing.planPreview.hiddenCount == privateNames.count)
        let request = try sharing.request(frames: [frame])
        #expect(request.planned == sharing.planPreview.entries)
        #expect(request.planned.map(\.ref) == [1, 2])
        #expect(Set(request.planned.map(\.label)) == ["Cups", "Desk lamp"])
        let wire = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        for label in privateNames + ["Teal tape", "A private room", box.uuidString, mug.id.uuidString, move.uuidString]
        {
            #expect(!wire.contains(label))
        }
        let ref = try #require(request.planned.first(where: { $0.label == "Cups" })?.ref)
        let seen = try next(sharing, response([content("Cups", 4, ref: ref)]))
        #expect(seen.supportedIDs == [mug.id])
        #expect(throws: BoxReviewError.changedScope) { try seen.camera(includingPlan: false) }
        #expect(try seen.camera(includingPlan: true).id == sharing.id)
        #expect(throws: BoxReviewError.response) { try next(noPlan, response([content("Cups", 4, ref: ref)])) }
        #expect(try noPlan.request(frames: [frame]).answers.isEmpty)
        let tooMany = try BoxPackingSession(board: board((0...80).map { line("Spoon \($0)") }), boxID: box)
        #expect(tooMany.canRequest && !tooMany.planPreview.canInclude)
        #expect(throws: BoxReviewError.cameraLimit) { try tooMany.camera(includingPlan: true) }
        #expect(try tooMany.request(frames: [frame]).planned.isEmpty)
    }

    @Test func aPartialGroupCanBeDescribedWithoutMakingAFalseInventoryLink() throws {
        let mugs = line("Mugs", 6)
        let state = board([mugs])
        let open = try BoxPackingSession(board: state, boxID: box).camera(includingPlan: true)
        let run = UUID()
        let scan = try next(open, response([content("Mugs", 4), content("Towel", 1, ref: nil)]), run: run)
        let first = try #require(scan.descriptionChoices.first)
        #expect(scan.supportedIDs.isEmpty && first.countDiffers && first.plannedQuantity == 6)
        var picked = scan.startReview()
        picked.extra = ""
        picked.looseIDs = [first.id]
        #expect(scan.label(picked) == "4 × Mugs")
        #expect(scan.contributingChecks(picked).map(\.runID) == [run])
        #expect(scan.reviewWarnings(picked).contains { $0.contains("outside") })
        #expect(throws: BoxReviewError.review) {
            try scan.confirm(picked, on: state, reviewedWarnings: false, context: time)
        }
        let events = try scan.confirm(picked, on: state, reviewedWarnings: true, context: time)
        guard case .boxContentsRecorded(let kept) = events.first?.event else {
            Issue.record("Missing carton membership")
            return
        }
        #expect(kept.itemIds.isEmpty && kept.captureId == nil)
        #expect(events.allSatisfy { $0.streamType == .box })
        #expect(events.first?.provenance.contains { $0.extractor.runId == run && $0.source.kind == .derived } == true)
        #expect(
            events.allSatisfy {
                if case .boxCustodyRecorded = $0.event { return false }
                return true
            })
        picked.itemIDs = [mugs.id]
        #expect(throws: BoxReviewError.both) {
            try scan.confirm(picked, on: state, reviewedWarnings: true, context: time)
        }
        picked.looseIDs = []
        #expect(scan.contributingChecks(picked).isEmpty)
        let countedByHand = try scan.confirm(picked, on: state, reviewedWarnings: true, context: time)
        #expect(countedByHand.flatMap(\.provenance).allSatisfy { $0.extractor.kind != .model })
        #expect(scan.label(picked) == "6 × Mugs")
    }

    @Test func doNotAssumeThatTwoSimilarDescriptionsAreTwoObjects() throws {
        let mug = line("Mug")
        let state = board([mug])
        let plain = try BoxPackingSession(board: state, boxID: box)
        let scan = try next(plain, response([content("Mug!", 1, ref: nil), content("MUG", 1, ref: nil)]))
        #expect(scan.unplanned.count == 1 && scan.omitted == 1)
        var draft = scan.startReview()
        draft.itemIDs = [mug.id]
        draft.looseIDs = Set(scan.unplanned.map(\.id))
        #expect(scan.reviewWarnings(draft).contains { $0.contains("same name") })
        #expect(throws: BoxReviewError.review) {
            try scan.confirm(draft, on: state, reviewedWarnings: false, context: time)
        }
        let plan = try plain.camera(includingPlan: true)
        let different = try next(plan, response([content("Coat", 1)]))
        #expect(different.supportedIDs.isEmpty && different.descriptionChoices.first?.nameDiffers == true)
        let uncertain = try next(plan, response([content("Mug", 1, confidence: 0.2)]))
        #expect(uncertain.supportedIDs.isEmpty)
        #expect(!uncertain.reviewWarnings(draft).isEmpty)
    }

}

extension CartonDecisionTests {
    @Test func choicesHaveSessionIdentityAndCannotJumpToTheNextCard() throws {
        let plan = board([])
        let start = try BoxPackingSession(board: plan, boxID: box)
        let count = BoxPackingQuestion(question: "All packed?", options: ["Yes", "No"])
        let ready = BoxPackingQuestion(question: "All wrapped?", options: ["Yes", "No"])
        let two = response(tips: ["Check padding!", "Wrap the mugs."], questions: [count, ready])
        var scan = try next(start, two)
        let done = try #require(scan.currentTip)
        let answer = try #require(scan.currentQuestion)
        let stranger = try next(BoxPackingSession(board: plan, boxID: box), two)
        let otherTip = try #require(stranger.currentTip)
        let otherQuestion = try #require(stranger.currentQuestion)
        let foreignTip = scan.finish(otherTip, done: false)
        #expect(!foreignTip)
        let foreignReply = scan.reply(to: otherQuestion, answer: "No")
        #expect(!foreignReply)
        let unknownChoice = scan.reply(to: answer, answer: "Other")
        #expect(!unknownChoice)
        let skippedQuestion = scan.reply(to: answer, answer: nil)
        #expect(skippedQuestion)
        let secondAnswer = scan.reply(to: answer, answer: "Yes")
        #expect(!secondAnswer)
        #expect(scan.currentQuestion?.text == ready.question)
        let skippedTip = scan.finish(done, done: false)
        #expect(skippedTip)
        let secondTap = scan.finish(done, done: true)
        #expect(!secondTap)
        let second = try #require(scan.currentTip)
        let wrap = try #require(scan.currentQuestion)
        let confirmedTip = scan.finish(second, done: true)
        #expect(confirmedTip)
        let answered = scan.reply(to: wrap, answer: "No")
        #expect(answered)
        let repeatTap = response(
            tips: ["Check PADDING.", "Wrap the mugs…"],
            questions: [.init(question: "ALL packed", options: ["Yes", "Not sure"]), ready])
        scan = try next(scan, repeatTap)
        #expect(scan.currentTip == nil && scan.currentQuestion == nil)
        let outgoing = try scan.request(frames: [frame])
        #expect(outgoing.answers.map(\.answer) == ["No"] && outgoing.answers.first?.question == ready.question)
        #expect(outgoing.guidanceHistory == ["Skipped · Check padding!", "Done · Wrap the mugs."])
        #expect(outgoing.stepIndex == 2)
    }

    @Test func allPrivateFieldsAreDroppedBeforeDisplayAndReplay() throws {
        let scan = try BoxPackingSession(board: board([]), boxID: box)
        for value in [
            "phone 206 555 0100", "Show Wi-Fi key", "Show a barcode", "SCAN YOUR QR CODE",
            "Caja fuerte", "¿Cuál es la contraseña?", "Show the mail", "5\u{200b}4\u{200c}3\u{200d}2",
            "lee@example.invalid", "https://example.invalid", "3 4 5 6", " ",
        ] {
            let response = response(
                [content(value, 1, ref: nil), content("Blue bowl", 1, ref: nil)], tips: [value],
                questions: [
                    .init(question: "What should we keep?", options: ["Towels", value]),
                    .init(question: value, options: ["Yes", "No"]),
                    .init(question: "Other?", options: ["Left", "LEFT!"]),
                ],
                notes: [value, "Blue bowl."],
                status: .init(
                    boxNumber: 8, frameIndex: 0, fullness: .halfFull,
                    estimatedWeight: .init(lowLb: 3, highLb: 6, confidence: nil, method: value)))
            let updated = try next(scan, response)
            #expect(updated.currentQuestion == nil && updated.currentTip == nil)
            #expect(updated.findings.map(\.observation.label) == ["Blue bowl"])
            #expect(updated.status == nil)
            let request = try updated.request(frames: [frame])
            #expect(request.notes == ["Blue bowl."])
            #expect(request.looseDescriptions == ["Blue bowl"])
            if value != " " {
                let wire = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
                #expect(!wire.contains(value))
            }
        }
    }

    @Test func aggregateWarningsNeverReplaceEvidenceAndInvalidAttemptsCannotBeSaved() throws {
        let scan = try BoxPackingSession(board: board([line("Mugs", 6)]), boxID: box).camera(includingPlan: true)
        for reports: [GatewayAttempt] in [
            [], [attempt(task: "walkthrough_step")], [attempt(cost: -5)], [attempt("person@example.invalid")],
            [attempt("secret-3214")], [attempt(outcome: .failed)], [attempt(), attempt()],
            [attempt(version: "1", outcome: .escalated), attempt()], [attempt(outcome: .inconsistent)],
        ] {
            #expect(throws: BoxReviewError.response) { try next(scan, response([content()], attempts: reports)) }
        }
        let a = UUID()
        let run = UUID()
        let chain = [attempt("small", outcome: .escalated), attempt("second", outcome: .repaired)]
        let first = try next(
            scan, response([content(), content("Spare", 1, ref: nil)], attempts: chain), view: a, run: run)
        let wrong = response([content("Other", 2, ref: 1, carton: 7), content("Table", 1, ref: nil, view: 1)])
        for reply in [wrong, response(rejected: 1), response([content()]), response(tips: ["Show the keypad"])] {
            #expect(throws: BoxReviewError.response) { try next(first, reply) }
        }
        #expect(throws: BoxReviewError.response) { try next(first, response(), view: a) }
        #expect(throws: BoxReviewError.response) { try next(first, response(), run: run) }
        let empty = try next(first, response())
        #expect(empty.stepIndex == 2 && empty.findings == first.findings)
        var picked = first.startReview()
        picked.itemIDs = first.plannedIDs
        picked.looseIDs = Set(first.unplanned.map(\.id))
        let reports = empty.contributingChecks(picked)
        #expect(reports.count == 1 && reports.first?.attempts == chain && reports.first?.runID == run)
        #expect(try next(first, response([content("Lamp", 1, ref: nil)])).contributingChecks(picked) == reports)
    }

    @Test func statusAndEarlierHeavyWarningSurviveAnEmptyCheckAndEndAtTheLimit() throws {
        let scan = try BoxPackingSession(board: board([]), boxID: box)
        let full = BoxPackingStatus(
            boxNumber: 8, frameIndex: 0, fullness: .full,
            estimatedWeight: .init(lowLb: 18, highLb: 45, confidence: 0.5, method: "Visual estimate"))
        var current = try next(scan, response(status: full))
        for i in 1..<20 {
            current = try next(current, response())
            #expect(current.status == full && current.statusStep == 0)
            #expect(current.stepIndex == i + 1)
        }
        #expect(current.reviewWarnings(current.startReview()).contains { $0.contains("heavy") })
        #expect(!current.canRequest)
        #expect(throws: BoxReviewError.cameraLimit) { try current.request(frames: [frame]) }
    }
}
