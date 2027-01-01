import CryptoKit
import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

extension OfflineHouse {
    fileprivate func check(_ file: OriginalFile, url: URL? = nil, owner: UUID? = nil) -> Bool {
        let upload: UploadCheck
        let path = url ?? recovery.local(file).url
        if file.id.document {
            upload = .document(.init(documentId: file.id.subject, householdId: owner ?? self.owner, fileURL: path))
        } else {
            upload = .photo(.init(captureId: file.id.subject, householdId: owner ?? self.owner, fileURL: path))
        }
        return upload.allows(store: store, keys: keys, photos: files.captures, papers: files.documents)
    }

    fileprivate func remote(_ file: OriginalFile) async throws -> Data? {
        if file.id.document { return try await tracking.downloadDocumentBlob(documentId: file.id.subject) }
        return try await tracking.downloadBlob(captureId: file.id.subject)
    }
}

@Suite struct UploadCheckTests {
    @Test func heldPDFCanBeRepairedWithoutDelayingAnotherFileOrADeletion() async throws {
        let cloud = InMemoryCloud()
        let h = try OfflineHouse(cloud: cloud)
        defer { h.close() }
        let trash = try h.capture(Data("delete during next upload".utf8))
        try await h.sync.syncOnce()
        #expect(try await h.remote(trash) != nil)
        let (paper, data) = try h.addPDF()
        let picture = try h.capture(Data("a live receipt".utf8))
        let local = h.recovery.local(paper)
        let wrong = Data(repeating: 46, count: data.count)
        try h.files.documents.encryptAndSave(plaintext: wrong, householdId: h.owner, documentId: paper.id.subject)
        let held = try #require(try local.read())
        try h.remove(trash)
        try await h.sync.syncOnce()
        #expect(try await h.remote(trash) == nil)
        #expect(try await h.remote(picture) != nil)
        #expect(try await h.remote(paper) == nil)
        #expect(try h.store.pendingDocumentBlobUploads().map(\.documentId) == [paper.id.subject])
        #expect(try local.read() == held && !local.hasSavedCopy)
        let problems = try h.store.uploadsNeedingReview()
        #expect(problems == [paper.id.subject])
        #expect(try h.household.board.includesAnyFile(in: problems))
        #expect(try !h.household.board.includesAnyFile(in: [UUID()]))
        #expect(await h.sync.status != .synced)
        let rejected = try h.plain(wrong)
        await #expect(throws: FileRecoveryError.mismatch) { try await h.recovery.restore(paper, using: .pdf(rejected)) }
        try await h.sync.syncOnce()
        #expect(try await h.remote(paper) == nil)
        let right = try h.plain(data)
        #expect(try await h.recovery.restore(paper, using: .pdf(right)) == .restored)
        #expect(try h.store.uploadsNeedingReview().isEmpty)
        #expect(try await h.remote(paper) == nil)
        try await h.sync.syncOnce()
        let delivered = try #require(try await h.remote(paper))
        #expect(try BlobDescriptor(paper).verify(delivered, key: h.key))
        #expect(try Data(contentsOf: local.saved[0]) == held)
        #expect(try h.store.pendingDocumentBlobUploads().isEmpty)
        let keys = InMemoryHouseholdKeyStore()
        let second = try HouseholdStorage(root: h.folder.appendingPathComponent("second"), keyStore: keys)
        let device = HouseholdSyncer(
            store: second.store, transport: InMemorySyncTransport(cloud: cloud, householdId: h.owner),
            keyStore: keys, blobStore: second.captures, documentBlobStore: second.documents)
        try await device.syncOnce()
        let received = try #require(
            try second.documents.verifiedDecryptedData(
                householdId: h.owner,
                documentId: paper.id.subject, expectedSHA256: paper.digest))
        #expect(received != wrong && received == data)
        #expect(try await LocalAgreementReview.read(received).terms.total?.amountCents == 123456)
    }

    @Test(arguments: [false, true])
    func admissionMustBeRenewedForEveryRetry(document: Bool) async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let file = try document ? h.addPDF().0 : h.capture(Data("seven chairs".utf8))
        let local = h.recovery.local(file)
        let initial = try #require(try local.read())
        #expect(h.check(file))
        let alternate = try h.plain(initial)
        #expect(!h.check(file, url: alternate))
        #expect(!h.check(file, owner: UUID()))
        #expect(try h.store.uploadsNeedingReview().isEmpty)
        var invalid = initial
        invalid[invalid.count - 1] ^= 1
        let other = try BlobCipher.seal(
            plaintext: Data(repeating: 8, count: file.bytes), key: h.key,
            kind: document ? .document : .capture, householdId: h.owner, recordId: file.id.subject)
        for bad in [invalid, other, Data(initial.dropFirst()), initial + Data([0])] {
            try local.write(bad)
            #expect(!h.check(file))
            try await h.sync.syncOnce()
            #expect(try await h.remote(file) == nil)
            #expect(try local.read() == bad)
            #expect(try h.store.uploadsNeedingReview() == [file.id.subject])
        }
        try local.purge()
        try FileManager.default.createSymbolicLink(at: local.url, withDestinationURL: alternate)
        #expect(!h.check(file))
        try await h.sync.syncOnce()
        #expect(try await h.remote(file) == nil)
        try local.purge()
        #expect(try Data(contentsOf: alternate) == initial)
        try local.write(initial)
        #expect(h.check(file))
        try await h.sync.syncOnce()
        #expect(try await h.remote(file) == initial)
        #expect(!h.check(file))
        #expect(try h.store.uploadsNeedingReview().isEmpty)
        try h.remove(file)
        #expect(!h.check(file))
    }

    @Test func orphanAndUnownedReferencesStayOnDiskAndOffTheTransport() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let orphan = UUID()
        let bytes = Data("orphan".utf8)
        _ = try h.key
        try h.files.captures.encryptAndSave(plaintext: bytes, householdId: h.owner, captureId: orphan)
        try h.store.insertPendingBlobUpload(captureId: orphan, householdId: h.owner, byteCount: bytes.count)
        let paper = try DocumentCommands.recordDocumentReceived(
            householdId: h.owner, moveId: UUID(),
            sha256: DocumentBlobStore.sha256Hex(bytes), pageCount: 1, byteCount: bytes.count, channel: .fileImport,
            receivedAt: Date(), context: h.household.command())
        try h.store.append([paper])
        try h.store.insertPendingDocumentBlobUpload(
            documentId: paper.streamId, householdId: h.owner, byteCount: bytes.count)
        try h.files.documents.encryptAndSave(plaintext: bytes, householdId: h.owner, documentId: paper.streamId)
        let photo = try h.household.capture(bytes, point: .survey)
        try h.store.insertPendingBlobUpload(captureId: photo, householdId: h.owner, byteCount: bytes.count + 1)
        try h.files.captures.encryptAndSave(plaintext: bytes, householdId: h.owner, captureId: photo)
        try await h.sync.syncOnce()
        #expect(try h.store.uploadsNeedingReview() == [orphan, paper.streamId, photo])
        #expect(try await h.tracking.downloadBlob(captureId: orphan) == nil)
        #expect(try await h.tracking.downloadBlob(captureId: photo) == nil)
        #expect(try await h.tracking.downloadDocumentBlob(documentId: paper.streamId) == nil)
        #expect(h.files.captures.hasLocalFile(captureId: orphan))
        #expect(h.files.documents.hasLocalFile(documentId: paper.streamId))
    }

    @Test func aLockedKeyAndLocalOnlyStateNeverLeaveTheDevice() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let scan = try h.capture(
            JSONEncoder().encode(RoomPlanSummary(dimensions: nil, surfaces: [], objects: [])),
            shared: true, measure: true, point: .survey)
        let key = try h.key
        let before = try h.recovery.local(scan).read()
        #expect(h.check(scan))
        try h.keys.delete(householdId: h.owner)
        try await h.sync.syncOnce()
        #expect(try h.keys.loadKey(householdId: h.owner) == nil)
        #expect(try await h.remote(scan) == nil)
        #expect(try h.store.uploadsNeedingReview() == [scan.id.subject])
        try h.keys.store(key, householdId: h.owner)
        #expect(h.check(scan))
        try h.store.markHouseholdLocalOnlyUnconfirmed(householdId: h.owner)
        #expect(!h.check(scan))
        try await h.sync.syncOnce()
        #expect(try await h.remote(scan) == nil)
        #expect(try h.recovery.local(scan).read() == before)
        try h.store.confirmHouseholdForSync(householdId: h.owner, account: InMemorySyncTransport.defaultAccountID)
        try await h.sync.syncOnce()
        #expect(try await h.remote(scan) == before)
        #expect(try h.store.uploadsNeedingReview().isEmpty)
    }

    @Test func staleFailuresCannotChangeAnAcceptedUploadOrDelete() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let (paper, _) = try h.addPDF()
        let photo = try h.capture(Data("example".utf8))
        try await h.sync.syncOnce()
        func late() throws {
            try h.store.markBlobMissingFile(captureId: photo.id.subject)
            try h.store.markDocumentBlobMissingFile(documentId: paper.id.subject)
            try h.store.markBlobQuotaExceeded(captureId: photo.id.subject)
            try h.store.markDocumentBlobQuotaExceeded(documentId: paper.id.subject)
            #expect(try h.store.uploadsNeedingReview().isEmpty)
            #expect(try !h.store.isDocumentBlobMissingFile(documentId: paper.id.subject))
            #expect(try !h.store.isBlobMissingFile(captureId: photo.id.subject))
            #expect(try !h.store.hasQuotaExceededDocumentBlob())
            #expect(try !h.store.hasQuotaExceededBlob())
        }
        try late()
        #expect(await h.sync.status == .synced)
        try h.remove(paper)
        try h.remove(photo)
        try late()
        #expect(try h.store.pendingBlobDeletions() == [photo.id.subject])
        #expect(try h.store.pendingDocumentBlobDeletions() == [paper.id.subject])
    }
}
