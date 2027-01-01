import CryptoKit
import Foundation
import HomerContracts
import HomerDomain
import PDFKit
import Testing

@testable import HomerData

@Suite struct OriginalRecoveryTests {
    @Test func ordinarySyncCannotRecoverFilesBehindTheDeltaCursor() async throws {
        let h = try OfflineHouse(consumed: true)
        defer { h.close() }
        let (paper, _) = try h.addPDF()
        let picture = try h.capture(Data("Desk photo".utf8))
        try await h.sync.syncOnce()
        for file in [paper, picture] { try h.recovery.local(file).purge() }
        try await h.sync.syncOnce()
        try await h.sync.syncOnce()
        #expect(try await h.recovery.check(h.list).available == 0)
        #expect(try await h.recovery.restore(picture, using: .cloud) == .restored)
        #expect(try await h.recovery.check(h.list).available == 1)
        #expect(try await h.recovery.restore(paper, using: .cloud) == .restored)
        #expect(try await h.recovery.check(h.list).available == 2)
    }

    @Test func previouslySyncedTwoDevicesReopenAnAgreementPhotoAndRoomMeasurementIndependently() async throws {
        let cloud = InMemoryCloud()
        let h = try OfflineHouse(cloud: cloud)
        defer { h.close() }
        #if DEBUG
        let image = try SeattleDemo.tabletop(marked: true)
        #else
        let image = Data("Saved photo".utf8)
        #endif
        let photo = try h.capture(image)
        let (doc, pdf) = try h.addPDF()
        let summary = try JSONEncoder().encode(RoomPlanSummary(dimensions: nil, surfaces: [], objects: []))
        let measure = try h.capture(summary, shared: true, measure: true, point: .survey)
        try await h.sync.syncOnce()
        let secondKeys = InMemoryHouseholdKeyStore()
        let other = try HouseholdStorage(root: h.folder.appendingPathComponent("second"), keyStore: secondKeys)
        let remote = InMemorySyncTransport(cloud: cloud, householdId: h.owner)
        let device = HouseholdSyncer(
            store: other.store, transport: remote, keyStore: secondKeys,
            blobStore: other.captures, documentBlobStore: other.documents)
        defer { device.shutdown() }
        try await device.syncOnce()
        try await device.syncOnce()
        let second = device.recovery
        let list = try other.store.offlineList(move: h.move, household: h.owner)
        #expect(list.files.count == 3)
        #expect(try await second.check(list).available == 3)
        #expect(try await remote.downloadNewEnvelopes().isEmpty)
        let count = cloud.envelopeCount(forHousehold: h.owner)
        let snapshot = try other.store.custodyTrail(move: h.move, household: h.owner)
        let revisions = try other.store.allEnvelopes(householdId: h.owner)
        let paper = try #require(list.files.first { $0.id.subject == doc.id.subject })
        let picture = try #require(list.files.first { $0.id.subject == photo.id.subject })
        let room = try #require(list.files.first { $0.id.subject == measure.id.subject })
        for file in list.files { try second.local(file).purge() }
        #expect(try await second.check(list).available == 0)
        #expect(try await second.choices(for: paper).service == .rehearsal)
        #expect(try await second.restore(paper, using: .cloud) == .restored)
        #expect(try await second.check(list).available == 1)
        #expect(try second.local(picture).read() == nil)
        let copy = try #require(
            try other.documents.verifiedDecryptedData(
                householdId: h.owner,
                documentId: paper.id.subject, expectedSHA256: paper.digest))
        #expect(copy == pdf && PDFDocument(data: copy)?.pageCount == 1)
        #expect(try !other.store.allowsDocumentNetwork(householdID: h.owner, documentID: paper.id.subject))
        #expect(try await second.restore(picture, using: .cloud) == .restored)
        let row = try #require(try other.store.capture(id: picture.id.subject))
        #expect(try other.captures.reviewedImage(row) == image)
        #expect(try await second.restore(room, using: .cloud) == .restored)
        let scan = try #require(try other.store.capture(id: room.id.subject))
        #expect(try other.captures.reviewedCapture(scan) == summary)
        #expect(try other.captures.reviewedImage(scan) == nil)
        #expect(try await second.check(list).available == 3)
        #expect(try await remote.downloadNewEnvelopes().isEmpty)
        #expect(cloud.envelopeCount(forHousehold: h.owner) == count)
        #expect(try other.store.custodyTrail(move: h.move, household: h.owner) == snapshot)
        #expect(try other.store.allEnvelopes(householdId: h.owner) == revisions)
        #expect(try other.store.pendingBlobUploads().isEmpty)
        #expect(try other.store.pendingDocumentBlobUploads().isEmpty)
        #expect(try await h.recovery.check(h.list).available == 3)
    }

    @Test func oneRequestForTheSelectedFileAndNoAutomaticBindingOrRestartOfSync() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let (file, _) = try h.addPDF()
        _ = try h.capture(Data("Other picture".utf8))
        let here = h.recovery.local(file)
        let data = try here.read()
        let service = RecordingRead { _ in data }
        let recovery = h.recovery(service)
        try here.purge()
        #expect(try await recovery.choices(for: file).pending)
        await #expect(throws: FileRecoveryError.notSynced) { try await recovery.restore(file, using: .cloud) }
        try h.store.markDocumentBlobUploaded(documentId: file.id.subject)
        await #expect(throws: FileRecoveryError.notSynced) { try await recovery.restore(file, using: .cloud) }
        #expect(try h.store.boundAccountID(householdId: h.owner) == nil)
        #expect(await service.accounts == 0)
        try h.bind()
        let queued = try h.store.pendingEnvelopes()
        let trail = try h.trail
        #expect(try await recovery.choices(for: file).service == .rehearsal)
        #expect(try await recovery.check(h.list).available == 1)
        #expect(await service.accounts == 0)
        #expect(await service.requests.isEmpty)
        #expect(try await recovery.restore(file, using: .cloud) == .restored)
        #expect(try await recovery.restore(file, using: .cloud) == .alreadyHere)
        #expect(await service.requests == [OriginalRequest(file, account: InMemorySyncTransport.defaultAccountID)])
        #expect(await service.accounts == 2)
        #expect(try here.read() == data)
        #expect(try h.trail == trail)
        #expect(try h.store.pendingEnvelopes() == queued)
        try here.purge()
        try h.store.markHouseholdLocalOnlyUnconfirmed(householdId: h.owner)
        #expect(try await recovery.choices(for: file).service == nil)
        await #expect(throws: FileRecoveryError.notSynced) { try await recovery.restore(file, using: .cloud) }
        #expect(await service.requests.count == 1)
        #expect(await service.accounts == 2)
    }

    @Test func signedOutWrongAccountOrMissingRecordCausesNoWrites() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let (file, _) = try h.addPDF()
        try await h.sync.syncOnce()
        let original = h.recovery.local(file)
        let bytes = try original.read()
        try original.purge()
        let snapshot = try h.trail
        for account in [nil, "a different account"] {
            let service = RecordingRead(account: account) { _ in bytes }
            await #expect(throws: FileRecoveryError.account) {
                try await h.recovery(service).restore(file, using: .cloud)
            }
            #expect(await service.requests.isEmpty)
            let switched = RecordingRead(after: account) { _ in bytes }
            await #expect(throws: FileRecoveryError.account) {
                try await h.recovery(switched).restore(file, using: .cloud)
            }
            #expect(await switched.requests.count == 1)
        }
        let missing = RecordingRead()
        await #expect(throws: FileRecoveryError.noBackup) { try await h.recovery(missing).restore(file, using: .cloud) }
        let broken = RecordingRead { _ in throw CocoaError(.fileReadNoSuchFile) }
        await #expect(throws: FileRecoveryError.unavailable) {
            try await h.recovery(broken).restore(file, using: .cloud)
        }
        await #expect(throws: FileRecoveryError.unavailable) { try await h.recovery(nil).restore(file, using: .cloud) }
        h.tracking.simulateAvailability(.iCloudOff)
        await #expect(throws: FileRecoveryError.unavailable) { try await h.recovery.restore(file, using: .cloud) }
        #expect(try h.trail == snapshot)
        #expect(try original.read() == nil)
        #expect(try h.store.boundAccountID(householdId: h.owner) == InMemorySyncTransport.defaultAccountID)
    }

    @Test(arguments: [true, false])
    func rejectsSubstitutionsBeforeInstallingOrMovingAnything(document: Bool) async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let (file, bytes) = try document ? h.addPDF() : (h.capture(Data("blue cup".utf8)), Data("blue cup".utf8))
        try await h.sync.syncOnce()
        let local = h.recovery.local(file)
        let original = try #require(try local.read())
        let wrong = Data(repeating: 46, count: bytes.count)
        let kind: BlobCipher.BlobKind = document ? .document : .capture
        let key = try h.key
        func wrap(
            _ value: Data, kind: BlobCipher.BlobKind, household: UUID? = nil, id: UUID? = nil,
            alternate: SymmetricKey? = nil
        ) throws -> Data {
            try BlobCipher.seal(
                plaintext: value, key: alternate ?? key, kind: kind, householdId: household ?? h.owner,
                recordId: id ?? file.id.subject)
        }
        let prior = try wrap(wrong, kind: kind)
        try local.write(prior)
        if !document {
            let projection = try #require(try h.store.capture(id: file.id.subject))
            #expect(try h.files.captures.reviewedImage(projection) == nil)
        }
        var badTag = original
        badTag[badTag.count - 1] ^= 1
        let samples: [Data] = [
            prior, badTag, original + Data([0]), Data(original.dropLast()), Data(),
            try wrap(bytes, kind: document ? .capture : .document), try wrap(bytes, kind: kind, household: UUID()),
            try wrap(bytes, kind: kind, id: UUID()),
            try wrap(bytes, kind: kind, alternate: SymmetricKey(size: .bits256)),
        ]
        for data in samples {
            let fake = RecordingRead { _ in data }
            await #expect(throws: FileRecoveryError.mismatch) {
                try await h.recovery(fake).restore(file, using: .cloud)
            }
            #expect(try local.read() == prior && !local.hasSavedCopy)
            #expect(await fake.requests.count == 1)
        }
        #expect(try await h.recovery.restore(file, using: .cloud) == .restored)
        #expect(try local.read() == original)
        #expect(try Data(contentsOf: local.saved[0]) == prior)
        // An earlier normal-sync receive cannot clobber a verified repair.
        try local.write(prior, ifAbsent: true)
        #expect(try local.read() == original)
    }
}
