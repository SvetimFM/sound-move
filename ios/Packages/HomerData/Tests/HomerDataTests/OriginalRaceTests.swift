import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct OriginalRaceTests {
    enum Change: CaseIterable, Sendable {
        case removeSubject, removeMove, retire, wipe, account, key, cancel, replace, denyGateway
    }

    @Test(arguments: Change.allCases, [false, true])
    func delayedAnswerDoesNotResurrectOrReplaceNewerFiles(change: Change, document: Bool) async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let file = try document ? h.addPDF().0 : h.capture(Data("photo".utf8))
        try await h.sync.syncOnce()
        let local = h.recovery.local(file)
        let remote = try #require(try local.read())
        try local.quarantine(local.position)
        if document { try h.store.setDocumentNetwork(true, householdID: h.owner, documentID: file.id.subject) }
        let reader = RecordingRead()
        let recovery = h.recovery(reader)
        await reader.onRead { [weak recovery] _ in
            switch change {
            case .removeSubject: try h.remove(file)
            case .removeMove:
                let review = try h.store.reviewMoveRemoval(h.move, in: h.owner)
                try h.store.removeMove(review, context: h.household.command())
                _ = try h.sync.clearRemovedFiles()
            case .retire: recovery?.stop()
            case .wipe:
                try h.store.wipeLocalHouseholdCompletely(
                    householdId: h.owner, captureBlobStore: h.files.captures,
                    documentBlobStore: h.files.documents, keyStore: h.keys)
            case .account: try h.store.markHouseholdLocalOnlyUnconfirmed(householdId: h.owner)
            case .key: try h.keys.delete(householdId: h.owner)
            case .cancel: withUnsafeCurrentTask { $0?.cancel() }
            case .replace:
                // Complete a second user action before releasing the first answer.
                let other = try await h.recovery.restore(file, using: .preserved)
                #expect(other == .restored)
            case .denyGateway: _ = try h.store.setOnlinePaused(true, from: h.store.onlineSettings())
            }
            return remote
        }
        let task = Task { try await recovery.restore(file, using: .cloud) }
        switch change {
        case .denyGateway:
            // Revoking a quote grant cannot be undone by file recovery.
            // The private iCloud read is independent of the optional gateway.
            #expect(try await task.value == .restored)
            #expect(try h.store.onlineSettings().paused)
            #expect(try h.store.onlineSettings().documents.isEmpty)
            #expect(try local.read() == remote)
        case .cancel:
            await #expect(throws: CancellationError.self) { try await task.value }
        case .key:
            await #expect(throws: FileRecoveryError.locked) { try await task.value }
        default:
            await #expect(throws: FileRecoveryError.changed) { try await task.value }
        }
        #expect(await reader.requests.count == 1)
        switch change {
        case .removeSubject, .removeMove, .wipe:
            #expect(local.position == .absent && !local.hasSavedCopy)
            await #expect(throws: FileRecoveryError.changed) { try await recovery.choices(for: file) }
            if document {
                #expect(try h.store.document(id: file.id.subject) == nil)
            } else {
                #expect(try h.store.capture(id: file.id.subject) == nil)
            }
        case .replace, .denyGateway:
            #expect(try local.read() == remote)
            #expect(!FileManager.default.fileExists(atPath: local.saved[1].path))
        default:
            #expect(local.position == .absent && local.hasSavedCopy)
        }
    }

    @Test func aRemoteDeletionBeatsRecoveryAndAllSavedCopies() async throws {
        let cloud = InMemoryCloud()
        let h = try OfflineHouse(cloud: cloud)
        defer { h.close() }
        let (doc, _) = try h.addPDF()
        try await h.sync.syncOnce()
        let secondKeys = InMemoryHouseholdKeyStore()
        let other = try HouseholdStorage(root: h.folder.appendingPathComponent("second"), keyStore: secondKeys)
        let second = HouseholdSyncer(
            store: other.store, transport: InMemorySyncTransport(cloud: cloud, householdId: h.owner),
            keyStore: secondKeys, blobStore: other.captures, documentBlobStore: other.documents)
        defer { second.shutdown() }
        try await second.syncOnce()
        try await second.syncOnce()
        let local = h.recovery.local(doc)
        let data = try #require(try local.read())
        try local.quarantine(local.position)
        let incoming = RecordingRead { _ in
            try second.deleteDocument(householdId: h.owner, documentId: doc.id.subject, context: h.household.command())
            try await second.syncOnce()
            try await h.sync.syncOnce()
            return data
        }
        await #expect(throws: FileRecoveryError.changed) { try await h.recovery(incoming).restore(doc, using: .cloud) }
        #expect(try h.store.isDocumentTombstoned(documentId: doc.id.subject))
        #expect(local.position == .absent && !local.hasSavedCopy)
        try h.sync.consumeDocumentBlobCiphertext(documentId: doc.id.subject, ciphertext: data)
        #expect(local.position == .absent && !local.hasSavedCopy)
        #expect(try h.list.files.isEmpty)
    }
}
