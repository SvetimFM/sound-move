import Foundation
import HomerDomain
import Observation

/// The sheet owns one of these. Only a checked, protected file can reach
/// the system picker. No URLs or passwords are properties of the session.
@MainActor @Observable public final class PhoneListExport {
    public struct Download: Identifiable, Sendable {
        public let id: UUID
        public let data: Data
        fileprivate init(_ bytes: Data) {
            id = UUID()
            data = bytes
        }
    }
    public enum Step: Equatable, Sendable { case choose, review, password, ready, saving, saved, verified, changed }
    public private(set) var step = Step.choose
    public private(set) var review: PhoneList?
    public private(set) var busy = false
    public private(set) var notice: PhoneListError?
    private var prepared: Data?
    private var pending: UUID?
    private var generation = UUID()
    @ObservationIgnored private var work: Task<Void, Never>?

    public init(_ list: PhoneList) {
        var fresh = list
        fresh.confirm(false)
        review = fresh
    }

    private func stop() {
        generation = UUID()
        work?.cancel()
        work = nil
        busy = false
    }

    public func close() {
        stop()
        prepared = nil
        pending = nil
        review = nil
        step = .changed
        notice = .changed
    }

    /// If a picker is already open, control of the protected bytes has
    /// passed to the system. An app cannot undo that handoff.
    public func pause() {
        if busy { stop() }
    }

    public func observe(_ board: MoveBoard?, owner: UUID?) {
        guard let board, let review, review.householdID == owner, review.matches(board) else {
            close()
            return
        }
    }

    public func chooseRoom(_ id: UUID?) {
        guard step == .choose else { return }
        review?.chooseRoom(id)
    }
    public func names(rooms: Bool, items: Bool) {
        guard step == .choose else { return }
        review?.names(rooms: rooms, items: items)
    }
    public func select(_ id: UUID, _ value: Bool) {
        guard step == .choose else { return }
        review?.include(id, value)
    }
    public func selectVisible(_ value: Bool) {
        guard step == .choose else { return }
        review?.selectVisible(value)
    }
    public func selectMoving() {
        guard step == .choose else { return }
        review?.selectMoving()
        notice = nil
    }

    /// Only retain the destination across an edit. A new decision might
    /// add items to a list that the resident had already limited by hand.
    public struct MovingReview: Equatable, Sendable {
        private let householdID: UUID
        private let moveID: UUID

        fileprivate init(_ list: PhoneList) {
            householdID = list.householdID
            moveID = list.moveID
        }

        public func allows(_ board: MoveBoard, owner: UUID?) -> Bool {
            owner == householdID && board.move.householdId == householdID
                && board.move.id == moveID && board.stage != .closed
        }

        public func restart(_ list: PhoneList, on board: MoveBoard, owner: UUID?) -> PhoneList? {
            guard allows(board, owner: owner), list.matches(board) else { return nil }
            var reset = list
            reset.chooseRoom(nil)
            reset.names(rooms: false, items: false)
            reset.selectVisible(false)
            return reset
        }
    }

    public func leaveForMovingReview(on board: MoveBoard, owner: UUID?) -> MovingReview? {
        guard step == .choose, let review, review.canReviewMovingItems else { return nil }
        let target = MovingReview(review)
        defer { close() }
        guard target.allows(board, owner: owner), review.matches(board) else { return nil }
        return target
    }

    public func choose() {
        guard review != nil, step != .saving else { return }
        stop()
        notice = nil
        pending = nil
        prepared = nil
        review?.confirm(false)
        step = .choose
    }
    public func preview() {
        guard step == .choose, let current = review else { return }
        guard current.summary.problem == nil else {
            notice = current.summary.problem
            return
        }
        notice = nil
        step = .review
    }
    public func confirm() {
        guard step == .review else { return }
        review?.confirm(true)
        if review?.approved == true { step = .password }
    }

    private nonisolated static func requireCurrent(_ review: PhoneList, in store: HouseholdStore) throws {
        guard let board = try? store.helperBoard(id: review.moveID, household: review.householdID),
            review.matches(board)
        else { throw PhoneListError.changed }
    }

    @concurrent private static func seal(
        _ review: PhoneList, in store: HouseholdStore,
        _ first: String, _ again: String
    ) async throws -> Data {
        try Task.checkCancellation()
        try requireCurrent(review, in: store)
        let bytes = try ProtectedRoomList.prepare(review, first, again)
        try Task.checkCancellation()
        try requireCurrent(review, in: store)
        return bytes
    }

    @discardableResult public func protect(_ first: String, again: String, in store: HouseholdStore) -> Task<
        Void, Never
    >? {
        guard !busy, step == .password, let review, review.approved else { return nil }
        busy = true
        notice = nil
        let token = generation
        let task = Task {
            defer {
                if token == self.generation {
                    self.work = nil
                    self.busy = false
                }
            }
            do {
                let bytes = try await Self.seal(review, in: store, first, again)
                guard token == generation, !Task.isCancelled else { return }
                prepared = bytes
                step = .ready
            } catch {
                guard token == generation, !Task.isCancelled else { return }
                if error as? PhoneListError == .changed {
                    close()
                } else {
                    notice = (error as? PhoneListError) ?? .protect
                }
            }
        }
        work = task
        return task
    }

    /// Re-read the live rows at the tap, even if the observation has not
    /// arrived yet. A canceled picker can retry the same prepared bytes.
    /// Once Files reports a save, another file requires fresh protection.
    public func request(in store: HouseholdStore, owner: UUID?) -> Download? {
        guard !busy, step == .ready,
            let prepared, let review, review.approved
        else { return nil }
        guard review.householdID == owner, (try? Self.requireCurrent(review, in: store)) != nil else {
            close()
            return nil
        }
        let file = Download(prepared)
        pending = file.id
        notice = nil
        step = .saving
        return file
    }

    public func cancel(_ id: UUID, failed: Bool = false) {
        guard id == pending, step == .saving else { return }
        pending = nil
        step = .ready
        notice = failed ? .save : nil
    }

    @discardableResult public func saved(_ id: UUID, at url: URL?) -> Task<Void, Never>? {
        guard id == pending, step == .saving else { return nil }
        pending = nil
        step = .saved
        guard let url else { return nil }
        return check(url)
    }

    @concurrent private static func compare(_ url: URL, with expected: Data) async throws {
        try Task.checkCancellation()
        guard let bytes = try? ProtectedRoomList.bytes(url) else { throw PhoneListError.unreadable }
        guard bytes == expected else { throw PhoneListError.mismatch }
    }

    public func couldNotReadSelection() {
        guard step == .saved, !busy else { return }
        notice = .unreadable
    }

    @discardableResult public func check(_ url: URL) -> Task<Void, Never>? {
        guard step == .saved, !busy, let prepared else { return nil }
        let token = UUID()
        generation = token
        busy = true
        notice = nil
        let task = Task {
            defer {
                if token == self.generation {
                    self.work = nil
                    self.busy = false
                }
            }
            do {
                try await Self.compare(url, with: prepared)
                guard token == generation, !Task.isCancelled else { return }
                step = .verified
            } catch {
                guard token == generation, !Task.isCancelled else { return }
                notice = (error as? PhoneListError) ?? .unreadable
            }
        }
        work = task
        return task
    }
}
