#if DEBUG
import Foundation
import HomerContracts
import HomerDomain
import Testing
@testable import HomerData

private enum CartonDelay: Error { case stopped }

@MainActor private func untilCarton(_ condition: @MainActor () -> Bool) async throws {
    let limit = ContinuousClock.now.advanced(by: .seconds(30))
    while !condition() {
        if ContinuousClock.now > limit { throw CartonDelay.stopped }
        try Task.checkCancellation()
        await Task.yield()
    }
}

@MainActor private final class BoxRecognizer {
    let timer: HandClock
    var held = false
    var fails = false
    var waiting: [CheckedContinuation<Void, Never>] = []
    var requests: [PreparedBoxStep] = []
    var starts: [Date] = []
    var active = 0
    var peak = 0
    var respond: (PreparedBoxStep) -> BoxContentsStepResponse = { cartonOutput($0) }
    init(timer: HandClock) { self.timer = timer }
    func send(_ request: PreparedBoxStep) async throws -> BoxContentsStepResponse {
        requests.append(request)
        starts.append(timer.now)
        active += 1
        peak = max(peak, active)
        defer { active -= 1 }
        // The request may finish even when the app has already left.
        if held { await withCheckedContinuation { waiting.append($0) } }
        if fails { throw CartonDelay.stopped }
        return respond(request)
    }
    func release() {
        held = false
        let pending = waiting
        waiting.removeAll()
        pending.forEach { $0.resume() }
    }
}

@MainActor private final class BoxPreparation {
    var next: CheckedContinuation<Void, Never>?
    func wait() async { await withCheckedContinuation { next = $0 } }
    func release() {
        let pending = next
        next = nil
        pending?.resume()
    }
}

@MainActor private struct PackingRig {
    let h: OfflineHouse
    let timer: HandClock
    let pace: CartonCameraClock
    let server: BoxRecognizer
    let start: BoxPackingSession
    let run: CartonRun
    init(sharing: Bool = false, prepare: @escaping CartonRun.Prepare = CartonRun.prepareView) throws {
        let device = try OfflineHouse()
        h = device
        let session = try device.carton(shared: sharing)
        start = session
        timer = HandClock()
        pace = CartonCameraClock(timer)
        let server = BoxRecognizer(timer: timer)
        self.server = server
        run = try CartonRun(
            session: session, frames: [], access: device.cameraGrant(session), pace: pace,
            step: { try await server.send($0) }, prepare: prepare)
    }
    func sample(_ i: Int, steady: Bool = false, at when: ContinuousClock.Instant = .now) throws -> WalkthroughSample {
        let photo = try h.sample(i % 10)
        return WalkthroughSample(
            jpegData: photo.jpegData, takenAt: Date(timeIntervalSinceReferenceDate: Double(10000 + i)), captured: when,
            steady: steady)
    }
    func reopen(_ pass: CartonPass? = nil) throws -> CartonRun {
        let session = pass?.session ?? start
        let server = self.server
        return try CartonRun(
            session: session, frames: pass?.frames ?? [], access: h.cameraGrant(session), pace: pace,
            step: { try await server.send($0) })
    }
    func pauseOnline() throws {
        let current = try h.store.onlineSettings()
        try h.store.setOnlinePaused(true, from: current)
    }
    func close() {
        run.close()
        server.release()
        timer.move(100)
        h.close()
    }
}

@MainActor @Suite(.serialized) struct CartonRunTests {
    @Test func B2818B2823CartonRejectsDelayedPictureAndFailureLeavesReviewOnly() async throws {
        let r = try PackingRig()
        defer { r.close() }
        let before = try Set(r.h.store.pendingEnvelopes().map(\.id))
        r.server.respond = { cartonOutput($0, loose: ["View \($0.value.stepIndex)"]) }
        let run = r.run
        #expect(run.offer(try r.sample(1)))
        await run.waitForCurrentWork()
        r.timer.move(3)
        #expect(run.offer(try r.sample(2, steady: true)))
        await run.waitForCurrentWork()
        #expect(run.canLookAgain)
        let tap = ContinuousClock.now
        let window = CameraFrameWindow()
        window.begin(at: tap - .seconds(1))
        run.requestAnother(at: tap)
        let callback = tap + .milliseconds(125)
        let earlier = try #require(window.timestamp(age: 0.25, received: callback))
        #expect(!run.offer(try r.sample(3, at: earlier)))
        #expect(run.expectsView)
        r.timer.move(3)
        let fresh = try #require(window.timestamp(age: 0.0625, received: callback))
        let final = try r.sample(4, at: fresh)
        #expect(run.offer(final))
        await run.waitForCurrentWork()
        window.stop()
        run.cameraUnavailable(denied: false)
        #expect(run.interruption == .unavailable && run.canReviewReceived)
        #expect(!run.offer(try r.sample(5)))
        run.reviewReceived()
        let review = try #require(run.takeReview())
        #expect(review.frames.count == 3 && review.frames.last?.takenAt == final.takenAt)
        #expect(review.session.findings.count == 3 && r.server.requests.count == 3)
        #expect(try Set(r.h.store.pendingEnvelopes().map(\.id)) == before)
        #expect(try r.h.store.pendingBlobUploads().isEmpty)
        #expect(try r.h.household.board.boxes == [r.start.box])
    }

    @Test func aPossibleExceptionDropsQueuedViewsEvenDuringFinish() async throws {
        for state in ["finishing", "paused", "active"] {
            let r = try PackingRig()
            defer { r.close() }
            let run = r.run
            let before = try Set(r.h.store.pendingEnvelopes().map(\.id))
            r.server.held = true
            r.server.respond = {
                cartonOutput($0, loose: ["Hissing battery"], tips: ["Take a closer picture"], fullness: .full)
            }
            #expect(run.offer(try r.sample(1)))
            try await untilCarton { !r.server.waiting.isEmpty }
            #expect(run.offer(try r.sample(2)))
            #expect(run.offer(try r.sample(3)))
            if state == "finishing" { run.finish() }
            if state == "paused" { run.pause() }
            #expect(run.pendingCount == 2)
            r.server.release()
            await run.waitForCurrentWork()
            #expect(run.phase == .paused && !run.canResume && run.pendingCount == 0)
            #expect(run.session.reviewReasons == [.urgent, .power])
            #expect(run.operation.contains("Review by hand") && run.session.currentTip == nil)
            #expect(run.takeAnnouncement() == nil && !run.expectsView && !run.canRetry)
            run.resume()
            #expect(!run.offer(try r.sample(4)))
            run.finish()
            await run.waitForCurrentWork()
            let review = try #require(run.takeReview())
            #expect(review.frames.count == 1 && r.server.requests.count == 1)
            #expect(try Set(r.h.store.pendingEnvelopes().map(\.id)) == before)
            #expect(throws: (any Error).self) { try r.reopen(review) }
        }
    }

    @Test func finishChecksTheLastHeldViewEvenWithoutFurtherMovement() async throws {
        let r = try PackingRig()
        defer { r.close() }
        let before = try Set(r.h.store.pendingEnvelopes().map(\.id))
        let run = r.run
        r.server.respond = { cartonOutput($0, loose: ["Line \($0.value.stepIndex)"]) }
        let first = try r.sample(1)
        let second = try r.sample(2)
        #expect(run.offer(first))
        await run.waitForCurrentWork()
        r.timer.move(0.25)
        #expect(run.offer(second))
        run.finish()
        try await untilCarton { r.timer.pending == 1 }
        #expect(run.waitingForInterval && run.pendingCount == 1 && run.phase == .finishing)
        #expect(!run.offer(first))
        r.timer.move(1.74)
        #expect(r.server.requests.count == 1)
        r.timer.move(0.02)
        await run.waitForCurrentWork()
        #expect(r.server.requests.count == 2 && r.server.peak == 1)
        #expect(r.server.starts[1].timeIntervalSince(r.server.starts[0]) >= 2)
        #expect(run.phase == .ready && run.pendingCount == 0)
        let kept = try #require(run.takeReview())
        #expect(run.phase == .closed && run.frames.isEmpty && run.takeReview() == nil)
        #expect(kept.frames.map(\.takenAt) == [first.takenAt, second.takenAt])
        #expect(kept.session.findings.map(\.frameID) == kept.frames.map(\.id))
        #expect(kept.frames.last?.data.base64EncodedString() == r.server.requests.last?.value.frames.first?.data)
        #expect(try Set(r.h.store.pendingEnvelopes().map(\.id)) == before)
        #expect(try r.h.store.pendingBlobUploads().isEmpty)
        #expect(try r.h.household.board.boxes == [r.start.box])
    }

    @Test func pauseDuringPreparationKeepsTheViewAndRefreshesChoicesBeforeSending() async throws {
        let gate = BoxPreparation()
        let r = try PackingRig(sharing: true) { session, id, bytes in
            if session.stepIndex == 1 { await gate.wait() }
            return try await CartonRun.prepareView(session, id, bytes)
        }
        defer {
            gate.release()
            r.close()
        }
        let run = r.run
        r.server.respond = {
            cartonOutput(
                $0, tips: ["Check padding."], questions: [.init(question: "All inside?", options: ["Yes", "No"])])
        }
        run.offer(try r.sample(1))
        await run.waitForCurrentWork()
        let question = try #require(run.session.currentQuestion)
        let tip = try #require(run.session.currentTip)
        #expect(run.takeAnnouncement()?.contains("Check padding.") == true)
        #expect(run.takeAnnouncement() == nil)
        r.timer.move(2)
        run.offer(try r.sample(2))
        try await untilCarton { gate.next != nil }
        run.pause()
        #expect(run.preparing && !run.sampling && run.canResume)
        #expect(run.answer(question, with: "No"))
        #expect(!run.answer(question, with: "Yes"))
        #expect(run.finishTip(tip, done: false))
        gate.release()
        await run.waitForCurrentWork()
        #expect(r.server.requests.count == 1 && run.pendingCount == 1)
        run.resume()
        await run.waitForCurrentWork()
        let actual = try #require(r.server.requests.last?.value)
        #expect(actual.answers.map(\.answer) == ["No"] && actual.guidanceHistory == ["Skipped · Check padding."])
        #expect(run.session.currentTip == nil && run.session.currentQuestion == nil && run.takeAnnouncement() == nil)
    }

    @Test func oneSettlingViewThenOnlyAChangedSceneOrDeliberateRequest() async throws {
        let r = try PackingRig()
        defer { r.close() }
        let run = r.run
        let steady = try r.sample(1, steady: true)
        for i in 0..<2 {
            r.timer.move(2)
            #expect(try run.offer(r.sample(2 + i)))
            await run.waitForCurrentWork()
            r.timer.move(2)
            #expect(run.offer(steady))
            await run.waitForCurrentWork()
            for _ in 0..<60 {
                r.timer.move(2)
                #expect(!run.offer(steady))
            }
        }
        #expect(r.server.requests.count == 4)
        #expect(run.canLookAgain)
        run.requestAnother(at: steady.captured.advanced(by: .seconds(1)))
        #expect(!run.offer(steady))
        let new = try r.sample(9, steady: true, at: steady.captured.advanced(by: .seconds(2)))
        #expect(run.offer(new))
        await run.waitForCurrentWork()
        #expect(r.server.requests.count == 5 && !run.expectsView && !run.offer(new))
    }

    @Test func aBurstPreservesRequestedLookAndNewestViewsWithOneActiveWorker() async throws {
        let r = try PackingRig()
        defer { r.close() }
        r.server.respond = { cartonOutput($0, tips: ["Add padding."]) }
        r.run.offer(try r.sample(0))
        await r.run.waitForCurrentWork()
        let tip = try #require(r.run.session.currentTip)
        r.timer.move(2)
        r.server.held = true
        r.run.offer(try r.sample(1))
        try await untilCarton { r.server.active == 1 }
        #expect(r.run.finishTip(tip, done: true))
        for i in 2...12 {
            let frame = try r.sample(i)
            #expect(r.run.offer(frame))
        }
        #expect(r.run.pendingCount == 4 && r.run.replacedViews == 7)
        r.run.finish()
        r.server.release()
        for count in 3...6 {
            try await untilCarton { r.timer.pending == 1 }
            r.timer.move(2)
            try await untilCarton { r.server.requests.count == count }
        }
        await r.run.waitForCurrentWork()
        let result = try #require(r.run.takeReview())
        let views = result.frames.map { Int($0.takenAt.timeIntervalSinceReferenceDate) - 10000 }
        #expect(views == [0, 1, 2, 10, 11, 12])
        #expect(r.server.peak == 1)
        #expect(r.server.requests.dropFirst(2).allSatisfy { $0.value.guidanceHistory == ["Done · Add padding."] })
        for (a, b) in zip(r.server.starts, r.server.starts.dropFirst()) { #expect(b.timeIntervalSince(a) >= 2) }
    }

    @Test func cancelOrPartialReviewCannotBeReopenedByAnOldReply() async throws {
        for method in ["cancel", "partial", "offline"] {
            let r = try PackingRig()
            defer { r.close() }
            let before = try Set(r.h.store.pendingEnvelopes().map(\.id))
            r.server.respond = { cartonOutput($0, loose: ["Towel"]) }
            r.run.offer(try r.sample(0))
            await r.run.waitForCurrentWork()
            r.timer.move(2)
            r.server.held = true
            r.server.respond = { cartonOutput($0, loose: ["Late bowl"]) }
            r.run.offer(try r.sample(1))
            try await untilCarton { r.server.active == 1 }
            if method == "offline" {
                try r.pauseOnline()
                r.run.withdrawAccess()
                #expect(!r.run.canRetry && r.run.interruption == .permission)
            }
            if method == "cancel" {
                r.run.close()
                #expect(r.run.takeReview() == nil && r.run.frames.isEmpty && r.run.session.findings.isEmpty)
            } else {
                r.run.pause()
                r.run.reviewReceived()
                let earlier = try #require(r.run.takeReview())
                #expect(earlier.session.findings.map(\.observation.label) == ["Towel"])
            }
            if method != "offline" {
                #expect(throws: CartonInterruption.finishing) { try r.reopen() }
            }
            r.server.release()
            try await untilCarton { !r.pace.busy }
            #expect(r.run.frames.isEmpty && r.run.phase == .closed && r.run.takeReview() == nil)
            #expect(try Set(r.h.store.pendingEnvelopes().map(\.id)) == before)
            if method != "offline" {
                let next = try r.reopen()
                defer { next.close() }
                next.offer(try r.sample(2))
                try await untilCarton { r.timer.pending == 1 }
                #expect(r.server.requests.count == 2 && r.server.active == 0)
                r.timer.move(2)
                await next.waitForCurrentWork()
                #expect(r.server.requests.count == 3 && r.server.peak == 1)
            }
        }
    }

    @Test func retryKeepsTheFailedFrameAndDrainsOnlyAfterAnExplicitTap() async throws {
        let r = try PackingRig()
        defer { r.close() }
        r.server.fails = true
        r.run.offer(try r.sample(1))
        r.run.finish()
        await r.run.waitForCurrentWork()
        #expect(r.run.phase == .interrupted && r.run.interruption == .recognition)
        #expect(r.run.canRetry && r.run.finishingAfterRetry && r.run.pendingCount == 1)
        r.server.fails = false
        r.server.respond = { cartonOutput($0, loose: ["Jar"]) }
        let first = try #require(r.server.requests.first)
        r.run.retry()
        r.run.retry()
        try await untilCarton { r.timer.pending == 1 }
        r.timer.move(2)
        await r.run.waitForCurrentWork()
        let retried = try #require(r.server.requests.last)
        #expect(r.server.requests.count == 2 && r.run.phase == .ready)
        #expect(retried.frameIDs == first.frameIDs && retried.value == first.value)
        #expect(r.run.frames.map(\.id) == first.frameIDs && r.run.session.findings.map(\.observation.label) == ["Jar"])
    }

    @Test func automaticPauseAndLimitStillLeaveReviewUsableWithOlderEvidence() async throws {
        let r = try PackingRig(sharing: true)
        defer { r.close() }
        r.server.respond = { request in
            if request.value.stepIndex == 0 { return cartonOutput(request, count: 6, fullness: .full) }
            return cartonOutput(request, fullness: .halfFull)
        }
        r.run.offer(try r.sample(1))
        await r.run.waitForCurrentWork()
        #expect(r.run.fullnessPause && r.run.canResume && !r.run.sampling)
        r.run.finish()
        await r.run.waitForCurrentWork()
        let first = try #require(r.run.takeReview())
        let selected = try #require(first.frames.first)
        let next = try r.reopen(first)
        defer { next.close() }
        for i in 1..<20 {
            r.timer.move(2)
            let photo = try r.sample(1 + i)
            #expect(next.offer(photo))
            await next.waitForCurrentWork()
        }
        #expect(next.session.stepIndex == 20 && next.phase == .paused && !next.canResume)
        #expect(r.server.requests.count == 20 && next.frames.count == 8)
        #expect(!next.frames.contains(selected) && selected.matches(next.session))
        let overflow = try r.sample(9)
        #expect(!next.offer(overflow))
        next.reviewReceived()
        let check = try #require(next.takeReview())
        #expect(check.frames.first?.step == 12 && check.frames.last?.step == 19)
        #expect(check.session.findings.first?.frameID == selected.id)
        #expect(check.session.supportedIDs == check.session.plannedIDs)
    }

    @Test func theWaitCanBePausedOrAbandonedWithoutSending() async throws {
        for keep in [false, true] {
            let r = try PackingRig()
            defer { r.close() }
            r.run.offer(try r.sample(1))
            await r.run.waitForCurrentWork()
            r.run.offer(try r.sample(2))
            r.run.finish()
            try await untilCarton { r.timer.pending == 1 }
            r.run.pause()
            r.timer.move(5)
            await r.run.waitForCurrentWork()
            #expect(r.server.requests.count == 1 && r.run.pendingCount == 1)
            if keep {
                r.run.finish()
                await r.run.waitForCurrentWork()
            } else {
                r.run.reviewReceived()
            }
            let result = try #require(r.run.takeReview())
            #expect(result.frames.count == (keep ? 2 : 1))
        }
    }

    @Test func losingPermissionAcrossPreparationOrTransportPreventsTheResult() async throws {
        for before in [true, false] {
            let hold = BoxPreparation()
            let r = try PackingRig { session, id, data in
                if before { await hold.wait() }
                return try await CartonRun.prepareView(session, id, data)
            }
            defer {
                hold.release()
                r.close()
            }
            r.server.held = !before
            r.server.respond = { cartonOutput($0, loose: ["Late"]) }
            r.run.offer(try r.sample(1))
            try await untilCarton { before ? hold.next != nil : r.server.active == 1 }
            try r.pauseOnline()
            hold.release()
            r.server.release()
            await r.run.waitForCurrentWork()
            #expect(!r.run.canRetry && r.run.interruption == .permission)
            #expect(r.server.requests.count == (before ? 0 : 1))
            #expect(r.run.pendingCount == 0 && r.run.session.findings.isEmpty && r.run.frames.isEmpty)
            r.run.retry()
            #expect(!r.run.sampling)
        }
    }

    @Test func failedSampleBadReplyAndDeniedCameraHaveDifferentPaths() async throws {
        let r = try PackingRig()
        defer { r.close() }
        r.run.offer(.init(jpegData: Data([0])))
        await r.run.waitForCurrentWork()
        #expect(r.run.interruption == .preparation && r.run.canRetry)
        #expect(r.run.pendingCount == 0 && r.server.requests.isEmpty)
        r.run.retry()
        r.server.respond = { cartonOutput($0, loose: ["See keypad"]) }
        r.run.offer(try r.sample(1))
        await r.run.waitForCurrentWork()
        #expect(r.run.interruption == .noResult && r.run.canRetry && r.run.pendingCount == 1)
        r.server.respond = { cartonOutput($0) }
        r.timer.move(2)
        r.run.retry()
        await r.run.waitForCurrentWork()
        #expect(r.run.sampling && r.run.session.stepIndex == 1 && r.run.frames.count == 1)
        r.run.cameraUnavailable(denied: true)
        #expect(r.run.interruption == .denied && r.run.canReviewReceived && !r.run.canRetry)
        r.run.reviewReceived()
        let saved = try #require(r.run.takeReview())
        #expect(saved.session.stepIndex == 1 && saved.frames.count == 1)
    }

    @Test func aNewRequestCanNeverProceedAfterThePlanChangedOnAnotherDevice() async throws {
        let r = try PackingRig(sharing: true)
        defer { r.close() }
        r.server.held = true
        r.server.respond = { cartonOutput($0, count: 6) }
        r.run.offer(try r.sample(2))
        try await untilCarton { r.server.active == 1 }
        let h = r.h.household
        var choices = r.start.startReview()
        choices.itemIDs = []
        choices.extra = "Different contents"
        let edit = BoxContentsEdit(r.start, choices: choices, reviewedWarnings: true)
        try h.store.saveBoxContents(edit, context: h.command())
        r.server.release()
        await r.run.waitForCurrentWork()
        #expect(r.run.interruption == .permission && r.run.session.findings.isEmpty && r.run.frames.isEmpty)
        #expect(!r.run.sampling && !r.run.canRetry)
    }
}
#endif
