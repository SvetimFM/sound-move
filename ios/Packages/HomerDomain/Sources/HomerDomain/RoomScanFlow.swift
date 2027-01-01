import Foundation

/// Screen state independent of camera availability. A callback belongs to
/// one attempt only. Privacy and interruption decisions are exercised on
/// hosts without RoomPlan as well as on iOS.
public struct RoomScanFlow: Sendable {
    public enum Phase: Equatable, Sendable {
        case ready, requesting, authorized, scanning, finishing, choosing, saving
        case failed(RoomScanGate.Problem), changed, closed
    }

    public private(set) var phase = Phase.ready
    public private(set) var attempt = UUID()
    public private(set) var survey: RoomSurvey?
    public static let processingLimit: Duration = .seconds(45)

    public init() {}

    public mutating func begin() {
        switch phase {
        case .ready, .choosing: break
        case .failed(let issue) where issue.canRetry: break
        default: return
        }
        forget()
        phase = .requesting
    }

    /// The permission alert itself can make the app briefly inactive.
    /// Defer camera start until both permission and foreground are true.
    public mutating func permission(_ issue: RoomScanGate.Problem?, for token: UUID, active: Bool) {
        guard token == attempt, phase == .requesting else { return }
        if let issue { fail(issue) }
        else { phase = active ? .scanning : .authorized }
    }

    public mutating func becameActive() {
        if phase == .authorized { phase = .scanning }
    }

    public mutating func finish() {
        if phase == .scanning { phase = .finishing }
    }

    public mutating func receive(_ outcome: Result<CapturedRoomMirror, RoomScanGate.Problem>, for token: UUID) {
        guard token == attempt, phase == .finishing || phase == .scanning else { return }
        switch outcome {
        case .failure(let problem): fail(problem)
        case .success(let room):
            guard phase == .finishing else {
                fail(.interrupted)
                return
            }
            survey = RoomSurvey(room)
            phase = .choosing
        }
    }

    public mutating func timeout(for token: UUID) {
        if token == attempt && phase == .finishing { fail(.timeout) }
    }

    /// A selection has no image, room metadata or Apple identifiers. It
    /// can only be applied to the attempt it came from, while on screen.
    public struct Choices: Equatable, Sendable {
        public let ids: Set<Int>
        public let layout: Bool
        fileprivate let attempt: UUID
        public var isEmpty: Bool { ids.isEmpty && !layout }
    }

    public var choices: Choices? {
        guard phase == .choosing, let survey else { return nil }
        return Choices(ids: survey.selected, layout: survey.includeLayout, attempt: attempt)
    }

    public private(set) var cleared: Choices?

    public mutating func select(_ id: RoomSurvey.Line.ID, included: Bool, for token: UUID) {
        guard token == attempt, phase == .choosing, let current = survey,
              current.lines.indices.contains(id), current.selected.contains(id) != included else { return }
        cleared = nil
        survey?.select(id, included: included)
    }

    public mutating func keepLayout(_ included: Bool, for token: UUID) {
        guard token == attempt, phase == .choosing, let current = survey,
              current.hasLayout, current.includeLayout != included else { return }
        cleared = nil
        survey?.keepLayout(included)
    }

    public mutating func clear(_ shown: Choices) {
        guard choices == shown, !shown.isEmpty else { return }
        cleared = shown
        for id in shown.ids { survey?.select(id, included: false) }
        survey?.keepLayout(false)
    }

    public mutating func undoClear(_ previous: Choices) {
        guard previous == cleared, attempt == previous.attempt, choices?.isEmpty == true else { return }
        cleared = nil
        for id in previous.ids { survey?.select(id, included: true) }
        survey?.keepLayout(previous.layout)
    }

    /// A tap still queued from a prior screen cannot save a different
    /// set of pieces, even when the two selections have the same count.
    public mutating func requestSave(_ shown: Choices) {
        guard choices == shown, survey?.chosenSummary != nil else { return }
        cleared = nil
        phase = .saving
    }

    public mutating func saveFailed(for token: UUID) {
        if token == attempt && phase == .saving { phase = .choosing }
    }

    public mutating func resignActive() {
        if phase == .scanning || phase == .finishing { fail(.interrupted) }
    }

    public mutating func background() {
        switch phase {
        case .ready, .failed, .changed, .closed: break
        case .saving: changed()
        default: fail(.interrupted)
        }
    }

    public mutating func changed() {
        forget()
        phase = .changed
    }

    public mutating func close() {
        forget()
        phase = .closed
    }

    private mutating func fail(_ issue: RoomScanGate.Problem) {
        forget()
        phase = .failed(issue)
    }

    private mutating func forget() {
        attempt = UUID()
        cleared = nil
        survey = nil
    }
}
