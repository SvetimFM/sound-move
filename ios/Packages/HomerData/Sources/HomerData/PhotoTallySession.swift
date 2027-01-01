import Foundation
import HomerContracts
import HomerDomain
import Observation

/// In-memory review of a picture from the camera or Photos. No access to the store,
/// image pipeline for uploads, recognition, or the household's files.
@MainActor @Observable public final class PhotoTallySession: Identifiable {
    public enum Phase: Hashable { case empty, loading, counting, checking(UUID), closed }
    nonisolated public let id = UUID()
    private let source: QuickRoom
    private let move: UUID
    private let kind: RoomKind
    private let language: QuickPick.Language
    public private(set) var phase = Phase.empty
    public private(set) var tally: PhotoTally?
    public private(set) var image: InspectionPhoto?
    public private(set) var notice: String?

    public init(draft: QuickRoom, in board: MoveBoard, owner: UUID?,
                kind: RoomKind, language: QuickPick.Language) throws {
        guard owner == draft.room.householdId else { throw PhotoTallyError.changed }
        _ = try PhotoTally(draft, on: board, kind: kind, language: language)
        self.source = draft
        self.kind = kind
        self.language = language
        self.move = board.move.id
    }

    public func current(_ board: MoveBoard, owner: UUID?, draft: QuickRoom) -> Bool {
        guard phase != .closed, board.move.id == move, source == draft, owner == source.room.householdId else {
            return false
        }
        do {
            try QuickRoomReview.requireDestination(source.room, on: board)
            return true
        } catch { return false }
    }

    public func begin(_ board: MoveBoard, owner: UUID?, draft: QuickRoom) throws -> UUID {
        guard phase == .empty, current(board, owner: owner, draft: draft) else { throw PhotoTallyError.changed }
        let next = try PhotoTally(source, on: board, kind: kind, language: language)
        tally = next
        notice = nil
        phase = .loading
        return next.photo
    }

    public func receive(_ result: Result<InspectionPhoto, PhotoReviewError>, for token: UUID) {
        guard phase == .loading, token == tally?.photo else { return }
        switch result {
        case .success(let photo):
            image = photo
            phase = .counting
        case .failure(let error):
            reset()
            notice = error == .tooLarge
                ? "Choose a smaller photo."
                : "Can’t open that photo. Try a downloaded JPEG or PNG copy, or count by hand in Quick picks."
        }
    }

    public enum Action { case choose(QuickPick), tap(Double, Double, Double, Double), add, remove(Int), undo }

    public func apply(_ action: Action, photo: UUID, on board: MoveBoard) throws {
        guard phase == .counting, var count = tally, count.photo == photo else { throw PhotoTallyError.changed }
        switch action {
        case .choose(let choice): try count.choose(choice)
        case .tap(let x, let y, let width, let height):
            try count.tap(x: x, y: y, width: width, height: height, on: board)
        case .add: try count.addOne(on: board)
        case .remove(let id): try count.remove(id)
        case .undo: try count.undo()
        }
        tally = count
    }

    public func check(_ board: MoveBoard, owner: UUID?, draft: QuickRoom, photo: UUID) throws {
        guard phase == .counting, let tally, photo == tally.photo else { throw PhotoTallyError.changed }
        _ = try tally.checked(on: board, owner: owner, current: draft, revision: tally.revision)
        phase = .checking(UUID())
    }

    public func back() {
        if case .checking = phase { phase = .counting }
    }

    public func use(_ board: MoveBoard, owner: UUID?, draft: QuickRoom, revision: UUID) throws -> QuickRoom {
        guard case .checking(let expected) = phase, let tally, expected == revision else {
            throw PhotoTallyError.changed
        }
        guard current(board, owner: owner, draft: draft) else {
            close()
            throw PhotoTallyError.changed
        }
        let result = try tally.checked(on: board, owner: owner, current: draft, revision: tally.revision)
        close()
        return result
    }

    public func reset() {
        guard phase != .closed else { return }
        image = nil
        tally = nil
        notice = nil
        phase = .empty
    }

    public func close() {
        reset()
        phase = .closed
    }
}
