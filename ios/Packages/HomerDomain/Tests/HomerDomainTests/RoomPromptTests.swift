import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

struct RoomPromptTests {
    typealias Engine = WalkthroughSessionEngine
    typealias Step = WalkthroughStep
    private var fresh: WalkthroughSession { Engine.start(roomKind: .living, roomLabel: "Room") }
    private func guide(
        _ id: String, _ target: String = "lower shelf", kind: Step.GuidanceKind = .pan,
        priority: Step.GuidancePriority = .normal
    ) -> Step.Action {
        .guide(
            .init(
                id: id, kind: kind, target: target, reason: "The end is in shadow.",
                frameReference: .init(frameIndex: 0, boundingBox: nil), priority: priority))
    }
    private func question(
        _ id: String, _ subject: String? = nil, _ text: String = "Is it coming?",
        options: [String] = []
    ) -> Step.Action {
        .askUser(.init(id: id, question: text, options: options, aboutRef: subject))
    }
    private func item(
        _ ref: String, _ label: String = "Shelf", refines: String? = nil, inferred: Bool = false,
        why: String? = nil
    ) -> Step.Action {
        .proposeItem(
            .init(
                ref: ref, label: label, category: .furniture, quantity: 1, quantityIsEstimate: false,
                volume: .init(lowCuFt: 4, highCuFt: 8, confidence: nil, method: "estimate"),
                weight: .init(lowLb: 12, highLb: 16, confidence: 0.8, method: "estimate"),
                dimensionRange: .init(lowIn: 32, highIn: 40, confidence: nil, method: "estimate"),
                fragile: false, disassemblyNotes: nil, confidence: 0.88, basis: inferred ? .inferred : .seen,
                basisReason: why, frameReference: .init(frameIndex: 0, boundingBox: nil), refines: refines))
    }
    private func fold(
        _ state: WalkthroughSession, _ actions: [Step.Action], photo: UUID = UUID(),
        receipt: Step.Receipt? = nil
    ) -> WalkthroughSession {
        Engine.applyStepResult(
            state, output: .init(actions: actions, receipt: receipt), keyframeIdsByFrameIndex: [0: photo])
    }
    private func request(_ state: WalkthroughSession, at: Date = Date()) throws -> (
        session: WalkthroughSession, request: Engine.StepRequest
    ) {
        let next = Engine.addFrame(state, data: "c2VsZg==", keyframeId: UUID())
        return try #require(Engine.beginStep(next, now: at))
    }

    @Test func aTapBelongsToTheDisplayedSampleEvenIfTheNextPromptIsMoreImportant() throws {
        let first = UUID()
        let second = UUID()
        var state = fold(fresh, [guide("g")], photo: first)
        let display = try #require(state.activeGuidance)
        #expect(state.heldKeyframes == [first])
        state = fold(state, [guide("g")], photo: second)
        #expect(state.heldKeyframes == [second])
        state = Engine.respond(state, to: display, outcome: .skipped)
        let current = try #require(state.activeGuidance)
        #expect(current.keyframeId == second)
        state = fold(state, [guide("g", "a different thing"), guide("urgent", "The desk", priority: .high)])
        state = Engine.respond(state, to: current, outcome: .done)
        #expect(state.guidance.allSatisfy { $0.outcome == .pending })
        let urgent = try #require(state.activeGuidance)
        #expect(urgent.id == "urgent")
        state = Engine.respond(state, to: urgent, outcome: .done)
        state = Engine.respond(state, to: urgent, outcome: .skipped)
        #expect(state.guidance.last?.outcome == .done)
        #expect(state.activeGuidance == current)
    }

    @Test func skippingAlsoRetiresPendingAndRephrasedRequestsAtThatSpot() throws {
        var state = fold(fresh, [guide("first"), guide("other", "Lower Shelf!", kind: .zoomIn)])
        #expect(state.guidance.count == 2)
        let card = try #require(state.activeGuidance)
        state = Engine.respond(state, to: card, outcome: .skipped)
        state = fold(state, [guide("first", "Desk"), guide("new", "Lower… SHELF", kind: .lookUnder)])
        #expect(state.activeGuidance == nil)
        #expect(state.heldKeyframes.isEmpty)
        #expect(state.guidance.count == 2)
        #expect(state.guidance.allSatisfy { $0.outcome == .skipped })
        state = Engine.addFrame(state, data: "AQID", keyframeId: UUID(), respondingToGuidanceId: card.id)
        #expect(state.pendingFrames.first?.respondingToGuidanceId == nil)
    }

    @Test func keepTheOneFollowThroughVisibleToTheServiceLongAfterOtherPromptsArrive() throws {
        var state = fold(fresh, [guide("first")])
        let card = try #require(state.activeGuidance)
        state = Engine.respond(state, to: card, outcome: .done)
        for i in 0..<53 {
            state = fold(state, [guide("g-\(i)", "Corner \(i)")])
        }
        state = Engine.addFrame(state, data: "AQID", keyframeId: UUID(), respondingToGuidanceId: "first")
        let input = try request(state).request.input
        #expect(input.frames.map(\.respondingToGuidanceId) == ["first", nil])
        #expect(input.guidanceHistory.count == Step.maxGuidanceHistory)
        #expect(input.guidanceHistory.last?.id == "first")
        #expect(input.guidanceHistory.last?.outcome == .done)
    }

    @Test func oneAnswerOrSkipPerQuestionAndSubject() throws {
        var state = fold(fresh, [question("a", "desk"), question("b", "chair"), question("c", "desk", "Is it COMING")])
        #expect(state.pendingQuestions.map(\.id) == ["a", "b"])
        let one = try #require(state.activeQuestion)
        state = try Engine.reply(state, to: one, answer: nil)
        #expect(state.answers.isEmpty)
        state = fold(
            state,
            [question("a", "shelf", "Name?"), question("d", "desk"), question("b", "chair", options: ["Yes", "No"])])
        let chair = try #require(state.activeQuestion)
        #expect(chair.options == ["Yes", "No"])
        #expect(throws: WalkthroughReplyError.replaced) { try Engine.reply(state, to: one, answer: "Yes") }
        #expect(throws: WalkthroughReplyError.replaced) { try Engine.reply(state, to: chair, answer: "Maybe") }
        state = try Engine.reply(state, to: chair, answer: "Yes")
        #expect(throws: WalkthroughReplyError.replaced) { try Engine.reply(state, to: chair, answer: "Yes") }
        state = fold(state, [question("b", "other", "Which one?"), question("new", "chair", "Is it coming.")])
        #expect(state.activeQuestion == nil)
        #expect(state.answers.map(\.answer) == ["Yes"])
        #expect(state.answers.first?.questionId == "b")
    }

    @Test func typedAnswerMustBeShortUnambiguousAndSafeBeforeItCanBeSent() throws {
        var state = fold(fresh, [question("books")])
        let card = try #require(state.activeQuestion)
        for invalid in ["", "   "] {
            #expect(throws: WalkthroughReplyError.missing) { try Engine.reply(state, to: card, answer: invalid) }
        }
        let combining = "a" + String(repeating: "\u{0301}", count: 130)
        #expect(throws: WalkthroughReplyError.length) { try Engine.reply(state, to: card, answer: combining) }
        #expect(throws: WalkthroughReplyError.length) {
            try Engine.reply(state, to: card, answer: String(repeating: "🛋", count: 121))
        }
        for text in [
            "ana@example.invalid", "206-555-0170", "３ ４ ５ ６", "١٢٣٤", "1234", "５‐６‐７‐８",
            "门 12\u{200d}34", "clave 23", "The P.I.N.", "show the keys", "Apt. 2", "21 Example Ave", "main\nroom",
            "\u{2066}text", "1\u{0}2", "Teléfono 555", "mira las tarjetas",
        ] {
            #expect(throws: WalkthroughReplyError.privateText) { try Engine.reply(state, to: card, answer: text) }
        }
        #expect(state.activeQuestion == card)
        #expect(state.answers.isEmpty)
        state = try Engine.reply(state, to: card, answer: "  Sólo van 3 cajas. ")
        let input = try request(state).request.input
        #expect(input.answers.map(\.answer) == ["Sólo van 3 cajas."])
    }

    @Test func onlySafeActionsEnterTheNextRound() throws {
        for id in ["safe-1", "café_2", "書棚-３", "a:0.2", "prior-299"] {
            #expect(WalkthroughPrivacy.identifier(id))
        }
        for id in [
            "", "g\n", "m/e", "p-i-n", "id-1234", "n\u{202d}", "x\u{200b}y", "email", "keys",
            String(repeating: "x", count: 65),
        ] {
            #expect(!WalkthroughPrivacy.identifier(id))
        }
        let state = fold(
            fresh,
            [
                guide("email"), guide("private", "Show the bank statement"), guide("another", "Show your passport"),
                guide("one", "Pan to the sofa"), question("bad", nil, "¿Cuál es tu código?"),
                question("badchoice", nil, options: ["Desk", "Document"]),
                question("duplicates", nil, options: ["Yes", "Yes"]),
                question("last", nil, "Are the books coming?"), .note(.init(text: "My number is 98101")),
                .note(.init(text: "The room is dark.")), .note(.init(text: "Apt 2")),
            ])
        #expect(state.guidance.map(\.id) == ["one"])
        #expect(state.pendingQuestions.map(\.id) == ["last"])
        #expect(try request(state).request.input.notes == ["The room is dark."])
    }

    @Test func staleReplyOrFailureDoesNotReplaceTheCurrentBatchOrReopenAClosedRoom() throws {
        let instant = Date()
        let first = try request(fresh, at: instant)
        let failed = Engine.failStep(first.session, request: first.request)
        let again = try #require(Engine.beginStep(failed, now: instant.addingTimeInterval(2)))
        #expect(again.request.input.frames == first.request.input.frames)
        let output = Step.Output(actions: [item("shelf")])
        var current = Engine.accept(again.session, response: output, for: first.request)
        current = Engine.failStep(current, request: first.request)
        #expect(current.items.isEmpty && current.isStepInFlight && current.stepIndex == 0)
        let closed = Engine.stopSending(current)
        let ignored = Engine.accept(closed, response: output, for: again.request)
        #expect(!ignored.isStepInFlight && ignored.pendingFrames.isEmpty && ignored.items.isEmpty)
        current = Engine.accept(current, response: output, for: again.request)
        current = Engine.accept(current, response: output, for: again.request)
        #expect(current.items.count == 1 && current.stepIndex == 1)
        #expect(Set(current.referencedKeyframeIds) == Set(again.request.keyframeIdsByFrameIndex.values))
    }

    @Test func oneRefinementCannotOverwriteTwoItemsOrReuseASavedIdentity() throws {
        let prior = Step.KnownItem(ref: "prior-0", label: "Desk", category: .furniture, quantity: 1, status: .confirmed)
        var state = Engine.start(roomKind: .living, roomLabel: "Room", seededKnownItems: [prior])
        state = fold(state, [item("bookcase"), item("lamp", "Lamp")])
        let before = state.items
        state = fold(
            state,
            [
                item("bookcase", "Cabinet", refines: "lamp"), item("lamp", "Reading lamp", refines: "unknown"),
                item("prior-0", "Dresser"), item("prior-42", "Table"),
            ])
        #expect(state.items == before)
        state = fold(
            state,
            [
                item("oak", "Oak shelf", refines: "bookcase"), item("lamp", "Reading lamp"),
                item("new", "Tool chest", refines: "missing"), item("seen", "Small desk", refines: "prior-0"),
            ])
        state = fold(state, [item("seen", "Desk")])
        #expect(state.items.map(\.ref) == ["oak", "lamp", "new", "seen"])
        #expect(state.items.map(\.label) == ["Oak shelf", "Reading lamp", "Tool chest", "Desk"])
        #expect(state.items.last?.previouslyCounted == true)
        let proposal = Engine.buildInventoryProposal(
            state, householdId: UUID(), homeId: UUID(), roomId: UUID(),
            model: "walkthrough_step", runId: UUID(), createdAt: Date())
        let desk = try #require(proposal.candidates.last)
        #expect(desk.alreadyInInventory)
        #expect(!InventoryReviewPolicy.isEligibleForConfirmAll(desk))
    }

    @Test func inferenceAndDeliberatelyMissingPhotoKeepTheirOwnSourcesAcrossCoding() throws {
        func source(_ model: String) throws -> Step.Receipt {
            let attempt = GatewayAttempt(
                task: "walkthrough_step", taskVersion: "2", adapter: "fake", model: model,
                inputTokens: 5, outputTokens: 2, costMicroUsd: 0, latencyMs: 1, outcome: .valid)
            return try #require(Step.Receipt(last: attempt, runID: UUID()))
        }
        let first = try source("recognizer-a")
        let second = try source("recognizer-b")
        let photo = UUID()
        var state = fold(fresh, [item("shelf"), item("sofa", "Sofa")], photo: photo, receipt: first)
        state = fold(
            state,
            [
                item("sofa", "Blue sofa"), item("guess", "Clothes", inferred: true, why: "Closet is closed."),
                item("absent", "Coats", inferred: true), item("blank", "Boots", inferred: true, why: "   "),
            ], receipt: second)
        let proposal = Engine.buildInventoryProposal(
            state, householdId: UUID(), homeId: UUID(), roomId: UUID(),
            model: "walkthrough_step", runId: UUID(), createdAt: Date(), missingKeyframeIds: [photo])
        let encoded = try JSONEncoder().encode(proposal)
        let restored = try JSONDecoder().decode(InventoryProposal.self, from: encoded)
        try #require(restored.candidates.count == 3)
        #expect(restored.candidates.map(\.receipt) == [first, second, second])
        let lost = restored.candidates[0]
        let noPhoto = try #require(InventoryProvenanceBuilder.provenance(for: lost, proposal: restored).first)
        #expect(noPhoto.source.kind == .derived && noPhoto.source.id == "walkthrough_without_photo/1")
        #expect(noPhoto.extractor.runId == first.runID && noPhoto.extractor.model == first.model)
        let guess = restored.candidates[2]
        #expect(guess.basis == .inferred && guess.pendingKeyframeId == nil && !guess.evidenceMissing)
        #expect(guess.volume.method == "inferred" && guess.weight.method == "inferred")
        #expect(guess.dimensionRange?.method == "inferred" && guess.volume.confidence == guess.confidence)
        let inferred = try #require(InventoryProvenanceBuilder.provenance(for: guess, proposal: restored).first)
        #expect(inferred.source.kind == .derived && inferred.source.locator?.section == "Closet is closed.")
        #expect(inferred.extractor.runId == second.runID && inferred.extractor.model == second.model)
        #expect(inferred.extractor.taskVersion == "2")
        #expect(!InventoryReviewPolicy.isEligibleForConfirmAll(guess))
    }

    @Test func largeRoomLeavesSpaceForRecentUpdatesWithoutTrimmingTheReview() throws {
        let prior = (0..<305).map { i in
            Step.KnownItem(
                ref: "prior-\(i)", label: "Earlier item", category: .furniture, quantity: 1, status: .confirmed)
        }
        var state = Engine.start(roomKind: .living, roomLabel: "Room", seededKnownItems: prior)
        let huge = "A" + String(repeating: "\u{0301}", count: 260)
        for start in stride(from: 0, to: 160, by: 40) {
            state = fold(state, (start..<(start + 40)).map { item("item-\($0)", huge) })
        }
        for i in 0..<28 {
            state = fold(state, [question("ask-\(i)", "item-\(i)"), .note(.init(text: "Shelf \(i)"))])
            let current = try #require(state.activeQuestion)
            state = try Engine.reply(state, to: current, answer: "Taking it")
        }
        let input = try request(state).request.input
        #expect(input.knownItems.count == Step.maxKnownItems)
        #expect(input.knownItems[149].ref == "prior-149")
        #expect(input.knownItems[150].ref == "item-10")
        #expect(input.knownItems.last?.ref == "item-159")
        #expect(input.knownItems.allSatisfy { $0.label.unicodeScalars.count <= Step.maxKnownItemLabelLength })
        #expect(state.items.count == 160)
        #expect(input.answers.count == Step.maxAnswers && input.notes.count == Step.maxNotes)
        #expect(input.answers.first?.questionId == "ask-8")
        state = fold(state, [question("ask-0", "item-0")])
        #expect(state.activeQuestion == nil)
    }
}

extension RoomPromptTests {
    @Test func fourLargePhotosAreDrainedInOrderWithoutReindexingTheWrongView() throws {
        var state = Engine.start(roomKind: .living, roomLabel: "Room")
        let data = String(repeating: "/", count: Step.maxEncodedFrameBytes / 3 + 2)
        let ids = [UUID(), UUID(), UUID(), UUID()]
        for id in ids { state = Engine.addFrame(state, data: data, keyframeId: id) }
        let date = Date()
        let first = try #require(Engine.beginStep(state, now: date))
        #expect(first.request.input.frames.map(\.index) == [0, 1])
        #expect(first.request.keyframeIdsByFrameIndex == [0: ids[0], 1: ids[1]])
        #expect(first.session.pendingFrames.map(\.keyframeId) == [ids[2], ids[3]])
        let retry = Engine.failStep(first.session, request: first.request)
        #expect(retry.pendingFrames.map(\.keyframeId) == ids)
        let next = Engine.accept(first.session, response: .init(actions: []), for: first.request)
        let other = try #require(Engine.beginStep(next, now: date.addingTimeInterval(2)))
        #expect(other.request.input.frames.map(\.index) == [0, 1])
        #expect(other.request.keyframeIdsByFrameIndex == [0: ids[2], 1: ids[3]])
        #expect(other.session.pendingFrames.isEmpty)
    }
}

extension RoomPromptTests {
    private func report(
        _ model: String = "claude-sonnet-5", task: String = "walkthrough_step", version: String = "2",
        adapter: String = "anthropic", input: Int = 100, output: Int = 20, cost: Int = 230, ms: Int = 1500,
        outcome: GatewayAttemptOutcome = .valid
    ) -> GatewayAttempt {
        .init(
            task: task, taskVersion: version, adapter: adapter, model: model, inputTokens: input,
            outputTokens: output, costMicroUsd: cost, latencyMs: ms, outcome: outcome)
    }

    @Test func onlyKeepCompleteReportsAndContributingResults() throws {
        let attempt = report("claude-haiku-4-5", outcome: .escalated)
        let last = report(outcome: .repaired)
        let receipt = try #require(Step.Receipt(last: last, runID: UUID()))
        let both = [attempt, last]
        let report1 = try #require(Step.Usage(receipt: receipt, attempts: both))
        #expect(report1.attempts == both)
        #expect(Step.Usage(receipt: nil, attempts: both) == nil)
        let output = Step.Output(actions: [item("shelf")], receipt: receipt, attempts: both)
        var state = Engine.applyStepResult(fresh, output: output, keyframeIdsByFrameIndex: [0: UUID()])
        #expect(state.usage == [receipt.runID: report1])
        let next = try #require(Step.Receipt(last: last, runID: UUID()))
        let noItems = Step.Output(actions: [guide("corner")], receipt: next, attempts: [last])
        state = Engine.applyStepResult(state, output: noItems, keyframeIdsByFrameIndex: [0: UUID()])
        #expect(state.usage == [receipt.runID: report1])
        let correction = Step.Output(actions: [item("shelf", "Small shelf")], receipt: next, attempts: [last])
        state = Engine.applyStepResult(state, output: correction, keyframeIdsByFrameIndex: [0: UUID()])
        #expect(state.items.map(\.receipt) == [next])
        #expect(state.usage.count == 1 && state.usage[next.runID]?.attempts == [last])
        state = fold(state, [item("shelf", "Updated shelf")])
        #expect(state.usage.isEmpty)
    }

    @Test func doNotTurnPrivateOrInvalidReportsIntoHouseholdRecords() throws {
        let final = report()
        let id = UUID()
        let receipt = try #require(Step.Receipt(last: final, runID: id))
        for bad in [
            report(task: "box_step"), report(""), report("me@example.invalid"), report("door-3141"),
            report("label\n"), report(adapter: "name 123"), report(version: "e"),
            report(version: "1\n"), report(version: "1.2.3.4"), report(version: "2065550123"),
            report(outcome: .failed), report(outcome: .escalated), report(outcome: .unrecognized("extra")),
        ] {
            #expect(Step.Receipt(last: bad, runID: id) == nil)
            #expect(Step.Usage(receipt: receipt, attempts: [bad]) == nil)
        }
        for attempts: [GatewayAttempt] in [
            [], [report("other")], [report(version: "1")], [final, final],
            [report(input: -1)], [report(output: Int.max)], [report(cost: -5)], [report(ms: 86_400_001)],
            [report(task: "pack", outcome: .escalated), final],
            [report(version: "1", outcome: .escalated), final],
            [report("email@example.invalid", outcome: .escalated), final],
            [report(adapter: "entry-1234", outcome: .escalated), final],
            Array(repeating: report(outcome: .escalated), count: 8) + [final],
        ] {
            #expect(Step.Usage(receipt: receipt, attempts: attempts) == nil)
            let output = Step.Output(actions: [item("desk")], receipt: receipt, attempts: attempts)
            #expect(output.usage == nil)
        }
        let bytes = try JSONEncoder().encode(receipt)
        let plain = String(decoding: bytes, as: UTF8.self)
        let altered = plain.replacingOccurrences(of: final.model, with: "name@example.invalid")
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(Step.Receipt.self, from: Data(altered.utf8)) }
        let restored = try JSONDecoder().decode(Step.Receipt.self, from: bytes)
        #expect(restored == receipt)
    }
}
