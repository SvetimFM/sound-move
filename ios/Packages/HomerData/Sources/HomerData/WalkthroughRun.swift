import Foundation
import HomerDomain
import Observation

@MainActor protocol WalkthroughTiming: AnyObject {
    var now: Date { get }
    func wait(until deadline: Date) async throws
}

@MainActor final class LiveWalkthroughTiming: WalkthroughTiming {
    private let origin = ContinuousClock.now
    private let date = Date()

    var now: Date {
        let elapsed = origin.duration(to: .now).components
        return date.addingTimeInterval(Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18)
    }

    func wait(until deadline: Date) async throws {
        try await Task.sleep(for: .seconds(max(0.001, deadline.timeIntervalSince(now))))
    }
}

/// One lifetime between Start and receipt of the local review. Intake is
/// bounded and never waits for the network. A single worker prepares,
/// schedules and sends, so a slow provider cannot build an upload backlog.
/// Edits, the clock and delayed responses all meet on the same actor.
@MainActor @Observable public final class WalkthroughRun: CameraIntake {
    public enum Phase: Equatable, Sendable {
        case capturing, paused, finishing, interrupted, ready, transferring, closed
    }

    public enum Failure: Equatable, Sendable {
        case denied, unavailable, preparation, recognition, permission
    }

    private struct Waiting {
        let sample: WalkthroughSample
        let reply: String?
    }
    private struct Follow {
        let id: String
        let target: String
        let after: ContinuousClock.Instant
    }

    private typealias Engine = WalkthroughSessionEngine
    public private(set) var session: WalkthroughSession
    public private(set) var phase: Phase = .capturing
    public private(set) var failure: Failure?
    public private(set) var waitingForInterval = false
    public private(set) var preparing = false
    public private(set) var finishingAfterRetry = false
    public private(set) var replacedViews = 0
    public private(set) var preparedViews = 0
    public private(set) var hasUnsentAnswer = false
    public private(set) var coveragePause = false
    @ObservationIgnored private var announced = Set<String>()
    private var offeredFinish = false
    public let basis: WalkthroughRoom
    private let sharing: WalkthroughRoom.Sharing
    private let permit: OnlinePermit
    private let stepper: any WalkthroughStepping
    private let timing: any WalkthroughTiming
    private let frames: WalkthroughKeyframeBuffer
    private let prepare: @Sendable (Data) async throws -> String
    private var waiting: [Waiting] = []
    private var follow: Follow?
    private var canSettle = true
    private var extraLook: ContinuousClock.Instant?
    public var expectsView: Bool { extraLook != nil || follow != nil }
    public var canRequestAnother: Bool {
        sampling && !canSettle && !expectsView && !hasUnsentAnswer && pendingCount == 0 && !session.isStepInFlight
    }
    public func requestAnother(at instant: ContinuousClock.Instant = .now) {
        guard canRequestAnother else { return }
        extraLook = instant
    }
    private var generation = UUID()
    @ObservationIgnored private var worker: Task<Void, Never>?

    public convenience init(opening: WalkthroughOpening, stepper: any WalkthroughStepping) {
        self.init(opening: opening, stepper: stepper, timing: LiveWalkthroughTiming())
    }

    init(
        opening: WalkthroughOpening, stepper: any WalkthroughStepping, timing: any WalkthroughTiming,
        frames: WalkthroughKeyframeBuffer = WalkthroughKeyframeBuffer(),
        prepare: @escaping @Sendable (Data) async throws -> String = WalkthroughRun.preparePhoto
    ) {
        self.session = opening.initial
        self.basis = opening.basis
        self.sharing = opening.sharing
        self.permit = opening.permit
        self.stepper = stepper
        self.timing = timing
        self.frames = frames
        self.prepare = prepare
    }

    @concurrent static func preparePhoto(_ bytes: Data) async throws -> String {
        try Task.checkCancellation()
        return try InventoryImagePrep.prepareWalkthroughFrameBase64(plaintext: bytes)
    }

    public var sampling: Bool { phase == .capturing }
    public var pendingCount: Int { waiting.count + session.pendingFrames.count + (preparing ? 1 : 0) }
    public var following: String? { follow?.target }
    public var canRetry: Bool {
        phase == .interrupted && !session.isStepInFlight && !preparing
            && (failure == .recognition || failure == .preparation)
    }
    public var canReviewReceived: Bool {
        (phase == .paused || phase == .interrupted) && !session.isStepInFlight && !preparing
    }
    private var processing: Bool { phase == .capturing || phase == .finishing }

    /// A sample already captured before the tap can never answer it. Keep
    /// the explicit follow-up when fresh ordinary views replace one another.
    @discardableResult public func offer(_ sample: WalkthroughSample) -> Bool {
        guard sampling else { return false }
        if let extraLook, sample.captured < extraLook { return false }
        let answersGuide = follow.map { sample.captured >= $0.after } ?? false
        // A slow pan can end in one clearer view after the scene change.
        // Holding a phone on that scene indefinitely must not keep paying
        // for the same description. A person can still ask for a new look.
        let requested = answersGuide || extraLook != nil || (hasUnsentAnswer && pendingCount == 0)
        guard sample.wanted(afterChange: canSettle, requested: requested) else { return false }
        guard sample.usable else {
            interrupt(.preparation)
            return false
        }
        if waiting.count == WalkthroughStep.maxFramesPerStep {
            guard let oldest = waiting.firstIndex(where: { $0.reply == nil }) else { return false }
            waiting.remove(at: oldest)
            replacedViews += 1
        }
        canSettle = !sample.steady
        extraLook = nil
        var reply: String?
        if let follow, answersGuide {
            reply = follow.id
            self.follow = nil
        }
        waiting.append(Waiting(sample: sample, reply: reply))
        schedule()
        return true
    }

    /// The card itself is the capability for this tap. The currently active
    /// entry may have changed since SwiftUI constructed the button.
    @discardableResult public func respond(
        to card: WalkthroughSession.GuidanceEntry,
        outcome: WalkthroughStep.GuidanceOutcome,
        at instant: ContinuousClock.Instant = .now
    ) -> Bool {
        guard sampling || phase == .paused, session.activeGuidance == card, outcome != .pending,
            outcome != .done || follow == nil
        else { return false }
        session = Engine.respond(session, to: card, outcome: outcome)
        if outcome == .done { follow = Follow(id: card.id, target: card.target, after: instant) }
        return true
    }

    public func cancelFollowThrough() {
        guard let follow else { return }
        session = Engine.cancelNextView(session, for: follow.id)
        self.follow = nil
    }

    public func reply(to question: WalkthroughSession.PendingQuestion, answer: String?) throws {
        guard sampling || phase == .paused else { throw WalkthroughReplyError.replaced }
        session = try Engine.reply(session, to: question, answer: answer)
        if answer != nil { hasUnsentAnswer = true }
    }

    public func picture(for card: WalkthroughSession.GuidanceEntry) async -> Data? {
        guard session.activeGuidance == card, let key = card.keyframeId else { return nil }
        let data = await frames.data(for: key)
        guard !Task.isCancelled, session.activeGuidance == card, sampling || phase == .paused else { return nil }
        return data
    }

    /// Return a prompt for accessibility or an optional haptic just once.
    /// Returning to the same card after a higher priority one is silent.
    public func takeAnnouncement() -> String? {
        guard sampling, let card = session.activeGuidance, announced.insert(card.id).inserted else { return nil }
        return WalkthroughGuidanceCopy.line(for: card)
    }

    public func cameraUnavailable(denied: Bool) {
        guard sampling else { return }
        interrupt(denied ? .denied : .unavailable)
    }

    public func pause() {
        guard sampling else { return }
        phase = .paused
    }

    public func pauseFinishing() {
        guard phase == .finishing else { return }
        coveragePause = false
        phase = .paused
    }

    public func resume() {
        guard phase == .paused else { return }
        coveragePause = false
        phase = .capturing
        schedule()
    }

    /// Explicitly process any views already accepted. The resident may
    /// instead choose reviewReceived() while paused to omit unsent views.
    public func finish() {
        guard sampling || phase == .paused else { return }
        cancelFollowThrough()
        extraLook = nil
        phase = .finishing
        schedule()
    }

    public func retry() {
        guard canRetry else { return }
        failure = nil
        phase = finishingAfterRetry ? .finishing : .capturing
        finishingAfterRetry = false
        schedule()
    }

    public func reviewReceived() {
        guard canReviewReceived else { return }
        abandonPending()
        phase = .ready
    }

    /// Online settings can change between camera samples. Invalidate any
    /// outstanding callback immediately and keep only earlier results.
    public func withdrawAccess() {
        guard phase != .closed, phase != .ready, phase != .transferring else { return }
        abandonPending()
        interrupt(.permission)
    }

    public func close() {
        guard phase != .closed else { return }
        abandonPending()
        phase = .closed
        session = Engine.start(roomKind: basis.room.kind, roomLabel: "Room")
        let memory = frames
        Task { _ = await memory.take(for: []) }
    }

    /// Transfer exactly once. The caller may retain the local review while
    /// offline. No account, permit, typed reply or guide is written to disk.
    public func takeReview(store: HouseholdStore) async throws -> GuidedReview {
        guard phase == .ready else { throw GuidedIssue.changed }
        phase = .transferring
        let token = generation
        defer { close() }
        let chosen = await frames.take(for: Set(session.referencedKeyframeIds))
        try Task.checkCancellation()
        guard token == generation, phase == .transferring else { throw CancellationError() }
        guard try store.walkthroughRoom(basis.room, moveID: basis.moveID) == basis else { throw GuidedIssue.changed }
        return try basis.review(session: session, sharing: sharing, frames: chosen)
    }

    /// Used by the scripted practice room to exercise the same scheduler.
    public func waitForCurrentWork() async { await worker?.value }

    private func abandonPending() {
        generation = UUID()
        worker?.cancel()
        worker = nil
        waiting.removeAll()
        follow = nil
        extraLook = nil
        waitingForInterval = false
        preparing = false
        hasUnsentAnswer = false
        session = Engine.stopSending(session)
    }

    private func interrupt(_ reason: Failure) {
        if phase == .interrupted && failure != .recognition && reason != .permission { return }
        finishingAfterRetry = phase == .finishing || finishingAfterRetry
        phase = .interrupted
        failure = reason
    }

    private func schedule() {
        guard worker == nil, processing else { return }
        let token = generation
        worker = Task { [weak self] in
            await self?.drain(token)
        }
    }

    private func current(_ token: UUID) -> Bool {
        token == generation && !Task.isCancelled
    }

    private func drain(_ token: UUID) async {
        defer {
            if token == generation {
                worker = nil
                preparing = false
                waitingForInterval = false
            }
        }
        while current(token), processing {
            guard !waiting.isEmpty || !session.pendingFrames.isEmpty else {
                if phase == .finishing { phase = .ready }
                return
            }
            if let last = session.lastStepSentAt,
                timing.now.timeIntervalSince(last) < WalkthroughStepCadence.minimumInterval
            {
                waitingForInterval = true
                do {
                    try await timing.wait(until: last.addingTimeInterval(WalkthroughStepCadence.minimumInterval))
                } catch {
                    if current(token) { interrupt(.recognition) }
                    return
                }
                guard current(token) else { return }
                waitingForInterval = false
                continue
            }

            // Never append later views to a failed or split batch. A retry
            // preserves the same frame mapping, including explicit links.
            if session.pendingFrames.isEmpty {
                let accepted = waiting.count
                for _ in 0..<accepted {
                    guard current(token), processing, !waiting.isEmpty else { return }
                    let next = waiting.removeFirst()
                    preparing = true
                    do {
                        let encoded = try await prepare(next.sample.jpegData)
                        guard current(token) else { return }
                        guard !encoded.isEmpty, encoded.utf8.count <= WalkthroughStep.maxEncodedFrameBytes,
                            let jpeg = Data(base64Encoded: encoded), !jpeg.isEmpty
                        else { throw GuidedIssue.frame }
                        let key = await frames.add(
                            jpegData: jpeg, takenAt: next.sample.takenAt, referencedIds: session.heldKeyframes)
                        guard current(token) else {
                            if phase == .closed { _ = await frames.take(for: []) }
                            return
                        }
                        session = Engine.addFrame(
                            session, data: encoded, keyframeId: key.id, respondingToGuidanceId: next.reply)
                        preparedViews += 1
                        preparing = false
                    } catch {
                        guard current(token) else { return }
                        if let id = next.reply { session = Engine.cancelNextView(session, for: id) }
                        interrupt(.preparation)
                        return
                    }
                }
            }
            guard current(token), processing else { return }
            guard let begun = Engine.beginStep(session, now: timing.now) else {
                interrupt(.preparation)
                return
            }
            session = begun.session
            let includedAnswer = hasUnsentAnswer
            hasUnsentAnswer = false
            do {
                let response = try await Self.recognize(begun.request.input, with: stepper, permit: permit)
                guard current(token) else { return }
                session = Engine.accept(session, response: response, for: begun.request)
                if sampling, !offeredFinish, session.roomStatus?.coverage == .complete,
                    session.activeQuestion == nil, session.activeGuidance == nil, follow == nil
                {
                    offeredFinish = true
                    coveragePause = true
                    phase = .paused
                }
            } catch {
                guard current(token) else { return }
                session = Engine.failStep(session, request: begun.request)
                hasUnsentAnswer = hasUnsentAnswer || includedAnswer
                interrupt(error is OnlineAccessError ? .permission : .recognition)
                return
            }
        }
    }

    @concurrent private static func recognize(
        _ input: WalkthroughStep.Input, with stepper: any WalkthroughStepping,
        permit: OnlinePermit
    ) async throws -> WalkthroughStep.Output {
        try permit.requireWalkthrough(input)
        let result = try await stepper.step(input)
        try permit.requireWalkthrough(input)
        return result
    }
}
