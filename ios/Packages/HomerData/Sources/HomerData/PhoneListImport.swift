import Foundation
import HomerDomain
import Observation

/// Temporary state for one list picker in the current move. An imported
/// list never enters the ordinary text editor or replaces a typed source.
@MainActor @Observable public final class PhoneListImport {
    public struct Selection: Identifiable, Hashable, Sendable {
        public let id = UUID()
        fileprivate let household, move: UUID
    }

    public private(set) var busy = false
    public private(set) var notice: PhoneListError?
    public private(set) var selection: Selection?
    public private(set) var review: RoomListReview?
    public var asking: Bool { file != nil }
    private var file: ProtectedRoomList?
    private var generation = UUID()
    @ObservationIgnored private var work: Task<Void, Never>?

    public init() {}

    public func pause() {
        generation = UUID()
        work?.cancel()
        work = nil
        busy = false
        if !asking && review == nil { selection = nil }
    }

    public func close() {
        pause()
        selection = nil
        review = nil
        file = nil
        notice = nil
    }

    public func changed(move: UUID, owner: UUID?) {
        guard let selection, selection.move != move || selection.household != owner else { return }
        close()
        notice = .changed
    }

    public func choose(on board: MoveBoard, owner: UUID?) -> Selection? {
        close()
        guard board.stage != .closed, board.move.householdId == owner else {
            notice = .changed
            return nil
        }
        let pick = Selection(household: board.move.householdId, move: board.move.id)
        selection = pick
        return pick
    }

    public func cancel(_ ticket: Selection, error: Bool = false) {
        guard ticket == selection else { return }
        close()
        if error { notice = .unavailable }
    }

    private nonisolated static func current(_ ticket: Selection, _ store: HouseholdStore) throws -> MoveBoard {
        guard let board = try? store.helperBoard(id: ticket.move, household: ticket.household),
            board.stage != .closed
        else { throw PhoneListError.changed }
        return board
    }

    private enum Result: Sendable {
        case ask(ProtectedRoomList)
        case show(RoomListReview)
    }

    @concurrent private static func read(_ url: URL, _ ticket: Selection, _ store: HouseholdStore) async throws
        -> Result
    {
        try Task.checkCancellation()
        _ = try current(ticket, store)
        let checked = try ProtectedRoomList(ProtectedRoomList.bytes(url))
        _ = try current(ticket, store)
        return .ask(checked)
    }

    @concurrent private static func open(
        _ file: ProtectedRoomList, _ password: String,
        _ ticket: Selection, _ store: HouseholdStore
    ) async throws -> Result {
        try Task.checkCancellation()
        _ = try current(ticket, store)
        let rows = try file.open(password)
        let board = try current(ticket, store)
        return .show(try RoomListReview(rows, on: board))
    }

    private func start(
        _ ticket: Selection, in store: HouseholdStore,
        operation: @escaping @Sendable () async throws -> Result
    ) -> Task<Void, Never>? {
        guard !busy, ticket == selection, review == nil else { return nil }
        let token = UUID()
        generation = token
        busy = true
        notice = nil
        let task = Task {
            defer {
                if token == self.generation {
                    self.busy = false
                    self.work = nil
                }
            }
            do {
                let outcome = try await operation()
                guard token == generation, ticket == selection, !Task.isCancelled else { return }
                guard (try? store.launchState().id) == ticket.household else { throw PhoneListError.changed }
                switch outcome {
                case .ask(let copy): file = copy
                case .show(let result):
                    file = nil
                    review = result
                }
            } catch {
                guard token == generation, !Task.isCancelled else { return }
                let issue = (error as? PhoneListError) ?? .format
                if issue != .unlock { close() }
                notice = issue
            }
        }
        work = task
        return task
    }

    @discardableResult public func read(_ url: URL, from ticket: Selection, in store: HouseholdStore) -> Task<
        Void, Never
    >? {
        guard file == nil else { return nil }
        return start(ticket, in: store) { try await Self.read(url, ticket, store) }
    }

    @discardableResult public func unlock(_ password: String, from ticket: Selection, in store: HouseholdStore) -> Task<
        Void, Never
    >? {
        guard let file else { return nil }
        return start(ticket, in: store) { try await Self.open(file, password, ticket, store) }
    }
}
