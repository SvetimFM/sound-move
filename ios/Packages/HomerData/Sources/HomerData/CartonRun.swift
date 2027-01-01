import Foundation
import HomerContracts
import HomerDomain
import Observation

/// Keep the start-to-start interval across pauses, reopening a pass
/// and even discarding a pass while the provider is still responding.
@MainActor @Observable public final class CartonCameraClock {
    let timing: any WalkthroughTiming
    private(set) var last: Date?
    private var active: UUID?
    public var busy: Bool { active != nil }

    public init() { timing = LiveWalkthroughTiming() }
    init(_ timing: any WalkthroughTiming) { self.timing = timing }

    var deadline: Date? {
        guard let last else { return nil }
        let next = last.addingTimeInterval(WalkthroughStepCadence.minimumInterval)
        return timing.now < next ? next : nil
    }
    fileprivate func start(_ id: UUID) throws {
        guard active == nil, deadline == nil else { throw CartonInterruption.finishing }
        active = id
        last = timing.now
    }
    fileprivate func end(_ id: UUID) {
        if active == id { active = nil }
    }
}

public enum CartonInterruption: LocalizedError, Equatable, Sendable {
    case finishing, permission, preparation, recognition, noResult, denied, unavailable
    public var errorDescription: String? {
        switch self {
        case .finishing: "An earlier check is still finishing. Wait for it or finish the label by hand."
        case .permission: "This box or its online permission changed. No further views will be sent."
        case .preparation:
            "This view couldn’t be prepared. The camera skipped it. You can take another view or use the list."
        case .recognition: "The last check didn’t finish. Retry that view or use the suggestions that arrived."
        case .noResult: "Homer couldn’t verify the last response. Retry that view or check the box by hand."
        case .denied: "Camera access is off. You can review the box by hand."
        case .unavailable: "The camera stopped. You can keep earlier suggestions or finish by hand."
        }
    }
}

/// A transfer is possible once. No caller gets unconfirmed images or
/// suggestions by observing an asynchronous completion after dismissing.
public struct CartonPass: Sendable {
    public let session: BoxPackingSession
    public let frames: [CartonFrame]
}

/// One temporary view of one open carton. A review is local until
/// confirmCarton commits the selected contents and their sources.
@MainActor @Observable public final class CartonRun: CameraIntake, Identifiable {
    public typealias Stepper = @Sendable (PreparedBoxStep) async throws -> BoxContentsStepResponse
    typealias Prepare = @Sendable (BoxPackingSession, UUID, Data) async throws -> PreparedBoxStep

    public enum Phase: Equatable, Sendable {
        case capturing, paused, finishing, interrupted, ready, closed
    }
    private struct Waiting {
        let id = UUID()
        let sample: WalkthroughSample
        let requested: Bool
    }
    private let initial: BoxPackingSession
    private let access: OnlinePermit
    private let pace: CartonCameraClock
    private let step: Stepper
    private let prepare: Prepare
    public private(set) var session: BoxPackingSession
    public private(set) var phase: Phase = .capturing
    public private(set) var interruption: CartonInterruption?
    public private(set) var frames: [CartonFrame]
    public private(set) var replacedViews = 0
    public private(set) var waitingForInterval = false
    public private(set) var preparing = false
    public private(set) var sending = false
    public private(set) var fullnessPause = false
    public private(set) var finishingAfterRetry = false
    private var stoppedForFull = false
    private var acceptsHold = true
    private var nextLook: ContinuousClock.Instant?
    private var waiting: [Waiting] = []
    private var selected: Waiting?
    private var prepared: PreparedBoxStep?
    private var generation = UUID()
    @ObservationIgnored private var worker: Task<Void, Never>?
    @ObservationIgnored private var announced: Set<UUID> = []

    public convenience init(
        session: BoxPackingSession, frames: [CartonFrame], access: OnlinePermit,
        pace: CartonCameraClock, step: @escaping Stepper
    ) throws {
        try self.init(
            session: session, frames: frames, access: access, pace: pace, step: step, prepare: Self.prepareView)
    }

    init(
        session: BoxPackingSession, frames: [CartonFrame], access: OnlinePermit,
        pace: CartonCameraClock, step: @escaping Stepper, prepare: @escaping Prepare
    ) throws {
        try access.check()
        guard !pace.busy else { throw CartonInterruption.finishing }
        guard case .carton(let snapshot) = access.purpose, snapshot.id == session.id,
            snapshot.stepIndex == session.stepIndex, snapshot.sharingPlan == session.sharingPlan,
            session.canRequest
        else { throw CartonInterruption.permission }
        guard frames.count <= 8, frames.allSatisfy({ $0.step != nil && $0.matches(session) }),
            Set(frames.map(\.id)).count == frames.count
        else { throw BoxReviewError.photo }
        self.session = session
        initial = session
        self.access = access
        self.frames = frames
        self.pace = pace
        self.step = step
        self.prepare = prepare
    }

    @concurrent static func prepareView(_ session: BoxPackingSession, _ id: UUID, _ bytes: Data) async throws
        -> PreparedBoxStep
    {
        try Task.checkCancellation()
        return try PreparedBoxStep(session: session, frames: [(id, bytes)])
    }

    public var sampling: Bool { phase == .capturing }
    private var processing: Bool { sampling || phase == .finishing }
    private var interactive: Bool { sampling || phase == .paused }
    public var pendingCount: Int { waiting.count + (selected != nil && !sending ? 1 : 0) }
    public var expectsView: Bool { nextLook != nil }
    public var hasRoom: Bool { session.stepIndex + waiting.count + (selected == nil ? 0 : 1) < BoxPackingSession.limit }
    public var canLookAgain: Bool {
        sampling && !expectsView && !acceptsHold && hasRoom && !sending && pendingCount == 0
    }
    public var canResume: Bool { phase == .paused && session.canRequest }
    public var canRetry: Bool {
        phase == .interrupted && !sending && !preparing
            && (interruption == .preparation || interruption == .recognition || interruption == .noResult)
    }
    public var canReviewReceived: Bool { phase == .paused || phase == .interrupted }

    public func requestAnother(at instant: ContinuousClock.Instant = .now) {
        guard canLookAgain else { return }
        nextLook = instant
    }

    /// No new sample enters at capacity. A deliberate follow-up displaces
    /// ordinary samples, never the other way around.
    @discardableResult public func offer(_ sample: WalkthroughSample) -> Bool {
        guard sampling, hasRoom else { return false }
        if let nextLook, sample.captured < nextLook { return false }
        guard sample.wanted(afterChange: acceptsHold, requested: expectsView) else { return false }
        guard sample.usable else {
            interrupt(.preparation)
            return false
        }
        if waiting.count >= WalkthroughStep.maxFramesPerStep {
            guard let first = waiting.firstIndex(where: { !$0.requested }) else { return false }
            waiting.remove(at: first)
            replacedViews += 1
        }
        waiting.append(.init(sample: sample, requested: expectsView))
        nextLook = nil
        acceptsHold = !sample.steady
        schedule()
        return true
    }

    /// A pending tap refers to the exact card that received it. A later
    /// answer can change the next request while this one is in flight.
    @discardableResult public func finishTip(
        _ prompt: CartonPrompt, done: Bool, at instant: ContinuousClock.Instant = .now
    ) -> Bool {
        guard interactive, session.finish(prompt, done: done) else { return false }
        if done && hasRoom { nextLook = instant }
        return true
    }

    @discardableResult public func answer(
        _ prompt: CartonPrompt, with value: String?, at instant: ContinuousClock.Instant = .now
    ) -> Bool {
        guard interactive, session.reply(to: prompt, answer: value) else { return false }
        if value != nil && hasRoom { nextLook = instant }
        return true
    }
    public func takeAnnouncement() -> String? {
        guard interactive else { return nil }
        var lines = [String]()
        for card in [session.currentTip, session.currentQuestion].compactMap({ $0 }) {
            if announced.insert(card.id).inserted { lines.append(card.text) }
        }
        return lines.isEmpty ? nil : lines.joined(separator: " ")
    }
    public func pause() {
        guard processing else { return }
        phase = .paused
        fullnessPause = false
    }
    public func resume() {
        guard canResume else { return }
        do { try access.check() } catch {
            withdrawAccess()
            return
        }
        phase = .capturing
        fullnessPause = false
        schedule()
    }
    public func finish() {
        guard interactive else { return }
        nextLook = nil
        phase = .finishing
        schedule()
    }
    public func retry() {
        guard canRetry else { return }
        do { try access.check() } catch {
            withdrawAccess()
            return
        }
        interruption = nil
        phase = finishingAfterRetry ? .finishing : .capturing
        finishingAfterRetry = false
        schedule()
    }
    public func cameraUnavailable(denied: Bool) {
        guard sampling else { return }
        interrupt(denied ? .denied : .unavailable)
    }
    public func withdrawAccess() {
        guard phase != .closed && phase != .ready else { return }
        discardPending()
        interrupt(.permission)
    }
    public func reviewReceived() {
        guard canReviewReceived else { return }
        discardPending()
        phase = .ready
    }

    /// No mutation of the underlying checklist until this transfer.
    public func takeReview() -> CartonPass? {
        guard phase == .ready else { return nil }
        let result = CartonPass(session: session, frames: frames)
        close()
        return result
    }
    public func close() {
        guard phase != .closed else { return }
        discardPending()
        phase = .closed
        frames = []
        session = initial
    }
    public func waitForCurrentWork() async { await worker?.value }

    private func interrupt(_ reason: CartonInterruption) {
        finishingAfterRetry = phase == .finishing || finishingAfterRetry
        phase = .interrupted
        interruption = reason
    }
    private func discardPending() {
        generation = UUID()
        worker?.cancel()
        worker = nil
        waiting.removeAll()
        nextLook = nil
        selected = nil
        prepared = nil
        sending = false
        preparing = false
        waitingForInterval = false
    }
    private func current(_ token: UUID) -> Bool { generation == token && !Task.isCancelled }
    private func schedule() {
        guard worker == nil, processing else { return }
        let token = generation
        worker = Task { [weak self] in await self?.drain(token) }
    }
    private func drain(_ token: UUID) async {
        defer {
            if token == generation {
                worker = nil
                preparing = false
                sending = false
                waitingForInterval = false
            }
        }
        while current(token), processing {
            guard selected != nil || !waiting.isEmpty else {
                if phase == .finishing { phase = .ready }
                return
            }
            if let deadline = pace.deadline {
                waitingForInterval = true
                do { try await pace.timing.wait(until: deadline) } catch {
                    if current(token) { interrupt(.recognition) }
                    return
                }
                guard current(token) else { return }
                waitingForInterval = false
                continue
            }
            if selected == nil { selected = waiting.removeFirst() }
            guard let view = selected else { return }

            if prepared == nil {
                do { try access.check() } catch {
                    withdrawAccess()
                    return
                }
                preparing = true
                do {
                    let request = try await prepare(session, view.id, view.sample.jpegData)
                    guard current(token) else { return }
                    guard request.frameIDs == [view.id] else { throw BoxReviewError.photo }
                    prepared = request
                } catch {
                    guard current(token) else { return }
                    selected = nil
                    if processing || phase == .paused { interrupt(.preparation) }
                    return
                }
                preparing = false
            }
            guard current(token), processing, let prepared else { return }

            let id = UUID()
            do {
                let request = try prepared.includingReplies(session)
                try access.requireCarton(request)
                try pace.start(id)
                defer { pace.end(id) }
                sending = true
                let response = try await step(request)
                guard current(token) else { return }
                try access.requireCarton(request)
                let photo = try CartonFrame(request, takenAt: view.sample.takenAt)
                try session.apply(
                    response, sessionID: request.sessionID, step: request.value.stepIndex,
                    frameIDs: request.frameIDs, runID: id)
                sending = false
                self.prepared = nil
                selected = nil
                frames.append(photo)
                if frames.count > 8 { frames.removeFirst(frames.count - 8) }
                // A possible exception wins even if Finish or Pause was
                // tapped while this view was already on its way. Never
                // drain the remaining queue after such a reply.
                if !session.reviewReasons.isEmpty {
                    nextLook = nil
                    waiting.removeAll()
                    phase = .paused
                    fullnessPause = false
                    return
                } else if sampling && !session.canRequest {
                    phase = .paused
                } else if sampling && !stoppedForFull && session.statusStep == photo.step
                    && session.status?.fullness == .full
                {
                    stoppedForFull = true
                    fullnessPause = true
                    phase = .paused
                }
            } catch {
                guard current(token) else { return }
                if error is OnlineAccessError || error is BoxLabelError || (error as? BoxReviewError) == .stale {
                    withdrawAccess()
                } else if let local = error as? CartonInterruption {
                    interrupt(local)
                } else if error is BoxReviewError || error is ValidationError {
                    interrupt(.noResult)
                } else {
                    do {
                        try access.check()
                        interrupt(.recognition)
                    } catch { withdrawAccess() }
                }
                return
            }
        }
    }
}
