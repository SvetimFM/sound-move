import CryptoKit
import Foundation
import HomerContracts
import HomerDomain
import PDFKit
import Testing

@testable import HomerData

@Suite struct OriginalPDFTests {
    @Test(arguments: [false, true])
    func matchingSelectionRepairsOnlyThisDeviceWithoutChangingHistory(localOnly: Bool) async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let reader = RecordingRead()
        let recovery = h.recovery(reader)
        let (file, bytes) = try h.addPDF()
        let id = file.id.subject
        let local = recovery.local(file)
        let before = try #require(try local.read())
        if localOnly { try h.store.markHouseholdLocalOnlyUnconfirmed(householdId: h.owner) }
        try h.store.setDocumentNetwork(!localOnly, householdID: h.owner, documentID: id)
        try h.store.markDocumentBlobQuotaExceeded(documentId: id)
        try h.store.markDocumentBlobMissingFile(documentId: id)
        let trail = try h.trail
        let pending = try h.store.pendingEnvelopes()
        let doc = try h.store.document(id: id)
        let permissions = try h.store.onlineSettings()
        let chosen = try h.plain(bytes)
        try local.purge()
        let controls = try await recovery.choices(for: file)
        #expect(controls.pdf && !controls.preserved && controls.service == nil)
        #expect(controls.status == .missing)
        await #expect(throws: FileRecoveryError.notSynced) { try await recovery.restore(file, using: .cloud) }
        #expect(try await recovery.restore(file, using: .pdf(chosen)) == .restored)
        #expect(try !h.store.isDocumentBlobMissingFile(documentId: id))
        #expect(try h.store.isDocumentBlobPendingUpload(documentId: id))
        #expect(try h.store.pendingDocumentBlobUploads().map(\.documentId) == [id])
        #expect(try h.store.document(id: id) == doc)
        #expect(try h.store.onlineSettings() == permissions)
        #expect(try h.store.documentProcessingAttempts(documentId: id) == nil)
        #expect(try h.trail == trail)
        #expect(try h.store.pendingEnvelopes() == pending)
        #expect(try h.store.boundAccountID(householdId: h.owner) == nil)
        let after = try #require(try local.read())
        #expect(before != after && after != bytes && after.count == bytes.count + 28)
        #expect(try await recovery.restore(file, using: .pdf(chosen)) == .alreadyHere)
        #expect(try await recovery.restore(file, using: .cloud) == .alreadyHere)
        #expect(try local.read() == after && !local.hasSavedCopy)
        #expect(await reader.accounts == 0)
        #expect(await reader.requests.isEmpty)
        let result = h.files.documents.displayOutcome(
            householdId: h.owner, documentId: id,
            expectedSHA256: file.digest, isPendingUpload: true)
        #expect(result == .data(bytes))
        #expect(try Data(contentsOf: chosen) == bytes)
        let paths = try FileManager.default.contentsOfDirectory(atPath: local.url.deletingLastPathComponent().path)
        #expect(paths == [local.url.lastPathComponent])
        let reopen = try HouseholdStorage(root: h.folder, keyStore: h.keys)
        let data = try #require(
            try reopen.documents.verifiedDecryptedData(householdId: h.owner, documentId: id, expectedSHA256: file.digest))
        #expect(PDFDocument(data: data)?.pageCount == 1)
        #expect(try reopen.store.onlineSettings() == permissions)
        #expect(try reopen.store.document(id: id) == doc)
        #expect(try await LocalAgreementReview.read(data).terms.total?.amountCents == 123456)
    }

    @Test func selectionRejectsEditsLargeDataLinksAndOtherKindsWithoutOverwriting() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let (file, bytes) = try h.addPDF()
        let here = h.recovery.local(file)
        var altered = bytes
        altered[altered.count / 2] ^= 1
        let prior = Data(repeating: 99, count: file.bytes + 28)
        try here.write(prior)
        for wrong in [
            altered, bytes + Data([0]), Data(bytes.dropLast()), Data(),
            TextPDFRenderer.render(title: "Copy", bodyText: "A different agreement"),
        ] {
            let chosen = try h.plain(wrong)
            await #expect(throws: FileRecoveryError.mismatch) {
                try await h.recovery.restore(file, using: .pdf(chosen))
            }
        }
        let right = try h.plain(bytes)
        let link = h.folder.appendingPathComponent("linked.pdf")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: right)
        for url in [
            link, h.folder, h.folder.appendingPathComponent("absent.pdf"),
            URL(string: "https://example.invalid/f.pdf")!,
        ] {
            await #expect(throws: FileRecoveryError.pickFile) { try await h.recovery.restore(file, using: .pdf(url)) }
        }
        #expect(try here.read() == prior && !here.hasSavedCopy)
        let photo = try h.capture(bytes)
        try h.recovery.local(photo).purge()
        await #expect(throws: FileRecoveryError.pickFile) { try await h.recovery.restore(photo, using: .pdf(right)) }
        #expect(try h.recovery.local(photo).read() == nil)
        #expect(try await h.recovery.restore(file, using: .pdf(right)) == .restored)
        #expect(try Data(contentsOf: here.saved[0]) == prior)
    }

    @Test(arguments: [false, true])
    func preservesFailureAfterUploadAlsoAndOnlyDeletesOnRequest(document: Bool) async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let file = try document ? h.addPDF().0 : h.capture(Data("photo copy".utf8))
        try await h.sync.syncOnce()
        let original = h.recovery.local(file)
        let good = try #require(try original.read())
        try original.quarantine(original.position)
        let bad = Data(repeating: 42, count: good.count)
        try original.write(bad)
        if document {
            let result = h.files.documents.displayOutcome(
                householdId: h.owner, documentId: file.id.subject,
                expectedSHA256: file.digest, isPendingUpload: false)
            #expect(result == .couldNotOpen)
            #expect(original.position == .absent)
        }
        let options = try await h.recovery.choices(for: file)
        #expect(options.preserved && options.service == .rehearsal)
        #expect(try await h.recovery.restore(file, using: .preserved) == .restored)
        #expect(try original.read() == good)
        #expect(try Data(contentsOf: original.saved[0]) == good)
        #expect(try Data(contentsOf: original.saved[1]) == bad)
        try h.remove(file)
        #expect(original.position == .absent && !original.hasSavedCopy)
        await #expect(throws: FileRecoveryError.changed) { try await h.recovery.restore(file, using: .cloud) }
        #expect(!FileManager.default.fileExists(atPath: original.saved[1].path))
    }

    @Test func refusesToRotateAwayAnyPreviousCopiesAndRollsBackLocalWarning() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let (file, pdf) = try h.addPDF()
        let here = h.recovery.local(file)
        for index in here.saved.indices {
            try here.write(Data([UInt8(index)]))
            try here.quarantine(here.position)
        }
        let active = Data([91, 82])
        try here.write(active)
        try h.store.markDocumentBlobMissingFile(documentId: file.id.subject)
        let selected = try h.plain(pdf)
        await #expect(throws: FileRecoveryError.noSpace) { try await h.recovery.restore(file, using: .pdf(selected)) }
        await #expect(throws: FileRecoveryError.protectedCopy) { try await h.recovery.restore(file, using: .preserved) }
        #expect(try h.store.isDocumentBlobMissingFile(documentId: file.id.subject))
        #expect(try here.read() == active)
        for index in here.saved.indices { #expect(try Data(contentsOf: here.saved[index]) == Data([UInt8(index)])) }
        try h.remove(file)
        #expect(here.position == .absent && !here.hasSavedCopy)
    }

    @Test func explicitlyDeletingASubjectUnlinksASymlinkWithoutDeletingItsTarget() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let (file, pdf) = try h.addPDF()
        let here = h.recovery.local(file)
        let selected = try h.plain(pdf)
        try here.purge()
        try FileManager.default.createSymbolicLink(at: here.url, withDestinationURL: selected)
        #expect(try await h.recovery.check(h.list).result(for: file) == .unreadable)
        await #expect(throws: FileRecoveryError.storage) { try await h.recovery.restore(file, using: .pdf(selected)) }
        #expect(try await !h.recovery.choices(for: file).pdf)
        try h.remove(file)
        #expect(try Data(contentsOf: selected) == pdf)
        #expect(here.position == .absent)
    }
}
