import CryptoKit
import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing
@testable import HomerData

/// Deliberately ignores cancellation. The offline path must not depend on the
/// network stack returning at all, even after a request has been canceled.
private actor HeldDiscovery: HouseholdDiscovery {
    private var pending: CheckedContinuation<[UUID], Never>?
    private var arrived: CheckedContinuation<Void, Never>?
    private(set) var requests = 0

    func discoverExistingHouseholds() async throws -> [UUID] {
        requests += 1
        return await withCheckedContinuation { continuation in
            pending = continuation
            arrived?.resume()
            arrived = nil
        }
    }
    func waitForRequest() async {
        if pending != nil { return }
        await withCheckedContinuation { arrived = $0 }
    }
    func answer(_ ids: [UUID]) {
        pending?.resume(returning: ids)
        pending = nil
    }
    func summarize(householdId: UUID) async throws -> HouseholdSummary { throw HouseholdLaunch.Failure.unclear }
}

private final class CheckingKeys: HouseholdKeyStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var created = Set<UUID>()
    private let base = InMemoryHouseholdKeyStore()
    var keys: Set<UUID> { lock.withLock { created } }

    func loadKey(householdId: UUID) throws -> SymmetricKey? { try base.loadKey(householdId: householdId) }
    func store(_ key: SymmetricKey, householdId: UUID) throws {
        try base.store(key, householdId: householdId)
        _ = lock.withLock { created.insert(householdId) }
    }
    func delete(householdId: UUID) throws {
        try base.delete(householdId: householdId)
        _ = lock.withLock { created.remove(householdId) }
    }
}

private struct UnavailableKeys: HouseholdKeyStoring {
    func loadKey(householdId: UUID) throws -> SymmetricKey? { nil }
    func store(_ key: SymmetricKey, householdId: UUID) throws { throw HouseholdLaunch.Failure.unclear }
    func delete(householdId: UUID) throws {}
}

@Suite struct SeattleStartupTests {
    private func folder() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }
    private func database(_ root: URL) -> URL { root.appendingPathComponent("HouseholdDatabase/household.sqlite") }
    private func bootstrap(_ store: HouseholdStore, discovery: any HouseholdDiscovery = NullHouseholdDiscovery(),
                           keys: any HouseholdKeyStoring = InMemoryHouseholdKeyStore()) -> HouseholdBootstrapper {
        HouseholdBootstrapper(store: store, keyStore: keys, discovery: discovery,
                              makeContext: { CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator()) })
    }

    @Test(arguments: ["HouseholdDatabase", "DocumentBlobs", "CaptureBlobs"])
    func blockedDirectoryKeepsEvidenceOutOfTemporaryStorage(_ path: String) throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let keys = InMemoryHouseholdKeyStore()
        let obstacle = root.appendingPathComponent(path)
        let bytes = Data("existing record".utf8)
        try bytes.write(to: obstacle)
        #expect(throws: (any Error).self) { try HouseholdStorage(root: root, keyStore: keys) }
        #expect(try Data(contentsOf: obstacle) == bytes)
        #expect(!FileManager.default.fileExists(atPath: database(root).path))
        try FileManager.default.removeItem(at: obstacle)
        let open = try HouseholdStorage(root: root, keyStore: keys)
        #expect(try open.store.launchState() == .empty)
        #expect(open.documents.fileURL(documentId: UUID()).path.hasPrefix(root.path + "/DocumentBlobs/"))
        #expect(open.captures.fileURL(captureId: UUID()).path.hasPrefix(root.path + "/CaptureBlobs/"))
    }

    @Test func damagedDatabaseNeverOpensAsEmptyOrReplacesTheOriginal() throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let path = database(root)
        try FileManager.default.createDirectory(at: path.deletingLastPathComponent(), withIntermediateDirectories: true)
        let original = Data(repeating: 0x61, count: 512)
        try original.write(to: path)
        for _ in 1...2 {
            #expect(throws: (any Error).self) { try HouseholdStorage(root: root, keyStore: InMemoryHouseholdKeyStore()) }
            #expect(try Data(contentsOf: path) == original)
        }
    }

    @Test(arguments: ["", "-shm", "-wal", "-journal"])
    func refusesToMixDatabasesOrSidecars(_ suffix: String) throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let old = root.appendingPathComponent("household.sqlite")
        let other = URL(fileURLWithPath: database(root).path + suffix)
        try FileManager.default.createDirectory(at: other.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("old".utf8).write(to: old)
        try Data("other".utf8).write(to: other)
        #expect(throws: HouseholdStorage.Failure.conflictingFiles) {
            try HouseholdStorage(root: root, keyStore: InMemoryHouseholdKeyStore())
        }
        #expect(try Data(contentsOf: old) == Data("old".utf8))
        #expect(try Data(contentsOf: other) == Data("other".utf8))
    }

    @Test func resumesOnlyDocumentedMovesAndNeverLosesAJournal() throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let old = root.appendingPathComponent("household.sqlite").path
        let new = database(root)
        let marker = new.deletingLastPathComponent().appendingPathComponent("sqlite-move.json")
        try FileManager.default.createDirectory(at: new.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(["-wal", "-shm", ""]).write(to: marker)
        try Data("db".utf8).write(to: URL(fileURLWithPath: old))
        try Data("wal".utf8).write(to: URL(fileURLWithPath: new.path + "-wal"))
        // An interrupted migration with a missing part must stop even with a marker.
        #expect(throws: HouseholdStorage.Failure.conflictingFiles) {
            try HouseholdStore.migrateLegacyDatabaseIfNeeded(fromLegacyPath: old, toNewPath: new.path)
        }
        try Data("shm".utf8).write(to: URL(fileURLWithPath: old + "-shm"))
        for _ in 1...2 { try HouseholdStore.migrateLegacyDatabaseIfNeeded(fromLegacyPath: old, toNewPath: new.path) }
        for (suffix, text) in [("", "db"), ("-wal", "wal"), ("-shm", "shm")] {
            #expect(try Data(contentsOf: URL(fileURLWithPath: new.path + suffix)) == Data(text.utf8))
            #expect(!FileManager.default.fileExists(atPath: old + suffix))
        }
        #expect(!FileManager.default.fileExists(atPath: marker.path))
    }

    @Test func localChoiceWinsBeforeUncooperativeDiscoveryReturnsAndSurvivesRestart() async throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let keys = CheckingKeys()
        let held = HeldDiscovery()
        let localID: UUID
        do {
            let storage = try HouseholdStorage(root: root, keyStore: keys)
            let start = bootstrap(storage.store, discovery: held, keys: keys)
            let originally = Task { await start.bootstrap() }
            await held.waitForRequest()
            #expect(start.currentStatus() == .looking)
            #expect(try storage.store.launchState() == .empty)
            let result = await start.startFreshOnThisDevice()
            localID = try #require(try storage.store.launchState().id)
            #expect(result == .ready(householdId: localID))
            #expect(try storage.store.launchState().action(for: localID) == .stayOffline)
            await held.answer([UUID(), UUID()])
            #expect(await originally.value == result)
            #expect(start.currentStatus() == result)
            #expect(try storage.store.eventCount() == 1)
        }
        let reopened = try HouseholdStorage(root: root, keyStore: keys)
        let returned = bootstrap(reopened.store, discovery: held, keys: keys)
        #expect(await returned.bootstrap() == .ready(householdId: localID))
        #expect(await held.requests == 1)
        #expect(keys.keys == [localID])
        #expect(try reopened.store.launchState() == .localOnly(localID))
        #expect(throws: HouseholdLaunch.Failure.changed) { try reopened.store.confirmHouseholdForSync(householdId: UUID(), account: "first") }
        #expect(throws: HouseholdLaunch.Failure.changed) { try reopened.store.launchState().action(for: UUID()) }
        #expect(try reopened.store.launchState().action(for: localID) == .stayOffline)
        try reopened.store.confirmHouseholdForSync(householdId: localID, account: "first")
        #expect(try reopened.store.launchState().action(for: localID) == .openLocally)
    }

    @Test func failureToSaveOrClearAnUploadBlockCannotChangeConsent() async throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let keys = CheckingKeys()
        let storage = try HouseholdStorage(root: root, keyStore: keys)
        let sql = try DatabaseQueue(path: database(root).path)
        let start = bootstrap(storage.store, keys: keys)
        try await sql.write { db in
            try db.execute(sql: """
                CREATE TRIGGER full BEFORE INSERT ON householdLocalOnlyFlags
                BEGIN SELECT RAISE(ABORT,'Disk full during setup'); END
                """)
        }
        #expect(await start.startFreshOnThisDevice() == .idle)
        #expect(start.lastError != nil)
        #expect(keys.keys.isEmpty)
        #expect(try storage.store.launchState() == .empty)
        #expect(try storage.store.eventCount() == 0)
        try await sql.write { db in
            try db.execute(sql: "DROP TRIGGER full")
            try db.execute(sql: """
                CREATE TRIGGER locked BEFORE DELETE ON householdLocalOnlyFlags
                BEGIN SELECT RAISE(ABORT,'Interrupted'); END
                """)
        }
        let status = await start.startFreshOnThisDevice()
        let id = try #require(try storage.store.launchState().id)
        #expect(keys.keys == [id])
        #expect(status == .ready(householdId: id))
        #expect(start.lastError == nil)
        #expect(throws: (any Error).self) { try storage.store.confirmHouseholdForSync(householdId: id, account: "second") }
        #expect(try storage.store.launchState() == .localOnly(id))
    }

    @Test func aBrokenRowCannotTriggerFreshStartOrDiscovery() async throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = try HouseholdStorage(root: root, keyStore: InMemoryHouseholdKeyStore())
        let sql = try DatabaseQueue(path: database(root).path)
        try await sql.write { db in try db.execute(sql: "INSERT INTO households (id) VALUES ('unreadable')") }
        let held = HeldDiscovery()
        let start = bootstrap(storage.store, discovery: held)
        #expect(await start.bootstrap() == .idle)
        #expect(start.lastError != nil)
        #expect(await start.startFreshOnThisDevice() == .idle)
        #expect(await held.requests == 0)
        #expect(try storage.store.eventCount() == 0)
    }

    @Test func anUnconfirmedStartCanSaveButCannotBindOrUpload() async throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let keys = CheckingKeys()
        let local = try HouseholdStorage(root: root, keyStore: keys)
        let start = bootstrap(local.store, keys: keys)
        _ = await start.startFreshOnThisDevice()
        let id = try #require(try local.store.launchState().id)
        let context = CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator())
        let opening = try MoveOpening(household: id, origin: MoveAddress.locality(city: "Seattle", state: "WA"),
            destination: MoveAddress.locality(), date: nil,
            start: .extra(.init(amountCents: 240055, currency: "USD"), reason: nil), context: context)
        try local.store.append(opening.events)
        let cloud = InMemoryCloud()
        let reader = InMemorySyncTransport(cloud: cloud, householdId: id)
        let writer = InMemorySyncTransport(cloud: cloud, householdId: id)
        let syncer = HouseholdSyncer(store: local.store, transport: writer, keyStore: keys,
            blobStore: local.captures, documentBlobStore: local.documents)
        writer.simulateSignedInAccount("first")
        #expect(await syncer.status == .iCloudOff)
        try await syncer.syncOnce()
        #expect(try await reader.downloadNewEnvelopes().isEmpty)
        #expect(try await reader.downloadHouseholdKey(householdId: id) == nil)
        #expect(try local.store.pendingEnvelopes().count == 5)
        #expect(try local.store.moveBoard(id: opening.id)?.charges.count == 1)

        // No account was bound or allowed to upload while the device was offline.
        writer.simulateSignedInAccount("second")
        try local.store.confirmHouseholdForSync(householdId: id, account: "second")
        try await syncer.syncOnce()
        #expect(try await reader.downloadNewEnvelopes().count == 5)
        #expect(try await reader.downloadHouseholdKey(householdId: id) != nil)
        #expect(await syncer.status == .synced)

        // A stale chooser cannot switch an established household to another zone.
        let attempt = await start.adopt(UUID(), captureBlobStore: local.captures, documentBlobStore: local.documents)
        #expect(attempt == .ready(householdId: id))
        #expect(start.lastError != nil)
        #expect(try local.store.launchState() == .established(id))
        #expect(try local.store.moveBoard(id: opening.id)?.charges.count == 1)
    }

    @Test func unavailableKeyDoesNotCreateAnUnusableHousehold() async throws {
        let store = try HouseholdStore()
        let start = bootstrap(store, keys: UnavailableKeys())
        #expect(await start.bootstrap() == .idle)
        #expect(start.lastError != nil)
        #expect(try store.launchState() == .empty)
        #expect(try store.eventCount() == 0)
    }

    @Test func lateForegroundDiscoveryDoesNotOverrideConfirmation() async throws {
        let store = try HouseholdStore()
        let held = HeldDiscovery()
        let start = bootstrap(store, discovery: held)
        let first = await start.startFreshOnThisDevice()
        let id = try #require(try store.launchState().id)
        let rechecking = Task { await start.recheckForOtherHouseholdsIfLocalOnly() }
        await held.waitForRequest()
        try store.confirmHouseholdForSync(householdId: id, account: "second")
        await held.answer([UUID()])
        #expect(await rechecking.value == first)
        #expect(start.currentStatus() == first)
        #expect(try store.launchState() == .established(id))
    }

    @Test func remoteChoiceCannotBecomeAFreshHouseholdWhileRestoring() async throws {
        let store = try HouseholdStore()
        let held = HeldDiscovery()
        let start = bootstrap(store, discovery: held)
        let result = Task { await start.bootstrap() }
        await held.waitForRequest()
        let id = UUID()
        await held.answer([id])
        let selected = await result.value
        #expect(selected == .ready(householdId: id))
        #expect(try store.launchState().action(for: id) == .restore)
        #expect(await start.startFreshOnThisDevice() == selected)
        #expect(await start.bootstrap() == selected)
        #expect(try store.eventCount() == 0)
    }
}
