import Foundation
import HomerContracts

/// In-memory editor for a single resident. A public session cannot prepare
/// a save or open a household's notes. The share step freezes one room.
public struct RentalSession: Sendable {
    public enum Step: Hashable, Sendable { case choose, guide, room, area, review, saved, report }

    public let homes: RentalHomes?
    public private(set) var step: Step = .choose
    public private(set) var selected: RentalRecord?
    public private(set) var reused = false
    public private(set) var review: RentalReview?
    public private(set) var snapshot: RentalWalk?
    public var draft = RentalDraft(home: .leaving)
    public var finding = RentalDraft(home: .leaving).open(.walls)
    public var includeDescriptions = false
    private var baseline: RentalDraft?

    public init(board: MoveBoard? = nil) {
        homes = board.map(RentalHomes.init)
    }

    public var pending: Bool {
        guard let baseline else { return false }
        return draft != baseline || (step == .area && backWouldDiscard)
    }
    public var backWouldDiscard: Bool {
        switch step {
        case .guide: baseline != draft
        case .area: finding != draft.open(finding.part)
        default: false
        }
    }

    public func current(on board: MoveBoard?) -> Bool {
        guard homes == board.map(RentalHomes.init) else { return false }
        if let selected {
            return board?.rentalRecords.contains { $0.id == selected.id && $0.value == selected.value } == true
        }
        return true
    }

    private mutating func begin(_ new: RentalDraft, repeatVisit: Bool) {
        baseline = new
        draft = new
        step = .guide
        reused = repeatVisit
        selected = nil
        review = nil
        snapshot = nil
        includeDescriptions = false
    }
    public mutating func start(_ home: RentalWalkHome) {
        guard step == .choose, RentalWalkHome.allKnown.contains(home) else { return }
        begin(RentalDraft(home: home), repeatVisit: false)
    }

    public mutating func open(_ id: UUID, on board: MoveBoard) throws {
        guard step == .choose || (step == .review && review != nil),
            homes == RentalHomes(board), let row = board.rentalRecords.first(where: { $0.id == id }),
            row.value.walk.issue == nil
        else { throw RentalIssue.stale }
        if step == .review, id != review?.recordID || row.value.walk != review?.walk { throw RentalIssue.stale }
        self = RentalSession(board: board)
        selected = row
        snapshot = row.value.walk
        step = .saved
    }
    /// Storage already accepted this visit. A missing result, changed home
    /// or removed record can never turn the confirmed draft back into a form.
    @discardableResult
    public mutating func finishSaving(_ id: UUID, on board: MoveBoard?) -> Bool {
        if let board, step == .review, id == review?.recordID {
            do {
                try open(id, on: board)
                return true
            } catch { /* Fall through to a clean session with no shareable draft. */ }
        }
        self = RentalSession()
        return false
    }

    public static func savedVisitNotice(spanish: Bool) -> String {
        spanish
            ? "La visita se guardó en este dispositivo. Cierra esta ventana y revisa las visitas de la mudanza. No vuelvas a guardarla."
            : "This device saved the visit. Close this screen and check the visits in your move. You don’t need to save it again."
    }

    public mutating func another(sameRoom: Bool) {
        guard step == .saved, let selected else { return }
        begin(RentalDraft(after: selected.value.walk, sameRoom: sameRoom), repeatVisit: true)
    }
    public mutating func room() {
        if step == .guide { step = .room }
    }
    public mutating func edit(_ part: RentalAreaPart) {
        guard step == .room, RentalAreaPart.allKnown.contains(part) else { return }
        finding = draft.open(part)
        step = .area
    }
    public mutating func keep() throws {
        guard step == .area else { throw RentalIssue.stale }
        try draft.apply(finding)
        step = .room
    }
    public mutating func clearArea() {
        guard step == .area else { return }
        draft.clear(finding.part)
        finding = draft.open(finding.part)
        step = .room
    }

    public mutating func prepare() throws {
        guard step == .room else { throw RentalIssue.stale }
        let walk = draft.walk
        if let issue = walk.issue { throw issue }
        review = try homes.map { try RentalReview(walk, homes: $0) }
        snapshot = walk
        step = .review
    }

    public func saveCandidate(on board: MoveBoard) throws -> RentalReview {
        guard step == .review, current(on: board), let review, review.walk == draft.walk, review.walk == snapshot
        else { throw RentalIssue.stale }
        return review
    }

    public mutating func preview() {
        guard step == .review || step == .saved, snapshot != nil else { return }
        includeDescriptions = false
        step = .report
    }

    public func report(on board: MoveBoard?, words: RentalWords) -> String? {
        guard step == .report, current(on: board), let snapshot, selected != nil || draft.walk == snapshot else {
            return nil
        }
        return words.report(snapshot, include: includeDescriptions)
    }

    @discardableResult public mutating func back(discard: Bool = false) -> Bool {
        guard discard || !backWouldDiscard else { return false }
        switch step {
        case .choose: return false
        case .guide, .saved:
            step = .choose
            reused = false
            baseline = nil
            selected = nil
            snapshot = nil
            review = nil
            draft = RentalDraft(home: .leaving)
            finding = draft.open(.walls)
        case .room: step = .guide
        case .area:
            finding = draft.open(finding.part)
            step = .room
        case .review:
            snapshot = nil
            review = nil
            step = .room
        case .report:
            step = selected == nil ? .review : .saved
        }
        includeDescriptions = false
        return true
    }
}
