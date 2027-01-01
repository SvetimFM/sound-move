import CryptoKit
import Foundation
import GRDB
import HomerDomain
import Testing

@testable import HomerData

private struct UnavailableRemoval: HouseholdKeyStoring {
    let base: InMemoryHouseholdKeyStore
    let removed: Bool

    func loadKey(householdId: UUID) throws -> SymmetricKey? { try base.loadKey(householdId: householdId) }
    func store(_ key: SymmetricKey, householdId: UUID) throws { try base.store(key, householdId: householdId) }
    func delete(householdId: UUID) throws {
        if removed { try base.delete(householdId: householdId) }
        throw HouseholdLaunch.Failure.changed
    }
}

@Suite struct SwitchCleanupTests {
    enum Interruption: CaseIterable, Sendable { case firstDirectory, secondDirectory, key, afterKey }

    @Test(arguments: Interruption.allCases)
    func nothingNewCanArriveBeforeCleanupAndRetryCannotEraseTheReplacement(step: Interruption) throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let manager = FileManager.default
        let a = try h.capture(Data("old".utf8))
        let (b, _) = try h.addPDF()
        let first = h.recovery.local(a)
        let second = h.recovery.local(b)
        let originals = [first, second]
        for item in originals {
            for path in item.saved { try Data("stored".utf8).write(to: path) }
        }

        try h.store.markHouseholdLocalOnlyUnconfirmed(householdId: h.owner)
        let next = try Commands.createHousehold(context: h.household.command())
        let chosen = try #require(CloudScope(next[0].householdId, "selected"))
        let failed = UnavailableRemoval(base: h.keys, removed: step == .afterKey)
        let oldPath: URL?
        switch step {
        case .firstDirectory: oldPath = first.url.deletingLastPathComponent()
        case .secondDirectory: oldPath = second.url.deletingLastPathComponent()
        default: oldPath = nil
        }
        let aside = h.folder.appendingPathComponent("heldAside")
        if let oldPath { try manager.moveItem(at: oldPath, to: aside) }
        #expect(throws: (any Error).self) {
            try h.store.wipeLocalHouseholdCompletely(
                householdId: h.owner, captureBlobStore: h.files.captures, documentBlobStore: h.files.documents,
                keyStore: failed, replacingWith: chosen)
        }
        if let oldPath { try manager.moveItem(at: aside, to: oldPath) }
        #expect(try h.store.isHouseholdWiped(householdId: h.owner))
        #expect(try h.store.pendingSwitch() == h.owner)
        #expect(try h.store.eventCount() == 0)
        #expect(try (first.read() != nil) == (step == .firstDirectory))
        #expect(try (second.read() != nil) == (oldPath != nil))
        #expect(try (h.keys.loadKey(householdId: h.owner) == nil) == (step == .afterKey))
        #expect(throws: HouseholdLaunch.Failure.changed) { try h.store.launchState() }
        #expect(throws: HouseholdLaunch.Failure.changed) { try h.store.receive(next, for: chosen) }
        #expect(throws: HouseholdLaunch.Failure.changed) { try h.store.appendNative(next) }
        #expect(throws: HouseholdLaunch.Failure.changed) { try h.store.appendHouseholdCreationIfNoneExists(next) }
        #expect(throws: HouseholdLaunch.Failure.changed) {
            try h.store.finishSwitch(
                from: chosen.household, captures: h.files.captures, documents: h.files.documents, keys: h.keys)
        }
        #expect(throws: HouseholdStorage.Failure.finishingSwitch) {
            try HouseholdStorage(root: h.folder, keyStore: failed)
        }
        #expect(try h.store.pendingSwitch() == h.owner)

        let reopened = try HouseholdStorage(root: h.folder, keyStore: h.keys)
        #expect(try reopened.store.pendingSwitch() == nil)
        #expect(try reopened.store.selectedRestore() == chosen)
        #expect(try h.keys.loadKey(householdId: h.owner) == nil)
        for item in originals {
            #expect(try item.read() == nil)
            #expect(!item.hasSavedCopy)
        }
        try reopened.store.receive(next, for: chosen)
        #expect(try reopened.store.launchState() == .established(chosen.household))

        let newId = UUID()
        let key = try h.keys.keyCreatingIfNeeded(householdId: chosen.household)
        try reopened.documents.encryptAndSave(
            plaintext: Data("a new agreement".utf8), householdId: chosen.household, documentId: newId)
        let file = ProtectedBlob(url: reopened.documents.fileURL(documentId: newId))
        let before = try #require(try file.read())
        try h.store.finishSwitch(from: h.owner, captures: h.files.captures, documents: h.files.documents, keys: h.keys)
        #expect(throws: HouseholdLaunch.Failure.changed) {
            try h.store.wipeLocalHouseholdCompletely(
                householdId: h.owner, captureBlobStore: h.files.captures, documentBlobStore: h.files.documents,
                keyStore: h.keys)
        }
        #expect(try reopened.store.launchState() == .established(chosen.household))
        #expect(try file.read() == before)
        #expect(try h.keys.loadKey(householdId: chosen.household) == key)
    }

    @Test func failedReceiptCannotBeginOrPartiallyCommitTheSwitch() throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let (paper, _) = try h.addPDF()
        let source = h.recovery.local(paper)
        let data = try #require(try source.read())
        let key = try h.key
        try h.store.markHouseholdLocalOnlyUnconfirmed(householdId: h.owner)
        let db = try DatabaseQueue(path: h.folder.appendingPathComponent("HouseholdDatabase/household.sqlite").path)
        try db.write { db in
            try db.execute(
                sql: """
                    CREATE TRIGGER refuse BEFORE INSERT ON switchCleanup
                    BEGIN SELECT RAISE(ABORT, 'No space'); END
                    """)
        }
        let chosen = try #require(CloudScope(UUID(), "selected"))
        #expect(throws: DatabaseError.self) {
            try h.store.wipeLocalHouseholdCompletely(
                householdId: h.owner, captureBlobStore: h.files.captures, documentBlobStore: h.files.documents,
                keyStore: h.keys, replacingWith: chosen)
        }
        #expect(try h.store.pendingSwitch() == nil)
        #expect(try h.store.boundAccountID(householdId: chosen.household) == nil)
        #expect(try h.store.launchState() == .localOnly(h.owner))
        #expect(try h.store.moveBoard(id: h.move) != nil)
        #expect(try h.keys.loadKey(householdId: h.owner) == key)
        #expect(try source.read() == data)
    }

    @Test func switchedStorageCanNeverPurgeThroughADirectoryLink() throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let manager = FileManager.default
        let old = try h.capture(Data("pickup".utf8))
        let directory = h.recovery.local(old).url.deletingLastPathComponent()
        let held = h.folder.appendingPathComponent("other")
        try manager.moveItem(at: directory, to: held)
        try manager.createSymbolicLink(at: directory, withDestinationURL: held)
        #expect(throws: HouseholdStorage.Failure.unreadableDirectory) {
            try h.files.captures.removeAllLocalFiles()
        }
        #expect(try !manager.contentsOfDirectory(atPath: held.path).isEmpty)
    }
}
