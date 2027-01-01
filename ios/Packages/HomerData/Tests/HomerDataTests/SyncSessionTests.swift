import CloudKit
import CryptoKit
import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

/// Pause after a real in-memory operation has generated its answer. Make
/// the requested change before the caller gets that answer.
private final class Intercept: SessionTransport, OriginalDownloading, @unchecked Sendable {
    enum Step {
        case send, receive, key, photo, paper, uploadPhoto, uploadPaper, deleteEvent, deletePhoto, deletePaper, restore
    }
    let base: InMemorySyncTransport
    private let lock = NSLock()
    private var action: (Step, @Sendable () -> Void)?
    private var interactions: [Step] = []
    init(_ base: InMemorySyncTransport) { self.base = base }

    func after(_ point: Step, _ work: @escaping @Sendable () -> Void) {
        lock.withLock { action = (point, work) }
    }
    var fired: Bool { lock.withLock { action == nil } }
    var visits: [Step] { lock.withLock { interactions } }
    private func on(_ step: Step) async {
        let trigger: (@Sendable () -> Void)? = lock.withLock {
            interactions.append(step)
            guard action?.0 == step else { return nil }
            defer { action = nil }
            return action?.1
        }
        if let trigger {
            await Task.yield()
            trigger()
        }
    }
    var selectedHousehold: UUID? { base.selectedHousehold }
    var accountRevision: UInt64 { base.accountRevision }
    var currentAccountID: String? { base.currentAccountID }
    var availability: TransportAvailability { base.availability }
    var pendingRecordIssue: TransportAvailability? { get async { await base.pendingRecordIssue } }
    var copyService: CopyService { .rehearsal }
    func deliveryFailed() { base.deliveryFailed() }
    func fetchOriginal(_ request: OriginalRequest) async throws -> Data? {
        let value = try await base.fetchOriginal(request)
        await on(.restore)
        return value
    }
    func upload(_ envelopes: [EventEnvelope]) async throws -> [EventEnvelope] {
        let value = try await base.upload(envelopes)
        await on(.send)
        return value
    }
    func downloadNewEnvelopes() async throws -> [EventEnvelope] {
        let value = try await base.downloadNewEnvelopes()
        await on(.receive)
        return value
    }
    func deleteEvents(ids: [UUID]) async throws -> DeletionOutcome {
        let value = try await base.deleteEvents(ids: ids)
        await on(.deleteEvent)
        return value
    }
    func confirmedEventDeletions(ids: [UUID]) async throws -> Set<UUID> {
        let value = try await base.confirmedEventDeletions(ids: ids)
        await on(.deleteEvent)
        return value
    }
    func queueBlobUpload(_ upload: BlobUpload) async throws -> BlobUploadOutcome {
        let value = try await base.queueBlobUpload(upload)
        await on(.uploadPhoto)
        return value
    }
    func downloadBlob(captureId: UUID) async throws -> Data? {
        let value = try await base.downloadBlob(captureId: captureId)
        await on(.photo)
        return value
    }
    func queueBlobDeletion(captureId: UUID) async throws -> DeletionOutcome {
        let value = try await base.queueBlobDeletion(captureId: captureId)
        await on(.deletePhoto)
        return value
    }
    func queueHouseholdKeyUpload(_ upload: HouseholdKeyUpload) async throws {
        try await base.queueHouseholdKeyUpload(upload)
    }
    func downloadHouseholdKey(householdId: UUID) async throws -> Data? {
        let value = try await base.downloadHouseholdKey(householdId: householdId)
        await on(.key)
        return value
    }
    func queueDocumentBlobUpload(_ upload: DocumentBlobUpload) async throws -> BlobUploadOutcome {
        let value = try await base.queueDocumentBlobUpload(upload)
        await on(.uploadPaper)
        return value
    }
    func downloadDocumentBlob(documentId: UUID) async throws -> Data? {
        let value = try await base.downloadDocumentBlob(documentId: documentId)
        await on(.paper)
        return value
    }
    func queueDocumentBlobDeletion(documentId: UUID) async throws -> DeletionOutcome {
        let value = try await base.queueDocumentBlobDeletion(documentId: documentId)
        await on(.deletePaper)
        return value
    }

    func device(_ files: HouseholdStorage, _ keys: any HouseholdKeyStoring) -> HouseholdSyncer {
        HouseholdSyncer(
            store: files.store, transport: self, keyStore: keys, blobStore: files.captures,
            documentBlobStore: files.documents)
    }
}

@Suite struct SyncSessionTests {
    @Test(arguments: [nil, "", " ", "id\n"] as [String?])
    func noKnownLoginCannotReadOrSendOrBind(value: String?) async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        h.tracking.simulateSignedInAccount(value)
        let track = Intercept(h.tracking)
        let device = track.device(h.files, h.keys)
        #expect(await device.status == .error)
        try await device.syncOnce()
        #expect(try h.store.boundAccountID(householdId: h.owner) == nil)
        #expect(try !h.store.pendingEnvelopes().isEmpty)
        #expect(track.visits.isEmpty)
    }

    @Test func loginCheckAloneDoesNotBindAndTwoDifferentHouseholdsCannotShareAnOutbox() async throws {
        let cloud = InMemoryCloud()
        let h = try OfflineHouse(cloud: cloud)
        defer { h.close() }
        #expect(await h.sync.status == .syncing)
        #expect(try h.store.boundAccountID(householdId: h.owner) == nil)
        let other = UUID()
        let track = Intercept(InMemorySyncTransport(cloud: cloud, householdId: other))
        let device = track.device(h.files, h.keys)
        try await device.syncOnce()
        #expect(track.visits.isEmpty)
        #expect(try h.store.boundAccountID(householdId: h.owner) == nil)
        #expect(cloud.envelopeCount(forHousehold: h.owner) == 0)
        #expect(cloud.envelopeCount(forHousehold: other) == 0)
    }

    @Test func failedOrUnavailableBindingMakesZeroCalls() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let track = Intercept(h.tracking)
        let device = track.device(h.files, h.keys)
        let queue = try DatabaseQueue(path: h.folder.appendingPathComponent("HouseholdDatabase/household.sqlite").path)
        try await queue.write { db in
            try db.execute(
                sql: """
                    CREATE TRIGGER stop BEFORE INSERT ON householdAccountBindings
                    BEGIN SELECT RAISE(FAIL, 'No space'); END
                    """)
        }
        await #expect(throws: DatabaseError.self) { try await device.syncOnce() }
        #expect(track.visits.isEmpty)
        try await queue.write { db in
            try db.execute(sql: "DROP TRIGGER stop")
            try db.execute(sql: "ALTER TABLE householdAccountBindings RENAME TO blocked")
        }
        await #expect(throws: DatabaseError.self) { try await device.syncOnce() }
        #expect(track.visits.isEmpty)
    }

    @Test func shutdownBeforeAnyPassPermanentlyStopsTheSession() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let track = Intercept(h.tracking)
        let device = track.device(h.files, h.keys)
        device.shutdown()
        try await device.syncOnce()
        #expect(track.visits.isEmpty)
        #expect(try h.store.boundAccountID(householdId: h.owner) == nil)
        #expect(try h.store.moveBoard(id: h.move) != nil)
    }
}

extension SyncSessionTests {
    private enum Stop: Sendable, CaseIterable { case shut, switchAccount, returnToSame }
    private typealias Point = Intercept.Step

    private func stop(_ change: Stop, _ track: Intercept, _ device: HouseholdSyncer, after step: Point) {
        track.after(step) { [weak device, base = track.base] in
            switch change {
            case .shut: device?.shutdown()
            case .switchAccount: base.simulateSignedInAccount("other")
            case .returnToSame:
                base.simulateSignedInAccount(nil)
                base.simulateSignedInAccount(InMemorySyncTransport.defaultAccountID)
            }
        }
    }

    @Test(arguments: [Point.receive, .key, .photo, .paper], Stop.allCases)
    private func lateDownloadsStayOutUntilAFreshPass(step: Point, change: Stop) async throws {
        let cloud = InMemoryCloud()
        let h = try OfflineHouse(cloud: cloud)
        defer { h.close() }
        let photo = try h.capture(Data("table leg".utf8))
        let (paper, _) = try h.addPDF()
        try await h.sync.syncOnce()
        let keys = InMemoryHouseholdKeyStore()
        let files = try HouseholdStorage(root: h.folder.appendingPathComponent("reader"), keyStore: keys)
        let track = Intercept(InMemorySyncTransport(cloud: cloud, householdId: h.owner))
        let device = track.device(files, keys)
        let chosen = try #require(CloudScope(h.owner, InMemorySyncTransport.defaultAccountID))
        try files.store.selectForRestore(chosen)
        stop(change, track, device, after: step)
        await #expect(throws: CancellationError.self) { try await device.syncOnce() }
        #expect(track.fired)
        #expect(track.visits.last == step)
        switch step {
        case .receive:
            #expect(try files.store.eventCount() == 0)
            #expect(try files.store.selectedRestore() == chosen)
        case .key: #expect(try keys.loadKey(householdId: h.owner) == nil)
        case .photo: #expect(!files.captures.hasLocalFile(captureId: photo.id.subject))
        case .paper: #expect(!files.documents.hasLocalFile(documentId: paper.id.subject))
        default: Issue.record("Unexpected interruption")
        }
        if change == .switchAccount {
            #expect(await device.status == .differentAccount)
            let before = track.visits
            try await device.syncOnce()
            #expect(before == track.visits)
        }
        track.base.simulateSignedInAccount(InMemorySyncTransport.defaultAccountID)
        let next = track.device(files, keys)
        try await next.syncOnce()
        #expect(try files.store.moveBoard(id: h.move) != nil)
        #expect(try keys.loadKey(householdId: h.owner) == h.key)
        #expect(files.captures.hasLocalFile(captureId: photo.id.subject))
        #expect(files.documents.hasLocalFile(documentId: paper.id.subject))
        #expect(await next.status == .synced)
    }

    @Test(arguments: [Point.send, .uploadPaper, .uploadPhoto, .deleteEvent, .deletePhoto, .deletePaper], Stop.allCases)
    private func lateConfirmationsLeaveTheLocalOutboxIntact(step: Point, change: Stop) async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let photo = try h.capture(Data("table leg".utf8))
        let (paper, _) = try h.addPDF()
        if [.deleteEvent, .deletePhoto, .deletePaper].contains(step) {
            try await h.sync.syncOnce()
            try h.remove(paper)
            try h.remove(photo)
        }
        let track = Intercept(h.tracking)
        let device = track.device(h.files, h.keys)
        stop(change, track, device, after: step)
        await #expect(throws: CancellationError.self) { try await device.syncOnce() }
        #expect(track.fired)
        #expect(track.visits.last == step)
        switch step {
        case .send: #expect(try !h.store.pendingEnvelopes().isEmpty)
        case .uploadPaper: #expect(try h.store.pendingDocumentBlobUploads().map(\.documentId) == [paper.id.subject])
        case .uploadPhoto: #expect(try h.store.pendingBlobUploads().map(\.captureId) == [photo.id.subject])
        case .deleteEvent: #expect(try !h.store.pendingEventDeletions().isEmpty)
        case .deletePhoto: #expect(try h.store.pendingBlobDeletions() == [photo.id.subject])
        case .deletePaper: #expect(try h.store.pendingDocumentBlobDeletions() == [paper.id.subject])
        default: Issue.record("Unexpected interruption")
        }
        track.base.simulateSignedInAccount(InMemorySyncTransport.defaultAccountID)
        let next = track.device(h.files, h.keys)
        try await next.syncOnce()
        #expect(await next.status == .synced)
    }

    @Test func evenAReturnToTheOriginalAccountRequiresANewRecoveryRequest() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let (paper, _) = try h.addPDF()
        try await h.sync.syncOnce()
        let track = Intercept(h.tracking)
        let device = track.device(h.files, h.keys)
        let local = h.recovery.local(paper)
        try local.purge()
        stop(.returnToSame, track, device, after: .restore)
        await #expect(throws: FileRecoveryError.account) { try await device.recovery.restore(paper, using: .cloud) }
        #expect(track.fired)
        #expect(try local.read() == nil)
        #expect(try await device.recovery.restore(paper, using: .cloud) == .restored)
    }
}

private actor CountPasses {
    private(set) var count = 0
    private(set) var peak = 0
    private(set) var processed = 0
    private var waiting = 0
    private var running = 0
    func edit() { waiting += 1 }
    func run() async {
        running += 1
        peak = max(peak, running)
        count += 1
        processed = waiting
        for _ in 0..<30 { await Task.yield() }
        running -= 1
    }
}

extension SyncSessionTests {
    @Test func concurrentLocalWritesCannotRaceForTheSameRemoteCursor() async throws {
        let counter = CountPasses()
        let queue = SyncQueue()
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<75 {
                group.addTask {
                    await counter.edit()
                    try await queue.run { await counter.run() }
                }
            }
            try await group.waitForAll()
        }
        #expect(await counter.peak == 1)
        #expect(await counter.processed == 75)
        let count = await counter.count
        try await queue.run { await counter.run() }
        #expect(await counter.count == count + 1)
    }

    @Test func failedLocalApplyRestartsTheSimulatedFetchFromTheLastSafeState() async throws {
        let cloud = InMemoryCloud()
        let h = try OfflineHouse(cloud: cloud)
        defer { h.close() }
        try await h.sync.syncOnce()
        let keys = InMemoryHouseholdKeyStore()
        let path = h.folder.appendingPathComponent("recover")
        let files = try HouseholdStorage(root: path, keyStore: keys)
        let selected = try #require(CloudScope(h.owner, InMemorySyncTransport.defaultAccountID))
        try files.store.selectForRestore(selected)
        let device = Intercept(InMemorySyncTransport(cloud: cloud, householdId: h.owner)).device(files, keys)
        let database = try DatabaseQueue(path: path.appendingPathComponent("HouseholdDatabase/household.sqlite").path)
        try await database.write { db in
            try db.execute(
                sql: """
                    CREATE TRIGGER stop BEFORE INSERT ON events
                    BEGIN SELECT RAISE(FAIL, 'No space'); END
                    """)
        }
        await #expect(throws: DatabaseError.self) { try await device.syncOnce() }
        #expect(try files.store.eventCount() == 0)
        #expect(try files.store.selectedRestore() == selected)
        try await database.write { db in try db.execute(sql: "DROP TRIGGER stop") }
        try await device.syncOnce()
        #expect(try files.store.moveBoard(id: h.move) != nil)
        #expect(try files.store.selectedRestore() == nil)
        #expect(await device.status == .synced)
    }
}
