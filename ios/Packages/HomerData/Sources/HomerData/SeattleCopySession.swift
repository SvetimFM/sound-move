import Foundation
import HomerDomain
import Observation

/// A selection is scoped to the household at the time Files opened. No URL
/// or passphrase is stored in UI state here. Only a review has a decoded move.
@MainActor @Observable public final class SeattleCopySession {
    public struct Selection: Identifiable, Equatable, Sendable {
        public let id: UUID
        public let household: UUID
        fileprivate init(_ household: UUID) {
            self.id = UUID()
            self.household = household
        }
    }

    public struct Review: Sendable {
        public let household: UUID
        public let file: SeattleFile
        public let preview: SeattlePreview
        public let wasProtected: Bool

        fileprivate init(_ file: SeattleFile, _ selection: Selection, protected: Bool) {
            household = selection.household
            self.file = file
            preview = SeattlePreview(file)
            wasProtected = protected
        }
    }

    public private(set) var sheet: Selection?
    public private(set) var review: Review?
    public private(set) var notice: String?
    public private(set) var busy = false
    @ObservationIgnored private var picker: Selection?
    @ObservationIgnored private var locked: SeattleCopyReader?
    @ObservationIgnored private var job: Task<Void, Never>?
    @ObservationIgnored private var generation = UUID()

    public init() {}

    private func stop() {
        generation = UUID()
        job?.cancel()
        job = nil
        busy = false
    }

    public func close() {
        stop()
        picker = nil
        locked = nil
        sheet = nil
        review = nil
        notice = nil
    }

    public func pauseUnlock() {
        guard sheet != nil, locked != nil else { return }
        stop()
        notice = nil
    }

    public func changed(to id: UUID?) {
        if let selected = sheet ?? picker, selected.household != id { fail(SeattleFileError.account) }
    }

    public func choose(in store: HouseholdStore) -> Selection? {
        close()
        guard let household = try? store.launchState().id else {
            fail(SeattleFileError.account)
            return nil
        }
        let value = Selection(household)
        picker = value
        return value
    }

    public func failedPicker(_ selection: Selection, error: Error) {
        guard selection == picker else { return }
        if (error as? CocoaError)?.code == .userCancelled { close() } else { fail(SeattleCopyError.unavailable) }
    }

    private func fail(_ error: Error) {
        if sheet == nil || (error as? SeattleFileError) == .account { close() }
        notice =
            (error as? SeattleCopyError)?.errorDescription
            ?? (error as? PhoneListError)?.errorDescription
            ?? (error as? SeattleFileError)?.errorDescription
            ?? SeattleCopyError.unavailable.errorDescription
    }

    private func launch(
        _ selected: Selection, in store: HouseholdStore,
        operation: @escaping @Sendable () async throws -> ResultOfRead
    ) -> Task<Void, Never>? {
        guard (try? store.launchState().id) == selected.household else {
            fail(SeattleFileError.account)
            return nil
        }
        stop()
        let token = generation
        notice = nil
        busy = true
        let task = Task {
            defer {
                if token == generation {
                    job = nil
                    busy = false
                }
            }
            do {
                let result = try await operation()
                guard token == generation, !Task.isCancelled else { return }
                guard (try? store.launchState().id) == selected.household else { throw SeattleFileError.account }
                switch result {
                case .locked(let reader): locked = reader
                case .review(let value):
                    locked = nil
                    review = value
                }
                picker = nil
                sheet = selected
            } catch {
                guard token == generation, !Task.isCancelled else { return }
                fail((try? store.launchState().id) == selected.household ? error : SeattleFileError.account)
            }
        }
        job = task
        return task
    }

    private enum ResultOfRead: Sendable {
        case locked(SeattleCopyReader)
        case review(Review)
    }

    @concurrent private static func read(
        _ load: @Sendable () async throws -> SeattleCopyReader,
        _ selection: Selection
    ) async throws -> ResultOfRead {
        try Task.checkCancellation()
        let reader = try await load()
        try Task.checkCancellation()
        guard let file = reader.plain else { return .locked(reader) }
        return .review(Review(file, selection, protected: false))
    }

    @discardableResult func read(
        _ selection: Selection, in store: HouseholdStore,
        load: @escaping @Sendable () async throws -> SeattleCopyReader
    ) -> Task<Void, Never>? {
        guard selection == picker, !busy else { return nil }
        return launch(selection, in: store) { try await Self.read(load, selection) }
    }

    @discardableResult public func read(_ url: URL, from selection: Selection, in store: HouseholdStore) -> Task<
        Void, Never
    >? {
        read(selection, in: store) { try SeattleCopyReader(url) }
    }

    @concurrent private static func prepare(
        _ password: String, _ copy: SeattleCopyReader,
        _ selection: Selection
    ) async throws -> ResultOfRead {
        let file = try copy.unlock(password)
        try Task.checkCancellation()
        return .review(Review(file, selection, protected: true))
    }

    @discardableResult public func unlock(
        _ password: String, for selection: Selection,
        in store: HouseholdStore
    ) -> Task<Void, Never>? {
        guard !busy, selection == sheet, let locked, review == nil else { return nil }
        return launch(selection, in: store) { try await Self.prepare(password, locked, selection) }
    }
}
