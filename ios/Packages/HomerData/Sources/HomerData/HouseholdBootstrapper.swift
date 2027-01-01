import Foundation
import HomerDomain

/// Orchestrates "does a household already exist for this account" through to "this device has
/// a household id to sync" - Fix round 2 item 6 ("discovery never guesses"). Lives in HomerData,
/// not the app target, so this - unlike `AppEnvironment`, which has no test target of its own -
/// is directly testable with `InMemoryHouseholdDiscovery`/`InMemoryCloud`, the same way
/// `HouseholdSyncer` is.
///
/// A household is only ever created locally once discovery itself *succeeded* and reported
/// zero, never merely because it failed or timed out - on error or timeout this keeps retrying,
/// indefinitely, until either discovery resolves definitively or the caller gives up on waiting
/// by calling `startFreshOnThisDevice()` (the UI's escape hatch). Single-flight: a second
/// `bootstrap()` call while one is already running awaits that same attempt rather than starting
/// an independent one.
public final class HouseholdBootstrapper: @unchecked Sendable {
    public enum Status: Equatable, Sendable {
        case idle
        /// Discovery is checking, or failed/timed out and is about to retry.
        case looking
        /// More than one household exists for this account. Fix round 2 item 6: this persists
        /// beyond the `bootstrap()` call that found it - `currentStatus()` keeps reporting it
        /// until something external resolves it - so every screen that would otherwise say
        /// "still setting up" can show it too, not only the bootstrapping screen itself.
        case multipleHouseholdsFound([UUID])
        /// Ready to sync as this household - freshly created, locally adopted, discovered, or
        /// started fresh on this device (in which case it is also local-only-unconfirmed; see
        /// `HouseholdStore.isHouseholdLocalOnlyUnconfirmed`).
        case ready(householdId: UUID)
    }

    private let store: HouseholdStore
    private let keyStore: any HouseholdKeyStoring
    private let discovery: any HouseholdDiscovery
    private let timeoutSeconds: Double
    private let retryDelaySeconds: Double
    /// Fix round 1 item L2 (security review): the per-household cap `summaries(for:)` puts each
    /// `discovery.summarize` call under, so a household with a long history or a slow/stalled
    /// network degrades to "Details unavailable" instead of leaving the chooser's spinner
    /// running with no way out.
    private let summaryTimeoutSeconds: Double
    private let makeContext: @Sendable () -> CommandContext

    private let lock = NSLock()
    private var status: Status = .idle
    // Only short local decisions hold this lock. In particular a stalled
    // discovery never prevents an explicit offline start or a status read.
    private let decisions = NSLock()
    private var inFlight: Task<Status, Never>?
    /// Item 9 (correctness, not security): the most recent failure creating a household locally
    /// (key generation, or the append itself) - never swallowed with a bare `try?`, mirroring
    /// Fix round 1 item 9's existing rule for this exact step. Fix round 2 (N3, security
    /// re-review): also the most recent failure *wiping* a household in `adopt` - renamed from
    /// `lastCreateError` since it now covers both; either kind replaces whatever was here before
    /// it, mirroring how each one already only ever reported the most recent attempt.
    private var lastBootstrapError: (any Error)?

    private struct Lookup: Sendable {
        let id = UUID()
        let revision: UUID
        let choices: [UUID]
        let account: String?
    }

    /// An opaque, short-lived selection for the confirmation sheet. The
    /// account itself never enters SwiftUI, the event log or the move.
    public struct SyncChoice: Sendable, Equatable {
        fileprivate let id: UUID
    }
    private var accountRevision = UUID()
    private var offered: Lookup?
    private var displayed: [UUID: HouseholdSummary] = [:]
    private var permission: (choice: SyncChoice, scope: CloudScope, expires: ContinuousClock.Instant)?
    public var canChooseAccount: Bool { discovery is any AccountDiscovery }

    public init(
        store: HouseholdStore,
        keyStore: any HouseholdKeyStoring,
        discovery: any HouseholdDiscovery,
        timeoutSeconds: Double = 10,
        retryDelaySeconds: Double = 2,
        summaryTimeoutSeconds: Double = 10,
        makeContext: @escaping @Sendable () -> CommandContext,
    ) {
        self.store = store
        self.keyStore = keyStore
        self.discovery = discovery
        self.timeoutSeconds = timeoutSeconds
        self.retryDelaySeconds = retryDelaySeconds
        self.summaryTimeoutSeconds = summaryTimeoutSeconds
        self.makeContext = makeContext
    }

    /// The last status any `bootstrap()`/`startFreshOnThisDevice()` call settled on, without
    /// starting or waiting for anything - what a screen other than the bootstrapping one itself
    /// reads to decide whether to show "multiple households found" (item 6).
    /// Even a return to the same account cannot revive a discarded
    /// confirmation or a chooser from before the notification.
    public func accountChanged() {
        decisions.withLock {
            accountRevision = UUID()
            permission = nil
            offered = nil
            displayed.removeAll()
        }
    }

    public func currentStatus() -> Status { lock.withLock { status } }

    public var lastError: (any Error)? { lock.withLock { lastBootstrapError } }

    /// Ensures a household exists, discovering one that already exists for this account before
    /// creating a new one. Safe to call more than once, and from more than one place
    /// concurrently (single-flight).
    @discardableResult
    public func bootstrap() async -> Status {
        let attempt: Task<Status, Never>? = decisions.withLock {
            if let inFlight { return inFlight }
            do {
                let state = try store.launchState()
                if case .multipleHouseholdsFound = currentStatus() { return nil }
                if state == .empty, let selected = try store.selectedRestore() {
                    lock.withLock { lastBootstrapError = nil }
                    setStatus(.ready(householdId: selected.household))
                    return nil
                }
                if let id = state.id {
                    if canChooseAccount { try store.protectUnboundHousehold(id) }
                    lock.withLock { lastBootstrapError = nil }
                    setStatus(.ready(householdId: id))
                    return nil
                }
                // A chosen remote zone can still be waiting for its first
                // event. Retrying must keep that choice.
                if case .ready = currentStatus() { return nil }
            } catch {
                lock.withLock { lastBootstrapError = error }
                setStatus(.idle)
                return nil
            }
            setStatus(.looking)
            let task = Task { await self.discoverThenCreateIfNeeded() }
            inFlight = task
            return task
        }
        if let attempt { return await attempt.value }
        return currentStatus()
    }

    /// The UI's escape hatch (item 6): stop waiting on discovery and create a household on this
    /// device right now, flagged local-only (`HouseholdStore.markHouseholdLocalOnlyUnconfirmed`)
    /// so nothing uploads until the owner explicitly confirms it - it may yet turn out a
    /// household was there all along, once discovery stops erroring or timing out. Cancels
    /// whatever `bootstrap()` call is in flight; safe to call even if none is.
    @discardableResult
    public func startFreshOnThisDevice() async -> Status {
        decisions.withLock {
            // The button may have been visible just as discovery completed.
            // Never replace the selected zone, a chooser or a restored store.
            switch currentStatus() {
            case .multipleHouseholdsFound, .ready: return currentStatus()
            case .looking, .idle: break
            }
            inFlight?.cancel()
            inFlight = nil
            do {
                if let id = try store.launchState().id { return setStatus(.ready(householdId: id)) }
                if let selected = try store.selectedRestore() {
                    return setStatus(.ready(householdId: selected.household))
                }
            } catch {
                lock.withLock { lastBootstrapError = error }
                return setStatus(.idle)
            }
            guard let householdId = createHouseholdLocally(localOnly: true) else { return setStatus(.idle) }
            return setStatus(.ready(householdId: householdId))
        }
    }

    /// While the household is local-only and unconfirmed, checks whether discovery can now find
    /// a *different* household that was in iCloud all along - the start-fresh confirmation's own
    /// promise ("if a household from another device appears later, we'll ask which one to keep
    /// using", docs/briefs/testflight-document-sync-and-household-setup.md). `bootstrap()` itself
    /// can never catch this: it early-returns `.ready` the moment a local household row exists,
    /// without ever consulting `discovery` again, which is exactly right for the common case
    /// (every later launch) but would hide this one. A no-op, returning the unchanged current
    /// status, once there is no local-only-unconfirmed household to check for, or once discovery
    /// itself fails - this is a best-effort recheck, never a blocking retry loop the way the
    /// initial bootstrap is. Never merges and never deletes anything automatically: every id
    /// discovery found - this device's own local-only one *always* included, fix round 1 (M3,
    /// security review): a local-only household never uploads its own zone, so real discovery
    /// can never find it on its own; this device's own id is injected explicitly rather than
    /// relying on discovery to report it, which it never will - is surfaced, so the owner's
    /// choice still sees the complete picture.
    ///
    /// Fix round 1 (M3): skips surfacing the chooser again if the owner already chose "keep
    /// using this device's household" (`keepUsingLocalHousehold`) for this *exact* set of other
    /// ids - a genuinely different set (a new household appears, or one disappears) still
    /// surfaces.
    @discardableResult
    public func recheckForOtherHouseholdsIfLocalOnly() async -> Status {
        guard case let .localOnly(householdId)? = try? store.launchState(),
              let found = try? await lookup() else { return currentStatus() }
        return decisions.withLock {
            // The household may have been confirmed, switched, or erased
            // while this read-only check was awaiting an answer.
            guard (try? store.launchState()) == .localOnly(householdId),
                  currentStatus() == .ready(householdId: householdId) else { return currentStatus() }
            guard !Task.isCancelled, accountRevision == found.revision else { return currentStatus() }
            let others = Set(found.choices.filter { $0 != householdId })
            guard !others.isEmpty else { return currentStatus() }
            if let dismissed = try? store.dismissedOtherHouseholdIds(forLocalHouseholdId: householdId), dismissed == others {
                return currentStatus()
            }
            offered = found
            displayed.removeAll()
            permission = nil
            return setStatus(.multipleHouseholdsFound([householdId] + others.sorted { $0.uuidString < $1.uuidString }))
        }
    }

    /// The owner chose one of several discovered households (docs/briefs/testflight-document-
    /// sync-and-household-setup.md "choosing a household adopts it and syncs"). Fix round 1 (M3,
    /// security review): if this device currently has its own local-only, unconfirmed household
    /// - a genuinely different id from `householdId` - this is a real switch, not a merge: wipes
    /// that household *completely* (`HouseholdStore.wipeLocalHouseholdCompletely`) before
    /// adopting the chosen one, so nothing of it can ever upload into the chosen household's
    /// zone. A household that has already synced anything (not local-only) is never wiped this
    /// way - the check below is exactly `isHouseholdLocalOnlyUnconfirmed`, not merely "some
    /// household exists locally." The other discovered households are left untouched, in
    /// iCloud, exactly as the brief requires ("never merge, and never delete anything
    /// automatically") - nothing here ever touches them. The caller (`AppEnvironment.
    /// adoptHousehold`) is responsible for discarding any syncer bound to the wiped household and
    /// building a fresh one for `householdId` - this type owns no syncer of its own.
    ///
    /// Fix round 2 (N3, security re-review): fails closed. A wipe that throws - a partial
    /// failure, per `wipeLocalHouseholdCompletely`'s own doc comment - must never still be
    /// followed by switching to the newly-chosen household: this returns `currentStatus()`
    /// unchanged (never `.ready(householdId:)` for the household that was just rejected) and
    /// records the failure in `lastError`, exactly like a failed household creation already does.
    @discardableResult
    public func adopt(_ householdId: UUID, captureBlobStore: CaptureBlobStore, documentBlobStore: DocumentBlobStore) async -> Status {
        let previous = decisions.withLock { (offered, displayed[householdId], currentStatus()) }
        let scope: CloudScope?
        do {
            if canChooseAccount {
                guard let listing = previous.0, let account = listing.account,
                    listing.choices.contains(householdId), case .multipleHouseholdsFound(let ids) = previous.2,
                    ids.contains(householdId), let selected = CloudScope(householdId, account)
                else { throw HouseholdLaunch.Failure.changed }
                // The zone must still exist. A summary from a different account
                // or a changed destination cannot authorize removing a local copy.
                let current = try await lookup()
                guard current.account == account, current.choices.contains(householdId)
                else { throw HouseholdLaunch.Failure.changed }
                if case .localOnly = try store.launchState() {
                    guard let seen = previous.1, seen.createdAt != nil,
                        try await summary(of: householdId, account: account) == seen
                    else { throw HouseholdLaunch.Failure.changed }
                }
                scope = selected
            } else {
                scope = nil
            }
            try Task.checkCancellation()
        } catch {
            lock.withLock { lastBootstrapError = error }
            return currentStatus()
        }
        return decisions.withLock {
            do {
                try Task.checkCancellation()
                guard currentStatus() == previous.2, offered?.id == previous.0?.id else {
                    throw HouseholdLaunch.Failure.changed
                }
                let state = try store.launchState()
                if let local = state.id {
                    guard state == .localOnly(local), local != householdId else { throw HouseholdLaunch.Failure.changed }
                    try store.wipeLocalHouseholdCompletely(
                        householdId: local, captureBlobStore: captureBlobStore, documentBlobStore: documentBlobStore,
                        keyStore: keyStore, replacingWith: scope, requireLocalOnly: true
                    )
                } else if let scope {
                    try store.selectForRestore(scope)
                }
                inFlight?.cancel()
                inFlight = nil
                lock.withLock { lastBootstrapError = nil }
                return setStatus(.ready(householdId: householdId))
            } catch {
                lock.withLock { lastBootstrapError = error }
                return currentStatus()
            }
        }
    }

    public var hasPendingSwitch: Bool { (try? store.pendingSwitch()) != nil }

    /// Retry only the committed cleanup. No new selection, discovery or
    /// destructive action can be initiated by this button.
    @concurrent public func finishPendingSwitch(captures: CaptureBlobStore, documents: DocumentBlobStore) async throws -> Status {
        try decisions.withLock {
            guard let owner = try store.pendingSwitch() else { throw HouseholdLaunch.Failure.changed }
            try store.finishSwitch(from: owner, captures: captures, documents: documents, keys: keyStore)
            let selection = try store.selectedRestore()
            lock.withLock { lastBootstrapError = nil }
            if let selection { return setStatus(.ready(householdId: selection.household)) }
            return setStatus(.idle)
        }
    }

    /// The owner chose "keep using this device's household" (fix round 1, M3) over the other
    /// household ids the chooser just showed - records the decision
    /// (`HouseholdStore.recordDismissedOtherHouseholdIds`) so `recheckForOtherHouseholdsIfLocalOnly`
    /// doesn't surface the chooser again for this exact same set, and returns to `.ready` with
    /// this device's own household untouched. Never deletes or merges anything, the household
    /// stays local-only and unconfirmed exactly as it was - the brief's own "the local-only
    /// notice remains."
    @discardableResult
    public func keepUsingLocalHousehold(_ householdId: UUID, insteadOf otherIds: some Sequence<UUID>) -> Status {
        decisions.withLock {
            do {
                guard try store.launchState() == .localOnly(householdId) else { throw HouseholdLaunch.Failure.changed }
                try store.recordDismissedOtherHouseholdIds(Set(otherIds), forLocalHouseholdId: householdId)
                lock.withLock { lastBootstrapError = nil }
                return setStatus(.ready(householdId: householdId))
            } catch {
                lock.withLock { lastBootstrapError = error }
                return currentStatus()
            }
        }
    }

    /// Builds one `HouseholdChoice` per candidate id, for the "multiple households found"
    /// chooser - `HouseholdDiscovery.summarize` can throw (an unreadable CloudKit zone, or the
    /// fake's own `simulateUnreadableSummary`); caught here, per id, into `.unavailable` ("if
    /// reading one fails, show it with 'Details unavailable'") so one bad household never keeps
    /// every other one from showing. Order matches `householdIds`.
    ///
    /// Fix round 1 item L2 (security review): each call is also put under `summaryTimeoutSeconds`
    /// - a household with a long history, or a slow or stalled network, times out into the exact
    /// same `.unavailable` a genuine read failure already gets, rather than leaving the
    /// chooser's spinner running with no way out.
    public func summaries(for householdIds: [UUID]) async -> [HouseholdChoice] {
        let listing = decisions.withLock { offered }
        var choices: [HouseholdChoice] = []
        for id in householdIds {
            do {
                if canChooseAccount && listing?.choices.contains(id) != true { throw HouseholdLaunch.Failure.changed }
                let value = try await summary(of: id, account: listing?.account)
                try decisions.withLock {
                    guard offered?.id == listing?.id, !Task.isCancelled else { throw HouseholdLaunch.Failure.changed }
                    if listing != nil { displayed[id] = value }
                }
                choices.append(.summary(value))
            } catch {
                choices.append(.unavailable(householdId: id))
            }
        }
        return choices
    }

    /// Authorize only the account seen both before and after the
    /// confirmation dialog. The UI cannot supply an arbitrary account.
    public func prepareSync(_ householdId: UUID) async throws -> SyncChoice {
        let revision = decisions.withLock { accountRevision }
        let account = try await Self.withTimeout(seconds: timeoutSeconds) { try await self.account() }
        return try decisions.withLock {
            try Task.checkCancellation()
            guard revision == accountRevision, currentStatus() == .ready(householdId: householdId),
                try store.launchState() == .localOnly(householdId),
                let scope = CloudScope(householdId, account)
            else { throw HouseholdLaunch.Failure.changed }
            let choice = SyncChoice(id: UUID())
            permission = (choice, scope, ContinuousClock.now.advanced(by: .seconds(120)))
            return choice
        }
    }

    public func cancelSync(_ choice: SyncChoice) {
        decisions.withLock {
            if permission?.choice == choice { permission = nil }
        }
    }

    public func confirmSync(_ choice: SyncChoice, householdId: UUID) async throws {
        defer { cancelSync(choice) }
        let account = try await Self.withTimeout(seconds: timeoutSeconds) { try await self.account() }
        try decisions.withLock {
            try Task.checkCancellation()
            guard let request = permission, request.choice == choice,
                request.scope == CloudScope(householdId, account), request.expires > .now,
                currentStatus() == .ready(householdId: householdId)
            else { throw HouseholdLaunch.Failure.changed }
            permission = nil
            try store.confirmHouseholdForSync(householdId: householdId, account: request.scope.account)
        }
    }

    private func account() async throws -> String? {
        guard let source = discovery as? any AccountDiscovery else { return nil }
        let account = try await source.signedInAccount()
        guard CloudScope.valid(account) else { throw HouseholdLaunch.Failure.changed }
        return account
    }

    private func lookup() async throws -> Lookup {
        try await Self.withTimeout(seconds: timeoutSeconds) {
            let revision = self.decisions.withLock { self.accountRevision }
            let before = try await self.account()
            let ids = try await self.discovery.discoverExistingHouseholds()
            guard try await self.account() == before else { throw HouseholdLaunch.Failure.changed }
            try Task.checkCancellation()
            guard revision == self.decisions.withLock({ self.accountRevision }) else { throw HouseholdLaunch.Failure.changed }
            return Lookup(revision: revision, choices: ids, account: before)
        }
    }

    private func summary(of household: UUID, account: String?) async throws -> HouseholdSummary {
        try await Self.withTimeout(seconds: summaryTimeoutSeconds) {
            guard try await self.account() == account else { throw HouseholdLaunch.Failure.changed }
            let summary = try await self.discovery.summarize(householdId: household)
            guard summary.householdId == household, try await self.account() == account else {
                throw HouseholdLaunch.Failure.changed
            }
            try Task.checkCancellation()
            return summary
        }
    }

    private func discoverThenCreateIfNeeded() async -> Status {
        let result = await discoverWithRetryUntilDefinitive()
        return decisions.withLock {
            guard !Task.isCancelled, let result else { return currentStatus() }
            inFlight = nil
            guard accountRevision == result.revision else {
                lock.withLock { lastBootstrapError = HouseholdLaunch.Failure.changed }
                return setStatus(.idle)
            }
            lock.withLock { lastBootstrapError = nil }
            switch result.choices.count {
            case 0:
                guard let id = createHouseholdLocally(localOnly: false, account: result.account)
                else { return setStatus(.idle) }
                return setStatus(.ready(householdId: id))
            case 1:
                let id = result.choices[0]
                do {
                    if let scope = CloudScope(id, result.account) { try store.selectForRestore(scope) }
                    return setStatus(.ready(householdId: id))
                } catch {
                    lock.withLock { lastBootstrapError = error }
                    return setStatus(.idle)
                }
            default:
                offered = result
                displayed.removeAll()
                return setStatus(.multipleHouseholdsFound(result.choices))
            }
        }
    }

    private func discoverWithRetryUntilDefinitive() async -> Lookup? {
        while !Task.isCancelled {
            do { return try await lookup() } catch {
                guard !Task.isCancelled else { return nil }
                try? await Task.sleep(for: .seconds(retryDelaySeconds))
            }
        }
        return nil
    }

    private func createHouseholdLocally(localOnly: Bool, account: String? = nil) -> UUID? {
        do {
            let envelopes = try Commands.createHousehold(context: makeContext())
            let householdId = envelopes[0].householdId
            _ = try keyStore.keyCreatingIfNeeded(householdId: householdId)
            do {
                if try !store.appendHouseholdCreationIfNoneExists(envelopes, localOnly: localOnly, account: account) {
                    try keyStore.delete(householdId: householdId)
                    lock.withLock { lastBootstrapError = nil }
                    return try store.launchState().id
                }
            } catch {
                // This creation has a new random ID. Rollback leaves no
                // household referencing it, so discard its unused key too.
                try? keyStore.delete(householdId: householdId)
                throw error
            }
            lock.withLock { lastBootstrapError = nil }
            return householdId
        } catch {
            lock.withLock { lastBootstrapError = error }
            return nil
        }
    }

    @discardableResult
    private func setStatus(_ newStatus: Status) -> Status {
        if case .multipleHouseholdsFound = newStatus {
            permission = nil
        } else {
            if offered != nil { permission = nil }
            offered = nil
            displayed.removeAll()
        }
        lock.withLock { status = newStatus }
        return newStatus
    }

    private struct TimeoutError: Error {}

    private static func withTimeout<T: Sendable>(seconds: Double, operation: @escaping @Sendable () async throws -> T) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask { try await operation() }
            group.addTask {
                try await Task.sleep(for: .seconds(seconds))
                throw TimeoutError()
            }
            defer { group.cancelAll() }
            return try await group.next()!
        }
    }
}
