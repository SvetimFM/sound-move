import Foundation

/// Owns one household review. Approval is tied to one exact preview and
/// spent when presenting the system sheet, even on cancel. A refresh may
/// never silently substitute new items into the copy already on screen.
public struct BriefingReview: Sendable {
    public struct Preview: Identifiable, Sendable {
        public let id = UUID()
        public let handout: CrewHandout
        fileprivate init(_ handout: CrewHandout) { self.handout = handout }
    }
    public enum Change: Sendable { case first, same, updated, missing }
    public let moveID: UUID
    public private(set) var source: CrewList?
    public private(set) var owner: UUID?
    public var choices = CrewChoices() {
        didSet {
            if choices != oldValue { armed = nil }
        }
    }
    private var armed: UUID?
    public init(moveID: UUID) { self.moveID = moveID }

    public mutating func reset() {
        let spanish = choices.spanish
        armed = nil
        choices = CrewChoices()
        choices.spanish = spanish
    }
    @discardableResult public mutating func observe(_ board: MoveBoard?, household: UUID?) -> Change {
        guard let board, board.move.id == moveID, board.move.householdId == household else {
            source = nil
            owner = nil
            reset()
            return .missing
        }
        if source?.matches(board) == true { return .same }
        let first = source == nil
        reset()
        source = CrewList(board)
        owner = board.move.householdId
        return first ? .first : .updated
    }
    public mutating func preview(check board: MoveBoard?, household: UUID?) -> Preview? {
        guard observe(board, household: household) == .same,
            let handout = source?.copy(choices), handout.shareable
        else {
            armed = nil
            return nil
        }
        let result = Preview(handout)
        armed = result.id
        return result
    }
    public mutating func authorize(_ preview: Preview, check board: MoveBoard?, household: UUID?) -> Bool {
        guard observe(board, household: household) == .same, armed == preview.id, preview.handout.shareable else {
            reset()
            return false
        }
        reset()
        return true
    }
}
