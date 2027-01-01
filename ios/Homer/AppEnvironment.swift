import Foundation
import HomerContracts
import HomerData
import HomerDomain
import HomerGateway
import SwiftUI

/// Wires together the household's store, sync and identity (device id, HLC) for the whole app,
/// and republishes what SwiftUI needs to read: the household, its moves, and the sync-status
/// indicator (ADR-0007; docs/briefs/phase-1a-household-log-and-sync.md "Move home" screen).
///
/// Everything here runs on the main actor: `HouseholdStore`'s own calls are synchronous and
/// already thread-safe (GRDB's `DatabaseQueue`), so there is nothing to gain from hopping off the
/// main actor for Phase 1a's data sizes, and it keeps every UI-facing property safe to read
/// directly from a view.
@MainActor
@Observable
final class AppEnvironment {
    let store: HouseholdStore
    let reminders: PhoneReminders
    var showReminderOverview = false
    let deviceId: UUID
    let householdKeyStore: any HouseholdKeyStoring
    let captureBlobStore: CaptureBlobStore
    let documentBlobStore: DocumentBlobStore
    /// Fix round 2 item 6 ("single-flight processing"): checked at the top of both
    /// `ingestDocument` and `processDocument` - a documentId already in flight means a second,
    /// overlapping call (a foreground resume racing an already-running extract) is a no-op.
    private let documentProcessingGate = DocumentProcessingGate()
    private(set) var sharedInbox: [SharedQueue.Entry] = []
    private(set) var inboxRevision = 0
    private(set) var importSession = UUID()
    @ObservationIgnored private var importAccess = DocumentImportAccess()
    private func endImportSession() {
        importAccess.invalidate()
        importAccess = DocumentImportAccess()
        importSession = UUID()
        inboxRevision += 1
    }
    private var activeInboxFiles: Set<URL> = []
    /// Room reviews use the document gate keyed by room ID. A resumed
    /// call can race a fresh tap. Only one may make a request.
    private let inventoryReviewGate = DocumentProcessingGate()
    private let gatewayConfiguration: GatewayClientConfiguration?
    private let gatewayAuthenticator: GatewayAuthenticator?
    private(set) var onlineSettings: OnlineSettings?
    var onlineTools: OnlineToolState {
        OnlineToolState(configured: Self.usesSampleGateway || gatewayConfiguration != nil, settings: onlineSettings)
    }
    var onlineAvailable: Bool { onlineTools.canRequest }
    private let hlcGenerator: HLCGenerator
    /// Fix round 2 items 6/7: the discovery/create/single-flight orchestration itself lives in
    /// `HomerData` (testable there, unlike this type) - this just relays its status.
    private let householdBootstrapper: HouseholdBootstrapper

    private(set) var syncer: HouseholdSyncer?
    private(set) var household: HouseholdProjection? {
        didSet { if household?.id != oldValue?.id { endImportSession() } }
    }
    private(set) var moves: [MoveProjection] = []
    enum RemovalNotice { case erased, clearingFiles }
    var removalNotice: RemovalNotice?
    private(set) var syncStatus: SyncStatus = .iCloudOff
    private(set) var uploadProblems = Set<UUID>()
    /// Fix round 1 item D11: "Looking for your household in iCloud..." while first launch checks
    /// for one before creating a new one; `RootView` reads this to show that message. Fix round 2
    /// item 6: `multipleHouseholdsFound` now persists beyond `bootstrap()` itself - see
    /// `refreshHouseholdLookupStatus()`.
    private(set) var householdLookupStatus: HouseholdLookupStatus = .idle {
        didSet { if householdLookupStatus != oldValue { endImportSession() } }
    }
    /// Fix round 1 item 9: `bootstrap()` no longer swallows a failure to create the household
    /// (and, critically, its key) with `try?` - a future screen can surface this; for now it is
    /// at least not silently lost, and the next launch retries (`store.household()` stays `nil`
    /// until both steps succeed).
    var bootstrapError: (any Error)? { householdBootstrapper.lastError }
    /// Fix round 1 item 15: bumped after every sync pass, successful or not, so a thumbnail that
    /// couldn't decrypt yet (its blob or the household key hadn't arrived) retries once the pass
    /// that might have changed that finishes, instead of spinning forever on the one decrypt
    /// attempt its initial `.task(id:)` made.
    private(set) var syncPassCount = 0
    /// A local file installation is not a sync pass. Refresh open readers only.
    private(set) var fileRevision = UUID()

    func recovered(_ file: OriginalFile) {
        if household?.id == file.id.household { fileRevision = UUID() }
    }

    private var observationTasks: [Task<Void, Never>] = []

    enum CaptureFlowError: Error {
        case noHousehold
        case unexpectedEventShape
        /// Fix round 1 finding 2 (correctness review, "a race can orphan a scan"): `scanRoomPlan`
        /// now shares `inventoryReviewGate` with `findItems` - both read and replace this room's
        /// `InventoryProposal`, so they must not run concurrently for the same room. This only
        /// fires for a genuinely overlapping call (a rescan racing a "Find items" tap, say); the
        /// UI disables both actions while either is in flight.
        case alreadyInFlight
    }

    enum DocumentFlowError: Error {
        case noHousehold
        case unexpectedEventShape
        /// Fix round 1 item 4: `correctedValue` didn't pass `CommitPolicy.normalizedCorrection` -
        /// blank input, or (for `vendor.role`/`quoteType`/`valuation`) not one of the picker's
        /// known values.
        case invalidCorrection
    }

    /// Phase 2d-2 (docs/briefs/phase-2d-diy-and-container-moves.md "Boxes as subjects").
    enum BoxFlowError: Error {
        case noHousehold
        case unexpectedEventShape
        /// `correctBox`/`recordBoxCustody`/`deleteBox` on a box id this device has no projection
        /// for - never silently a no-op (CORRECTNESS_BAR 6). Mirrors `HouseholdStore.
        /// BoxCommandError.boxNotFound`, which is what `correctBox`/`recordBoxCustody` actually
        /// throw underneath (fix round 1 finding 1) - this is the one other callers see.
        case boxNotFound
        /// Fix round 1 finding 4: `correctBox(field: .number, ...)` out of `BoxAdded.schema.
        /// json`'s 1...9999 bound, or `correctBox(field: .roomId, ...)` naming a room that isn't
        /// one of this box's home's current rooms - `HouseholdStore.BoxCommandError.
        /// numberOutOfRange`/`.roomNotFound` underneath.
        case invalidCorrection
    }

    enum HouseholdLookupStatus: Equatable {
        case idle
        case looking
        case failed
        case finishingSwitch
        case restoring(UUID)
        case restoreFailed(UUID)
        /// Fix round 1 item D11: surfaced as a state; resolution UI comes later.
        case multipleHouseholdsFound([UUID])
    }

    init() throws {
        deviceId = Self.loadOrCreateDeviceId()
        hlcGenerator = HLCGenerator()
        #if HOMER_REHEARSAL
        let root = try Rehearsal.directory()
        householdKeyStore = RehearsalKeyStore(root: root)
        #else
        householdKeyStore = HouseholdKeyStore()
        let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
        #endif
        let storage = try HouseholdStorage(root: root, keyStore: householdKeyStore)
        store = storage.store
        reminders = PhoneReminders(store: storage.store, center: LocalChecklistCenter.build())
        captureBlobStore = storage.captures
        documentBlobStore = storage.documents

        onlineSettings = try? storage.store.onlineSettings()
        let configuration = Self.gatewayConfigurationFromInfoPlist()
        gatewayConfiguration = configuration
        gatewayAuthenticator = Self.usesSampleGateway ? nil : configuration.map {
            Self.makeGatewayAuthenticator(baseURL: $0.baseURL)
        }

        let store = store
        let householdKeyStore = householdKeyStore
        let hlcGenerator = hlcGenerator
        let deviceId = deviceId
        householdBootstrapper = HouseholdBootstrapper(
            store: store, keyStore: householdKeyStore, discovery: Self.makeDiscovery(),
            makeContext: { CommandContext(deviceId: deviceId, hlcGenerator: hlcGenerator) },
        )
    }

    /// Expose the offline choice *before* starting remote discovery. An
    /// existing local record opens immediately, even with a slow network.
    func bootstrap() async {
        if (try? store.launchState()) == .empty, householdBootstrapper.currentStatus() == .idle {
            householdLookupStatus = .looking
        }
        let result = await householdBootstrapper.bootstrap()
        guard householdBootstrapper.currentStatus() == result else { return }
        finishOpening(result)
    }

    func startFreshOnThisDevice() async {
        guard householdLookupStatus == .looking else { return }
        let result = await householdBootstrapper.startFreshOnThisDevice()
        guard householdBootstrapper.currentStatus() == result else { return }
        finishOpening(result)
    }

    private func finishOpening(_ status: HouseholdBootstrapper.Status) {
        guard case .ready(let id) = status else {
            refreshHouseholdLookupStatus(status)
            return
        }
        do {
            let action = try store.launchState().action(for: id)
            if action != .restore {
                try readLocalHousehold(id)
            } else {
                householdLookupStatus = .restoring(id)
                household = nil
                moves = []
            }
            if syncer == nil {
                syncer = makeSyncer(householdId: id, localOnly: action == .stayOffline)
            }
            if action == .stayOffline {
                syncStatus = .iCloudOff
                if let syncer { Task.detached { _ = try? syncer.clearRemovedFiles() } }
            }
            else {
                syncStatus = .syncing
                triggerSync()
            }
        } catch { householdLookupStatus = .failed }
    }

    private func readLocalHousehold(_ id: UUID) throws {
        guard let current = try store.household(), current.id == id else { throw HouseholdLaunch.Failure.changed }
        household = current
        moves = try store.moves().filter { $0.householdId == id }
        startObservingIfNeeded()
        householdLookupStatus = .idle
    }

    func retryRestore(_ id: UUID) {
        guard householdLookupStatus == .restoreFailed(id),
              householdBootstrapper.currentStatus() == .ready(householdId: id) else { return }
        syncer?.shutdown()
        syncer = nil
        finishOpening(.ready(householdId: id))
    }

    /// Whether the current household was started fresh on this device and is still waiting on
    /// the owner's confirmation before anything syncs - `RootView`/`MoveHomeView` read this to
    /// show the confirmation prompt.
    func isHouseholdLocalOnlyUnconfirmed() -> Bool {
        guard let householdId = try? store.household()?.id else { return false }
        return (try? store.isHouseholdLocalOnlyUnconfirmed(householdId: householdId)) ?? false
    }

    /// The owner confirmed a "started fresh" household should go to iCloud after all.
    var canOfferSync: Bool { householdBootstrapper.canChooseAccount }

    var localOnlyHouseholdID: UUID? {
        guard syncer != nil, householdLookupStatus == .idle, let owner = household?.id,
            (try? store.launchState()) == .localOnly(owner) else { return nil }
        return owner
    }

    func prepareLocalSync(_ id: UUID) async throws -> HouseholdBootstrapper.SyncChoice {
        guard localOnlyHouseholdID == id else { throw HouseholdLaunch.Failure.changed }
        let result = try await householdBootstrapper.prepareSync(id)
        guard localOnlyHouseholdID == id, !Task.isCancelled else {
            householdBootstrapper.cancelSync(result)
            throw HouseholdLaunch.Failure.changed
        }
        return result
    }

    func cancelLocalSync(_ choice: HouseholdBootstrapper.SyncChoice) {
        householdBootstrapper.cancelSync(choice)
    }

    func confirmLocalSync(_ choice: HouseholdBootstrapper.SyncChoice, for id: UUID) async throws {
        guard localOnlyHouseholdID == id else { throw HouseholdLaunch.Failure.changed }
        try await householdBootstrapper.confirmSync(choice, householdId: id)
        guard householdLookupStatus == .idle, household?.id == id, try store.launchState() == .established(id)
        else { throw HouseholdLaunch.Failure.changed }
        syncer?.shutdown()
        syncer = makeSyncer(householdId: id, localOnly: false)
        syncStatus = .syncing
        triggerSync()
    }

    /// Re-checks discovery for a household from another device appearing later, while this
    /// household is still local-only and unconfirmed - the start-fresh confirmation's own
    /// promise (docs/briefs/testflight-document-sync-and-household-setup.md). `RootView` calls
    /// this on every return to the foreground, alongside `triggerSync()`.
    func recheckHouseholdDiscoveryIfLocalOnly() async {
        guard householdLookupStatus == .idle, isHouseholdLocalOnlyUnconfirmed() else { return }
        let status = await householdBootstrapper.recheckForOtherHouseholdsIfLocalOnly()
        guard case .multipleHouseholdsFound = status, isHouseholdLocalOnlyUnconfirmed(),
              householdBootstrapper.currentStatus() == status else { return }
        refreshHouseholdLookupStatus(status)
    }

    /// One `HouseholdChoice` per id in `householdLookupStatus`'s own `multipleHouseholdsFound`
    /// list (docs/briefs/testflight-document-sync-and-household-setup.md "multiple households
    /// found" chooser) - `HouseholdChooserView` reads this to render its rows. Pure wiring onto
    /// `HouseholdBootstrapper.summaries(for:)`, which is where the "Details unavailable" fallback
    /// actually decides.
    func multipleHouseholdChoices() async -> [HouseholdChoice] {
        guard case .multipleHouseholdsFound(let ids) = householdLookupStatus else { return [] }
        // Fix round 1 (M3): this device's own local household is rendered separately
        // (`isThisDevicesLocalHousehold`/`localHouseholdSummary`) - it never synced a zone, so
        // asking a real discovery to `summarize` it would only ever throw.
        let remoteIds = ids.filter { !isThisDevicesLocalHousehold($0) }
        return await householdBootstrapper.summaries(for: remoteIds)
    }

    /// The owner picked one of the households `multipleHouseholdChoices()` showed - adopts it and
    /// syncs, the same way an automatically-resolved single household does; the others stay
    /// untouched in iCloud (`HouseholdBootstrapper.adopt`'s own doc comment).
    ///
    /// Fix round 1 (M3, correctness finding 1, security review): `syncer` is always rebuilt now,
    /// never only `if syncer == nil` - before this fix, a syncer already bound to this device's
    /// own local-only household (from `startFreshOnThisDevice`/`bootstrap`) was never replaced,
    /// so "adopting" a different household silently kept using the old one. Shut down, then
    /// nulled out, *before* `HouseholdBootstrapper.adopt` runs (which may wipe that same
    /// household out from under the old syncer) so nothing here ever calls back into a syncer
    /// bound to a household that no longer exists locally.
    ///
    /// Fix round 2 (N3, security re-review): `shutdown()` (new) stops the old syncer's transport
    /// from persisting any further state for the household it was bound to - see
    /// `HouseholdSyncer.shutdown`'s own doc comment. `adopt` can now also fail closed (the wipe
    /// threw) rather than switching: `bootstrapStatus` then stays whatever it already was, never
    /// `.ready(householdId:)` for the household just rejected, so this rebuilds a syncer for
    /// whatever household is still actually active locally (if any) instead of leaving the app
    /// with none at all. `bootstrapError` surfaces why to a future screen.
    func adoptHousehold(_ householdId: UUID) async {
        guard case .multipleHouseholdsFound(let ids) = householdLookupStatus,
              ids.contains(householdId) else { return }
        syncer?.shutdown()
        syncer = nil
        let result = await householdBootstrapper.adopt(householdId, captureBlobStore: captureBlobStore,
                                               documentBlobStore: documentBlobStore)
        guard result == .ready(householdId: householdId), householdBootstrapper.lastError == nil else {
            if householdBootstrapper.hasPendingSwitch {
                household = nil
                moves = []
                householdLookupStatus = .finishingSwitch
                return
            }
            if let local = try? store.launchState(), let id = local.id {
                syncer = makeSyncer(householdId: id, localOnly: local == .localOnly(id))
            }
            householdLookupStatus = .multipleHouseholdsFound(ids)
            return
        }
        finishOpening(result)
    }

    func finishHouseholdSwitch() async -> Bool {
        guard householdLookupStatus == .finishingSwitch, syncer == nil else { return false }
        do {
            let result = try await householdBootstrapper.finishPendingSwitch(
                captures: captureBlobStore, documents: documentBlobStore)
            if result == .idle { await bootstrap() } else { finishOpening(result) }
            return householdLookupStatus != .finishingSwitch
        } catch { return false }
    }

    /// Fix round 1 (M3): whether `householdId` is this device's own local household, while it is
    /// still local-only and unconfirmed - what the chooser labels "This device" and offers
    /// "Keep using this device's household" for, instead of the "switch and wipe" flow every
    /// other row gets.
    func isThisDevicesLocalHousehold(_ householdId: UUID) -> Bool {
        guard let localHouseholdId = try? store.household()?.id, localHouseholdId == householdId else { return false }
        return (try? store.isHouseholdLocalOnlyUnconfirmed(householdId: localHouseholdId)) ?? false
    }

    /// The "This device" row's own summary, and the confirmation's own counts for the other
    /// (iCloud) rows' "this device's not-yet-synced household will be removed" warning - both
    /// built the exact same way a discovered household's summary is (`HouseholdSummaryBuilder`),
    /// just fed this device's own local events instead of a remote zone's (fix round 1, M3).
    func localHouseholdSummary(householdId: UUID) -> HouseholdSummary? {
        guard let envelopes = try? store.allEnvelopes(householdId: householdId) else { return nil }
        return HouseholdSummaryBuilder.build(householdId: householdId, from: envelopes)
    }

    /// The owner chose "keep using this device's household" (fix round 1, M3) - the chooser
    /// closes and, per `HouseholdBootstrapper.keepUsingLocalHousehold`'s own doc comment, won't
    /// come back on every foreground for this exact same set of other household ids. The local
    /// household itself is untouched - still local-only and unconfirmed, so
    /// `isHouseholdLocalOnlyUnconfirmed()`'s notice keeps showing exactly as before.
    func keepUsingThisDevicesHousehold() {
        guard case .multipleHouseholdsFound(let ids) = householdLookupStatus, let localHouseholdId = try? store.household()?.id else { return }
        let otherIds = ids.filter { $0 != localHouseholdId }
        let status = householdBootstrapper.keepUsingLocalHousehold(localHouseholdId, insteadOf: otherIds)
        refreshHouseholdLookupStatus(status)
    }

    /// Fix round 2 item 6: `multipleHouseholdsFound` must persist beyond `bootstrap()` itself, so
    /// re-reads `householdBootstrapper.currentStatus()` rather than only ever reacting to what
    /// the one call that just ran returned - any screen can call this (or just read
    /// `householdLookupStatus` after the app has already called it once) to find out the state
    /// is still "multiple households found" long after the bootstrapping screen moved on.
    private func refreshHouseholdLookupStatus(_ bootstrapStatus: HouseholdBootstrapper.Status) {
        switch bootstrapStatus {
        case .idle:
            householdLookupStatus = .failed
        case .ready:
            finishOpening(bootstrapStatus)
        case .looking:
            householdLookupStatus = .looking
        case .multipleHouseholdsFound(let ids):
            householdLookupStatus = .multipleHouseholdsFound(ids)
        }
    }

    #if DEBUG
    /// Fix round 1 (M3): makes the "This device" row and the "use the household from iCloud"
    /// confirmation reachable for a screenshot - there is no UI automation in this environment
    /// to wait out a real "start fresh, then discovery resolves" timing window (the same
    /// limitation `RootView`'s own `--homer-screenshot-start-fresh-confirm` handling already
    /// works around by bypassing the real flow). Marks whatever household `bootstrap()` already
    /// created as local-only-unconfirmed directly - the same trick
    /// `DebugLaunchSupport.applyIfRequested`'s `--homer-seed-demo-local-only-household` case
    /// already uses - and sets `householdLookupStatus` to exactly the state
    /// `recheckForOtherHouseholdsIfLocalOnly` would itself reach once a second household is
    /// discoverable, with a second id that intentionally resolves to "Details unavailable"
    /// (no real CloudKit account in this environment either way) - enough to show both rows and
    /// the real confirmation dialog's real warning text, without needing a second real household.
    func seedHouseholdChooserThisDeviceScreenshot() {
        guard let localHouseholdId = try? store.household()?.id else { return }
        try? store.markHouseholdLocalOnlyUnconfirmed(householdId: localHouseholdId)
        householdLookupStatus = .multipleHouseholdsFound([localHouseholdId, UUID()])
    }
    #endif

    private static func makeDiscovery() -> any HouseholdDiscovery {
        #if HOMER_REHEARSAL
        if ProcessInfo.processInfo.arguments.contains("--homer-hold-lookup") {
            return Rehearsal.WaitingDiscovery()
        }
        #endif
        #if DEBUG
        // docs/briefs/testflight-document-sync-and-household-setup.md: makes the "multiple
        // households found" chooser reachable for a screenshot with no real iCloud account - see
        // `DebugLaunchSupport.makeFakeMultipleHouseholdsDiscovery`.
        if ProcessInfo.processInfo.arguments.contains("--homer-screenshot-multiple-households") {
            return DebugLaunchSupport.makeFakeMultipleHouseholdsDiscovery()
        }
        #endif
        guard !Self.usesFakeSync else { return NullHouseholdDiscovery() }
        #if HOMER_CLOUDKIT_ENTITLED
        return CloudKitHouseholdDiscovery()
        #else
        return NullHouseholdDiscovery()
        #endif
    }

    static var usesSampleGateway: Bool {
        #if HOMER_REHEARSAL
        if ProcessInfo.processInfo.arguments.contains("--homer-without-service") { return false }
        #endif
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("--homer-fake-gateway")
        #else
        return false
        #endif
    }

    /// Reuse credentials, never a prior request's permission.
    func service(_ permit: OnlinePermit) throws -> any GatewayClientProtocol {
        try permit.check()
        #if DEBUG
        if Self.usesSampleGateway {
            #if HOMER_REHEARSAL
            if CommandLine.arguments.contains("--homer-hold-packing") {
                switch permit.purpose {
                case .guidance, .plan: return FakeGatewayClient(delay: .seconds(30), permit: permit)
                default: break
                }
            }
            #endif
            return FakeGatewayClient(permit: permit)
        }
        #endif
        return try configuredGateway(permit)
    }

    func walkthroughStepper(_ permit: OnlinePermit) throws -> any WalkthroughStepping {
        try permit.check()
        #if DEBUG
        if Self.usesSampleGateway { return FakeWalkthroughStepper() }
        #endif
        return try configuredGateway(permit)
    }

    private func configuredGateway(_ permit: OnlinePermit) throws -> GatewayClient {
        guard let gatewayConfiguration else {
            throw GatewayError.notAuthorized(message: "Online services are not configured for this build.")
        }
        return GatewayClient(configuration: gatewayConfiguration, permit: permit, authenticator: gatewayAuthenticator)
    }

    func refreshOnlineTools() {
        onlineSettings = try? store.onlineSettings()
        packingSession.accessChanged(onlineSettings)
    }

    func updatePause(_ paused: Bool, from settings: OnlineSettings) throws {
        defer { refreshOnlineTools() }
        guard paused || onlineTools.configured else { throw OnlineAccessError.unavailable }
        try store.setOnlinePaused(paused, from: settings)
    }

    func observeOnlineTools() async {
        do {
            for try await _ in store.observeOnlineSettings() {
                if Task.isCancelled { return }
                // Observations may arrive after an immediately visible switch
                // in a second window. Read the current committed choice.
                refreshOnlineTools()
            }
        } catch {
            if !Task.isCancelled {
                onlineSettings = nil
                packingSession.reset()
            }
        }
    }

    private static func gatewayConfigurationFromInfoPlist() -> GatewayClientConfiguration? {
        #if HOMER_REHEARSAL
        // Rehearsals can use the practice client or no client at all.
        // They never fall through to a real endpoint.
        return nil
        #else
        let baseURLString = Bundle.main.object(forInfoDictionaryKey: "HomerGatewayBaseURL") as? String
        let token = Bundle.main.object(forInfoDictionaryKey: "HomerGatewayDevToken") as? String
        return GatewayClientConfiguration(appBaseURL: baseURLString, devToken: token)
        #endif
    }

    private static func makeGatewayAuthenticator(baseURL: URL) -> GatewayAuthenticator {
        GatewayAuthenticator(
            appAttest: RealAppAttestProvider(), credentialStore: GatewayKeychainCredentialStore(), baseURL: baseURL,
        )
    }

    func context() -> CommandContext {
        CommandContext(deviceId: deviceId, hlcGenerator: hlcGenerator)
    }

    func accountChanged() {
        guard canOfferSync else { return }
        householdBootstrapper.accountChanged()
        syncer?.accountChanged()
        if localOnlyHouseholdID == nil { triggerSync() }
    }

    func refreshSyncStatus() async {
        guard let syncer else { return }
        let status = await syncer.status
        if self.syncer === syncer { syncStatus = status }
    }

    /// Runs a command's resulting envelopes through the store, then fires a sync pass without
    /// waiting for it - a move committed mid-session must upload eventually, but `commit` itself
    /// must never block on the network (docs/briefs/phase-1a-household-log-and-sync.md "Fix
    /// round 1" item 1).
    func commit(_ envelopes: [EventEnvelope]) throws {
        try store.appendNative(envelopes)
        triggerSync()
    }

    /// Starts one sync pass without waiting for it. Safe to call from a synchronous context
    /// (right after `commit`) or fire-and-forget from an async one (a scene-phase change); safe
    /// to call repeatedly or concurrently, since `syncOnce()` just re-uploads/re-downloads
    /// whatever is still pending and `HouseholdStore.append` ignores ids it already has.
    func triggerSync() {
        Task { await self.runSyncPass() }
    }

    /// Runs one sync pass and refreshes `syncStatus` regardless of outcome. Exposed separately
    /// from `triggerSync()` for a caller that can afford to wait for the result - a remote
    /// notification handler that wants to report `.newData` vs. `.noData` accurately.
    @discardableResult
    func runSyncPass() async -> Bool {
        if let current = syncer, current.needsNewEngine {
            guard case .ready(let id) = householdBootstrapper.currentStatus(),
                await current.canRestartEngine(for: id), self.syncer === current,
                householdBootstrapper.currentStatus() == .ready(householdId: id)
            else {
                if self.syncer === current, case .restoring(let owner) = householdLookupStatus {
                    householdLookupStatus = .restoreFailed(owner)
                }
                await refreshSyncStatus()
                return false
            }
            current.shutdown()
            syncer = makeSyncer(householdId: id, localOnly: false)
        }
        guard let syncer else { return false }
        let succeeded: Bool
        do {
            try await syncer.syncOnce()
            succeeded = true
        } catch {
            succeeded = false
        }
        guard self.syncer === syncer else { return false }
        switch householdLookupStatus {
        case .restoring(let id), .restoreFailed(let id):
            do {
                guard try store.launchState() == .established(id) else { throw HouseholdLaunch.Failure.changed }
                try readLocalHousehold(id)
            } catch { householdLookupStatus = .restoreFailed(id) }
        default: break
        }
        await refreshSyncStatus()
        syncPassCount += 1  // item 15: unconditional, so a thumbnail retries whether or not this pass changed anything.
        return succeeded
    }

    // --- rooms and captures (docs/briefs/phase-1c-capture-and-encrypted-blobs.md) -------------

    /// A committed local erasure is final even if the file system needs
    /// a retry or another device is offline. Never wait on the network.
    func eraseMove(_ snapshot: MoveRemoval) async throws {
        let owner = snapshot.move.householdId
        guard householdLookupStatus == .idle, household?.id == owner, let syncer else {
            throw MoveErasureError.unavailable
        }
        let local = store, context = context()
        let cleared = try await Task.detached(priority: .userInitiated) {
            try local.removeMove(snapshot, context: context)
            return (try? syncer.clearRemovedFiles()) == true
        }.value
        packingSession.reset()
        guard household?.id == owner else { return }
        moves.removeAll { $0.id == snapshot.move.id }
        if syncStatus == .synced { syncStatus = .syncing }
        reminders.refresh()
        removalNotice = cleared ? .erased : .clearingFiles
        triggerSync()
    }

    /// The household's id, read straight from `store` rather than the `household` property
    /// above: `household` is only as fresh as `startObservingIfNeeded`'s observation task has
    /// managed to run by now (which nothing here waits for), while the store itself is already
    /// up to date the instant `HouseholdBootstrapper`'s `append` call returns - the gap matters
    /// for a command fired immediately after launch, before that first observation has landed.
    private func currentHouseholdId() -> UUID? {
        try? store.household()?.id
    }

    func addRoom(homeId: UUID, name: String, kind: RoomKind) throws -> RoomProjection {
        guard let householdId = currentHouseholdId() else { throw CaptureFlowError.noHousehold }
        let envelopes = try Commands.addRoom(householdId: householdId, homeId: homeId, name: name, kind: kind, context: context())
        try commit(envelopes)
        guard case .roomAdded(let payload) = envelopes[0].event else { throw CaptureFlowError.unexpectedEventShape }
        return RoomProjection(id: payload.roomId, householdId: householdId, homeId: homeId, name: payload.name, kind: payload.kind)
    }

    /// Downsamples, hashes, encrypts and saves `rawImageData` (`CaptureBlobStore.processAndSave`
    /// - downsampling and encryption off the main actor), then commits the `capture.added`
    /// event with the resulting metadata. The image itself never touches an event or the command
    /// layer - only dimensions, media type and the plaintext's hash do.
    @discardableResult
    func addCapture(
        rawImageData: Data, homeId: UUID, roomId: UUID, moveId: UUID?,
        custodyPoint: CustodyPoint, source: CaptureAddedSource,
        contents: BoxContentsEdit? = nil,
        related: (@MainActor (CaptureProjection) throws -> [EventEnvelope])? = nil,
    ) async throws -> CaptureProjection {
        guard let householdId = currentHouseholdId() else { throw CaptureFlowError.noHousehold }
        let commandContext = context()
        // Deterministic from `commandContext.commandId` - `Commands.addCapture` derives the
        // exact same id internally (its own "slot 0"), so this is safe to compute ahead of time
        // purely to name the blob before the command itself ever runs.
        let captureId = DeterministicID.derive(from: commandContext.commandId, index: 0)

        let captureBlobStore = captureBlobStore
        var recorded = false
        defer {
            if !recorded { try? captureBlobStore.purgeLocalFile(captureId: captureId) }
        }
        try Task.checkCancellation()
        let processed = try await Task.detached(priority: .userInitiated) {
            try captureBlobStore.processAndSave(rawImageData: rawImageData, householdId: householdId, captureId: captureId)
        }.value

        try Task.checkCancellation()
        guard householdId == currentHouseholdId() else { throw CaptureFlowError.noHousehold }
        let envelopes = try Commands.addCapture(
            householdId: householdId, homeId: homeId, roomId: roomId, moveId: moveId,
            mediaType: processed.mediaType, widthPx: processed.widthPx, heightPx: processed.heightPx,
            byteCount: processed.byteCount, sha256: processed.sha256, takenAt: Date(),
            custodyPoint: custodyPoint, source: source, context: commandContext,
        )
        guard let first = envelopes.first, case .captureAdded(let payload) = first.event else {
            throw CaptureFlowError.unexpectedEventShape
        }
        let projection = CaptureProjection(
            id: captureId, householdId: householdId, homeId: homeId, roomId: roomId, moveId: moveId,
            mediaType: payload.mediaType, widthPx: payload.widthPx, heightPx: payload.heightPx,
            byteCount: payload.byteCount, sha256: payload.sha256, takenAt: payload.takenAt,
            custodyPoint: payload.custodyPoint, source: payload.source,
        )
        let attached = try related?(projection) ?? []
        if let contents {
            guard attached.isEmpty else { throw BoxReviewError.stale }
            try store.saveBoxContents(contents, media: first, context: context())
        } else {
            try store.appendLocalMedia(first, related: attached)
        }
        recorded = true
        triggerSync()
        return projection
    }

    /// Physical deletion, everywhere (ADR-0007): `HouseholdSyncer.deleteCapture` removes the
    /// local event, projection row and blob file immediately; the cloud record and other
    /// devices catch up on the next sync pass, triggered right after.
    func deleteCapture(captureId: UUID) throws {
        guard let householdId = currentHouseholdId(), let syncer else { throw CaptureFlowError.noHousehold }
        try syncer.deleteCapture(householdId: householdId, captureId: captureId, context: context())
        triggerSync()
    }

    /// Require a live row and the exact committed bytes before display.
    func decryptedImage(captureId: UUID) -> Data? {
        _ = fileRevision
        guard let householdId = currentHouseholdId(), let photo = try? store.capture(id: captureId),
              householdId == photo.householdId else { return nil }
        return try? captureBlobStore.reviewedImage(photo)
    }

    // --- boxes and crew briefing (docs/briefs/phase-2d-diy-and-container-moves.md part 2d-2) --

    func boxes(homeId: UUID) -> [BoxProjection] {
        (try? store.boxes(homeId: homeId)) ?? []
    }

    func box(id: UUID) -> BoxProjection? {
        try? store.box(id: id)
    }

    /// Every room of `homeId`, keyed by id - what label text and the crew briefing both need to
    /// turn a box's bare `roomId` into a name.
    func roomsById(homeId: UUID) -> [UUID: RoomProjection] {
        let rooms = (try? store.rooms(homeId: homeId)) ?? []
        return Dictionary(uniqueKeysWithValues: rooms.map { ($0.id, $0) })
    }

    /// Resolve the room and assign a label atomically with creation.
    @discardableResult
    func addBox(moveID: UUID, room: RoomProjection, contentsSummary: String?, fragile: Bool) throws -> BoxProjection {
        guard let householdID = currentHouseholdId(), room.householdId == householdID else { throw BoxFlowError.noHousehold }
        let fresh = try store.createBox(moveID: moveID, room: room, contents: contentsSummary,
                                        fragile: fragile, context: context())
        triggerSync()
        return fresh
    }

    /// Fix round 1 finding 1: was a bare `BoxCommands.correctBox` + `commit`, with no check that
    /// `boxId` names a box that actually exists - an unknown or already-deleted box silently
    /// no-op'd (`BoxProjector.applyCorrection`'s own defensive guard), with nothing telling the
    /// caller. Finding 4: `field: .number`/`.roomId` had no bound/existence check either. The
    /// existence check lives in `HouseholdStore.correctBox` (`BoxCommandError.boxNotFound`); the
    /// field validation lives in `BoxCommands.correctBox` itself (`CommandError.
    /// boxNumberOutOfRange`/`.boxRoomNotFound`) - both testable there, since this file has none
    /// (CLAUDE.md "No logic in the app target"). This just maps either to the `BoxFlowError`
    /// this package's own callers already handle.
    func correctBox(boxId: UUID, field: BoxCorrectedField, value: String, previousValue: String?) throws {
        guard let householdId = currentHouseholdId() else { throw BoxFlowError.noHousehold }
        do {
            _ = try store.correctBox(
                householdId: householdId, boxId: boxId, field: field, value: value, previousValue: previousValue, context: context(),
            )
        } catch BoxCommandError.boxNotFound {
            throw BoxFlowError.boxNotFound
        } catch CommandError.boxNumberOutOfRange, CommandError.boxRoomNotFound {
            throw BoxFlowError.invalidCorrection
        }
        triggerSync()
    }

    /// Records one custody point for one box - called once per box, whether from a single scan
    /// or, one call at a time, from a batch scan that records the same point for several boxes
    /// in a row ("loaded" for box after box - docs/briefs/phase-2d-diy-and-container-moves.md
    /// part 2d-2 "Scanning"). Fix round 1 finding 1: the existence check moved into
    /// `HouseholdStore.recordBoxCustody` for the same reason as `correctBox` above.
    @discardableResult
    func recordBoxCustody(boxId: UUID, custodyPoint: BoxCustodyPoint, who: BoxCustodyRecordedWho) throws -> BoxProjection {
        guard let householdId = currentHouseholdId() else { throw BoxFlowError.noHousehold }
        do {
            _ = try store.recordBoxCustody(
                householdId: householdId, boxId: boxId, custodyPoint: custodyPoint, who: who, occurredAt: Date(), context: context(),
            )
        } catch BoxCommandError.boxNotFound {
            throw BoxFlowError.boxNotFound
        }
        triggerSync()
        guard let box = box(id: boxId) else { throw BoxFlowError.unexpectedEventShape }
        return box
    }

    /// Keep local privacy controls independent of the presence of a sync transport.
    func deleteBox(_ choice: BoxRemoval, matched: Bool) throws {
        guard household?.id == choice.box.householdId else { throw BoxRemoval.Error.changed }
        try store.removeBox(choice, matched: matched, context: context())
        if !choice.local { triggerSync() }
    }

    /// Resolves a scanned QR payload against this home's own boxes - `BoxScannerView`'s only
    /// decision point, kept in this testable layer rather than the scanner view itself (brief
    /// Environment note: "keep the decision logic testable and the scanner view thin").
    func resolveBoxScan(payload: String, homeId: UUID) -> BoxScanOutcome {
        let knownIds = Set(boxes(homeId: homeId).map(\.id))
        return BoxScanOutcome.resolve(scannedPayload: payload, knownBoxIds: knownIds)
    }

    // --- documents and quotes (docs/briefs/phase-1b-ios-quote-flow.md) ------------------------

    func documents(moveId: UUID) -> [DocumentProjection] {
        (try? store.documents(moveId: moveId)) ?? []
    }

    /// A missing copy or missing key is not proof a download is running.
    func documentDisplayOutcome(documentId: UUID) -> DocumentDisplayOutcome {
        guard let householdId = currentHouseholdId(), let document = try? store.document(id: documentId),
              document.householdId == householdId else { return .downloading }
        return documentBlobStore.displayOutcome(
            householdId: householdId, documentId: documentId, expectedSHA256: document.sha256,
            isPendingUpload: (try? store.isDocumentBlobPendingUpload(documentId: documentId)) ?? true
        )
    }

    func route(for moveId: UUID) -> MoveRoute {
        guard let move = try? store.move(id: moveId), let homes = try? store.homes() else { return .unknown }
        return MoveRoute(from: homes.first { $0.id == move.originHomeId }?.address,
                         to: homes.first { $0.id == move.destinationHomeId }?.address)
    }

    func quoteComparisonInputs(board: MoveBoard) -> [QuoteComparisonInput] {
        guard currentHouseholdId() == board.move.householdId else { return [] }
        let shipment = QuoteShipment(board), now = Date()
        return board.documents.filter { $0.kind == .quote }.compactMap { document in
            shipment.comparisonInput(for: document.id, review: reading(for: document), now: now)
        }
    }

    /// A local suggestion belongs to exactly one committed reading.
    func reading(for document: DocumentProjection) -> QuoteReview? {
        guard document.quoteExtraction != nil, let review = try? store.quoteReview(document.id),
              review.document == document else { return nil }
        return review
    }

    func proposal(documentId: UUID, task: String) -> Proposal? {
        try? store.proposal(documentId: documentId, task: task)
    }

    /// Whether `documentId` has used up every automatic processing attempt but was never
    /// quarantined - `QuoteCardView`'s visible "Couldn't read this quote - Retry" state (item 5).
    func documentNeedsManualRetry(documentId: UUID) -> Bool {
        guard let attempts = try? store.documentProcessingAttempts(documentId: documentId) else { return false }
        let hasExtraction = (try? store.document(id: documentId))?.quoteExtraction != nil
        return DocumentProcessingPolicy.needsManualRetry(
            processingAttempts: attempts.processingAttempts, quarantined: attempts.quarantined, alreadyProcessed: hasExtraction,
        )
    }

    /// Imports one PDF: encrypts and stores its bytes, commits `document.received` (both the
    /// document's id and this command's id deterministic from the plaintext's SHA-256 - fix
    /// round 1 item 5, "idempotent import" - so retrying after a crash can never duplicate it),
    /// and leaves it ready for local review. The user opts in to gateway work separately.
    @discardableResult
    func importDocument(data: Data, moveId: UUID, channel: DocumentReceivedChannel) async throws -> UUID {
        guard channel == .fileImport else { throw DocumentImportIssue.source }
        return try await ingestDocument(.file(data), moveID: moveId).id
    }

    @discardableResult
    func keepPaperCopy(_ copy: PaperworkSession.Copy) async throws -> DocumentImportReceipt {
        guard currentHouseholdId() == copy.owner else { throw DocumentImportIssue.changed }
        return try await ingestDocument(.paper(copy), moveID: copy.move)
    }

    func allowDocumentNetwork(_ allowed: Bool, for id: UUID, from settings: OnlineSettings? = nil) throws {
        guard let household = currentHouseholdId() else { throw MoveInputError.reference }
        defer { refreshOnlineTools() }
        guard !allowed || onlineAvailable else { throw OnlineAccessError.unavailable }
        try store.setDocumentNetwork(allowed, householdID: household, documentID: id, from: settings)
    }

    func removeDocument(_ document: DocumentProjection) throws {
        guard let syncer, currentHouseholdId() == document.householdId else { throw MoveInputError.reference }
        try syncer.deleteDocument(householdId: document.householdId, documentId: document.id, context: context())
        triggerSync()
    }

    /// The fixture runner may explicitly exercise the fake adapter. It has no effect
    /// on ordinary imports, including those made while a debug build is running.
    #if DEBUG
    @discardableResult
    func importDemoDocument(data: Data, moveId: UUID, channel: DocumentReceivedChannel) async throws -> UUID {
        let id = try await importDocument(data: data, moveId: moveId, channel: channel)
        if Self.usesSampleGateway, let household = currentHouseholdId() {
            try allowDocumentNetwork(true, for: id)
            try await processDocument(householdId: household, moveId: moveId, documentId: id)
            try allowDocumentNetwork(false, for: id)
        }
        return id
    }
    #endif

    /// One explicit selection per request. This never grants whole-document
    /// permissions and cannot be resumed from the processing queue.
    func reviewBooking(_ review: BookingReview, document: DocumentProjection,
                       selected: Set<ReservationDocument.Line.ID>) async throws -> ReservationReading {
        func validateSource() throws {
            try Task.checkCancellation()
            guard document.householdId == currentHouseholdId(), review.sourceSHA256 == document.sha256,
                  let live = try store.document(id: document.id), live.householdId == document.householdId,
                  live.moveId == document.moveId, live.sha256 == document.sha256,
                  try !store.isDocumentTombstoned(documentId: document.id) else { throw ReservationDocumentError.stale }
        }
        try validateSource()
        guard documentProcessingGate.beginIfNotInFlight(document.id) else { throw DocumentFlowError.unexpectedEventShape }
        defer { documentProcessingGate.release(document.id) }
        let sent = try review.selecting(selected)
        let runID = UUID()
        let access = try store.authorizeOnline(.booking(document: document.id, sha256: document.sha256),
            householdID: document.householdId, moveID: document.moveId)
        let response = try await service(access).extractRentalReservation(sent)
        try access.check()
        try validateSource()
        guard !response.attempts.isEmpty, response.attempts.count <= 4,
              response.attempts.allSatisfy({
                  $0.task == "extract_rental_reservation" && $0.taskVersion == "1" &&
                  $0.model.range(of: #"^[A-Za-z0-9._:/-]{1,160}$"#, options: .regularExpression) != nil &&
                  $0.adapter.range(of: #"^[A-Za-z0-9._-]{1,64}$"#, options: .regularExpression) != nil
              }) else { throw DocumentFlowError.unexpectedEventShape }
        let result = try await review.checked(response, sent: sent, runID: runID)
        try access.check()
        try validateSource()
        try commit([DocumentCommands.recordTaskRun(
            householdId: document.householdId, moveId: document.moveId, documentId: document.id,
            task: "extract_rental_reservation", runId: runID, attempts: response.attempts, context: context()
        )])
        return result
    }

    private func canProcess(_ access: OnlinePermit) -> Bool {
        (try? access.check()) != nil
    }

    /// The importer shares the analysis gate but has no gateway. Keep
    /// the task structured so leaving a review cancels any unfinished read.
    private func ingestDocument(_ source: DocumentIntake.Source, moveID: UUID) async throws -> DocumentImportReceipt {
        guard householdLookupStatus == .idle, let owner = currentHouseholdId() else {
            throw DocumentImportIssue.changed
        }
        let session = importSession
        let importer = DocumentIntake(store: store, files: documentBlobStore, keys: householdKeyStore,
            gate: documentProcessingGate, access: importAccess, deviceID: deviceId, clock: hlcGenerator)
        defer { inboxRevision += 1 }
        let result = try await importer.keep(source, householdID: owner, moveID: moveID)
        if importSession == session, currentHouseholdId() == owner {
            if result.status == .kept { triggerSync() }
            fileRevision = UUID()
        }
        return result
    }

    /// The classify + extract step alone, as a retryable step keyed by `documentId` with an
    /// attempt cap (fix round 1 item 5) - callable again later (resumed on launch/foreground,
    /// item 6) for a document whose ingest already succeeded but whose processing didn't.
    func processDocument(householdId: UUID, moveId: UUID, documentId: UUID) async throws {
        // No service in this build. Leave earlier permissions revocable
        // and the attempt budget unchanged, without reading the PDF.
        guard onlineTools.configured,
              let access = try? store.authorizeOnline(.quote(document: documentId), householdID: householdId, moveID: moveId)
        else { return }
        // Fix round 2 item 6: the exact scenario named - "a foreground resume during an in-flight
        // extract" - a second, overlapping `processDocument` for the same documentId (this
        // function's own retry/resume callers can legitimately race each other) is a no-op; it
        // never calls `beginProcessingAttempt` at all, so the attempt counter and the eventual
        // Proposal/event are never duplicated.
        guard documentProcessingGate.beginIfNotInFlight(documentId) else {
            return
        }
        defer { documentProcessingGate.release(documentId) }

        let attempts = try store.beginProcessingAttempt(documentId: documentId, householdId: householdId)
        let hasExtraction = (try? store.document(id: documentId))?.quoteExtraction != nil
        guard
            DocumentProcessingPolicy.shouldAttemptProcessing(
                attemptsSoFar: attempts.processingAttempts - 1, quarantined: attempts.quarantined, alreadyProcessed: hasExtraction,
            )
        else {
            return
        }

        do {
            guard let document = try store.document(id: documentId) else { throw DocumentFlowError.unexpectedEventShape }
            // Fix round 1 item M1 (security review): verified, not just decrypted - a second
            // device must never extract (and send to the gateway) a document whose decrypted
            // bytes don't match what `document.received` committed.
            guard let plaintextData = try documentBlobStore.verifiedDecryptedData(householdId: householdId, documentId: documentId, expectedSHA256: document.sha256)
            else {
                throw DocumentFlowError.unexpectedEventShape
            }
            let extractedText = try await Task.detached(priority: .userInitiated) {
                try await DocumentTextExtractor.extractDocumentText(fromPDFData: plaintextData)
            }.value
            guard canProcess(access) else { return }
            let redacted = DocumentTextExtractor.redactedForGateway(extractedText)

            if document.kind == nil {
                try await runClassification(access, householdId: householdId, moveId: moveId, documentId: documentId, documentText: redacted.minimizedForClassification())
            }

            // Deliverable 2 ("low-confidence classification"): extraction only ever runs for a
            // document classified (by the model, confidently, or by the user's own later answer
            // - `answerDocumentClassification` below) as a quote. Everything else - low
            // confidence, or a kind this phase doesn't process - needs the "What is this
            // document?" card instead (`QuoteCardView`'s own classification-question state), and
            // must never be silently treated as a quote.
            // A booking can only be reviewed online from a fresh selection of
            // lines. Never run booking extraction from this quote pipeline.
            guard canProcess(access),
                  (try? store.document(id: documentId))?.kind == .quote else { return }

            try await runQuoteExtraction(
                access, householdId: householdId, moveId: moveId, documentId: documentId, documentText: redacted,
                source: extractedText, plaintextData: plaintextData,
            )
        } catch {
            guard canProcess(access) else { return }
            try? store.recordProcessingFailure(documentId: documentId, error: "document analysis failed")
            throw error
        }
    }

    /// The "Retry" in "Couldn't read this quote - Retry" (fix round 1 item 5): a fresh attempt
    /// budget for a document that used up every automatic one, triggered explicitly by the user
    /// rather than the next launch/foreground.
    func retryProcessing(documentId: UUID) async {
        guard onlineTools.canRetry(documentId),
              let householdId = currentHouseholdId(), let document = try? store.document(id: documentId) else { return }
        try? store.resetProcessingAttempts(documentId: documentId)
        try? await processDocument(householdId: householdId, moveId: document.moveId, documentId: documentId)
    }

    /// Deliverable 2 ("low-confidence classification"): the user answered "What is this
    /// document?" directly, because `classify_document` either returned low confidence or a kind
    /// this phase doesn't process, so nothing ran automatically. Committing `kind: .quote` here
    /// runs extraction right away, exactly as a confident `classify_document` call would have;
    /// anything else just records the answer and stops - "stores it with no extraction yet" (a
    /// contract or bill of lading - Phase 3) or "keeps the document and stops processing"
    /// ("something else"). The extraction attempt itself is best-effort (`try?`, matching
    /// `retryProcessing`'s own choice): a transient gateway failure here surfaces exactly like
    /// any other processing failure (`documentNeedsManualRetry`'s "Couldn't read this quote -
    /// Retry"), not as a crash of the user's own classification answer.
    func answerDocumentClassification(documentId: UUID, kind: DocumentKind) async throws {
        guard let householdId = currentHouseholdId(), let document = try store.document(id: documentId),
              householdId == document.householdId, !Task.isCancelled else {
            throw DocumentFlowError.noHousehold
        }
        let envelope = try DocumentCommands.recordUserClassification(householdId: householdId, documentId: documentId, kind: kind, context: context())
        try store.append([envelope])
        triggerSync()
        guard kind == .quote else { return }
        try? await processDocument(householdId: householdId, moveId: document.moveId, documentId: documentId)
    }

    /// Resumes every document in the current household that still needs a processing attempt -
    /// fix round 1 item 6, called from `RootView`'s `scenePhase == .active` (launch and
    /// foreground). Never throws: one document's failure is recorded against its own attempt
    /// count (inside `processDocument`) and never stops the rest of the backlog from resuming.
    func resumePendingProcessing() async {
        guard onlineTools.configured, let householdId = currentHouseholdId() else { return }
        guard let documentIds = try? store.documentIdsNeedingProcessing(householdId: householdId) else { return }
        for documentId in documentIds {
            guard let moveId = try? store.document(id: documentId)?.moveId else { continue }
            try? await processDocument(householdId: householdId, moveId: moveId, documentId: documentId)
        }
    }

    private func runClassification(_ access: OnlinePermit, householdId: UUID, moveId: UUID, documentId: UUID, documentText: RedactedDocumentText) async throws {
        let runId = UUID()
        guard canProcess(access) else { return }
        let response = try await service(access).classifyDocument(documentText)
        guard canProcess(access) else { return }

        let taskRunEnvelope = try DocumentCommands.recordTaskRun(
            householdId: householdId, moveId: moveId, documentId: documentId, task: "classify_document",
            runId: runId, attempts: response.attempts, context: context(),
        )
        try store.append([taskRunEnvelope])

        let model = response.attempts.last?.model ?? "unknown"
        let taskVersion = response.attempts.last?.taskVersion
        let decision = CommitPolicy.decideClassification(documentId: documentId, kind: response.output.kind, confidence: response.output.confidence)

        let proposal = Proposal(
            id: UUID(), householdId: householdId, documentId: documentId, moveId: moveId, task: "classify_document",
            model: model, runId: runId,
            candidates: [
                Proposal.Candidate(
                    factPath: "kind", displayValue: response.output.kind.rawValue,
                    verified: decision.event != nil, reason: decision.event != nil ? nil : "confidence below auto-commit threshold",
                )
            ],
            arithmeticInconsistency: nil, status: decision.proposalStatus, createdAt: Date(),
        )
        try store.saveProposal(proposal)

        if let classifiedEnvelope = try DocumentCommands.commitClassification(
            householdId: householdId, documentId: documentId, decision: decision, proposalId: proposal.id,
            task: "classify_document", taskVersion: taskVersion, model: model, runId: runId, context: context(),
        ) {
            try store.append([classifiedEnvelope])
        }
    }

    private func runQuoteExtraction(
        _ access: OnlinePermit, householdId: UUID, moveId: UUID, documentId: UUID, documentText: RedactedDocumentText, source: DocumentText, plaintextData: Data,
    ) async throws {
        let runId = UUID()
        guard canProcess(access) else { return }
        let response = try await service(access).extractQuote(documentText)
        guard canProcess(access) else { return }

        let taskRunEnvelope = try DocumentCommands.recordTaskRun(
            householdId: householdId, moveId: moveId, documentId: documentId, task: "extract_quote",
            runId: runId, attempts: response.attempts, context: context(),
        )
        try store.append([taskRunEnvelope])

        let model = response.attempts.last?.model ?? "unknown"
        let taskVersion = response.attempts.last?.taskVersion

        // Compare the text layer and rendered pages off the main actor.
        // This can outlive a permission, an open household or a pending quote.
        let decision = try await QuoteDocumentReview.check(
            documentID: documentId, extraction: response.output, source: source, pdf: plaintextData, permit: access)
        guard canProcess(access) else { return }

        // Fix round 1 (structural lead decision): the Proposal's candidates are exactly
        // `decision.reviewItems`, not independently re-derived from `verificationReport.spans` -
        // the latter ignored CommitPolicy's own forced-review verdict (a verified-but-favorable
        // `quoteType: binding` showed `verified: true` here even though CommitPolicy always
        // downgrades it, so its "Check this" badge and confirm/correct controls never appeared)
        // and could include a fact the model never asserted at all (a never-stated deposit) as a
        // spurious review item.
        let candidates = decision.reviewItems
        let proposal = Proposal(
            id: UUID(), householdId: householdId, documentId: documentId, moveId: moveId, task: "extract_quote",
            model: model, runId: runId, candidates: candidates,
            arithmeticInconsistency: decision.arithmeticInconsistency, status: decision.proposalStatus, createdAt: Date(),
        )
        let extractedEnvelope = try DocumentCommands.commitQuoteExtraction(
            householdId: householdId, documentId: documentId, decision: decision, proposalId: proposal.id,
            task: "extract_quote", taskVersion: taskVersion, model: model, runId: runId, context: context(),
        )
        try store.saveQuoteReading(proposal, reading: extractedEnvelope, using: access)

        // Phase 1d-wiring: the quote is now committed - recompute its analysis right away (the
        // inventory/risk/cost-range picture, independent of the vendor's FMCSA status), then look
        // up its vendor if it has a verified identifier. `verifyVendorIfNeeded` recomputes again
        // once the dated response lands, so the UI never has to poll for it.
        recomputeQuoteAnalysis(householdId: householdId, documentId: documentId)
        await verifyVendorIfNeeded(access, householdId: householdId, documentId: documentId)
    }

    // MARK: - vendor verification and quote analysis (docs/briefs/phase-1d-wiring.md)

    /// "Look it up once per vendor": a no-op once `documentId` already has a `vendor.verified`
    /// event, or if the committed quote has no verified USDOT/MC number at all
    /// (`QuoteAnalysisWiring.fmcsaLookupInput`). Best-effort throughout (`try?`): a gateway
    /// failure here must never fail the quote import itself - the badge just stays "Couldn't
    /// check yet" (brief deliverable 1: "never 'unverified = bad'").
    private func verifyVendorIfNeeded(_ access: OnlinePermit, householdId: UUID, documentId: UUID) async {
        guard let document = try? store.document(id: documentId), let extraction = document.quoteExtraction else { return }
        guard route(for: document.moveId) == .interstate else { return }
        guard let input = QuoteAnalysisWiring.fmcsaLookupInput(quote: extraction, alreadyVerified: document.vendorRegistration != nil) else { return }
        guard canProcess(access),
              let registration = try? await service(access).lookupFmcsa(input),
              canProcess(access) else { return }

        guard let verifiedEnvelope = try? DocumentCommands.commitVendorVerification(householdId: householdId, documentId: documentId, registration: registration, context: context())
        else { return }
        // A lookup answers a dated question about a registry record. It
        // cannot confirm the role the company offered for this job.
        try? store.appendNative([verifiedEnvelope])
        recomputeQuoteAnalysis(householdId: householdId, documentId: documentId)
        triggerSync()
    }

    /// Preserve the previous opinion as history. All live surfaces compute
    /// again, including after remote edits or expiration of a registry check.
    private func recomputeQuoteAnalysis(householdId: UUID, documentId: UUID) {
        guard let moveID = try? store.document(id: documentId)?.moveId,
              let board = try? store.moveBoard(id: moveID), board.move.householdId == householdId,
              let current = board.currentQuote(documentId, now: Date()),
              let envelope = try? DocumentCommands.commitQuoteAnalysisIfChanged(
                  householdId: householdId, documentId: documentId, analysis: current.analysis,
                  previousAnalysis: current.document.analysis, inventoryIDs: current.inventoryIDs, context: context())
        else { return }
        try? store.appendNative([envelope])
    }

    /// "Recompute when items change": every quote whose move's *origin* home is `homeId` -
    /// called after an `item.added`/`item.corrected`/`item.disposition_set` commits (confirming,
    /// batch-confirming or editing a confirmed inventory candidate, or changing what it's going to
    /// do with an item).
    func recomputeQuoteAnalyses(homeId: UUID) {
        guard let householdId = currentHouseholdId() else { return }
        guard let moves = try? store.moves() else { return }
        for move in moves where move.originHomeId == homeId {
            for document in (try? store.documents(moveId: move.id)) ?? [] where document.quoteExtraction != nil {
                recomputeQuoteAnalysis(householdId: householdId, documentId: document.id)
            }
        }
    }

    /// The database owns the durable outbox. Return a separate local file
    /// warning if cleanup was interrupted after the review already committed.
    func removeItem(_ review: ItemRemoval, photos: Set<UUID>) throws -> Bool {
        guard currentHouseholdId() == review.item.householdId else { throw MoveInputError.reference }
        try store.removeItem(review, including: photos, context: context())
        packingSession.forget(itemID: review.item.id)
        var filesRemoved = true
        for id in photos {
            do { try captureBlobStore.purgeLocalFile(captureId: id) }
            catch { filesRemoved = false }
        }
        recomputeQuoteAnalyses(homeId: review.item.homeId)
        triggerSync()
        return filesRemoved
    }

    /// Commits one `item.disposition_set` (docs/briefs/phase-2b-make-everything-fit.md: move,
    /// sell, donate, storage, discard) and re-triggers the same quote-analysis recompute
    /// `item.added`/`item.corrected` already do (finding 2, fix round 1) - setting an item aside
    /// (or back to moving) changes what every quote on this home's moves should count toward its
    /// inventory match and cost estimate, same as adding or correcting an item does.
    @discardableResult
    func setItemDisposition(_ item: ItemProjection, disposition: ItemDisposition) throws -> EventEnvelope {
        let envelope = try ItemCommands.setDisposition(householdId: item.householdId, itemId: item.id, disposition: disposition, context: context())
        try store.updateItem(item, with: [envelope])
        triggerSync()
        recomputeQuoteAnalyses(homeId: item.homeId)
        return envelope
    }

    func recordQuoteEdit(_ edit: QuoteEdit, for review: QuoteReview) throws {
        guard currentHouseholdId() == review.document.householdId else { throw MoveInputError.reference }
        try store.saveQuoteReview(review, edit: edit, context: context())
        recomputeQuoteAnalysis(householdId: review.document.householdId, documentId: review.document.id)
        triggerSync()
    }

    /// Save only the draft the resident has just checked. Sending remains
    /// a separate action in Mail or their chosen sharing destination.
    func commitMessageDraft(_ letter: QuoteLetter, keeping selected: Set<String>, text: String) throws -> UUID {
        let id = try store.saveQuoteLetter(letter, keeping: selected, text: text, context: context())
        triggerSync()
        return id
    }

    /// Records that a drafted message was actually sent (`message.sent`) - called only once the
    /// mail composer (or, without a configured mail account, the share sheet) reports the send
    /// actually completed. Homer never sends mail itself; this only ever records what the user's
    /// own mail app already did.
    func recordMessageSent(documentId: UUID, messageId: UUID) throws {
        guard let householdId = currentHouseholdId() else { throw DocumentFlowError.noHousehold }
        let envelope = try DocumentCommands.recordMessageSent(householdId: householdId, documentId: documentId, messageId: messageId, sentAt: Date(), context: context())
        try store.append([envelope])
        triggerSync()
    }


    /// Foreground work lists the protected local copies. Assignment always
    /// needs the exact preview, even when there is only one stored move.
    func refreshInbox() {
        #if HOMER_REHEARSAL
        let root = try? Rehearsal.directory().appendingPathComponent(SharedQueue.directoryName, isDirectory: true)
        #else
        let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedQueue.appGroupIdentifier)?
            .appendingPathComponent(SharedQueue.directoryName, isDirectory: true)
        #endif
        sharedInbox = root.map { SharedQueue.pending(in: $0) } ?? []
        inboxRevision += 1
    }

    func verifyMessage(_ preview: SharedQueue.Preview?, destination: SharedDestination, session: UUID) throws {
        let move = destination.move
        guard session == importSession, householdLookupStatus == .idle, currentHouseholdId() == move.householdId,
              destination.matches(try store.helperBoard(id: move.id, household: move.householdId))
        else { throw DocumentImportIssue.changed }
        if let preview {
            guard case .message = preview.content, sharedInbox.contains(preview.entry),
                  !activeInboxFiles.contains(preview.entry.id) else { throw MessageInputError.stale }
            try preview.recheck()
        }
    }

    func discardShared(_ copy: SharedQueue.Preview) async throws {
        guard sharedInbox.contains(copy.entry), activeInboxFiles.insert(copy.entry.id).inserted
        else { throw MessageInputError.stale }
        defer { activeInboxFiles.remove(copy.entry.id); refreshInbox() }
        try await Task.detached(priority: .userInitiated) { try copy.remove() }.value
    }

    func importSharedPDF(
        _ copy: SharedQueue.Preview, destination: SharedDestination, session: UUID
    ) async throws -> DocumentImportReceipt {
        guard session == importSession, householdLookupStatus == .idle,
              currentHouseholdId() == destination.move.householdId else { throw DocumentImportIssue.changed }
        guard case .pdf = copy.content, sharedInbox.contains(copy.entry),
              activeInboxFiles.insert(copy.entry.id).inserted else { throw DocumentImportIssue.source }
        defer { activeInboxFiles.remove(copy.entry.id); refreshInbox() }
        return try await ingestDocument(.shared(copy, destination), moveID: destination.move.id)
    }

    func undeliverableImports(for move: MoveProjection) throws -> [UndeliverableImport] {
        guard householdLookupStatus == .idle, currentHouseholdId() == move.householdId else { return [] }
        return try store.undeliverableImports(householdId: move.householdId, move: move)
    }

    /// A warning is not an inbox item. Neither clearing it nor reopening
    /// its retry budget can read, remove or assign a pending file.
    func clearImportWarning(_ review: UndeliverableImport, for move: MoveProjection, retry: Bool) throws {
        guard householdLookupStatus == .idle, currentHouseholdId() == move.householdId
        else { throw DocumentImportIssue.changed }
        try store.resolveImportWarning(review, for: move, retry: retry)
        inboxRevision += 1
    }

    // --- inventory review (docs/briefs/phase-1c-inventory-review.md) --------------------------

    enum InventoryFlowError: Error {
        case noHousehold
        case noCapturesInRoom
        /// A resumed or backgrounded review already owns this room.
        case alreadyInFlight
    }

    #if DEBUG
    /// Only synthetic launch fixtures can use an automatic photo selection.
    func findDemoItems(room: RoomProjection, moveId: UUID) async throws -> InventoryProposal {
        guard CommandLine.arguments.contains("--homer-fake-gateway") else { throw MoveInputError.reference }
        let review = try store.scanReview(room: room, moveID: moveId)
        let photos = CaptureSelection.select(from: review.photos.filter { !review.sensitive.contains($0.id) },
                                             observedCaptureIds: review.used)
        return try await findItems(review.choose(Set(photos.map(\.id)), includeMeasurement: false))
    }
    #endif

    /// Prepare only the reviewed photos, in the order shown. Revalidate
    /// after decoding, after the request and at the proposal commit.
    /// This can propose candidates. Only a subsequent review creates items.
    func findItems(_ scan: InventoryScan) async throws -> InventoryProposal {
        let room = scan.review.room, moveId = scan.review.moveID
        guard let householdId = currentHouseholdId(), householdId == room.householdId else { throw InventoryFlowError.noHousehold }
        guard inventoryReviewGate.beginIfNotInFlight(room.id) else { throw InventoryFlowError.alreadyInFlight }
        defer { inventoryReviewGate.release(room.id) }
        let access = try store.authorizeOnline(.inventory(scan), householdID: householdId, moveID: moveId)
        let selected = scan.images
        let roomPlanCapture = scan.measured
        let captureBlobStore = captureBlobStore
        let roomKind = room.kind
        let (preparedInput, captureMeta): (PreparedInventoryInput, [(captureId: UUID, takenAt: Date)]) = try await Task.detached(priority: .userInitiated) {
            var plaintexts: [Data] = []
            var meta: [(captureId: UUID, takenAt: Date)] = []
            for capture in selected {
                // A partial submission would change the reviewed set and image indices.
                guard let plaintext = try captureBlobStore.reviewedImage(capture)
                else { throw MoveInputError.reference }
                plaintexts.append(plaintext)
                meta.append((captureId: capture.id, takenAt: capture.takenAt))
            }
            let roomPlanSummary: RoomPlanSummary? = roomPlanCapture.flatMap { capture in
                guard let plaintext = try? captureBlobStore.reviewedCapture(capture) else { return nil }
                guard let decoded = try? JSONDecoder().decode(RoomPlanSummary.self, from: plaintext) else { return nil }
                // Refuse an invalid scan. The household can turn off the
                // measurement option and submit just the reviewed photos.
                guard (try? decoded.validate()) != nil else { return nil }
                return decoded
            }
            if roomPlanCapture != nil, roomPlanSummary == nil { throw MoveInputError.reference }
            let prepared = try InventoryImagePrep.prepareInput(roomKind: roomKind, plaintextImages: plaintexts, roomPlanSummary: roomPlanSummary)
            return (prepared, meta)
        }.value
        guard !captureMeta.isEmpty else { throw InventoryFlowError.noCapturesInRoom }

        try Task.checkCancellation()
        try store.checkScan(scan)
        let response = try await service(access).inventoryFromCapture(preparedInput)
        try access.check()

        let runId = UUID()
        let taskRunEnvelope = try DocumentCommands.recordTaskRun(
            householdId: householdId, moveId: moveId, documentId: nil, task: "inventory_from_capture",
            runId: runId, attempts: response.attempts, context: context(),
        )
        try store.append([taskRunEnvelope])

        let model = response.attempts.last?.model ?? "unknown"
        let flagsByIndex = InventoryVerificationFlags.flagsByItemIndex(report: response.verification, itemCount: response.output.items.count)
        let candidateIds = response.output.items.map { _ in UUID() }
        let preparedImageIndices = Set(0..<captureMeta.count)
        let captureIdByImageIndex = Dictionary(uniqueKeysWithValues: captureMeta.enumerated().map { ($0.offset, $0.element.captureId) })

        // Keep room history available even after a later live session. A
        // measurement can carry forward only without old image indices.
        let basis = try store.walkthroughRoom(room, moveID: moveId)
        let confirmedRecords: [InventoryDuplicateDetection.ConfirmedInventoryRecord] = basis.reviews.flatMap { historical in
            historical.candidates.filter { $0.status == .confirmed }.map { candidate in
                InventoryDuplicateDetection.ConfirmedInventoryRecord(
                    category: candidate.category, label: candidate.label,
                    seenIn: candidate.seenIn.compactMap { seenIn in
                        guard let captureId = historical.capture(forImageIndex: seenIn.imageIndex)?.captureId else { return nil }
                        return InventoryDuplicateDetection.SeenCapture(captureId: captureId, boundingBox: seenIn.boundingBox)
                    },
                )
            }
        }

        let measuredForDedup = basis.pendingMeasurements
            .map { InventoryDuplicateDetection.MeasuredCandidate(id: $0.id, category: $0.category, label: $0.label) }

        let candidates = response.output.items.enumerated().map { index, item -> InventoryProposal.Candidate in
            let flags = flagsByIndex[index] ?? .clean
            let seenCaptures: [InventoryDuplicateDetection.SeenCapture] =
                if let captureId = captureIdByImageIndex[item.seenInImageIndex] {
                    [InventoryDuplicateDetection.SeenCapture(captureId: captureId, boundingBox: item.boundingBox)]
                } else {
                    []
                }
            let alreadyInInventory = InventoryDuplicateDetection.isAlreadyInInventory(
                label: item.label, category: item.category, seenIn: seenCaptures, existing: confirmedRecords,
            )
            // "A measured candidate wins the volume when both describe one item" (this brief):
            // flagging the duplicate here, the same way the gateway's own flagged-duplicate-of-
            // another-candidate pairs are, excludes this candidate from "Confirm all" and makes
            // "Merge" fold it into the still-pending measured one - which keeps that measured
            // candidate's own volume untouched (`InventoryReviewPolicy.merge`).
            let measuredDuplicateId = InventoryDuplicateDetection.duplicateOfMeasured(label: item.label, category: item.category, measured: measuredForDedup)
            let duplicateOfCandidateIds = flags.duplicateOfIndices.map { candidateIds[$0] } + (measuredDuplicateId.map { [$0] } ?? [])
            return InventoryCandidateFactory.build(
                id: candidateIds[index], item: item, flags: flags, duplicateOfCandidateIds: duplicateOfCandidateIds,
                alreadyInInventory: alreadyInInventory, preparedImageIndices: preparedImageIndices,
            )
        }

        let carriedForwardMeasured = basis.pendingMeasurements
        let proposal = InventoryProposal(
            id: UUID(), householdId: householdId, homeId: room.homeId, roomId: room.id, task: "inventory_from_capture",
            model: model, runId: runId, roomNotes: InventoryCandidateFactory.redactRoomNotes(response.output.roomNotes),
            images: preparedInput.value.images.enumerated().map { index, image in
                InventoryProposal.SourceImage(index: image.index, captureId: captureMeta[index].captureId, takenAt: captureMeta[index].takenAt)
            },
            // RoomPlan 1: `totalCapturesInRoom` is compared against `images.count`, which only
            // ever counts photos - counting this room's RoomPlan capture here too would make
            // "Scanned X of Y photos" overcount by one and offer a "Scan the rest" that finds
            // nothing left to scan.
            candidates: carriedForwardMeasured + candidates, createdAt: Date(),
            totalCapturesInRoom: scan.review.photos.count,
            roomPlanCaptureId: roomPlanCapture?.id, moveId: moveId,
        )
        try store.saveScan(scan, suggestion: proposal, in: basis)
        return proposal
    }

    /// A room scan never needs recognition or an online permission.
    /// Serialize with photo and walkthrough reviews for this room.
    @discardableResult
    func scanRoomPlan(_ choice: RoomSurvey, in basis: WalkthroughRoom) async throws -> InventoryProposal {
        let id = basis.room.id
        guard currentHouseholdId() == basis.room.householdId else { throw CaptureFlowError.noHousehold }
        guard inventoryReviewGate.beginIfNotInFlight(id) else { throw CaptureFlowError.alreadyInFlight }
        defer { inventoryReviewGate.release(id) }
        let proposal = try await store.saveRoomSurvey(
            choice, in: basis, files: captureBlobStore, context: context())
        guard currentHouseholdId() == basis.room.householdId else { throw CaptureFlowError.noHousehold }
        triggerSync()
        return proposal
    }

    func currentInventoryProposal(roomId: UUID) -> InventoryProposal? {
        try? store.inventoryProposal(roomId: roomId)
    }

    // MARK: - packing_guidance (docs/briefs/core-2-3-packing.md Core 3)

    let packingSession = PackingSession()

    func cachedPackingActions(for board: MoveBoard) -> [GuidanceCard] {
        packingSession.materials(board: board, settings: onlineSettings)
    }

    func packingGuidance(_ request: PackingAdviceRequest, settings: OnlineSettings) async throws -> PackingAdvice {
        let answer = try await packingSession.ask(request, store: store, settings: settings, context: context) {
            permit, input in
            try await self.service(permit).packingGuidance(input)
        }
        triggerSync()
        return answer
    }

    func planPacking(_ request: PackingRequest, settings: OnlineSettings) async throws -> ReviewedPackingPlan {
        let review = try await packingSession.plan(request, store: store, settings: settings, context: context) {
            permit, input in
            try await self.service(permit).planPacking(input)
        }
        triggerSync()
        return review
    }

    /// One reviewed save. The original frame time, picture, saved items and
    /// links become available to household sync together.
    func confirmGuidedReview(_ review: GuidedReview, selection: GuidedInventory.Preview) async throws -> GuidedReview {
        let owner = review.basis.room.householdId
        guard currentHouseholdId() == owner else { throw GuidedIssue.changed }
        let next = try await store.confirmGuided(review, choosing: selection, files: captureBlobStore, context: context())
        guard currentHouseholdId() == owner else { throw GuidedIssue.changed }
        triggerSync()
        recomputeQuoteAnalyses(homeId: review.basis.room.homeId)
        return next
    }

    /// Photo, measurement and existing review actions cannot create a new
    /// guided batch or turn a temporary frame reference into evidence.
    func decideInventory(_ choice: StoredInventory.Action, batchID: UUID, in basis: WalkthroughRoom) throws {
        guard currentHouseholdId() == basis.room.householdId else { throw GuidedIssue.changed }
        let change = try basis.stored(batchID).choose(choice, context: context())
        try store.saveReview(change.proposal, replacing: change.original, committing: change.events, in: basis)
        if !change.events.isEmpty {
            triggerSync()
            recomputeQuoteAnalyses(homeId: basis.room.homeId)
        }
    }

    private func makeSyncer(householdId: UUID, localOnly: Bool) -> HouseholdSyncer {
        let transport: any SyncTransport
        if localOnly {
            // Keep local deletion and blob operations available without
            // constructing a CKSyncEngine that could work autonomously.
            transport = NullSyncTransport()
        } else if Self.usesFakeSync {
            // DEBUG-only, used for screenshot capture so the sync-status indicator has
            // something other than "no iCloud account" to show without a real one - see
            // DebugLaunchSupport.swift.
            #if HOMER_REHEARSAL
            transport = InMemorySyncTransport(cloud: InMemoryCloud(), householdId: householdId,
                blobDeltasConsumed: ProcessInfo.processInfo.arguments.contains("--homer-seed-offline-files"))
            #else
            transport = InMemorySyncTransport(cloud: InMemoryCloud(), householdId: householdId)
            #endif
        } else {
            #if HOMER_CLOUDKIT_ENTITLED
            // Only a signed build with the real container entitlement defines this condition
            // (ios/project.yml's `HOMER_CLOUDKIT_FLAG`; unsigned builds - `pnpm ios:build`, CI,
            // the simulator run - override it to empty). Constructing a `CKContainer` without a
            // matching entitlement can trap instead of failing gracefully, so this has to be
            // ruled out at compile time, not caught at runtime.
            if let cloudKit = try? CloudKitSyncTransport(
                householdId: householdId, store: store, blobStore: captureBlobStore, documentBlobStore: documentBlobStore,
                keyStore: householdKeyStore,
            ) {
                transport = cloudKit
            } else {
                transport = NullSyncTransport()
            }
            #else
            transport = NullSyncTransport()
            #endif
        }
        return HouseholdSyncer(
            store: store, transport: transport, keyStore: householdKeyStore, blobStore: captureBlobStore,
            documentBlobStore: documentBlobStore,
        )
    }

    private func startObservingIfNeeded() {
        guard observationTasks.isEmpty else { return }

        observationTasks.append(
            Task { [store] in
                do {
                    for try await files in store.observeUploadProblems() { self.uploadProblems = files }
                } catch { self.syncStatus = .error }
            }
        )

        observationTasks.append(
            Task { [store] in
                do {
                    for try await household in store.observeHousehold() {
                        self.household = household
                    }
                } catch {
                    // ValueObservation only fails if the database itself becomes unreadable;
                    // there's nothing more specific to do here than stop updating.
                }
            }
        )
        observationTasks.append(
            Task { [store] in
                do {
                    for try await moves in store.observeMoves() {
                        let live = Set(moves.map(\.id))
                        if self.moves.contains(where: { !live.contains($0.id) }) {
                            self.packingSession.reset()
                        }
                        self.moves = moves
                    }
                } catch {
                }
            }
        )
    }

    private static func loadOrCreateDeviceId() -> UUID {
        let key = "homer.deviceId"
        if let stored = UserDefaults.standard.string(forKey: key), let uuid = UUID(uuidString: stored) {
            return uuid
        }
        let fresh = UUID()
        UserDefaults.standard.set(fresh.uuidString, forKey: key)
        return fresh
    }

    private static var usesFakeSync: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--homer-fake-sync")
        #else
        false
        #endif
    }
}
