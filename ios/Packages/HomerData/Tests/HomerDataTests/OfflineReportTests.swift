import CryptoKit
import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct OfflineReportTests {
    @Test func emptyHouseholdAndFiftyPicturesWithGapsOnDisk() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let reader = RecordingRead()
        let recovery = h.recovery(reader)
        let empty = try await recovery.check(h.list)
        #expect(empty.count == 0 && empty.available == 0)
        #expect(try h.keys.loadKey(householdId: h.owner) == nil)
        let (paper, _) = try h.addPDF()
        let proposal = try OfferReading(pasted: "Company: Testing only\nTotal: $1,234.56\nPickup: 2/5/2027")
        let first = try h.household.act(
            .offer(proposal.terms, kind: .estimate, baseline: nil, document: paper.id.subject))
        try h.household.act(.plan(.professional, .household, .cost, offer: first))
        let (other, _) = try h.addPDF("Later document")
        for index in 1...50 {
            let file = try h.capture(Data("Picture \(index)".utf8), shared: index.isMultiple(of: 2))
            if index.isMultiple(of: 3) { try recovery.local(file).purge() }
        }
        let measure = RoomPlanSummary(dimensions: nil, surfaces: [], objects: [])
        let scan = try h.capture(JSONEncoder().encode(measure), shared: true, measure: true, point: .survey)
        let orphan = UUID()
        try h.files.captures.encryptAndSave(plaintext: Data("unattached".utf8), householdId: h.owner, captureId: orphan)
        let list = try h.list
        #expect(list.files.prefix(2).map(\.id) == [paper.id, other.id])
        #expect(list.rows.first?.label == "Selected · Testing only")
        #expect(list.files.filter(\.sharedHome).count == 26)
        #expect(list.files.count == 53)
        #expect(!list.files.contains { $0.id.subject == orphan })
        let entries = try h.trail
        let check = try await recovery.check(list) { progress, total in
            #expect((1...53).contains(progress))
            #expect(total == 53)
        }
        #expect(check.available == 37 && check.count == 53)
        #expect(check.summary == "37 of 53 files matched")
        #expect(check.result(for: scan) == .matches && check.result(for: paper) == .matches)
        #expect(list.files.count { check.result(for: $0) == .missing } == 16)
        #expect(try check.applies(to: h.list) && !empty.applies(to: list))
        #expect(await recovery.unchanged(check))
        #expect(try h.trail == entries)
        #expect(await reader.accounts == 0)
        #expect(await reader.requests.isEmpty)
        try recovery.local(other).purge()
        #expect(await !recovery.unchanged(check))
        let next = try await recovery.check(h.list)
        #expect(next.available == 36)
        #expect(next.result(for: other) == .missing)
        try h.remove(scan)
        #expect(try !next.applies(to: h.list))
        await #expect(throws: FileRecoveryError.changed) { try await recovery.check(list) }
    }

    @Test func localCheckNeverReplacesAKeyOrMovesFailedFiles() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let (file, bytes) = try h.addPDF()
        let local = h.recovery.local(file)
        let before = try local.read()
        let originalKey = try h.key
        try h.keys.delete(householdId: h.owner)
        let lost = try await h.recovery.check(h.list)
        #expect(lost.result(for: file) == .locked)
        #expect(try await !h.recovery.choices(for: file).pdf)
        let chosen = try h.plain(bytes)
        await #expect(throws: FileRecoveryError.locked) { try await h.recovery.restore(file, using: .pdf(chosen)) }
        #expect(try h.keys.loadKey(householdId: h.owner) == nil)
        try h.keys.store(originalKey, householdId: h.owner)
        #expect(throws: HouseholdKeyConflict.self) {
            try h.keys.store(SymmetricKey(size: .bits256), householdId: h.owner)
        }
        let conflict = try await h.recovery.check(h.list)
        #expect(conflict.result(for: file) == .locked)
        #expect(
            h.files.documents.displayOutcome(
                householdId: h.owner, documentId: file.id.subject,
                expectedSHA256: file.digest, isPendingUpload: false) == .couldNotOpen)
        #expect(try local.read() == before)
        #expect(!local.hasSavedCopy)
        #expect(throws: HouseholdKeyConflict.self) { try h.keys.loadKey(householdId: h.owner) }
    }

    @Test func catchesEarlyAndLateChangesAndRetainsIndependentResults() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let (oldest, _) = try h.addPDF()
        let (middle, _) = try h.addPDF("No change")
        let (newest, _) = try h.addPDF("First to check")
        let list = try h.list
        let result = try await h.recovery.check(list) { current, _ in
            if current == 1 {
                try? h.recovery.local(newest).purge()
                try? h.recovery.local(oldest).purge()
            }
        }
        #expect(result.result(for: newest) == .changed)
        #expect(result.result(for: oldest) == .changed)
        #expect(result.result(for: middle) == .matches)
        #expect(await !h.recovery.unchanged(result))
        let changed = try await h.recovery.check(list) { current, total in
            if current == total { try? h.keys.delete(householdId: h.owner) }
        }
        #expect(changed.result(for: middle) == .locked)
        await #expect(throws: FileRecoveryError.changed) {
            try await h.recovery.check(list) { current, _ in
                if current == 1 { try? h.remove(oldest) }
            }
        }
    }

    @Test func cancellingACheckCannotDeleteFilesOrReportSuccess() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let (doc, _) = try h.addPDF()
        let before = try h.recovery.local(doc).read()
        let check = Task {
            try await h.recovery.check(h.list) { _, _ in withUnsafeCurrentTask { $0?.cancel() } }
        }
        await #expect(throws: CancellationError.self) { try await check.value }
        #expect(try h.recovery.local(doc).read() == before)
        #expect(try await h.recovery.check(h.list).available == 1)
    }
}
