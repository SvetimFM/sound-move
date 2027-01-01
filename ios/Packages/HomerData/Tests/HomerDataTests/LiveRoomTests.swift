#if DEBUG
import Foundation
import GRDB
import HomerContracts
import HomerDomain
import ImageIO
import Testing

@testable import HomerData

private typealias Step = WalkthroughStep

/// Only a time advance releases the scheduler. Yielding the actor or
/// receiving another camera sample cannot advance the test clock.
@MainActor final class HandClock: WalkthroughTiming {
    var now = Date(timeIntervalSinceReferenceDate: 100)
    private var wakes: [UUID: (Date, CheckedContinuation<Void, any Error>)] = [:]
    var pending: Int { wakes.count }

    func wait(until deadline: Date) async throws {
        if deadline <= now { return }
        let id = UUID()
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            try await withCheckedThrowingContinuation { next in wakes[id] = (deadline, next) }
        } onCancel: {
            Task { @MainActor in self.wakes.removeValue(forKey: id)?.1.resume(throwing: CancellationError()) }
        }
    }
    func move(_ seconds: TimeInterval) {
        now = now.addingTimeInterval(seconds)
        for (key, value) in wakes where value.0 <= now {
            wakes.removeValue(forKey: key)?.1.resume()
        }
    }
}

private enum Drop: Error { case connection }
@MainActor private final class Probe: WalkthroughStepping {
    let clock: HandClock
    var hold = false
    var fail = false
    var output = Step.Output(actions: [])
    var requests: [Step.Input] = []
    var starts: [Date] = []
    var active = 0
    var peak = 0
    var waiting: [CheckedContinuation<Void, Never>] = []

    init(_ clock: HandClock) { self.clock = clock }

    func step(_ input: Step.Input) async throws -> Step.Output {
        requests.append(input)
        starts.append(clock.now)
        active += 1
        peak = max(active, peak)
        defer { active -= 1 }
        // Deliberately ignore cancellation, like a late callback.
        if hold { await withCheckedContinuation { waiting.append($0) } }
        if fail { throw Drop.connection }
        return output
    }
    func release() {
        hold = false
        let all = waiting
        waiting.removeAll()
        for task in all { task.resume() }
    }
}

@MainActor private final class ImageGate {
    var blocked: CheckedContinuation<Void, Never>?
    func hold(_ data: Data) async -> String {
        await withCheckedContinuation { blocked = $0 }
        return data.base64EncodedString()
    }
    func release() {
        let next = blocked
        blocked = nil
        next?.resume()
    }
}

private func photo(_ number: UInt8, at instant: ContinuousClock.Instant = .now) -> WalkthroughSample {
    .init(jpegData: Data([number]), takenAt: Date(timeIntervalSinceReferenceDate: Double(number)), captured: instant)
}
private func numbers(_ input: Step.Input) -> [UInt8] {
    input.frames.compactMap { Data(base64Encoded: $0.data)?.first }
}
private func suggestion(_ name: String = "Lamp", ref: String = "lamp") -> Step.Action {
    .proposeItem(
        .init(
            ref: ref, label: name, category: .furniture, quantity: 1, quantityIsEstimate: false,
            volume: .init(lowCuFt: 3, highCuFt: 6, confidence: 0.8, method: "estimate"),
            weight: .init(lowLb: 5, highLb: 10, confidence: 0.8, method: "estimate"),
            dimensionRange: nil, fragile: false, disassemblyNotes: nil, confidence: 0.91,
            basis: .seen, basisReason: nil, frameReference: .init(frameIndex: 0, boundingBox: nil), refines: nil))
}
private let guidance = Step.Action.guide(
    .init(
        id: "shelf", kind: .zoomIn, target: "Bottom shelf",
        reason: "The corner is dark.",
        frameReference: .init(frameIndex: 0, boundingBox: .init(x: 0.25, y: 0.65, width: 0.5, height: 0.25)),
        priority: .high))
private let question = Step.Action.askUser(.init(id: "books", question: "How many books?", options: [], aboutRef: nil))

/// A failure to progress must fail the suite instead of wedging the run.
/// The bound is independent of the controlled cadence and not a test
/// expectation about machine speed.
@MainActor private func until(_ condition: @MainActor () -> Bool) async throws {
    let stop = ContinuousClock.now.advanced(by: .seconds(30))
    while !condition() {
        if ContinuousClock.now > stop { throw Drop.connection }
        try Task.checkCancellation()
        await Task.yield()
    }
}

private func untilEmpty(_ memory: WalkthroughKeyframeBuffer) async throws {
    let stop = ContinuousClock.now.advanced(by: .seconds(30))
    while await memory.count > 0 {
        if ContinuousClock.now > stop { throw Drop.connection }
        try Task.checkCancellation()
        await Task.yield()
    }
}

@MainActor private struct Rig {
    let clock: HandClock
    let device: OfflineHouse
    let probe: Probe
    let memory: WalkthroughKeyframeBuffer
    let run: WalkthroughRun

    init(capacity: Int = 24, prepare: @escaping @Sendable (Data) async throws -> String = { $0.base64EncodedString() })
        async throws
    {
        clock = HandClock()
        device = try OfflineHouse()
        probe = Probe(clock)
        memory = WalkthroughKeyframeBuffer(capacity: capacity, hardCapacity: capacity * 2)
        let opening = try await device.store.openWalkthrough(
            device.guidedRoom, sharing: .init(), files: device.files.captures)
        run = WalkthroughRun(opening: opening, stepper: probe, timing: clock, frames: memory, prepare: prepare)
    }
    func finish() {
        run.close()
        probe.release()
        clock.move(100)
        device.close()
    }
    func withdraw() throws {
        let before = try device.store.onlineSettings()
        try device.store.setOnlinePaused(true, from: before)
    }
    func first(_ actions: [Step.Action] = []) async {
        probe.output = .init(actions: actions)
        run.offer(photo(1))
        await run.waitForCurrentWork()
        probe.output = .init(actions: [])
    }
}

@Suite(.serialized, .timeLimit(.minutes(2))) @MainActor struct LiveRoomTests {
    @Test func B2818B2823BufferedRoomPictureCannotAnswerATapAndCameraLossKeepsSuggestions() async throws {
        let r = try await Rig()
        defer { r.finish() }
        let before = try Set(r.device.store.pendingEnvelopes().map(\.id))
        r.probe.output = .init(actions: [suggestion()])
        #expect(r.run.offer(photo(1)))
        await r.run.waitForCurrentWork()
        r.probe.output = .init(actions: [])
        r.clock.move(3)
        #expect(r.run.offer(.init(jpegData: Data([2]), steady: true)))
        await r.run.waitForCurrentWork()
        #expect(r.run.canRequestAnother)
        let tap = ContinuousClock.now
        let window = CameraFrameWindow()
        window.begin(at: tap - .seconds(1))
        r.run.requestAnother(at: tap)
        let callback = tap + .milliseconds(125)
        let earlier = try #require(window.timestamp(age: 0.25, received: callback))
        #expect(!r.run.offer(photo(3, at: earlier)))
        #expect(r.run.expectsView)
        r.clock.move(3)
        let fresh = try #require(window.timestamp(age: 0.0625, received: callback))
        #expect(r.run.offer(photo(4, at: fresh)))
        await r.run.waitForCurrentWork()
        window.stop()
        r.run.cameraUnavailable(denied: false)
        #expect(r.run.failure == .unavailable && r.run.canReviewReceived)
        #expect(!r.run.offer(photo(5)))
        r.run.reviewReceived()
        let draft = try await r.run.takeReview(store: r.device.store)
        #expect(draft.inventory.lines.map(\.candidate.label) == ["Lamp"])
        #expect(r.probe.requests.map(numbers) == [[1], [2], [4]])
        #expect(try Set(r.device.store.pendingEnvelopes().map(\.id)) == before)
    }

    @Test func aLonePendingViewWakesWithoutAnotherMovement() async throws {
        let r = try await Rig()
        defer { r.finish() }
        await r.first()
        #expect(r.probe.requests.count == 1)
        r.clock.move(1.75)
        r.run.offer(photo(2))
        try await until { r.clock.pending == 1 }
        #expect(r.run.waitingForInterval)
        #expect(r.probe.requests.count == 1)
        r.clock.move(0.125)
        #expect(r.probe.requests.count == 1)
        r.clock.move(0.125)
        await r.run.waitForCurrentWork()
        #expect(r.probe.requests.map(numbers) == [[1], [2]])
        #expect(r.probe.starts.map(\.timeIntervalSinceReferenceDate) == [100, 102])
        #expect(r.run.pendingCount == 0)
        r.clock.move(20)
        r.run.finish()
        await r.run.waitForCurrentWork()
        #expect(r.run.phase == .ready && r.probe.requests.count == 2)
    }

    @Test func aSlowRequestKeepsFourNewViewsAndFinishesExactlyOnce() async throws {
        let r = try await Rig()
        defer { r.finish() }
        r.probe.hold = true
        r.run.offer(photo(1))
        try await until { r.probe.active == 1 }
        for i: UInt8 in 2...12 { r.run.offer(photo(i)) }
        #expect(r.run.pendingCount == 4 && r.run.replacedViews == 7)
        r.run.finish()
        #expect(!r.run.offer(photo(13)))
        #expect(r.run.phase == .finishing)
        r.clock.move(3)
        #expect(r.probe.requests.count == 1)
        r.probe.release()
        await r.run.waitForCurrentWork()
        #expect(r.probe.requests.map(numbers) == [[1], [9, 10, 11, 12]])
        #expect(r.probe.peak == 1)
        #expect(r.probe.starts.map(\.timeIntervalSinceReferenceDate) == [100, 103])
        #expect(r.run.phase == .ready && r.run.pendingCount == 0)
    }

    @Test func finishAtIntakeAndDuringPreparationWaitsForTheAcceptedImage() async throws {
        for early in [true, false] {
            let gate = ImageGate()
            let r = try await Rig(prepare: { await gate.hold($0) })
            defer {
                gate.release()
                r.finish()
            }
            r.run.offer(photo(3))
            if early { r.run.finish() }
            try await until { gate.blocked != nil }
            if !early { r.run.finish() }
            #expect(r.probe.requests.isEmpty && r.run.phase == .finishing && r.run.preparing)
            gate.release()
            await r.run.waitForCurrentWork()
            #expect(r.probe.requests.map(numbers) == [[3]])
            #expect(r.run.phase == .ready)
        }
    }

    @Test func pausingAndLeavingCannotStartANewRequest() async throws {
        let r = try await Rig()
        defer { r.finish() }
        await r.first()
        r.run.offer(photo(2))
        try await until { r.clock.pending == 1 }
        r.run.pause()
        #expect(!r.run.offer(photo(3)))
        r.clock.move(6)
        await r.run.waitForCurrentWork()
        #expect(r.probe.requests.map(numbers) == [[1]])
        #expect(r.run.pendingCount == 1)
        r.run.resume()
        await r.run.waitForCurrentWork()
        #expect(r.probe.requests.map(numbers) == [[1], [2]])
        r.run.offer(photo(4))
        try await until { r.clock.pending == 1 }
        r.run.close()
        try await until { r.clock.pending == 0 }
        r.clock.move(8)
        #expect(r.probe.requests.count == 2)
        #expect(r.run.pendingCount == 0 && r.run.phase == .closed)
        try await untilEmpty(r.memory)
    }

    @Test func oneResponseMayFinishWhilePausedButOnlyAnExplicitResumeCanSendMore() async throws {
        let r = try await Rig()
        defer { r.finish() }
        r.probe.hold = true
        r.probe.output = .init(actions: [suggestion()])
        r.run.offer(photo(1))
        try await until { r.probe.active == 1 }
        r.run.offer(photo(2))
        r.run.pause()
        #expect(!r.run.canReviewReceived)
        r.clock.move(4)
        r.probe.release()
        await r.run.waitForCurrentWork()
        #expect(r.run.session.items.map(\.label) == ["Lamp"])
        #expect(r.probe.requests.count == 1 && r.run.pendingCount == 1)
        r.run.reviewReceived()
        let draft = try await r.run.takeReview(store: r.device.store)
        #expect(draft.inventory.lines.map(\.candidate.label) == ["Lamp"])
        #expect(r.probe.requests.count == 1)
        #expect(r.run.phase == .closed && r.run.session.items.isEmpty)
        await #expect(throws: GuidedIssue.changed) { try await r.run.takeReview(store: r.device.store) }
    }

    @Test func latePreparationAndRecognitionAreIgnoredOnClose() async throws {
        let gate = ImageGate()
        let loading = try await Rig(prepare: { await gate.hold($0) })
        defer {
            gate.release()
            loading.finish()
        }
        loading.run.offer(photo(2))
        try await until { gate.blocked != nil }
        let end = Task { @MainActor in await loading.run.waitForCurrentWork() }
        await Task.yield()
        loading.run.close()
        gate.release()
        await end.value
        #expect(loading.run.phase == .closed && loading.probe.requests.isEmpty)
        try await untilEmpty(loading.memory)

        let r = try await Rig()
        defer { r.finish() }
        r.probe.output = .init(actions: [suggestion(), question, guidance])
        r.probe.hold = true
        r.run.offer(photo(1))
        try await until { r.probe.active == 1 }
        r.run.offer(photo(2))
        let completing = Task { @MainActor in await r.run.waitForCurrentWork() }
        await Task.yield()
        r.run.close()
        r.probe.release()
        await completing.value
        try await until { r.probe.active == 0 }
        #expect(r.run.session.items.isEmpty && r.run.session.activeQuestion == nil)
        #expect(r.run.session.activeGuidance == nil && r.probe.requests.count == 1)
        try await untilEmpty(r.memory)
        #expect(try r.device.store.captures(roomId: r.device.household.roomID).isEmpty)
        #expect(try r.device.store.allInventoryProposals(roomId: r.device.household.roomID).isEmpty)
    }

    @Test func anOlderSampleCannotAnswerAndANewerOneCannotDisplaceTheResponse() async throws {
        let r = try await Rig()
        defer { r.finish() }
        await r.first([question, guidance])
        let shown = try #require(r.run.session.activeGuidance)
        let asking = try #require(r.run.session.activeQuestion)
        #expect(await r.run.picture(for: shown) == Data([1]))
        r.run.pause()
        #expect(throws: WalkthroughReplyError.privateText) { try r.run.reply(to: asking, answer: "Keypad 0012") }
        try r.run.reply(to: asking, answer: "About 30")
        #expect(r.run.hasUnsentAnswer)
        r.run.resume()
        let tap = ContinuousClock.now
        #expect(r.run.respond(to: shown, outcome: .done, at: tap))
        #expect(!r.run.respond(to: shown, outcome: .skipped))
        #expect(await r.run.picture(for: shown) == nil)
        r.run.offer(photo(2, at: tap.advanced(by: .milliseconds(-1))))
        #expect(r.run.following == "Bottom shelf")
        r.run.offer(photo(3, at: tap.advanced(by: .milliseconds(1))))
        #expect(r.run.following == nil)
        for i: UInt8 in 4...10 { r.run.offer(photo(i)) }
        r.run.finish()
        try await until { r.clock.pending == 1 }
        r.clock.move(2)
        await r.run.waitForCurrentWork()
        let request = try #require(r.probe.requests.last)
        #expect(numbers(request) == [3, 8, 9, 10])
        #expect(request.frames.map(\.respondingToGuidanceId) == ["shelf", nil, nil, nil])
        #expect(request.guidanceHistory.first?.outcome == .done)
        #expect(request.answers.map(\.answer) == ["About 30"])
        #expect(!r.run.hasUnsentAnswer && r.run.phase == .ready)
    }

    @Test func cancelOrSkipDoesNotAttachAnotherImageOrInventAnAnswer() async throws {
        for cancel in [true, false] {
            let r = try await Rig()
            defer { r.finish() }
            await r.first([question, guidance])
            let shown = try #require(r.run.session.activeGuidance)
            let asking = try #require(r.run.session.activeQuestion)
            if cancel {
                #expect(r.run.respond(to: shown, outcome: .done))
                r.run.cancelFollowThrough()
            } else {
                #expect(r.run.respond(to: shown, outcome: .skipped))
            }
            try r.run.reply(to: asking, answer: nil)
            #expect(!r.run.hasUnsentAnswer)
            r.clock.move(2)
            r.probe.output = .init(actions: [question, guidance])
            r.run.offer(photo(2))
            await r.run.waitForCurrentWork()
            let next = try #require(r.probe.requests.last)
            #expect(next.guidanceHistory.first?.outcome == .skipped)
            #expect(next.frames.first?.respondingToGuidanceId == nil && next.answers.isEmpty)
            #expect(r.run.session.activeQuestion == nil && r.run.session.activeGuidance == nil)
        }
    }

    @Test func finalFailureIsVisibleAndOnlyExplicitRetryCanResendIt() async throws {
        let r = try await Rig()
        defer { r.finish() }
        await r.first([suggestion()])
        r.probe.fail = true
        r.run.offer(photo(5))
        r.run.finish()
        try await until { r.clock.pending == 1 }
        r.clock.move(2)
        await r.run.waitForCurrentWork()
        #expect(r.run.failure == .recognition && r.run.finishingAfterRetry)
        #expect(r.run.phase == .interrupted && r.run.canRetry)
        #expect(!r.run.offer(photo(6)))
        r.run.resume()
        r.run.finish()
        r.clock.move(15)
        #expect(r.probe.requests.count == 2)
        r.run.retry()
        r.run.retry()
        await r.run.waitForCurrentWork()
        #expect(r.probe.requests.map(numbers) == [[1], [5], [5]])
        #expect(r.run.canReviewReceived && r.run.pendingCount == 1 && r.run.canRetry)
        r.run.reviewReceived()
        let draft = try await r.run.takeReview(store: r.device.store)
        #expect(draft.inventory.lines.count == 1 && draft.inventory.pendingFrameIDs.count == 1)
        let key = try #require(draft.inventory.pendingFrameIDs.first)
        #expect(draft.image(key)?.jpegData == Data([1]))
        #expect(draft.image(key)?.takenAt.timeIntervalSinceReferenceDate == 1)
        #expect(await r.memory.count == 0)
        #expect(try r.device.store.captures(roomId: r.device.household.roomID).isEmpty)
    }

    @Test func explicitRetryWaitsForTheIntervalAndNeverReplaysTwice() async throws {
        let r = try await Rig()
        defer { r.finish() }
        r.probe.fail = true
        r.run.offer(photo(3))
        await r.run.waitForCurrentWork()
        #expect(r.run.canRetry && !r.run.finishingAfterRetry)
        r.probe.fail = false
        r.run.retry()
        try await until { r.clock.pending == 1 }
        r.run.offer(photo(4))
        r.clock.move(2)
        try await until { r.probe.requests.count == 2 && r.clock.pending == 1 }
        #expect(r.probe.requests.map(numbers) == [[3], [3]])
        r.clock.move(2)
        await r.run.waitForCurrentWork()
        #expect(r.probe.requests.map(numbers) == [[3], [3], [4]])
        #expect(r.run.phase == .capturing && r.run.session.stepIndex == 2 && r.probe.peak == 1)
    }

    @Test func permissionChangesBeforeDuringAndAfterAreCheckedSeparately() async throws {
        for late in [false, true] {
            let r = try await Rig()
            defer { r.finish() }
            if !late { try r.withdraw() }
            r.probe.output = .init(actions: [suggestion()])
            r.probe.hold = late
            r.run.offer(photo(1))
            if late {
                try await until { r.probe.active == 1 }
                try r.withdraw()
                r.probe.release()
            }
            await r.run.waitForCurrentWork()
            #expect(r.run.failure == .permission && !r.run.canRetry && !r.run.sampling)
            #expect(r.run.session.items.isEmpty)
            #expect(r.probe.requests.count == (late ? 1 : 0))
        }
        let r = try await Rig()
        defer { r.finish() }
        await r.first([suggestion()])
        r.run.finish()
        await r.run.waitForCurrentWork()
        let place = try r.device.guidedRoom.room.id
        try r.device.store.append(
            r.device.household.board.addList(
                [.init("Visitor chair", size: .chair)], roomID: place,
                acceptDuplicates: false, context: r.device.household.command()))
        await #expect(throws: GuidedIssue.changed) { try await r.run.takeReview(store: r.device.store) }
        #expect(r.run.phase == .closed)
        #expect(try r.device.store.captures(roomId: place).isEmpty)
    }

    @Test func anUnreadableViewAndCameraErrorsOfferALocalExit() async throws {
        let r = try await Rig(prepare: { data in
            guard data.first != 2 else { throw GuidedIssue.frame }
            return data.base64EncodedString()
        })
        defer { r.finish() }
        r.run.offer(photo(1))
        r.run.offer(photo(2))
        r.run.finish()
        await r.run.waitForCurrentWork()
        #expect(r.run.failure == .preparation && r.probe.requests.isEmpty)
        #expect(r.run.pendingCount == 1)
        r.run.retry()
        await r.run.waitForCurrentWork()
        #expect(r.probe.requests.map(numbers) == [[1]] && r.run.phase == .ready)
        for refused in [true, false] {
            let c = try await Rig()
            defer { c.finish() }
            c.run.cameraUnavailable(denied: refused)
            #expect(c.run.failure == (refused ? .denied : .unavailable))
            #expect(!c.run.canRetry && c.run.canReviewReceived)
            #expect(!c.run.offer(photo(2)))
            c.run.reviewReceived()
            #expect(c.run.phase == .ready && c.probe.requests.isEmpty)
        }
    }

    @Test func aHeldPromptSurvivesOrdinaryPressureAndFallsBackAfterHardEviction() async throws {
        let r = try await Rig(capacity: 1)
        defer { r.finish() }
        await r.first([guidance, suggestion()])
        let card = try #require(r.run.session.activeGuidance)
        r.probe.output = .init(actions: [suggestion("Desk", ref: "desk")])
        r.clock.move(2)
        r.run.offer(photo(2))
        await r.run.waitForCurrentWork()
        #expect(await r.run.picture(for: card) == Data([1]))
        r.probe.output = .init(actions: [suggestion("Chair", ref: "chair")])
        r.clock.move(2)
        r.run.offer(photo(3))
        r.run.finish()
        await r.run.waitForCurrentWork()
        #expect(await r.memory.count == 2)
        let lost = try #require(card.keyframeId)
        #expect(await r.memory.data(for: lost) == nil)
        let draft = try await r.run.takeReview(store: r.device.store)
        #expect(draft.inventory.lines.first(where: { $0.candidate.label == "Lamp" })?.candidate.evidenceMissing == true)
        #expect(draft.inventory.pendingFrameIDs.count == 2)
    }

    @Test func displayAndReviewUseTheExactResampledJPEGWithoutCameraMetadata() async throws {
        let r = try await Rig(prepare: WalkthroughRun.preparePhoto)
        defer { r.finish() }
        let raw = try r.device.sample(2)
        func properties(_ data: Data) throws -> NSDictionary {
            let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
            return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil)) as NSDictionary
        }
        #expect(try properties(raw.jpegData)[kCGImagePropertyGPSDictionary] != nil)
        r.probe.output = .init(actions: [guidance, suggestion()])
        r.run.offer(.init(jpegData: raw.jpegData, takenAt: raw.takenAt))
        await r.run.waitForCurrentWork()
        let card = try #require(r.run.session.activeGuidance)
        let shown = try #require(await r.run.picture(for: card))
        let frame = try #require(r.probe.requests.first?.frames.first)
        #expect(shown == Data(base64Encoded: frame.data))
        let info = try properties(shown)
        #expect(info[kCGImagePropertyGPSDictionary] == nil)
        #expect(!info.description.contains("Fictional household"))
        r.run.finish()
        await r.run.waitForCurrentWork()
        let review = try await r.run.takeReview(store: r.device.store)
        let key = try #require(review.inventory.pendingFrameIDs.first)
        #expect(review.image(key)?.jpegData == shown)
        #expect(review.image(key)?.takenAt == raw.takenAt)
        #expect(await r.memory.count == 0)
        #expect(try r.device.store.captures(roomId: r.device.household.roomID).isEmpty)
    }
    @Test func onlyFirstCompleteObservationSuggestsAPauseAndDoesNotDiscardWaitingViews() async throws {
        let r = try await Rig()
        defer { r.finish() }
        #expect(r.run.currentStatus.contains("first view"))
        let complete = Step.Action.roomStatus(.init(coverage: .complete, remainingAreas: [], summary: "Covered"))
        r.probe.output = .init(actions: [complete, suggestion(), suggestion("Lamp", ref: "lamp-two")])
        r.probe.hold = true
        r.run.offer(photo(1))
        try await until { r.probe.active == 1 }
        #expect(r.run.currentStatus.contains("Checking"))
        r.run.offer(photo(2))
        #expect(r.run.currentStatus.contains("waiting"))
        r.probe.release()
        await r.run.waitForCurrentWork()
        #expect(r.run.coveragePause && r.run.phase == .paused)
        #expect(r.run.pendingCount == 1 && r.run.finishTitle.contains("waiting"))
        #expect(r.run.countLine == "2 suggestions")
        #expect(r.run.chips.map(\.id) == ["lamp", "lamp-two"])
        #expect(Set(r.run.chips.map(\.announcement)).count == 2)
        r.clock.move(3)
        r.run.resume()
        await r.run.waitForCurrentWork()
        #expect(r.probe.requests.map(numbers) == [[1], [2]])
        #expect(r.run.sampling && !r.run.coveragePause)
    }

    @Test func aGuideCanTriggerOneAnnouncementEvenAfterAPauseAndRefresh() async throws {
        let r = try await Rig()
        defer { r.finish() }
        await r.first([guidance])
        #expect(r.run.takeAnnouncement()?.contains("Bottom shelf") == true)
        #expect(r.run.takeAnnouncement() == nil)
        r.run.pause()
        r.run.resume()
        r.clock.move(3)
        r.probe.output = .init(actions: [guidance])
        r.run.offer(photo(2))
        await r.run.waitForCurrentWork()
        #expect(r.run.takeAnnouncement() == nil)
        let second = Step.Action.guide(
            .init(
                id: "desk", kind: .pan, target: "Writing desk",
                reason: "I can see the edge.", frameReference: nil, priority: .high))
        r.clock.move(3)
        r.probe.output = .init(actions: [second])
        r.run.offer(photo(3))
        await r.run.waitForCurrentWork()
        #expect(r.run.takeAnnouncement()?.contains("Writing desk") == true)
        let newer = try #require(r.run.session.activeGuidance)
        r.run.respond(to: newer, outcome: .skipped)
        #expect(r.run.session.activeGuidance?.id == "shelf" && r.run.takeAnnouncement() == nil)
    }

    @Test func stationaryCameraSettlesOncePerSceneAndCanBeAskedToCheckOneMoreTime() async throws {
        let r = try await Rig()
        defer { r.finish() }
        func steady(_ value: UInt8, at instant: ContinuousClock.Instant = .now) -> WalkthroughSample {
            .init(jpegData: Data([value]), captured: instant, steady: true)
        }
        for initial: UInt8 in [1, 3] {
            r.clock.move(3)
            r.run.offer(photo(initial))
            await r.run.waitForCurrentWork()
            for attempt in 1...60 {
                r.clock.move(3)
                let accepted = r.run.offer(steady(initial + 1))
                #expect(accepted == (attempt == 1))
                await r.run.waitForCurrentWork()
            }
            #expect(r.run.canRequestAnother)
        }
        #expect(r.probe.requests.map(numbers) == [[1], [2], [3], [4]])
        let tap = ContinuousClock.now
        r.run.requestAnother(at: tap)
        #expect(!r.run.canRequestAnother && r.run.expectsView)
        #expect(!r.run.offer(steady(5, at: tap.advanced(by: .milliseconds(-1)))))
        #expect(r.run.offer(steady(6, at: tap.advanced(by: .milliseconds(1)))))
        #expect(!r.run.offer(steady(7)))
        await r.run.waitForCurrentWork()
        #expect(r.probe.requests.map(numbers) == [[1], [2], [3], [4], [6]])
        #expect(r.run.canRequestAnother && !r.run.expectsView)
    }

    @Test func deliberateAnswerAndFollowThroughMayUseASettledViewExactlyOnce() async throws {
        let r = try await Rig()
        defer { r.finish() }
        func same(_ index: UInt8) -> WalkthroughSample { .init(jpegData: Data([index]), steady: true) }
        r.probe.output = .init(actions: [question, guidance])
        r.run.offer(same(1))
        await r.run.waitForCurrentWork()
        r.probe.output = .init(actions: [])
        #expect(!r.run.offer(same(2)))
        let q = try #require(r.run.session.activeQuestion)
        try r.run.reply(to: q, answer: "Two")
        r.clock.move(2)
        #expect(r.run.offer(same(3)))
        #expect(!r.run.offer(same(4)))
        await r.run.waitForCurrentWork()
        #expect(r.probe.requests.last?.answers.first?.answer == "Two")
        let card = try #require(r.run.session.activeGuidance)
        #expect(r.run.respond(to: card, outcome: .done))
        r.clock.move(2)
        #expect(r.run.offer(same(5)))
        #expect(!r.run.offer(same(6)))
        await r.run.waitForCurrentWork()
        #expect(r.probe.requests.map(numbers) == [[1], [3], [5]])
        #expect(r.probe.requests.last?.frames.first?.respondingToGuidanceId == "shelf")
    }

    @Test func pauseFinalDrainThenRevokeABusySessionWithoutLosingEarlierResults() async throws {
        let r = try await Rig()
        defer { r.finish() }
        await r.first([suggestion()])
        r.run.offer(photo(2))
        r.run.finish()
        try await until { r.clock.pending == 1 }
        r.run.pauseFinishing()
        r.clock.move(3)
        await r.run.waitForCurrentWork()
        #expect(r.run.pendingCount == 1 && r.probe.requests.count == 1 && r.run.phase == .paused)
        r.probe.hold = true
        r.probe.output = .init(actions: [suggestion("Chair", ref: "chair")])
        r.run.finish()
        try await until { r.probe.active == 1 }
        r.run.withdrawAccess()
        r.probe.release()
        try await until { r.probe.active == 0 }
        r.run.retry()
        r.run.resume()
        #expect(!r.run.offer(photo(3)))
        #expect(!r.run.canRetry && r.run.failure == .permission)
        #expect(r.probe.requests.count == 2 && r.run.canReviewReceived)
        r.run.reviewReceived()
        let earlier = try await r.run.takeReview(store: r.device.store)
        #expect(earlier.inventory.lines.map(\.candidate.label) == ["Lamp"])
    }

    private func charge(_ version: String = "1", _ model: String = "sample-one") -> GatewayAttempt {
        GatewayAttempt(
            task: "walkthrough_step", taskVersion: version, adapter: "fake", model: model,
            inputTokens: 4, outputTokens: 2, costMicroUsd: 304, latencyMs: 21, outcome: .valid)
    }

    @Test func noReportBeforeConfirmationEvenIfAPreviewContainsPaidAttempts() async throws {
        for method in ["close", "skip", "rollback"] {
            let r = try await Rig(prepare: WalkthroughRun.preparePhoto)
            defer { r.finish() }
            let h = r.device
            _ = try h.key
            let before = try Set(h.store.pendingEnvelopes().map(\.id))
            let receipt = try #require(Step.Receipt(last: charge(), runID: UUID()))
            r.probe.output = .init(
                actions: [suggestion(), suggestion("Desk", ref: "desk")], receipt: receipt, attempts: [charge()])
            let sample = try h.sample(7)
            r.run.offer(.init(jpegData: sample.jpegData, takenAt: sample.takenAt))
            r.run.finish()
            await r.run.waitForCurrentWork()
            if method == "close" {
                #expect(r.run.session.usage[receipt.runID] != nil)
                r.run.close()
                #expect(r.run.session.usage.isEmpty)
                try h.noNewData(before)
                continue
            }
            var draft = try await r.run.takeReview(store: h.store)
            let preview = try draft.inventory.preview(.batch)
            #expect(preview.newRuns == [receipt.runID])
            #expect(preview.lines.count == 2 && preview.newFrames.count == 1)
            try h.noNewData(before)
            if method == "skip" {
                for line in preview.lines { try draft.skip(line.id) }
                #expect(throws: GuidedIssue.selection) { try draft.inventory.check(preview) }
                try h.noNewData(before)
                continue
            }
            let queue = try h.roomTestQueue
            try await queue.write { db in
                try db.execute(
                    sql: """
                        CREATE TRIGGER refuse_report AFTER INSERT ON events
                        WHEN NEW.type = 'task.run_recorded' BEGIN SELECT RAISE(ABORT, 'Stop'); END;
                        """)
            }
            let unchanged = draft
            await #expect(throws: DatabaseError.self) {
                try await h.store.confirmGuided(
                    unchanged, choosing: preview, files: h.files.captures, context: h.household.command())
            }
            try await queue.write { db in try db.execute(sql: "DROP TRIGGER refuse_report") }
            try h.noNewData(before)
            let saved = try await h.store.confirmGuided(
                unchanged, choosing: preview, files: h.files.captures, context: h.household.command())
            #expect(saved.inventory.saved.count == 2)
            await #expect(throws: GuidedIssue.self) {
                try await h.store.confirmGuided(
                    unchanged, choosing: preview, files: h.files.captures, context: h.household.command())
            }
            let restart = try HouseholdStorage(root: h.folder, keyStore: h.keys)
            let added = try restart.store.pendingEnvelopes().filter { !before.contains($0.id) }
            let reports = added.compactMap { entry -> TaskRunRecorded? in
                switch entry.event {
                case .taskRunRecorded(let report): return report
                case .itemAdded, .observationRecorded, .captureAdded: return nil
                default:
                    Issue.record("A room check wrote an unrelated event")
                    return nil
                }
            }
            #expect(reports.map(\.runId) == [receipt.runID])
            #expect(reports.first?.attempts == [charge()])
            #expect(try restart.store.items(roomId: h.household.roomID).count == 2)
            #expect(try restart.store.pendingBlobUploads().count == 1)
        }
    }

    @Test func reopenedRoomRetainsEachContributingAttemptOnlyForConfirmedLines() async throws {
        let r = try await Rig(prepare: WalkthroughRun.preparePhoto)
        defer { r.finish() }
        let early = try #require(Step.Receipt(last: charge(), runID: UUID()))
        let other = charge("2", "sample-two")
        let later = try #require(Step.Receipt(last: other, runID: UUID()))
        let guess = Step.Action.proposeItem(
            .init(
                ref: "coats", label: "Coats", category: .clothing, quantity: 2, quantityIsEstimate: true,
                volume: .init(lowCuFt: 1, highCuFt: 3, confidence: 0.6, method: "estimate"),
                weight: .init(lowLb: 3, highLb: 5, confidence: 0.5, method: "estimate"), dimensionRange: nil,
                fragile: false, disassemblyNotes: nil, confidence: 0.5, basis: .inferred,
                basisReason: "The coat closet was closed.",
                frameReference: nil, refines: nil))
        r.probe.output = .init(
            actions: [suggestion(), suggestion("Desk", ref: "desk"), question], receipt: early, attempts: [charge()])
        let one = try r.device.sample(1)
        r.run.offer(.init(jpegData: one.jpegData, takenAt: one.takenAt))
        await r.run.waitForCurrentWork()
        let asked = try #require(r.run.session.activeQuestion)
        try r.run.reply(to: asked, answer: "Leave these here")
        let two = try r.device.sample(2)
        r.probe.output = .init(
            actions: [
                suggestion("Writing desk", ref: "desk"), guess,
                suggestion("Spare table", ref: "spare"),
            ], receipt: later, attempts: [other])
        r.clock.move(2)
        r.run.offer(.init(jpegData: two.jpegData, takenAt: two.takenAt))
        r.run.finish()
        await r.run.waitForCurrentWork()
        var draft = try await r.run.takeReview(store: r.device.store)
        for label in ["Lamp", "Writing desk", "Coats"] {
            let line = try #require(draft.inventory.pending.first(where: { $0.label == label }))
            let selected = try draft.inventory.preview(.single(line.id, keepPhoto: label == "Writing desk"))
            let expected: [UUID] = label == "Lamp" ? [early.runID] : label == "Writing desk" ? [later.runID] : []
            #expect(selected.newRuns == expected)
            if label == "Writing desk" {
                // A second device must not invent a replacement household key.
                // A failed photo save also leaves the usage report unconsumed.
                let blocked = draft
                let before = try Set(r.device.store.pendingEnvelopes().map(\.id))
                await #expect(throws: GuidedIssue.missingKey) {
                    try await r.device.store.confirmGuided(
                        blocked, choosing: selected, files: r.device.files.captures,
                        context: r.device.household.command())
                }
                #expect(try Set(r.device.store.pendingEnvelopes().map(\.id)) == before)
                #expect(try r.device.store.pendingBlobUploads().isEmpty)
                let owner = r.device.owner
                let primary = InMemoryHouseholdKeyStore()
                #expect(try r.device.keys.loadKey(householdId: owner) == nil)
                try r.device.keys.store(primary.keyCreatingIfNeeded(householdId: owner), householdId: owner)
            }
            draft = try await r.device.store.confirmGuided(
                draft, choosing: selected, files: r.device.files.captures,
                context: r.device.household.command())
        }
        let restart = try HouseholdStorage(root: r.device.folder, keyStore: r.device.keys)
        let room = r.device.household.roomID
        let source = try #require(try restart.store.allInventoryProposals(roomId: room).first)
        #expect(source.candidates.map(\.receipt) == [early, later, later])
        let images = try restart.store.captures(roomId: room)
        let single = try #require(images.first)
        #expect(images.count == 1 && single.takenAt == two.takenAt)
        let pending = try restart.store.pendingEnvelopes()
        let reports = pending.compactMap { entry -> TaskRunRecorded? in
            if case .taskRunRecorded(let record) = entry.event, record.task == "walkthrough_step" {
                #expect(entry.streamId == r.device.move)
                return record
            }
            return nil
        }
        #expect(reports.count == 2)
        #expect(reports.allSatisfy { $0.documentId == nil && $0.moveId == r.device.move })
        #expect(reports.first(where: { $0.runId == early.runID })?.attempts == [charge()])
        #expect(reports.first(where: { $0.runId == later.runID })?.attempts == [other])
        let encoded = String(decoding: try HomerJSON.encoder.encode(pending), as: UTF8.self)
        #expect(!encoded.contains("Spare table") && !encoded.contains("Leave these here"))
        let items = try restart.store.items(roomId: room)
        #expect(items.count == 3)
        for c in source.candidates {
            let id = try #require(c.committedItemId)
            let added = try #require(pending.first(where: { $0.streamId == id && $0.proposalId == source.id }))
            let fact = try #require(added.provenance.first(where: { $0.extractor.kind == .model }))
            #expect(fact.extractor.runId == c.receipt?.runID && fact.extractor.taskVersion == c.receipt?.taskVersion)
            #expect(fact.extractor.model == c.receipt?.model)
            switch c.label {
            case "Writing desk":
                #expect(fact.source.kind == .capture && fact.source.id == single.id.uuidString)
            case "Lamp":
                #expect(fact.source.kind == .derived && fact.source.id == "walkthrough_without_photo/1")
            case "Coats":
                #expect(fact.source.kind == .derived && fact.source.locator?.section == c.basisReason)
                #expect(items.first(where: { $0.id == id })?.currentVolume?.method == "inferred")
            default: Issue.record("Unexpected line in saved proposal")
            }
        }
    }

}
#endif
