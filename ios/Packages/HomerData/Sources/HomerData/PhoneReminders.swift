import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Observation

struct PhoneOptIn: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "phoneReminders"
    let moveId: String
    let householdId: String
    let service: Bool
    let warranty: Bool
    let timeline: Bool

    var options: PhoneReminderOptions { .init(service: service, warranty: warranty, timeline: timeline) }

    init(moveID: UUID, household: UUID, options: PhoneReminderOptions) {
        moveId = moveID.uuidString
        householdId = household.uuidString
        service = options.service
        warranty = options.warranty
        timeline = options.timeline
    }
}

public enum PhoneReminderError: LocalizedError, Equatable {
    case changed, permission, unavailable

    public var errorDescription: String? {
        switch self {
        case .changed: "This household or its reminder settings changed. Reopen the current move."
        case .permission: "Reminders need permission in iPhone Settings. Your timeline is still available."
        case .unavailable: "Reminders are unavailable. Check the timeline for your next dates."
        }
    }
}

public enum PhoneAuthorization: Equatable, Sendable {
    case notDetermined, enabled, quiet, denied, unavailable
    public var allowed: Bool { self == .enabled || self == .quiet }
}

/// This interface is deliberately limited to nonrepeating generic notices.
/// A task label, contact, key, location or private note cannot be scheduled.
@MainActor public protocol PhoneReminderCenter: AnyObject {
    func permission() async -> PhoneAuthorization
    func askPermission() async throws
    func pendingIDs() async -> Set<String>
    func deliveredIDs() async -> Set<String>
    func cancel(_ pending: Set<String>)
    func dismiss(_ delivered: Set<String>)
    func schedule(_ notice: PhoneNotice) async throws
}

public struct PhoneReminderLedger: Equatable, Sendable {
    public let household: UUID
    public internal(set) var preferences: [UUID: PhoneReminderOptions] = [:]
    public internal(set) var sources: [UUID: PhoneReminderDates] = [:]
    public var days: Set<CalendarDate> { sources.values.reduce(into: Set()) { $0.formUnion($1.days) } }
    public func options(for move: UUID) -> PhoneReminderOptions { preferences[move] ?? .init() }
}

public struct PhoneReminderReport: Equatable, Sendable {
    public let permission: PhoneAuthorization
    public let scheduled: Int
    public let deferred: Int
    public let needsRetry: Bool
}

/// One serialized writer for the system notification center across all
/// windows, households and moves. A noncooperative system callback can
/// neither authorize a different household nor overwrite a newer plan.
@MainActor @Observable public final class PhoneReminders {
    private let store: HouseholdStore
    private let center: any PhoneReminderCenter
    private let now: () -> Date
    private let zone: () -> TimeZone
    public private(set) var household: UUID?
    public private(set) var source: PhoneReminderLedger?
    public private(set) var report: PhoneReminderReport?
    public private(set) var updating = false
    public private(set) var readFailed = false
    @ObservationIgnored private var session = UUID()
    @ObservationIgnored private var decisions: [UUID: UUID] = [:]
    @ObservationIgnored private var revision = UUID()
    @ObservationIgnored private var streamID = UUID()
    @ObservationIgnored private var observation: Task<Void, Never>?
    @ObservationIgnored private var writer: Task<Void, Never>?

    public init(store: HouseholdStore, center: any PhoneReminderCenter, now: @escaping () -> Date = { Date() },
                zone: @escaping () -> TimeZone = { TimeZone.current }) {
        self.store = store
        self.center = center
        self.now = now
        self.zone = zone
    }

    deinit { observation?.cancel() }

    public func monitor(_ id: UUID?) {
        if household != id {
            session = UUID()
            decisions.removeAll()
            source = nil
            report = nil
            household = id
        }
        refresh()
    }

    /// Recheck system permission and local time on foreground or a clock
    /// change. This route never asks the system for authorization.
    public func refresh() {
        let streamID = UUID()
        self.streamID = streamID
        observation?.cancel()
        revision = UUID()
        readFailed = false
        guard let household else {
            replace(nil)
            return
        }
        updating = true
        observation = Task { [weak self, store] in
            do {
                for try await ledger in store.observePhoneReminders(household: household) {
                    guard !Task.isCancelled, let self, self.streamID == streamID else { return }
                    self.replace(ledger)
                }
            } catch {
                guard !Task.isCancelled, let self, self.streamID == streamID else { return }
                self.readFailed = true
                self.replace(nil)
            }
        }
    }

    /// Only the user's explicit Save button enters this path. Turning
    /// everything off must work even with revoked or missing permission.
    public func save(_ options: PhoneReminderOptions, for moveID: UUID, household: UUID,
                     expected: PhoneReminderOptions) async throws {
        guard self.household == household, source?.household == household,
              source?.options(for: moveID) == expected else { throw PhoneReminderError.changed }
        let original = session, token = UUID()
        decisions[moveID] = token
        defer { if decisions[moveID] == token { decisions.removeValue(forKey: moveID) } }

        func checkScope() throws {
            try Task.checkCancellation()
            guard self.session == original, self.household == household,
                  self.decisions[moveID] == token else { throw PhoneReminderError.changed }
        }
        if options.active {
            var current = await center.permission()
            try checkScope()
            if current == .notDetermined {
                do { try await center.askPermission() }
                catch { throw PhoneReminderError.unavailable }
                try checkScope()
                current = await center.permission()
                try checkScope()
            }
            guard current.allowed else {
                refresh()
                throw current == .unavailable ? PhoneReminderError.unavailable : PhoneReminderError.permission
            }
        }
        try checkScope()
        try store.setPhoneReminders(options, for: moveID, household: household, expected: expected)
        refresh()
    }

    private func replace(_ ledger: PhoneReminderLedger?) {
        source = ledger
        updating = true
        let old = writer, ticket = UUID()
        revision = ticket
        writer = Task { [weak self] in
            await old?.value
            guard let self, self.revision == ticket else { return }
            guard let result = await self.reconcile(ledger, ticket: ticket), self.revision == ticket else { return }
            self.report = result
            self.updating = false
        }
    }

    private func reconcile(_ ledger: PhoneReminderLedger?, ticket: UUID) async -> PhoneReminderReport? {
        let permission = await center.permission()
        guard revision == ticket else { return nil }
        let pending = await center.pendingIDs()
        let delivered = await center.deliveredIDs()
        guard revision == ticket else { return nil }
        let managed = pending.filter { $0.hasPrefix(PhoneNotice.prefix) }
        let old = delivered.filter { $0.hasPrefix(PhoneNotice.prefix) }
        if !old.isEmpty { center.dismiss(old) }
        let plan = ledger.map {
            PhoneReminderPlan(days: $0.days, household: $0.household, now: now(), zone: zone(),
                              otherPending: pending.count - managed.count)
        }
        let wanted = permission.allowed ? plan?.next ?? [] : []
        let ids = Set(wanted.map(\.id))
        let removed = managed.subtracting(ids)
        if !removed.isEmpty { center.cancel(removed) }
        var failed = false
        for notice in wanted where !managed.contains(notice.id) {
            guard revision == ticket else { return nil }
            do { try await center.schedule(notice) }
            catch { failed = true }
            guard revision == ticket else {
                // A save or account switch raced a noncancellable add.
                // The next queued pass is the only writer that can replace it.
                center.cancel([notice.id])
                return nil
            }
        }
        let actual = await center.pendingIDs().filter { $0.hasPrefix(PhoneNotice.prefix) }
        guard revision == ticket else { return nil }
        return .init(permission: permission, scheduled: ids.intersection(actual).count, deferred: plan?.deferred ?? 0,
                     needsRetry: failed || actual != ids)
    }
}
