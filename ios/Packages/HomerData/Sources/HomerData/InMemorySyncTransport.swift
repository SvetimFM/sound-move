import Foundation
import HomerContracts
import HomerDomain

/// A fake "cloud" shared by several `InMemorySyncTransport` instances, each standing in for one
/// simulated device's connection to it - construct one `InMemoryCloud` per test "household
/// account" and hand it to one `InMemorySyncTransport` per simulated device
/// (docs/briefs/phase-1a-household-log-and-sync.md deliverable 3). All mutable state lives here,
/// guarded by a lock, which is what makes every `InMemorySyncTransport` sharing it safe to use
/// concurrently.
///
/// Fix round 2 item 0 ("make the fake honest"): every simulation knob below defaults to today's
/// unconditionally-succeeds behavior, so no existing test is affected unless it opts in.
public final class InMemoryCloud: @unchecked Sendable {
    private let lock = NSLock()
    private var recordsById: [UUID: EventEnvelope] = [:]
    private var order: [UUID] = []
    /// Ids physically deleted (`deleteEvents`). Deliberately *not* removed from `order` - `order`
    /// is indexed by every device's own `cursor`, so shrinking it would shift every later id to
    /// a different index and corrupt every cursor already past this point. `records(after:)`
    /// filters these out instead, so `order`'s indices never change.
    private var deletedIds: Set<UUID> = []
    private var lastIssuedRecordedAt: Date = .distantPast
    private let clock: @Sendable () -> Date

    private var blobsByCapture: [UUID: Data] = [:]
    private var blobsByDocument: [UUID: Data] = [:]
    private var householdKeysByHousehold: [UUID: Data] = [:]
    /// Fix round: an id whose `HouseholdDiscovery.summarize` call throws instead of answering,
    /// for exercising "If reading one fails, show it with 'Details unavailable'" (docs/briefs/
    /// testflight-document-sync-and-household-setup.md) without a real, unreadable CloudKit zone.
    private var householdIdsWithUnreadableSummary: Set<UUID> = []
    /// Fix round 1 item L2 (security review): an id whose `HouseholdDiscovery.summarize` call
    /// waits this long before resolving - for exercising "the chooser never hangs without a way
    /// out" (`HouseholdBootstrapper.summaries(for:)`'s own per-call timeout) without a real,
    /// slow/stalled CloudKit read.
    private var householdIdsWithSlowSummary: [UUID: Duration] = [:]
    /// `nil` (the default) means unlimited. Set with `setQuotaRemainingBytes` to simulate a full
    /// iCloud account for `uploadBlob` (docs/briefs/phase-1c-capture-and-encrypted-blobs.md
    /// "quotaExceeded keeps everything local").
    private var quotaRemainingBytes: Int?
    /// Fix round 2 item 0: an event id or capture id that is stuck - every upload attempt for it
    /// resolves the way `CKSyncEngine` would report a non-transient failure or an over-quota
    /// save, every pass, until a test clears it. Keyed by the id the upload is *for*, not by
    /// device: every simulated device shares one "cloud", so a stuck record is stuck for all of
    /// them, the same way a real record's save state is.
    private var simulatedRecordFailures: [UUID: SimulatedRecordFailure] = [:]
    /// Fix round 2 item 0: an id whose deletion request this fake "cloud" accepts but never
    /// confirms - `HouseholdSyncer.processPendingDeletions` must leave it queued for a retry
    /// rather than erroring loudly or quietly treating it as done.
    private var idsWhoseDeletionNeverConfirms: Set<UUID> = []
    private var simulatedDiscoveryDelay: Duration?
    private var simulatedDiscoveryFails = false
    /// Fix round 1 item 11: how many times `InMemoryHouseholdDiscovery.discoverExistingHouseholds`
    /// has actually been called - lets a test poll for "several genuine retry cycles have
    /// happened" (`waitUntil`) instead of guessing a fixed sleep is long enough for that to be
    /// true on whatever machine the test happens to run on.
    private var discoveryAttempts = 0

    public init(clock: @escaping @Sendable () -> Date = { Date() }) {
        self.clock = clock
    }

    /// Seeds `envelopes` directly, as if every one of them had already been uploaded and
    /// confirmed - the synchronous half of `InMemorySyncTransport.upload`'s own (already
    /// synchronous) logic, exposed so a caller that isn't itself a simulated device's transport
    /// can still build fixture state. Used by the app's DEBUG-only screenshot harness
    /// (`DebugLaunchSupport`, to make "multiple households found" reachable with no real iCloud
    /// account) and is just as reasonable for a test that wants to seed another household's
    /// history directly rather than through a second simulated device.
    public func seedForTesting(_ envelopes: [EventEnvelope]) {
        _ = upload(envelopes)
    }

    /// Test-only: how many envelopes this fake "cloud" holds for `householdId` right now - fix
    /// round 1 (M3, security review)'s own "nothing of A ever reached B's zone" check needs a
    /// before/after count, without needing the full envelopes themselves the way `summarize`'s
    /// own (`fileprivate`) `envelopes(forHousehold:)` does.
    public func envelopeCount(forHousehold householdId: UUID) -> Int {
        envelopes(forHousehold: householdId).count
    }

    public func setQuotaRemainingBytes(_ bytes: Int?) {
        lock.lock()
        defer { lock.unlock() }
        quotaRemainingBytes = bytes
    }

    /// Fix round 2 item 0: simulates `CKSyncEngine` reporting a non-transient failure or
    /// quota-exceeded for this id's every future save attempt, regardless of record type - an
    /// event id or a capture id (for its blob) both work. `nil` clears it.
    public func simulateRecordFailure(id: UUID, _ failure: SimulatedRecordFailure?) {
        lock.lock()
        defer { lock.unlock() }
        simulatedRecordFailures[id] = failure
    }

    /// Makes `InMemoryHouseholdDiscovery.summarize(householdId:)` throw for this id until a test
    /// calls this again with `false` - the fake's counterpart to a real household whose CloudKit
    /// zone can't be read.
    public func simulateUnreadableSummary(householdId: UUID, _ enabled: Bool = true) {
        lock.lock()
        defer { lock.unlock() }
        if enabled {
            householdIdsWithUnreadableSummary.insert(householdId)
        } else {
            householdIdsWithUnreadableSummary.remove(householdId)
        }
    }

    /// Fix round 1 item L2: makes `InMemoryHouseholdDiscovery.summarize(householdId:)` wait
    /// `delay` before resolving for this id - `nil` clears it. Pass a duration longer than
    /// `HouseholdBootstrapper`'s own `summaryTimeoutSeconds` to prove a slow household times out
    /// into `.unavailable` rather than hanging the chooser.
    public func simulateSlowSummary(householdId: UUID, _ delay: Duration?) {
        lock.lock()
        defer { lock.unlock() }
        householdIdsWithSlowSummary[householdId] = delay
    }

    /// Fix round 2 item 0: this id's deletion request is accepted but never confirmed -
    /// `deleteEvents`/`deleteBlob` report `.stillPending` for it every time, without actually
    /// removing the record, until a test calls this again with `false`.
    public func simulateDeletionNeverConfirms(id: UUID, _ enabled: Bool = true) {
        lock.lock()
        defer { lock.unlock() }
        if enabled {
            idsWhoseDeletionNeverConfirms.insert(id)
        } else {
            idsWhoseDeletionNeverConfirms.remove(id)
        }
    }

    /// Fix round 2 item 0: `HouseholdDiscovery.discoverExistingHouseholds` waits this long before
    /// resolving (or never returns, for a test that wants to prove a caller's own timeout fires -
    /// pass a duration longer than that timeout). `nil` (the default) resolves immediately.
    public func simulateSlowDiscovery(_ delay: Duration?) {
        lock.lock()
        defer { lock.unlock() }
        simulatedDiscoveryDelay = delay
    }

    /// Fix round 2 item 0: `HouseholdDiscovery.discoverExistingHouseholds` throws
    /// `SimulatedDiscoveryFailure` instead of answering, every call, until a test calls this
    /// again with `false`.
    public func simulateFailingDiscovery(_ fails: Bool) {
        lock.lock()
        defer { lock.unlock() }
        simulatedDiscoveryFails = fails
    }

    fileprivate func upload(_ envelopes: [EventEnvelope]) -> [EventEnvelope] {
        lock.lock()
        defer { lock.unlock() }
        return envelopes.compactMap { envelope -> EventEnvelope? in
            if simulatedRecordFailures[envelope.id] != nil { return nil }  // stuck: never confirmed.
            if let existing = recordsById[envelope.id] {
                return existing
            }
            let recordedAt = nextRecordedAt()
            let stored = envelope.withRecordedAt(recordedAt)
            recordsById[envelope.id] = stored
            order.append(envelope.id)
            return stored
        }
    }

    fileprivate func records(after cursor: Int) -> (envelopes: [EventEnvelope], cursor: Int) {
        lock.lock()
        defer { lock.unlock() }
        guard cursor < order.count else { return ([], order.count) }
        let ids = order[cursor...]
        // `compactMap`, not a force-unwrap: an id in this range may have been physically deleted
        // (its `recordsById` entry removed) since the caller's last call.
        return (ids.compactMap { recordsById[$0] }, order.count)
    }

    fileprivate func deleteEvents(ids: [UUID]) -> DeletionOutcome {
        lock.lock()
        defer { lock.unlock() }
        guard !ids.contains(where: { idsWhoseDeletionNeverConfirms.contains($0) }) else { return .stillPending }
        for id in ids {
            recordsById.removeValue(forKey: id)
            deletedIds.insert(id)
            simulatedRecordFailures.removeValue(forKey: id)  // item 1: a deleted id never lingers in a failure set.
        }
        return .confirmed
    }

    /// Fix round 1 item D11, tested with this fake transport: household ids this fake "account"
    /// already has at least one event for. A real private database answers "does a household
    /// already exist" by listing zones; this fake has no zone concept, but every envelope already
    /// carries its `householdId`, so scanning what's been uploaded answers the same question.
    fileprivate func knownHouseholdIds() -> Set<UUID> {
        lock.lock()
        defer { lock.unlock() }
        return Set(recordsById.values.map(\.householdId))
    }

    /// Every envelope ever uploaded for `householdId`, across every simulated device - what
    /// `InMemoryHouseholdDiscovery.summarize` feeds `HouseholdSummaryBuilder.build`, the same way
    /// a real `CloudKitHouseholdDiscovery` would feed it a zone's fetched `Event` records.
    fileprivate func envelopes(forHousehold householdId: UUID) -> [EventEnvelope] {
        lock.lock()
        defer { lock.unlock() }
        return recordsById.values.filter { $0.householdId == householdId }
    }

    fileprivate func summaryIsUnreadable(householdId: UUID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return householdIdsWithUnreadableSummary.contains(householdId)
    }

    fileprivate func summaryDelay(householdId: UUID) -> Duration? {
        lock.lock()
        defer { lock.unlock() }
        return householdIdsWithSlowSummary[householdId]
    }

    fileprivate func uploadBlob(captureId: UUID, data: Data) -> BlobUploadOutcome {
        lock.lock()
        defer { lock.unlock() }
        switch simulatedRecordFailures[captureId] {
        case .quotaExceeded:
            return .quotaExceeded
        case .nonTransient:
            // `SyncTransport.queueBlobUpload`: never thrown for a per-record outcome - a stuck
            // blob stays `.stillPending` forever, exactly like an unresolved real save.
            return .stillPending
        case nil:
            break
        }
        if let remaining = quotaRemainingBytes, data.count > remaining {
            return .quotaExceeded
        }
        if let remaining = quotaRemainingBytes {
            quotaRemainingBytes = remaining - data.count
        }
        blobsByCapture[captureId] = data
        return .uploaded
    }

    fileprivate func downloadBlob(captureId: UUID) -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return blobsByCapture[captureId]
    }

    fileprivate func deleteBlob(captureId: UUID) -> DeletionOutcome {
        lock.lock()
        defer { lock.unlock() }
        guard !idsWhoseDeletionNeverConfirms.contains(captureId) else { return .stillPending }
        blobsByCapture.removeValue(forKey: captureId)
        simulatedRecordFailures.removeValue(forKey: captureId)  // item 1: a deleted id never lingers in a failure set.
        return .confirmed
    }

    // --- document blobs (docs/briefs/testflight-document-sync-and-household-setup.md): the
    // three calls above, mirrored exactly for documents. The same `simulatedRecordFailures`,
    // `quotaRemainingBytes` and `idsWhoseDeletionNeverConfirms` are reused, keyed by documentId -
    // one fake "cloud account" has one quota and one set of stuck/never-confirmed ids regardless
    // of what kind of record they belong to, the same way a real iCloud account does. ------------

    fileprivate func uploadDocumentBlob(documentId: UUID, data: Data) -> BlobUploadOutcome {
        lock.lock()
        defer { lock.unlock() }
        switch simulatedRecordFailures[documentId] {
        case .quotaExceeded:
            return .quotaExceeded
        case .nonTransient:
            return .stillPending
        case nil:
            break
        }
        if let remaining = quotaRemainingBytes, data.count > remaining {
            return .quotaExceeded
        }
        if let remaining = quotaRemainingBytes {
            quotaRemainingBytes = remaining - data.count
        }
        blobsByDocument[documentId] = data
        return .uploaded
    }

    fileprivate func downloadDocumentBlob(documentId: UUID) -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return blobsByDocument[documentId]
    }

    fileprivate func deleteDocumentBlob(documentId: UUID) -> DeletionOutcome {
        lock.lock()
        defer { lock.unlock() }
        guard !idsWhoseDeletionNeverConfirms.contains(documentId) else { return .stillPending }
        blobsByDocument.removeValue(forKey: documentId)
        simulatedRecordFailures.removeValue(forKey: documentId)
        return .confirmed
    }

    /// A no-op if a key is already present: the key never changes once a household has one, so
    /// the first upload - whichever device gets there first - wins.
    fileprivate func uploadHouseholdKey(householdId: UUID, keyData: Data) {
        lock.lock()
        defer { lock.unlock() }
        if householdKeysByHousehold[householdId] == nil {
            householdKeysByHousehold[householdId] = keyData
        }
    }

    fileprivate func downloadHouseholdKey(householdId: UUID) -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return householdKeysByHousehold[householdId]
    }

    /// Test-only: forces this household's remote key to `keyData`, bypassing the normal
    /// "first upload wins" rule - simulates a key that has, somehow, already diverged
    /// remotely (Fix round 2 item 5's regression test: this should never happen for a genuine
    /// household, but is exactly what a real conflict - or a bug - looks like from a device
    /// that already has its own key).
    public func setHouseholdKeyForTesting(householdId: UUID, keyData: Data) {
        lock.lock()
        defer { lock.unlock() }
        householdKeysByHousehold[householdId] = keyData
    }

    fileprivate func hasSimulatedFailure(_ kind: SimulatedRecordFailure) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return simulatedRecordFailures.values.contains(kind)
    }

    fileprivate func discoveryDelay() -> Duration? {
        lock.lock()
        defer { lock.unlock() }
        return simulatedDiscoveryDelay
    }

    fileprivate func discoveryShouldFail() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return simulatedDiscoveryFails
    }

    fileprivate func recordDiscoveryAttempt() {
        lock.lock()
        defer { lock.unlock() }
        discoveryAttempts += 1
    }

    /// Fix round 1 item 11: lets a test poll on this instead of a fixed sleep.
    public func discoveryAttemptCount() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return discoveryAttempts
    }

    /// Ensures every issued `recordedAt` is strictly increasing, even if `clock()` returns the
    /// same instant twice in a row (likely, given test clocks and real clock resolution) - a
    /// real server's record creation times are likewise always distinguishable.
    private func nextRecordedAt() -> Date {
        let candidate = Swift.max(clock(), lastIssuedRecordedAt.addingTimeInterval(0.001))
        lastIssuedRecordedAt = candidate
        return candidate
    }
}

/// Fix round 2 item 0: the two ways `CKSyncEngine` can resolve a sent record other than success -
/// mirrored here so a test can make `InMemorySyncTransport` exhibit the same two failure shapes
/// `CloudKitSyncTransport` does, for any record type (an event, a blob, or the household key).
public enum SimulatedRecordFailure: Sendable, Equatable {
    case nonTransient
    case quotaExceeded
}

/// Thrown by `InMemoryHouseholdDiscovery.discoverExistingHouseholds` once a test calls
/// `InMemoryCloud.simulateFailingDiscovery(true)`.
public struct SimulatedDiscoveryFailure: Error, Equatable, Sendable {
    public init() {}
}

/// One simulated device's connection to a shared `InMemoryCloud`.
///
/// `@unchecked Sendable`: `cursor` and the simulation knobs below are mutable, guarded by
/// `stateLock`, not by the compiler.
public final class InMemorySyncTransport: SyncTransport, @unchecked Sendable {
    private let cloud: InMemoryCloud
    /// Fix round 2 (N1, security re-review): mirrors `CloudKitSyncTransport`'s own
    /// `householdId` - when set, this transport behaves like a transport genuinely scoped to one
    /// household's zone: `upload`/`queueBlobUpload`/`queueDocumentBlobUpload` drop anything for a
    /// *different* household rather than ever letting it reach the shared `InMemoryCloud`, and
    /// `downloadNewEnvelopes` only ever hands back this household's own events, even when
    /// `cloud` also holds another household's (several tests share one `InMemoryCloud` across
    /// more than one simulated "household account" - `multipleHouseholdsThenChooseThenSync`'s
    /// own doc comment). `nil` (the default) keeps every existing call site's behavior exactly
    /// as it was before this fix - unfiltered, matching how this fake behaved when it had no
    /// concept of household scoping at all.
    private let householdId: UUID?
    /// Rehearse a device with no further blob deliveries on its delta
    /// cursor. A deliberately requested original can still be fetched.
    private let blobDeltasConsumed: Bool
    private let stateLock = NSLock()
    private var cursor = 0
    private var version: UInt64 = 0
    /// Fix round 2 item 0: defaults to `.available`, matching this fake's only behavior before
    /// this fix round, so a test that never calls `simulateAvailability` is unaffected.
    private var simulatedAvailability: TransportAvailability = .available
    /// Fix round 2 item 0/7: defaults to `defaultAccountID` for every instance that doesn't call
    /// `simulateSignedInAccount` itself - so a multi-device test that never touches account
    /// simulation keeps behaving as "every simulated device is signed into the same account",
    /// matching this fake's behavior before this fix round.
    private var simulatedAccountID: String? = InMemorySyncTransport.defaultAccountID

    public static let defaultAccountID = "fake-account"

    public init(cloud: InMemoryCloud, householdId: UUID? = nil, blobDeltasConsumed: Bool = false) {
        self.blobDeltasConsumed = blobDeltasConsumed
        self.cloud = cloud
        self.householdId = householdId
    }

    public var availability: TransportAvailability { stateLock.withLock { simulatedAvailability } }

    /// Fix round 2 item 0: simulates this one simulated device's own account status changing -
    /// offline, a transient error, or back to normal - independent of every other device sharing
    /// the same `InMemoryCloud`.
    public func simulateAvailability(_ availability: TransportAvailability) {
        stateLock.withLock { simulatedAvailability = availability }
    }

    public var pendingRecordIssue: TransportAvailability? {
        get async {
            if cloud.hasSimulatedFailure(.quotaExceeded) { return .quotaExceeded }
            if cloud.hasSimulatedFailure(.nonTransient) { return .error }
            return nil
        }
    }

    public var currentAccountID: String? { stateLock.withLock { simulatedAccountID } }

    /// Fix round 2 item 0 (item 7's scenario): simulates this one device signing out (`nil`) or
    /// switching to a different Apple ID (any other string), independent of every other
    /// simulated device sharing the same `InMemoryCloud` - the same way two real devices can be
    /// signed into different accounts.
    public func simulateSignedInAccount(_ accountID: String?) {
        stateLock.withLock {
            if simulatedAccountID != accountID {
                version &+= 1
                cursor = 0
                simulatedAccountID = accountID
            }
        }
    }

    public func upload(_ envelopes: [EventEnvelope]) async throws -> [EventEnvelope] {
        // Fix round 2 (N1, security re-review): mirrors `CloudKitSyncTransport.upload`'s own
        // household-boundary check - dropped, never reaching the shared `InMemoryCloud` at all,
        // when this transport is scoped to a household (`householdId != nil`) and an envelope is
        // for a different one.
        guard let householdId else { return cloud.upload(envelopes) }
        let scoped = envelopes.filter { $0.householdId == householdId }
        guard !scoped.isEmpty else { return [] }
        return cloud.upload(scoped)
    }

    public func downloadNewEnvelopes() async throws -> [EventEnvelope] {
        // `NSLock.lock()`/`unlock()` are unavailable in async contexts (a lock must not be held
        // across a suspension point); `withLock` scopes each critical section to a synchronous
        // closure instead, which is fine to call from here since neither one awaits anything.
        let (myCursor, login) = stateLock.withLock { (cursor, version) }
        let (envelopes, newCursor) = cloud.records(after: myCursor)
        try stateLock.withLock {
            guard login == version else { throw CancellationError() }
            cursor = newCursor
        }
        // Fix round 2 (N1, security re-review): `CloudKitSyncTransport`'s own zone-scoped fetch,
        // mirrored here - a household-scoped transport only ever hands back its own household's
        // events, even when `cloud` also holds another one's (several tests deliberately share
        // one `InMemoryCloud` across more than one simulated "household account").
        guard let householdId else { return envelopes }
        return envelopes.filter { $0.householdId == householdId }
    }

    public func deleteEvents(ids: [UUID]) async throws -> DeletionOutcome {
        cloud.deleteEvents(ids: ids)
    }

    public func queueBlobUpload(_ upload: BlobUpload) async throws -> BlobUploadOutcome {
        // Fix round 2 (N1, security re-review): mirrors `CloudKitSyncTransport.queueBlobUpload`'s
        // own guard.
        if let householdId, upload.householdId != householdId { return .stillPending }
        let data = try Data(contentsOf: upload.fileURL)
        return cloud.uploadBlob(captureId: upload.captureId, data: data)
    }

    public func downloadBlob(captureId: UUID) async throws -> Data? {
        blobDeltasConsumed ? nil : cloud.downloadBlob(captureId: captureId)
    }

    public func queueBlobDeletion(captureId: UUID) async throws -> DeletionOutcome {
        cloud.deleteBlob(captureId: captureId)
    }

    public func queueHouseholdKeyUpload(_ upload: HouseholdKeyUpload) async throws {
        cloud.uploadHouseholdKey(householdId: upload.householdId, keyData: upload.keyData)
    }

    public func downloadHouseholdKey(householdId: UUID) async throws -> Data? {
        cloud.downloadHouseholdKey(householdId: householdId)
    }

    public func queueDocumentBlobUpload(_ upload: DocumentBlobUpload) async throws -> BlobUploadOutcome {
        // Fix round 2 (N1, security re-review): mirrors `queueBlobUpload`'s own guard.
        if let householdId, upload.householdId != householdId { return .stillPending }
        let data = try Data(contentsOf: upload.fileURL)
        return cloud.uploadDocumentBlob(documentId: upload.documentId, data: data)
    }

    public func downloadDocumentBlob(documentId: UUID) async throws -> Data? {
        blobDeltasConsumed ? nil : cloud.downloadDocumentBlob(documentId: documentId)
    }

    public func queueDocumentBlobDeletion(documentId: UUID) async throws -> DeletionOutcome {
        cloud.deleteDocumentBlob(documentId: documentId)
    }
}

extension InMemorySyncTransport: SessionTransport {
    var selectedHousehold: UUID? { householdId }
    var accountRevision: UInt64 { stateLock.withLock { version } }
    func deliveryFailed() { stateLock.withLock { cursor = 0 } }
}

/// Fix round 1 item D11: the fake transport's half of "second device joins the existing
/// household" - wraps the same `InMemoryCloud` a test's simulated devices already share.
public struct InMemoryHouseholdDiscovery: HouseholdDiscovery {
    private let cloud: InMemoryCloud

    public init(cloud: InMemoryCloud) {
        self.cloud = cloud
    }

    /// Fix round 2 item 0: honors `simulateSlowDiscovery`/`simulateFailingDiscovery`, so
    /// `HouseholdBootstrapper`'s "never guess" retry/timeout behavior (item 6) is testable
    /// against this fake, not just against the real, unverifiable-in-this-environment
    /// `CloudKitHouseholdDiscovery`.
    public func discoverExistingHouseholds() async throws -> [UUID] {
        cloud.recordDiscoveryAttempt()
        if let delay = cloud.discoveryDelay() {
            try await Task.sleep(for: delay)
        }
        if cloud.discoveryShouldFail() {
            throw SimulatedDiscoveryFailure()
        }
        return Array(cloud.knownHouseholdIds())
    }

    /// Feeds `HouseholdSummaryBuilder.build` every envelope this fake "cloud" has ever recorded
    /// for `householdId` - `CloudKitHouseholdDiscovery.summarize`'s fake counterpart. Throws
    /// `SimulatedUnreadableSummary` once a test calls `InMemoryCloud.simulateUnreadableSummary`.
    public func summarize(householdId: UUID) async throws -> HouseholdSummary {
        guard !cloud.summaryIsUnreadable(householdId: householdId) else { throw SimulatedUnreadableSummary() }
        if let delay = cloud.summaryDelay(householdId: householdId) {
            try await Task.sleep(for: delay)
        }
        return HouseholdSummaryBuilder.build(householdId: householdId, from: cloud.envelopes(forHousehold: householdId))
    }
}

/// Thrown by `InMemoryHouseholdDiscovery.summarize` once a test calls
/// `InMemoryCloud.simulateUnreadableSummary(householdId:)`.
public struct SimulatedUnreadableSummary: Error, Equatable, Sendable {
    public init() {}
}

extension InMemorySyncTransport: OriginalDownloading {
    var copyService: CopyService { .rehearsal }

    func fetchOriginal(_ request: OriginalRequest) async throws -> Data? {
        try Task.checkCancellation()
        guard householdId == nil || householdId == request.household, currentAccountID == request.account
        else { throw FileRecoveryError.account }
        guard availability == .available else { throw FileRecoveryError.unavailable }
        return request.document
            ? cloud.downloadDocumentBlob(documentId: request.subject)
            : cloud.downloadBlob(captureId: request.subject)
    }
}
