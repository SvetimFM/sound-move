import CloudKit
import CryptoKit
import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct CloudRecordScopeTests {
    @Test func rechecksEventIdentityLoginAndCurrentKeyWithoutAContainer() throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let scope = try #require(CloudScope(h.owner, "expected"))
        let records = CloudRecords(selected: scope)
        let current = CKRecord.ID(recordName: scope.account)
        let other = CKRecord.ID(recordName: "another")
        #expect(records.keepsSession(.signIn(currentUser: current)))
        #expect(!records.keepsSession(.signIn(currentUser: other)))
        #expect(!records.keepsSession(.signOut(previousUser: current)))
        #expect(!records.keepsSession(.switchAccounts(previousUser: current, currentUser: other)))
        #expect(!records.keepsSession(.switchAccounts(previousUser: other, currentUser: current)))
        let event = try #require(try h.store.pendingEnvelopes().first)
        let target = CKRecord.ID(recordName: event.id.uuidString, zoneID: records.zone)
        let zone = CKRecordZone.ID(zoneName: "wrong", ownerName: CKCurrentUserDefaultName)
        let key = CKRecord.ID(recordName: h.owner.uuidString, zoneID: records.zone)
        #expect(records.eventMatches(target, event))
        #expect(!records.eventMatches(key, event))
        #expect(!records.eventMatches(CKRecord.ID(recordName: event.id.uuidString, zoneID: zone), event))
        let alternate = try #require(CloudScope(UUID(), scope.account))
        #expect(!CloudRecords(selected: alternate).eventMatches(target, event))
        #expect(!records.keyMatches(target))
        #expect(!records.keyMatches(CKRecord.ID(recordName: h.owner.uuidString, zoneID: zone)))
        #expect(records.keyMatches(key))
        let bytes = try h.key.withUnsafeBytes { Data($0) }
        let upload = HouseholdKeyUpload(householdId: h.owner, keyData: bytes)
        #expect(records.keyAvailable(upload, for: key, in: h.keys))
        #expect(!records.keyAvailable(.init(householdId: UUID(), keyData: bytes), for: key, in: h.keys))
        #expect(!records.keyAvailable(.init(householdId: h.owner, keyData: Data()), for: key, in: h.keys))
        #expect(!records.keyAvailable(upload, for: target, in: h.keys))
        try h.keys.delete(householdId: h.owner)
        #expect(!records.keyAvailable(upload, for: key, in: h.keys))
        _ = try h.key
        #expect(!records.keyAvailable(upload, for: key, in: h.keys))
    }

    @Test func retryRebuildsItsListFromCurrentOwnedDeletions() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let photo = try h.capture(Data("glass".utf8))
        let (paper, _) = try h.addPDF()
        try await h.sync.syncOnce()
        let scope = try #require(CloudScope(h.owner, InMemorySyncTransport.defaultAccountID))
        let records = CloudRecords(selected: scope)
        #expect(try records.permittedDeletions(in: h.store).isEmpty)
        try h.remove(photo)
        try h.remove(paper)
        let expected = try h.store.pendingEventDeletions().map { $0.eventId.uuidString }
        #expect(!expected.isEmpty)
        let names = expected + [photo.id.subject.uuidString, "doc-" + paper.id.subject.uuidString]
        let database = try DatabaseQueue(
            path: h.folder.appendingPathComponent("HouseholdDatabase/household.sqlite").path)
        let foreign = UUID()
        let localOrphan = UUID()
        let blocked = UUID()
        try await database.write { db in
            try PendingEventDeletionRow(
                eventId: foreign.uuidString, subjectId: UUID().uuidString, createdAt: Date(),
                householdId: UUID().uuidString
            ).insert(db)
            try PendingEventDeletionRow(
                eventId: localOrphan.uuidString, subjectId: UUID().uuidString, createdAt: Date()
            ).insert(db)
            try PendingEventDeletionRow(
                eventId: blocked.uuidString, subjectId: UUID().uuidString, createdAt: Date(),
                afterMarkerId: UUID().uuidString, householdId: h.owner.uuidString
            ).insert(db)
            try PendingEventDeletionRow(
                eventId: h.owner.uuidString, subjectId: UUID().uuidString, createdAt: Date(),
                householdId: h.owner.uuidString
            ).insert(db)
        }
        let allowed = try records.permittedDeletions(in: h.store)
        #expect(allowed == Set(names.map { CKRecord.ID(recordName: $0, zoneID: records.zone) }))
        let other = try #require(CloudScope(UUID(), scope.account))
        #expect(try CloudRecords(selected: other).permittedDeletions(in: h.store).isEmpty)
        try await h.sync.syncOnce()
        let remaining = try Set(h.store.pendingEventDeletions().map(\.eventId))
        #expect(remaining == [localOrphan, foreign, blocked, h.owner])
        #expect(try records.permittedDeletions(in: h.store).isEmpty)
    }

    @Test func migrationForgetsUnscopedCursorAndAttributesOnlyProvablePendingDeletes() throws {
        let db = try DatabaseQueue()
        let migrator = Migrations.migrator()
        try migrator.migrate(db, upTo: "v25_reviewedQuoteRoles")
        let id = UUID()
        let subject = UUID()
        let a = UUID()
        let b = UUID()
        let orphan = UUID()
        let marker = try Commands.deleteCapture(
            householdId: id, captureId: subject, context: CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator())
        )
        try db.write { db in
            for event in marker { try EventRow(envelope: event).insert(db) }
            try db.execute(
                sql: "INSERT INTO syncEngineState(id, stateData) VALUES (?, ?)",
                arguments: ["default", Data("opaque".utf8)])
            for (event, target, after) in [
                (a, subject, nil as String?), (b, UUID(), marker[0].id.uuidString),
                (orphan, UUID(), nil),
            ] {
                try db.execute(
                    sql: """
                        INSERT INTO pendingEventDeletions(eventId, subjectId, createdAt, afterMarkerId) VALUES (?,?,?,?)
                        """, arguments: [event.uuidString, target.uuidString, Date(), after])
            }
        }
        try migrator.migrate(db)
        try db.read { db throws -> Void in
            #expect(try SyncEngineStateRow.fetchCount(db) == 0)
            #expect(try PendingEventDeletionRow.fetchCount(db) == 3)
            #expect(try PendingEventDeletionRow.fetchOne(db, key: a.uuidString)?.householdId == id.uuidString)
            #expect(try PendingEventDeletionRow.fetchOne(db, key: b.uuidString)?.householdId == id.uuidString)
            #expect(try PendingEventDeletionRow.fetchOne(db, key: orphan.uuidString)?.householdId == nil)
            #expect(try EventRow.fetchCount(db) == marker.count)
        }
    }
}
