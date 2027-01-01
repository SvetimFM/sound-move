import CryptoKit
import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

/// A discovery whose answer and failure mode the test controls directly, and that counts how
/// many times it was actually called - what `bootstrapIsSingleFlight` needs that
/// `InMemoryHouseholdDiscovery` (which answers from shared state, not a per-call script) can't
/// easily give.
private final class ScriptedHouseholdDiscovery: HouseholdDiscovery, @unchecked Sendable {
    private let lock = NSLock()
    private var _callCount = 0
    private var resultsByCall: [Result<[UUID], any Error>]
    private let fallback: Result<[UUID], any Error>

    init(_ results: [Result<[UUID], any Error>], thenRepeat fallback: Result<[UUID], any Error>) {
        resultsByCall = results
        self.fallback = fallback
    }

    var callCount: Int { lock.withLock { _callCount } }

    func discoverExistingHouseholds() async throws -> [UUID] {
        // Found incidentally while verifying fix round 1 item 11's stability fix:
        // `bootstrapIsSingleFlight` below was itself flaky (reliably so, not just
        // occasionally) without a real suspension point here - this scripted fake resolved so
        // fast that, under load, the scheduler could run `bootstrap()`'s *entire* first call
        // (acquire the single-flight slot, run discovery, release it) before ever giving its
        // sibling `async let` task a chance to run at all, so the second call legitimately found
        // nothing in flight and started its own attempt. A real `await` point - even a tiny one -
        // gives the scheduler a chance to interleave the two tasks, which is what that test needs
        // to actually exercise the single-flight path it's testing, rather than racing against it.
        try await Task.sleep(for: .milliseconds(10))
        let result = lock.withLock {
            _callCount += 1
            return resultsByCall.isEmpty ? fallback : resultsByCall.removeFirst()
        }
        return try result.get()
    }

    /// Never exercised by any test in this file (none of them reaches "multiple households
    /// found") - a real implementation is still required to satisfy the protocol.
    func summarize(householdId: UUID) async throws -> HouseholdSummary { throw ScriptedFailure() }
}

private struct ScriptedFailure: Error {}

private func makeBootstrapper(
    discovery: any HouseholdDiscovery, timeoutSeconds: Double = 5, retryDelaySeconds: Double = 0.01,
) throws -> (bootstrapper: HouseholdBootstrapper, store: HouseholdStore) {
    let store = try HouseholdStore()
    let keyStore = InMemoryHouseholdKeyStore()
    let deviceId = UUID()
    let hlcGen = HLCGenerator()
    let bootstrapper = HouseholdBootstrapper(
        store: store, keyStore: keyStore, discovery: discovery,
        timeoutSeconds: timeoutSeconds, retryDelaySeconds: retryDelaySeconds,
        makeContext: { CommandContext(deviceId: deviceId, hlc: hlcGen.now()) },
    )
    return (bootstrapper, store)
}

@Test func bootstrapCreatesAHouseholdWhenDiscoverySucceedsWithZero() async throws {
    let (bootstrapper, store) = try makeBootstrapper(discovery: ScriptedHouseholdDiscovery([], thenRepeat: .success([])))

    let status = await bootstrapper.bootstrap()

    guard case .ready(let householdId) = status else {
        Issue.record("expected .ready, got \(status)")
        return
    }
    #expect(try store.household()?.id == householdId)
    #expect(try !store.isHouseholdLocalOnlyUnconfirmed(householdId: householdId))
}

@Test func bootstrapAdoptsTheOneHouseholdDiscoveryFinds() async throws {
    let existingId = UUID()
    let (bootstrapper, store) = try makeBootstrapper(discovery: ScriptedHouseholdDiscovery([], thenRepeat: .success([existingId])))

    let status = await bootstrapper.bootstrap()

    #expect(status == .ready(householdId: existingId))
    // Adopting is just returning the id - no local history exists until a sync pass downloads
    // it, so nothing is created here.
    #expect(try store.household() == nil)
}

@Test func bootstrapReportsMultipleHouseholdsFound() async throws {
    let idA = UUID()
    let idB = UUID()
    let (bootstrapper, _) = try makeBootstrapper(discovery: ScriptedHouseholdDiscovery([], thenRepeat: .success([idA, idB])))

    let status = await bootstrapper.bootstrap()

    #expect(status == .multipleHouseholdsFound([idA, idB]) || status == .multipleHouseholdsFound([idB, idA]))
    #expect(bootstrapper.currentStatus() == status)  // Fix round 2 item 6: persists beyond the call itself.
}

/// Fix round 2 item 6 ("discovery never guesses"): a household is only ever created once
/// discovery itself *succeeds* and reports zero - never merely because it failed. This fails on
/// a bootstrapper with no retry loop at all, which is what existed before this fix round.
@Test func bootstrapRetriesOnFailureRatherThanGuessingZeroHouseholds() async throws {
    let existingId = UUID()
    let discovery = ScriptedHouseholdDiscovery(
        [.failure(ScriptedFailure()), .failure(ScriptedFailure())], thenRepeat: .success([existingId]),
    )
    let (bootstrapper, store) = try makeBootstrapper(discovery: discovery, retryDelaySeconds: 0.01)

    let status = await bootstrapper.bootstrap()

    #expect(status == .ready(householdId: existingId))
    #expect(discovery.callCount == 3)  // two failures, then the real answer - never gave up and guessed zero.
    #expect(try store.household() == nil)  // adopted, not created - proves it never took the "zero" path.
}

/// Same guarantee for a timeout specifically (discovery that never resolves on its own).
///
/// Fix round 1 item 11: a bounded poll (`waitUntil`) replaces the previous fixed 200ms sleep
/// before the first check. A fixed sleep risked two different failures on a slow/contended
/// runner: too few retry cycles elapsing to mean anything (the thing this test exists to prove),
/// or - rarer, but still a real race - the check landing before the bootstrapper's `setStatus
/// (.looking)` had even run. Polling for several genuine `discoverExistingHouseholds` calls
/// (not just elapsed wall-clock time) directly verifies multiple real timeout-and-retry cycles
/// happened, bounded at 2s so a genuine regression still fails relatively promptly.
@Test func bootstrapRetriesOnTimeoutRatherThanGuessingZeroHouseholds() async throws {
    let cloud = InMemoryCloud()
    cloud.simulateSlowDiscovery(.seconds(100))  // far longer than the bootstrapper's own timeout below.
    let discovery = InMemoryHouseholdDiscovery(cloud: cloud)
    let (bootstrapper, store) = try makeBootstrapper(discovery: discovery, timeoutSeconds: 0.05, retryDelaySeconds: 0.01)

    let task = Task { await bootstrapper.bootstrap() }
    await waitUntil(timeout: .seconds(2)) { cloud.discoveryAttemptCount() >= 3 }
    #expect(cloud.discoveryAttemptCount() >= 3)  // several genuine retry cycles actually happened.
    #expect(bootstrapper.currentStatus() == .looking)  // still retrying - never fell through to "create one".
    #expect(try store.household() == nil)

    cloud.simulateSlowDiscovery(nil)  // let it resolve now.
    let status = await task.value
    guard case .ready = status else {
        Issue.record("expected .ready once discovery stopped timing out, got \(status)")
        return
    }
}

/// The UI's escape hatch: stops waiting and creates a household right now, flagged local-only
/// so nothing uploads until the owner confirms it.
@Test func startFreshOnThisDeviceCancelsTheWaitAndCreatesALocalOnlyHousehold() async throws {
    let cloud = InMemoryCloud()
    cloud.simulateFailingDiscovery(true)
    let discovery = InMemoryHouseholdDiscovery(cloud: cloud)
    let (bootstrapper, store) = try makeBootstrapper(discovery: discovery, retryDelaySeconds: 0.01)

    let task = Task { await bootstrapper.bootstrap() }
    // Fix round 1 item 11: a bounded poll in place of a fixed 50ms sleep - waits only as long as
    // it actually takes to start retrying, up to 2s, rather than guessing a delay that might be
    // too short on a slow or contended runner.
    await waitUntil(timeout: .seconds(2)) { bootstrapper.currentStatus() == .looking }
    #expect(bootstrapper.currentStatus() == .looking)

    let freshStatus = await bootstrapper.startFreshOnThisDevice()

    guard case .ready(let householdId) = freshStatus else {
        Issue.record("expected .ready, got \(freshStatus)")
        return
    }
    #expect(try store.household()?.id == householdId)
    #expect(try store.isHouseholdLocalOnlyUnconfirmed(householdId: householdId))

    _ = await task.value  // the cancelled original call must still settle without hanging the test.
}

/// A second `bootstrap()` call while one is already in flight awaits that same attempt rather
/// than starting an independent, concurrent lookup.
@Test func bootstrapIsSingleFlight() async throws {
    let existingId = UUID()
    let discovery = ScriptedHouseholdDiscovery([], thenRepeat: .success([existingId]))
    let (bootstrapper, _) = try makeBootstrapper(discovery: discovery)

    async let first = bootstrapper.bootstrap()
    async let second = bootstrapper.bootstrap()
    let (statusA, statusB) = await (first, second)

    #expect(statusA == .ready(householdId: existingId))
    #expect(statusB == .ready(householdId: existingId))
    #expect(discovery.callCount == 1)
}

// --- "multiple households found" chooser (docs/briefs/testflight-document-sync-and-household-
// setup.md): tested with the real fakes, `InMemoryHouseholdDiscovery`/`InMemoryCloud`, as the
// brief asks - not `ScriptedHouseholdDiscovery` above, which only `bootstrapIsSingleFlight`
// specifically needs. --------------------------------------------------------------------------

/// Creates and syncs a household on its own fresh store/syncer pair sharing `cloud` - a stand-in
/// for "another device already has a household in this iCloud account". The syncer's transport
/// is scoped to exactly this new household id (fix round 2, N1, security re-review: mirrors
/// `CloudKitSyncTransport`'s own per-zone scoping) - without this, a fresh store's very first
/// sync pass downloads *everything* `cloud` has ever held, including another household this
/// same test already created and synced via an earlier call to this helper, which would corrupt
/// this household's own store with a different one's rows.
private func createAndSyncAHousehold(cloud: InMemoryCloud) async throws -> UUID {
    let store = try HouseholdStore()
    let created = try Commands.createHousehold(context: CommandContext(deviceId: UUID(), hlc: HLC(millis: 1, counter: 0)))
    let householdId = created[0].householdId
    let syncer = HouseholdSyncer(
        store: store, transport: InMemorySyncTransport(cloud: cloud, householdId: householdId), keyStore: InMemoryHouseholdKeyStore(),
        blobStore: try makeTestBlobStore(), documentBlobStore: try makeTestDocumentBlobStore(),
    )
    try store.append(created)
    try await syncer.syncOnce()
    return householdId
}

/// "Start fresh" followed by discovery of another household (exit criteria): the owner starts
/// fresh while discovery hasn't resolved; later, a genuinely different household - one that was
/// in iCloud all along - becomes discoverable, and `recheckForOtherHouseholdsIfLocalOnly` must
/// surface it rather than silently staying "ready" forever (`bootstrap()` itself never would,
/// since it early-returns once a local household row exists). Fix round 1 (M3, security
/// review): the surfaced set always includes this device's own local-only id too, labeled "This
/// device" by the chooser - never left for discovery to guess, which it never would (a
/// local-only household never uploads its own zone).
@Test func startFreshThenLaterDiscoveryOfAnotherHouseholdSurfacesAsMultipleHouseholdsFound() async throws {
    let cloud = InMemoryCloud()
    let (bootstrapper, store) = try makeBootstrapper(discovery: InMemoryHouseholdDiscovery(cloud: cloud))

    let freshStatus = await bootstrapper.startFreshOnThisDevice()
    guard case .ready(let localHouseholdId) = freshStatus else {
        Issue.record("expected .ready, got \(freshStatus)")
        return
    }
    #expect(try store.isHouseholdLocalOnlyUnconfirmed(householdId: localHouseholdId))

    // Nothing else exists yet - rechecking is a no-op.
    let unchanged = await bootstrapper.recheckForOtherHouseholdsIfLocalOnly()
    #expect(unchanged == .ready(householdId: localHouseholdId))

    // A household from another device appears - genuinely in iCloud, not this device's own
    // local-only one (which never uploads anything while unconfirmed).
    let otherHouseholdId = try await createAndSyncAHousehold(cloud: cloud)

    let afterRecheck = await bootstrapper.recheckForOtherHouseholdsIfLocalOnly()
    guard case .multipleHouseholdsFound(let ids) = afterRecheck else {
        Issue.record("expected .multipleHouseholdsFound, got \(afterRecheck)")
        return
    }
    #expect(Set(ids) == Set([localHouseholdId, otherHouseholdId]))
    #expect(bootstrapper.currentStatus() == afterRecheck)
    // Never merges, never deletes: the local-only household is still right there, untouched.
    #expect(try store.household()?.id == localHouseholdId)
}

/// Multiple households, then choose, then sync (exit criteria): discovery finds two genuinely
/// different households; `summaries(for:)` describes both; `adopt` picks one, and a normal sync
/// pass afterward pulls that household's full history onto this device - the other household is
/// left completely untouched, in iCloud, exactly as the brief requires.
@Test func multipleHouseholdsThenChooseThenSync() async throws {
    let cloud = InMemoryCloud()
    let householdA = try await createAndSyncAHousehold(cloud: cloud)
    let householdB = try await createAndSyncAHousehold(cloud: cloud)

    let (bootstrapper, store) = try makeBootstrapper(discovery: InMemoryHouseholdDiscovery(cloud: cloud))
    let status = await bootstrapper.bootstrap()
    guard case .multipleHouseholdsFound(let ids) = status else {
        Issue.record("expected .multipleHouseholdsFound, got \(status)")
        return
    }
    #expect(Set(ids) == Set([householdA, householdB]))

    let choices = await bootstrapper.summaries(for: ids)
    #expect(choices.count == 2)
    #expect(Set(choices.map(\.householdId)) == Set([householdA, householdB]))
    for choice in choices {
        guard case .summary(let summary) = choice else {
            Issue.record("expected every choice to be readable, got \(choice)")
            continue
        }
        #expect(summary.createdAt != nil)
    }

    let adopted = await bootstrapper.adopt(householdA, captureBlobStore: try makeTestBlobStore(), documentBlobStore: try makeTestDocumentBlobStore())
    #expect(adopted == .ready(householdId: householdA))
    #expect(try store.household() == nil)  // adopting never creates anything locally by itself

    // Fix round 2 (N1, security re-review): scoped to `householdA` - without this, a fresh
    // store's first sync pass would also download householdB's rows from the same shared
    // `cloud`, defeating "only the chosen household landed locally" below.
    let syncer = HouseholdSyncer(
        store: store, transport: InMemorySyncTransport(cloud: cloud, householdId: householdA), keyStore: InMemoryHouseholdKeyStore(),
        blobStore: try makeTestBlobStore(), documentBlobStore: try makeTestDocumentBlobStore(),
    )
    try await syncer.syncOnce()

    #expect(try store.household()?.id == householdA)  // only the chosen household landed locally
    #expect(try store.allEnvelopes(householdId: householdB).isEmpty)  // B's own rows never arrived here
}

// --- fix round 1 (M3, security review): adopting after start fresh is a real, confirmed switch,
// never a silent merge --------------------------------------------------------------------------

/// The exact scenario the security review's M1 finding named: "start fresh, recheck finds B,
/// adopt B; then the active household and syncer are B, and nothing of A is in B's fake zone."
/// `A` gets real local content (a home) before the switch, so there's something concrete that
/// could leak if the wipe or the "never reuse the old syncer" fix were wrong.
@Test func adoptingAfterStartFreshWipesTheLocalHouseholdAndNeverUploadsItIntoTheChosenZone() async throws {
    let cloud = InMemoryCloud()
    let (bootstrapper, store) = try makeBootstrapper(discovery: InMemoryHouseholdDiscovery(cloud: cloud))
    let captureBlobStore = try makeTestBlobStore()
    let documentBlobStore = try makeTestDocumentBlobStore()

    let freshStatus = await bootstrapper.startFreshOnThisDevice()
    guard case .ready(let localHouseholdId) = freshStatus else {
        Issue.record("expected .ready, got \(freshStatus)")
        return
    }
    #expect(try store.isHouseholdLocalOnlyUnconfirmed(householdId: localHouseholdId))

    // Give A real local content - a distinguishing address - so a leak into B's zone would be
    // something concrete to find, not just an empty household row.
    let deviceId = UUID()
    let hlcGen = HLCGenerator()
    let aAddress = Address(line1: "1 A Street", line2: nil, city: "Nowhere", region: "NA", postalCode: "00000", country: "US", latitude: nil, longitude: nil)
    let homeEnvelopes = try Commands.addHome(
        householdId: localHouseholdId, address: aAddress, kind: .house, context: CommandContext(deviceId: deviceId, hlc: hlcGen.now()),
    )
    try store.append(homeEnvelopes)
    #expect(try store.homes().count == 1)

    let otherHouseholdId = try await createAndSyncAHousehold(cloud: cloud)
    let beforeSwitchEventCount = cloud.envelopeCount(forHousehold: otherHouseholdId)

    let afterRecheck = await bootstrapper.recheckForOtherHouseholdsIfLocalOnly()
    guard case .multipleHouseholdsFound(let ids) = afterRecheck else {
        Issue.record("expected .multipleHouseholdsFound, got \(afterRecheck)")
        return
    }
    // M3: this device's own local-only household is always included, labeled "This device" by
    // the UI - never left for discovery to guess (it never would; a local-only household never
    // uploads its own zone).
    #expect(Set(ids) == Set([localHouseholdId, otherHouseholdId]))

    let adopted = await bootstrapper.adopt(otherHouseholdId, captureBlobStore: captureBlobStore, documentBlobStore: documentBlobStore)
    #expect(adopted == .ready(householdId: otherHouseholdId))
    // A is wiped completely - nothing local until B's own content downloads below.
    #expect(try store.household() == nil)
    #expect(try store.homes().isEmpty)
    #expect(try store.isHouseholdWiped(householdId: localHouseholdId))  // N1's deny-list entry

    // Fix round 2 (N1, security re-review): scoped to `otherHouseholdId` - the review's own
    // complaint about this exact test (`cloud.envelopeCount(forHousehold: otherHouseholdId)`
    // counts rows *by their own householdId*, so a leaked A-tagged row would never show up in
    // B's count regardless of whether the fake actually modeled zone separation). Scoping the
    // transport is what makes "nothing of A ever reached B's zone" an observable property of
    // this fake at all, rather than a check that would pass even if the leak were real.
    let syncer = HouseholdSyncer(
        store: store, transport: InMemorySyncTransport(cloud: cloud, householdId: otherHouseholdId), keyStore: InMemoryHouseholdKeyStore(),
        blobStore: captureBlobStore, documentBlobStore: documentBlobStore,
    )
    try await syncer.syncOnce()

    // The active household is genuinely B now, with B's own content downloaded.
    #expect(try store.household()?.id == otherHouseholdId)
    // Nothing of A ever reached B's fake zone - B's own event count in the cloud is unchanged by
    // the whole switch, and A's own tagged rows are genuinely zero in the cloud too (not merely
    // absent from B's own count).
    #expect(cloud.envelopeCount(forHousehold: otherHouseholdId) == beforeSwitchEventCount)
    #expect(cloud.envelopeCount(forHousehold: localHouseholdId) == 0)
    #expect(try store.homes().isEmpty)  // A's home never appeared, locally or via a sync pass.
}

/// Fix round 2 (N1, security re-review): the review's own named scenario - a task started
/// before the switch (quote extraction, classification, vendor verification, "Find items") can
/// still be running when the owner adopts a different household, and must never be able to
/// append its result for the *just-wiped* household afterward, however long it takes to finish.
/// Simulated here as a plain envelope `store.append`ed *after* `adopt` has already wiped
/// `localHouseholdId` - standing in for the straggler task's own late `store.append`/
/// `saveProposal` call, which is exactly what a real `AppEnvironment.runQuoteExtraction` etc.
/// does once its gateway call finally returns. This is the test that fails without the N1
/// deny-list: before that fix, this straggler event would sit in `pendingEnvelopes()` and the
/// very next sync pass (bound to B's zone) would upload it there.
@Test func straggllerAppendAfterAdoptIsDroppedRatherThanUploadedIntoTheChosenZone() async throws {
    let cloud = InMemoryCloud()
    let (bootstrapper, store) = try makeBootstrapper(discovery: InMemoryHouseholdDiscovery(cloud: cloud))
    let captureBlobStore = try makeTestBlobStore()
    let documentBlobStore = try makeTestDocumentBlobStore()

    let freshStatus = await bootstrapper.startFreshOnThisDevice()
    guard case .ready(let localHouseholdId) = freshStatus else {
        Issue.record("expected .ready, got \(freshStatus)")
        return
    }
    let otherHouseholdId = try await createAndSyncAHousehold(cloud: cloud)

    let adopted = await bootstrapper.adopt(otherHouseholdId, captureBlobStore: captureBlobStore, documentBlobStore: documentBlobStore)
    #expect(adopted == .ready(householdId: otherHouseholdId))

    // The straggler: a task that captured `localHouseholdId` before the switch, and only
    // finishes (and tries to commit its result) after the wipe already ran.
    let strayHomeEnvelopes = try Commands.addHome(
        householdId: localHouseholdId,
        address: Address(line1: "1 Straggler Ave", line2: nil, city: "Nowhere", region: "NA", postalCode: "00000", country: "US", latitude: nil, longitude: nil),
        kind: .house, context: CommandContext(deviceId: UUID(), hlc: HLC(millis: 999, counter: 0)),
    )
    try store.append(strayHomeEnvelopes)  // must be silently dropped, not an error.

    #expect(try store.homes().isEmpty)  // never landed locally at all...
    #expect(try store.allEnvelopes(householdId: localHouseholdId).isEmpty)  // ...not even as an unsynced row.

    let syncer = HouseholdSyncer(
        store: store, transport: InMemorySyncTransport(cloud: cloud, householdId: otherHouseholdId), keyStore: InMemoryHouseholdKeyStore(),
        blobStore: captureBlobStore, documentBlobStore: documentBlobStore,
    )
    try await syncer.syncOnce()

    #expect(try store.household()?.id == otherHouseholdId)
    #expect(try store.homes().isEmpty)  // the straggler's home never appeared, even after a real sync pass
    #expect(cloud.envelopeCount(forHousehold: localHouseholdId) == 0)  // ...and never reached the cloud either
}

/// Fix round 2 (N3, security re-review): a direct test of the wipe itself, asserting every
/// store it touches ends up empty - events, projections, proposals, the attempt row, the
/// chooser-dismissal row, both kinds of blob file, the sync-engine state row and the key -
/// rather than only inferring it from `store.household() == nil` the way the switch tests above
/// do.
@Test func wipeLocalHouseholdCompletelyClearsEveryStoreItTouches() throws {
    let store = try HouseholdStore()
    let keyStore = InMemoryHouseholdKeyStore()
    let captureBlobStore = try makeTestBlobStore(keyStore: keyStore)
    let documentBlobStore = try makeTestDocumentBlobStore(keyStore: keyStore)
    let hlcGen = HLCGenerator()
    let deviceId = UUID()
    func ctx() -> CommandContext { CommandContext(deviceId: deviceId, hlc: hlcGen.now()) }

    let householdEnvelopes = try Commands.createHousehold(context: ctx())
    try store.append(householdEnvelopes)
    let householdId = householdEnvelopes[0].householdId
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)

    let roomId = UUID()
    let captureEnvelopes = try Commands.addCapture(
        householdId: householdId, homeId: UUID(), roomId: roomId, moveId: nil,
        mediaType: .jpeg, widthPx: 10, heightPx: 10, byteCount: 11, sha256: String(repeating: "a", count: 64),
        takenAt: Date(), custodyPoint: .survey, source: .camera, context: ctx(),
    )
    try store.append(captureEnvelopes)
    guard case .captureAdded(let capturePayload) = captureEnvelopes[0].event else {
        Issue.record("expected captureAdded")
        return
    }
    try captureBlobStore.encryptAndSave(plaintext: Data("photo".utf8), householdId: householdId, captureId: capturePayload.captureId)
    try store.insertPendingBlobUpload(captureId: capturePayload.captureId, householdId: householdId, byteCount: 5)

    let documentEnvelope = try DocumentCommands.recordDocumentReceived(
        householdId: householdId, moveId: UUID(), sha256: String(repeating: "b", count: 64), pageCount: 1, byteCount: 5,
        channel: .fileImport, receivedAt: Date(), context: ctx(),
    )
    try store.append([documentEnvelope])
    guard case .documentReceived(let documentPayload) = documentEnvelope.event else {
        Issue.record("expected documentReceived")
        return
    }
    let documentId = documentPayload.documentId
    try documentBlobStore.encryptAndSave(plaintext: Data("pdf".utf8), householdId: householdId, documentId: documentId)
    try store.insertPendingDocumentBlobUpload(documentId: documentId, householdId: householdId, byteCount: 3)
    _ = try store.beginImportAttempt(documentId: documentId, householdId: householdId, sha256: String(repeating: "b", count: 64))
    try store.saveProposal(
        Proposal(
            id: UUID(), householdId: householdId, documentId: documentId, moveId: nil, task: "classify_document",
            model: "test-model", runId: UUID(), candidates: [], arithmeticInconsistency: nil, status: .pending, createdAt: Date(),
        )
    )

    let scope = try #require(CloudScope(householdId, "test"))
    #expect(try store.bindAccountIfNeeded(householdId: householdId, accountID: scope.account))
    try store.saveSyncEngineState(Data("engine state".utf8), for: scope)
    #expect(try store.loadSyncEngineState(for: scope) == Data("engine state".utf8))
    try store.markHouseholdLocalOnlyUnconfirmed(householdId: householdId)
    try store.recordDismissedOtherHouseholdIds([UUID()], forLocalHouseholdId: householdId)

    // Preconditions: everything really is there before the wipe.
    #expect(try store.household() != nil)
    #expect(try !store.allEnvelopes(householdId: householdId).isEmpty)
    #expect(try store.documentProcessingAttempts(documentId: documentId) != nil)
    #expect(try store.proposal(documentId: documentId, task: "classify_document") != nil)
    #expect(try !store.pendingBlobUploads().isEmpty)
    #expect(try !store.pendingDocumentBlobUploads().isEmpty)
    #expect(captureBlobStore.hasLocalFile(captureId: capturePayload.captureId))
    #expect(documentBlobStore.hasLocalFile(documentId: documentId))
    #expect(try keyStore.loadKey(householdId: householdId) != nil)
    #expect(try store.hasSyncEngineState())

    try store.wipeLocalHouseholdCompletely(householdId: householdId, captureBlobStore: captureBlobStore, documentBlobStore: documentBlobStore, keyStore: keyStore)

    #expect(try store.household() == nil)
    #expect(try store.allEnvelopes(householdId: householdId).isEmpty)
    #expect(try store.allCaptures().isEmpty)
    #expect(try store.allDocuments().isEmpty)
    #expect(try store.documentProcessingAttempts(documentId: documentId) == nil)
    #expect(try store.proposal(documentId: documentId, task: "classify_document") == nil)
    #expect(try store.pendingBlobUploads().isEmpty)
    #expect(try store.pendingDocumentBlobUploads().isEmpty)
    #expect(try !store.isHouseholdLocalOnlyUnconfirmed(householdId: householdId))
    #expect(try store.dismissedOtherHouseholdIds(forLocalHouseholdId: householdId) == nil)
    #expect(!captureBlobStore.hasLocalFile(captureId: capturePayload.captureId))
    #expect(!documentBlobStore.hasLocalFile(documentId: documentId))
    #expect(try keyStore.loadKey(householdId: householdId) == nil)
    #expect(try !store.hasSyncEngineState())
    #expect(try store.isHouseholdWiped(householdId: householdId))
}

/// Fix round 2 (N3, security re-review): retrying a wipe for the same household id (the natural
/// recovery after `adoptFailsClosedWhenTheWipeThrowsRatherThanSwitchingAnyway`'s own scenario -
/// the owner tries "Use this household" again once whatever failed the first time clears) must
/// never throw a primary-key conflict on the N1 deny-list row the first attempt's database phase
/// already committed. This is the test that fails with `WipedHouseholdRow(...).insert(db)`
/// instead of `.save(db)`.
@Test func wipeLocalHouseholdCompletelyCanBeRetriedForTheSameHouseholdIdWithoutThrowing() throws {
    let store = try HouseholdStore()
    let keyStore = InMemoryHouseholdKeyStore()
    let captureBlobStore = try makeTestBlobStore(keyStore: keyStore)
    let documentBlobStore = try makeTestDocumentBlobStore(keyStore: keyStore)

    let householdEnvelopes = try Commands.createHousehold(context: CommandContext(deviceId: UUID(), hlc: HLC(millis: 1, counter: 0)))
    try store.append(householdEnvelopes)
    let householdId = householdEnvelopes[0].householdId

    try store.wipeLocalHouseholdCompletely(householdId: householdId, captureBlobStore: captureBlobStore, documentBlobStore: documentBlobStore, keyStore: keyStore)
    #expect(try store.isHouseholdWiped(householdId: householdId))

    // Must not throw the second time, even though the deny-list row (and every other row this
    // touches) is already gone/already there.
    try store.wipeLocalHouseholdCompletely(householdId: householdId, captureBlobStore: captureBlobStore, documentBlobStore: documentBlobStore, keyStore: keyStore)
    #expect(try store.isHouseholdWiped(householdId: householdId))
}

/// Fix round 2 (N3, security re-review): `adopt` fails closed - a wipe that throws must never
/// still switch to the newly-chosen household. Forces the failure by removing the capture blob
/// directory out from under the store right before `adopt` runs, so `removeAllLocalFiles()`
/// throws partway through the wipe (after the database phase - events, projections, the N1
/// deny-list entry - has already committed as its own transaction; see
/// `wipeLocalHouseholdCompletely`'s own doc comment on why that ordering, and its one named
/// residual, is intentional).
@Test func adoptFailsClosedWhenTheWipeThrowsRatherThanSwitchingAnyway() async throws {
    let cloud = InMemoryCloud()
    let (bootstrapper, store) = try makeBootstrapper(discovery: InMemoryHouseholdDiscovery(cloud: cloud))
    let captureDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let keyStore = InMemoryHouseholdKeyStore()
    let captureBlobStore = try CaptureBlobStore(directory: captureDirectory, keyStore: keyStore)
    let documentBlobStore = try makeTestDocumentBlobStore()

    let freshStatus = await bootstrapper.startFreshOnThisDevice()
    guard case .ready(let localHouseholdId) = freshStatus else {
        Issue.record("expected .ready, got \(freshStatus)")
        return
    }
    let otherHouseholdId = try await createAndSyncAHousehold(cloud: cloud)

    // Sabotage: the capture-blob directory is gone, so `CaptureBlobStore.removeAllLocalFiles`
    // throws when the wipe reaches it.
    try FileManager.default.removeItem(at: captureDirectory)

    let adopted = await bootstrapper.adopt(otherHouseholdId, captureBlobStore: captureBlobStore, documentBlobStore: documentBlobStore)

    // Never switched to B - the bootstrapper's own status is exactly what it already was before
    // this call, not `.ready(householdId: otherHouseholdId)`.
    #expect(adopted == .ready(householdId: localHouseholdId))
    #expect(bootstrapper.lastError != nil)  // reported, not swallowed
    // The database phase of the wipe already committed before the file step threw - A's own
    // deny-list entry (N1) is in place regardless, so nothing more can ever be appended for it.
    #expect(try store.household() == nil)
    #expect(try store.isHouseholdWiped(householdId: localHouseholdId))
}

/// The chooser's "Keep using this device's household" (M3): the household stays local-only and
/// untouched, and a *second* recheck for the exact same set of other ids doesn't surface the
/// chooser again - only a genuinely different set does.
@Test func keepUsingLocalHouseholdRemembersTheDecisionForTheExactSameSetOfOtherIds() async throws {
    let cloud = InMemoryCloud()
    let (bootstrapper, store) = try makeBootstrapper(discovery: InMemoryHouseholdDiscovery(cloud: cloud))

    let freshStatus = await bootstrapper.startFreshOnThisDevice()
    guard case .ready(let localHouseholdId) = freshStatus else {
        Issue.record("expected .ready, got \(freshStatus)")
        return
    }

    let otherHouseholdId = try await createAndSyncAHousehold(cloud: cloud)
    let firstRecheck = await bootstrapper.recheckForOtherHouseholdsIfLocalOnly()
    guard case .multipleHouseholdsFound = firstRecheck else {
        Issue.record("expected .multipleHouseholdsFound, got \(firstRecheck)")
        return
    }

    let kept = bootstrapper.keepUsingLocalHousehold(localHouseholdId, insteadOf: [otherHouseholdId])
    #expect(kept == .ready(householdId: localHouseholdId))
    #expect(try store.isHouseholdLocalOnlyUnconfirmed(householdId: localHouseholdId))  // untouched - still local-only.

    // Same set again - never comes back.
    let secondRecheck = await bootstrapper.recheckForOtherHouseholdsIfLocalOnly()
    #expect(secondRecheck == .ready(householdId: localHouseholdId))

    // A genuinely different set - a second, different household appears - surfaces again.
    let thirdHouseholdId = try await createAndSyncAHousehold(cloud: cloud)
    let thirdRecheck = await bootstrapper.recheckForOtherHouseholdsIfLocalOnly()
    guard case .multipleHouseholdsFound(let ids) = thirdRecheck else {
        Issue.record("expected .multipleHouseholdsFound, got \(thirdRecheck)")
        return
    }
    #expect(Set(ids) == Set([localHouseholdId, otherHouseholdId, thirdHouseholdId]))
}

/// The related race (correctness finding, M3): `createHouseholdLocally` refuses when a household
/// already exists, checked atomically through `HouseholdStore.appendHouseholdCreationIfNoneExists`
/// - two concurrent "start fresh" calls must never land two households (two keys) in one store.
@Test func concurrentStartFreshCallsNeverCreateTwoHouseholds() async throws {
    let (bootstrapper, store) = try makeBootstrapper(discovery: InMemoryHouseholdDiscovery(cloud: InMemoryCloud()))

    async let first = bootstrapper.startFreshOnThisDevice()
    async let second = bootstrapper.startFreshOnThisDevice()
    let (statusA, statusB) = await (first, second)

    guard case .ready(let idA) = statusA, case .ready(let idB) = statusB else {
        Issue.record("expected both .ready, got \(statusA) and \(statusB)")
        return
    }
    #expect(idA == idB)
    #expect(try store.household()?.id == idA)
}

/// `HouseholdStore.appendHouseholdCreationIfNoneExists` directly: the same atomicity, tested
/// without any concurrency at all - a second call must refuse once a household already exists,
/// deterministically, not just "usually win the race."
@Test func appendHouseholdCreationIfNoneExistsRefusesASecondHouseholdOnceOneExists() throws {
    let store = try HouseholdStore()
    let first = try Commands.createHousehold(context: CommandContext(deviceId: UUID(), hlc: HLC(millis: 1, counter: 0)))
    #expect(try store.appendHouseholdCreationIfNoneExists(first))
    #expect(try store.household()?.id == first[0].householdId)

    let second = try Commands.createHousehold(context: CommandContext(deviceId: UUID(), hlc: HLC(millis: 2, counter: 0)))
    #expect(try !store.appendHouseholdCreationIfNoneExists(second))
    #expect(try store.household()?.id == first[0].householdId)  // unchanged.
}

/// Fix round 1 item L2 (security review): "the chooser never hangs without a way out" - a
/// household whose summary never resolves (a long history, or a slow/stalled network) times out
/// into `.unavailable`, the exact same outcome a genuine read failure already gets, rather than
/// leaving `summaries(for:)` - and so the chooser's spinner - waiting forever.
@Test func summariesTimesOutASlowHouseholdIntoUnavailableRatherThanHangingForever() async throws {
    let cloud = InMemoryCloud()
    let householdA = try await createAndSyncAHousehold(cloud: cloud)
    let householdB = try await createAndSyncAHousehold(cloud: cloud)
    cloud.simulateSlowSummary(householdId: householdB, .seconds(100))  // far longer than the timeout below.

    let store = try HouseholdStore()
    let bootstrapper = HouseholdBootstrapper(
        store: store, keyStore: InMemoryHouseholdKeyStore(), discovery: InMemoryHouseholdDiscovery(cloud: cloud),
        summaryTimeoutSeconds: 0.05, makeContext: { CommandContext(deviceId: UUID(), hlc: HLC(millis: 1, counter: 0)) },
    )

    let choices = await bootstrapper.summaries(for: [householdA, householdB])

    #expect(choices.count == 2)
    guard case .summary(let summaryA) = choices[0] else {
        Issue.record("expected householdA to be readable, got \(choices[0])")
        return
    }
    #expect(summaryA.householdId == householdA)
    guard case .unavailable(let unavailableId) = choices[1] else {
        Issue.record("expected householdB to time out as unavailable, got \(choices[1])")
        return
    }
    #expect(unavailableId == householdB)
}

/// Fix round 1 item L2: `HouseholdSummaryBuilder.fold`/`finish` (the incremental, page-by-page
/// path `CloudKitHouseholdDiscovery.summarize` now uses) produce the exact same result as
/// `build(householdId:from:)` always did - proving the refactor didn't change what a summary
/// says, only how it's computed.
@Test func houseHoldSummaryBuilderFoldAndFinishMatchBuildExactly() throws {
    let householdId = UUID()
    let deviceId = UUID()
    let hlcGen = HLCGenerator()
    func ctx() -> CommandContext { CommandContext(deviceId: deviceId, hlc: hlcGen.now()) }

    let created = try Commands.createHousehold(context: ctx())
    let chicago = Address(line1: "233 S Wacker Dr", line2: nil, city: "Chicago", region: "IL", postalCode: "60606", country: "US", latitude: nil, longitude: nil)
    let home = try Commands.addHome(householdId: householdId, address: chicago, kind: .apartment, context: ctx())
    guard case .homeAdded(let homePayload) = home[0].event else {
        Issue.record("expected homeAdded")
        return
    }
    let move = try Commands.createMove(
        householdId: householdId, originHomeId: UUID(), destinationHomeId: homePayload.homeId, dateWindow: nil, captureIntent: nil, context: ctx(),
    )
    let room = try Commands.addRoom(householdId: householdId, homeId: homePayload.homeId, name: "Living room", kind: .living, context: ctx())

    let envelopes = created + home + move + room

    let builtAllAtOnce = HouseholdSummaryBuilder.build(householdId: householdId, from: envelopes)
    let foldedPageByPage = HouseholdSummaryBuilder.finish(
        householdId: householdId,
        state: envelopes.reduce(HouseholdSummaryBuilder.FoldState()) { HouseholdSummaryBuilder.fold($0, applying: $1) },
    )
    #expect(builtAllAtOnce == foldedPageByPage)
    #expect(builtAllAtOnce.destinationCity == "Chicago")
    #expect(builtAllAtOnce.roomCount == 1)
}

/// An unreadable summary (exit criteria): "if reading one fails, show it with 'Details
/// unavailable'" - one household's summary throwing never keeps another's from coming back
/// correctly.
@Test func summariesForUnreadableHouseholdFallBackToUnavailable() async throws {
    let cloud = InMemoryCloud()
    let householdA = try await createAndSyncAHousehold(cloud: cloud)
    let householdB = try await createAndSyncAHousehold(cloud: cloud)
    cloud.simulateUnreadableSummary(householdId: householdB)

    let (bootstrapper, _) = try makeBootstrapper(discovery: InMemoryHouseholdDiscovery(cloud: cloud))
    let choices = await bootstrapper.summaries(for: [householdA, householdB])

    #expect(choices.count == 2)
    guard case .summary(let summaryA) = choices[0] else {
        Issue.record("expected householdA to be readable, got \(choices[0])")
        return
    }
    #expect(summaryA.householdId == householdA)
    guard case .unavailable(let unavailableId) = choices[1] else {
        Issue.record("expected householdB to be unavailable, got \(choices[1])")
        return
    }
    #expect(unavailableId == householdB)
}
