import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

/// Migration checks can inspect the old identifier without treating
/// an unversioned or retired choice as live authorization.
func historicPermissionID(_ document: UUID, _ owner: UUID, _ db: Database) throws -> UUID? {
    try String.fetchOne(db, sql: """
        SELECT retiredGrant FROM documentNetworkPermission WHERE documentId = ? AND householdId = ?
        """, arguments: [document.uuidString, owner.uuidString]).flatMap(UUID.init(uuidString:))
}

extension SeattleTestMove {
    fileprivate func onlineDocument(_ digit: String = "a", move: UUID? = nil) throws -> UUID {
        let entry = try DocumentCommands.recordDocumentReceived(
            householdId: householdID, moveId: move ?? moveID, sha256: String(repeating: digit, count: 64),
            pageCount: 3, byteCount: 100, channel: .fileImport,
            receivedAt: Date(timeIntervalSince1970: 1_800_000_000), context: command())
        try store.append([entry])
        return entry.streamId
    }

    fileprivate func allow(_ id: UUID, _ value: Bool = true, using settings: OnlineSettings? = nil) throws {
        try store.setDocumentNetwork(value, householdID: householdID, documentID: id, from: settings)
    }

    fileprivate func permit(_ purpose: OnlinePurpose, move: UUID? = nil) throws -> OnlinePermit {
        try store.authorizeOnline(purpose, householdID: householdID, moveID: move ?? moveID)
    }
}

@Suite struct OnlineToolsTests {
    private func withPath(_ test: (String) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try test(root.appendingPathComponent("review.sqlite").path)
    }

    @Test func aBuildWithoutAServiceCanRemoveEarlierPermissionsAndPreserveAPause() throws {
        let db = try HouseholdStore()
        let move = try SeattleTestMove(db)
        let first = try move.onlineDocument()
        let second = try move.onlineDocument("b")
        try move.allow(first)
        try move.allow(second)
        let saved = try db.onlineSettings()
        let offline = OnlineToolState(configured: false, settings: saved)
        #expect(!offline.canRequest && !offline.canResume && !offline.canRetry(first))
        #expect(saved.allows(first) && saved.allows(second))
        #expect(try db.onlineSettings() == saved)

        try move.allow(first, false)
        let revised = try db.onlineSettings()
        #expect(!revised.allows(first) && revised.allows(second))
        let restored = OnlineToolState(configured: true, settings: revised)
        #expect(restored.canRequest && !restored.canResume)
        #expect(!restored.canRetry(first) && restored.canRetry(second))

        let paused = try db.setOnlinePaused(true, from: revised)
        let stillOffline = OnlineToolState(configured: false, settings: paused)
        #expect(!stillOffline.canResume && !stillOffline.canRequest && !stillOffline.canRetry(second))
        let connected = OnlineToolState(configured: true, settings: paused)
        #expect(connected.canResume && !connected.canRequest && !connected.canRetry(second))
        let resumed = try db.setOnlinePaused(false, from: paused)
        let active = OnlineToolState(configured: true, settings: resumed)
        #expect(active.canRequest && !active.canRetry(first) && !active.canRetry(second))
        #expect(throws: OnlineAccessError.changed) { try move.permit(.quote(document: second)) }
    }

    @Test func missingPreferencesPreventStartingAndResumingEvenWithAClient() {
        for configured in [false, true] {
            let unavailable = OnlineToolState(configured: configured, settings: nil)
            #expect(!unavailable.canResume && !unavailable.canRequest && !unavailable.canRetry(UUID()))
        }
    }

    @Test func firstLaunchPauseAndTwoIndependentMovesSurviveReopen() throws {
        try withPath { path in
            let db = try HouseholdStore(path: path)
            let start = try db.onlineSettings()
            #expect(start.householdID == nil && !start.paused && start.documents.isEmpty)
            let held = try db.setOnlinePaused(true, from: start)
            let h = try SeattleTestMove(db)
            let one = try h.onlineDocument()
            #expect(throws: OnlineAccessError.paused) { try h.allow(one) }
            let open = try db.setOnlinePaused(false, from: held)
            #expect(open.documents.isEmpty)
            let second = try MoveOpening(
                household: h.householdID, origin: MoveAddress.locality(city: "Seattle", state: "WA"),
                destination: MoveAddress.locality(city: "Tacoma", state: "WA"), date: nil,
                start: .extra(.init(amountCents: 12000, currency: "USD"), reason: "Trip fee"), context: h.command())
            try db.saveOpening(second)
            let two = try h.onlineDocument("b", move: second.id)
            let events = try db.pendingEnvelopes()
            try h.allow(one)
            try h.allow(two)
            let permitted = try db.onlineSettings()
            #expect(permitted.householdID == h.householdID)
            #expect(Set(permitted.documents.map(\.moveID)) == [h.moveID, second.id])
            #expect(permitted.documents.allSatisfy { $0.pageCount == 3 && $0.origin == "Seattle" })
            #expect(Set(permitted.documents.compactMap(\.destination)) == ["Bellevue", "Tacoma"])
            #expect(throws: OnlineAccessError.changed) { try h.permit(.quote(document: two)) }
            let old = try h.permit(.quote(document: two), move: second.id)
            let stop = try db.setOnlinePaused(true, from: open)
            #expect(stop.paused && stop.documents.isEmpty)
            #expect(throws: OnlineAccessError.paused) { try old.check() }
            #expect(try db.pendingEnvelopes().map(\.id) == events.map(\.id))
            let reopened = try HouseholdStore(path: path)
            #expect(try reopened.onlineSettings() == stop)
            #expect(throws: OnlineAccessError.changed) { try reopened.setOnlinePaused(false, from: held) }
            let clear = try reopened.setOnlinePaused(false, from: stop)
            #expect(!clear.paused && clear.documents.isEmpty)
            #expect(throws: OnlineAccessError.changed) { try h.allow(one, using: permitted) }
            #expect(try reopened.document(id: two) != nil)
            try h.allow(two, using: clear)
            #expect(throws: OnlineAccessError.changed) { try old.check() }
            try h.permit(.quote(document: two), move: second.id).check()
            #expect(try db.pendingEnvelopes().map(\.id) == events.map(\.id))
            let other = try HouseholdStore()
            try other.append(db.allEnvelopes(householdId: h.householdID))
            #expect(try other.onlineSettings().documents.isEmpty)
        }
    }

    @Test func revocationIsPerDocumentAndFreshConsentCannotRestoreAnOldPermit() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let a = try h.onlineDocument()
        let b = try h.onlineDocument("b")
        #expect(throws: OnlineAccessError.changed) { try h.permit(.quote(document: a)) }
        try h.allow(a)
        try h.allow(b)
        let first = try h.permit(.quote(document: a))
        let other = try h.permit(.quote(document: b))
        try h.allow(a)
        try first.check()
        try h.allow(a, false)
        try other.check()
        #expect(try h.store.onlineSettings().documents.map(\.id) == [b])
        #expect(throws: OnlineAccessError.changed) { try first.check() }
        try h.allow(a)
        #expect(throws: OnlineAccessError.changed) { try first.check() }
        let live = try h.permit(.quote(document: a))
        try h.store.append([
            DocumentCommands.deleteDocument(householdId: h.householdID, documentId: a, context: h.command())
        ])
        #expect(throws: OnlineAccessError.changed) { try live.check() }
        try other.check()
        try h.store.removeMove(h.store.reviewMoveRemoval(h.moveID, in: h.householdID), context: h.command())
        #expect(throws: OnlineAccessError.changed) { try other.check() }
        #expect(try h.store.onlineSettings().documents.isEmpty)
    }

    @Test func bookingIsBoundToTheReviewedBytesAndNeverGrantsStandingAccess() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let id = try h.onlineDocument()
        let digest = String(repeating: "a", count: 64)
        let scope = OnlinePurpose.booking(document: id, sha256: digest)
        let booking = try h.permit(scope)
        #expect(throws: OnlineAccessError.changed) { try h.permit(.booking(document: id, sha256: digest + "0")) }
        #expect(throws: OnlineAccessError.changed) {
            try h.store.authorizeOnline(scope, householdID: UUID(), moveID: h.moveID)
        }
        #expect(throws: OnlineAccessError.changed) { try h.permit(.quote(document: id)) }
        #expect(try h.store.onlineSettings().documents.isEmpty)
        let stop = try h.store.setOnlinePaused(true, from: h.store.onlineSettings())
        #expect(throws: OnlineAccessError.paused) { try h.permit(scope) }
        try h.store.setOnlinePaused(false, from: stop)
        #expect(throws: OnlineAccessError.changed) { try booking.check() }
        try h.permit(scope).check()
        #expect(try h.store.onlineSettings().documents.isEmpty)
    }

    @Test func deletingOrChangingTheSelectedSourceWhileWaitingBlocksSubmission() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Plates\nMugs")
        let board = try h.board
        let room = try #require(board.rooms.first)
        let item = try #require(board.items.first)
        let shot = try h.capture(Data([1, 2, 3]), point: .survey)
        let scan = try h.store.scanReview(room: room, moveID: h.moveID).choose([shot], includeMeasurement: false)
        let selected = try h.permit(.inventory(scan))
        let plan = try h.permit(.plan(PackingRequest(board, role: .household)))
        let advice = try h.permit(.guidance(PackingAdviceRequest(board,item:item,role:.household)))
        try advice.check()
        let walk = try h.permit(.walkthrough(room: room, measurement: nil))
        let (box, entry) = try BoxCommands.addBox(
            householdId: h.householdID, homeId: board.move.originHomeId, roomId: h.roomID, number: 10,
            contentsSummary: "Kitchen", fragile: true, captureIds: [], itemIds: [item.id], context: h.command())
        try h.store.append([entry])
        #expect(throws: PackingPlanError.stale) { try plan.check() }
        let packing = try h.permit(.carton(BoxPackingSession(board: h.board, boxID: box)))
        try selected.check()
        try h.store.append(Commands.deleteCapture(householdId: h.householdID, captureId: shot, context: h.command()))
        #expect(throws: MoveInputError.reference) { try selected.check() }
        #expect(throws: PackingPlanError.stale) { try advice.check() }
        let current = [packing, walk]
        for permission in current { try permission.check() }
        let pause = try h.store.setOnlinePaused(true, from: h.store.onlineSettings())
        for permission in current { #expect(throws: OnlineAccessError.paused) { try permission.check() } }
        try h.store.setOnlinePaused(false, from: pause)
        for permission in current { #expect(throws: OnlineAccessError.changed) { try permission.check() } }
    }

    @Test func aMoverCheckNeedsNoMoveButASavedQuoteMustStillBeThatFile() throws {
        let empty = try HouseholdStore()
        let pasted = try MoverCheckRequest(pasted: "Example Movers\nTotal $900")
        try empty.authorizeMoverCheck(pasted).requireMoverCheck(pasted)

        let h = try SeattleTestMove(HouseholdStore())
        let id = try h.onlineDocument("a")
        func saved(_ digest: String, _ document: UUID) throws -> MoverCheckRequest {
            try MoverCheckRequest(DocumentText(text: "[[page 1]]\nTotal $900", pageCount: 1), source: .quote(
                document: document, household: h.householdID, sha256: String(repeating: digest, count: 64)))
        }
        let request = try saved("a", id)
        let permit = try h.store.authorizeMoverCheck(request)
        try permit.requireMoverCheck(request)
        #expect(throws: OnlineAccessError.changed) { try h.store.authorizeMoverCheck(saved("b", id)) }
        #expect(throws: OnlineAccessError.changed) { try h.store.authorizeMoverCheck(saved("a", UUID())) }
        // Looking once is not standing permission to read the file online.
        #expect(try !h.store.allowsDocumentNetwork(householdID: h.householdID, documentID: id))

        let pause = try h.store.setOnlinePaused(true, from: h.store.onlineSettings())
        #expect(throws: OnlineAccessError.paused) { try permit.requireMoverCheck(request) }
        try h.store.setOnlinePaused(false, from: pause)
        #expect(throws: OnlineAccessError.changed) { try permit.requireMoverCheck(request) }
    }

    @Test func losingTheControlRecordBlocksRatherThanResumesRequests() throws {
        try withPath { path in
            let h = try SeattleTestMove(HouseholdStore(path: path))
            let id = try h.onlineDocument()
            try h.allow(id)
            let permit = try h.permit(.quote(document: id))
            let probe = try DatabaseQueue(path: path)
            try probe.write { try $0.execute(sql: "DELETE FROM onlineTools") }
            #expect(throws: OnlineAccessError.unavailable) { try permit.check() }
            #expect(throws: OnlineAccessError.unavailable) { try h.allow(id) }
            #expect(throws: OnlineAccessError.unavailable) { try h.store.onlineSettings() }
            try h.allow(id, false)
            #expect(try h.store.document(id: id) != nil)
        }
    }

    @Test func interruptedPauseIsAtomicAndReported() throws {
        try withPath { path in
            let h = try SeattleTestMove(HouseholdStore(path: path))
            let a = try h.onlineDocument()
            let b = try h.onlineDocument("b")
            try h.allow(a)
            try h.allow(b)
            let before = try h.store.onlineSettings()
            let probe = try DatabaseQueue(path: path)
            try probe.write { db in
                try db.execute(
                    sql: """
                        CREATE TRIGGER hold BEFORE UPDATE ON onlineTools
                        BEGIN SELECT RAISE(ABORT, 'stop'); END
                        """)
            }
            #expect(throws: DatabaseError.self) { try h.store.setOnlinePaused(true, from: before) }
            #expect(try h.store.onlineSettings() == before)
            try probe.write { try $0.execute(sql: "DROP TRIGGER hold") }
            let stop = try h.store.setOnlinePaused(true, from: before)
            #expect(stop.paused && stop.documents.isEmpty)
        }
    }

    @Test func B2600ToB2603UpgradeKeepsTheFileAndBlocksUnnamedRetriesUntilFreshApproval() throws {
        try withPath { path in
            let base = try SeattleTestMove(HouseholdStore())
            let id = try base.onlineDocument()
            let old = UUID()
            let owner = base.householdID
            let events = try base.store.allEnvelopes(householdId: owner)
            do {
                let earlier = try DatabaseQueue(path: path)
                try Migrations.migrator().migrate(earlier, upTo: "v33_preparedPDFs")
                try earlier.write { db in
                    for event in events { try HouseholdStore.appendOne(event, db: db) }
                    try db.execute(
                        sql: "INSERT INTO documentNetworkPermission VALUES (?,?,?)",
                        arguments: [id.uuidString, owner.uuidString, old.uuidString])
                }
            }
            let upgraded = try HouseholdStore(path: path)
            let state = try upgraded.onlineSettings()
            #expect(state.householdID == owner && state.needsReview == [id])
            #expect(!state.paused && !state.allows(id) && state.documents.isEmpty)
            #expect(try !upgraded.allowsDocumentNetwork(householdID: owner, documentID: id))
            #expect(try upgraded.document(id: id)?.sha256 == String(repeating: "a", count: 64))
            #expect(throws: OnlineAccessError.changed) {
                try upgraded.authorizeOnline(.quote(document: id), householdID: owner, moveID: base.moveID)
            }
            let new = try DatabaseQueue(path: path)
            let prior = try new.read { db in
                let legacy = try String.fetchOne(db, sql: """
                    SELECT grantId FROM documentNetworkPermission WHERE documentId = ? AND householdId = ?
                    """, arguments: [id.uuidString, owner.uuidString])
                return try (historicPermissionID(id, owner, db), OnlineState.grant(id, owner, db), legacy)
            }
            #expect(prior.0 == old)
            #expect(prior.1 == nil)
            #expect(prior.2 == nil)
            try upgraded.setDocumentNetwork(true, householdID: owner, documentID: id, from: state)
            let active = try upgraded.authorizeOnline(.quote(document: id), householdID: owner, moveID: base.moveID)
            try active.check()
            let stored = try upgraded.onlineSettings()
            #expect(stored.needsReview.isEmpty && stored.documents.map(\.id) == [id])
            let renewed = try new.read { db in try OnlineState.grant(id, owner, db) }
            #expect(renewed != nil && renewed != old)
            #expect(try HouseholdStore(path: path).onlineSettings().allows(id))
            #expect(try upgraded.allEnvelopes(householdId: owner).map(\.id) == events.map(\.id))
            let replica = try HouseholdStore()
            try replica.append(events)
            #expect(try !replica.onlineSettings().allows(id))
        }
    }

    @Test func B2604ToB2606RetiredNoticeStopsInflightWorkAndReapprovalCannotResumeIt() throws {
        try withPath { path in
            let h = try SeattleTestMove(HouseholdStore(path: path))
            let a = try h.onlineDocument()
            let b = try h.onlineDocument("b")
            try h.allow(a)
            try h.allow(b)
            let old = try h.permit(.quote(document: a))
            let independent = try h.permit(.quote(document: b))
            let db = try DatabaseQueue(path: path)
            try db.write { conn in
                try conn.execute(sql: "UPDATE documentNetworkPermission SET notice = 'retired' WHERE documentId = ?",
                                 arguments: [a.uuidString])
            }
            #expect(throws: OnlineAccessError.changed) { try old.check() }
            #expect(throws: OnlineAccessError.changed) { try h.permit(.quote(document: a)) }
            try independent.check()
            let stale = try h.store.onlineSettings()
            #expect(stale.needsReview == [a] && stale.documents.map(\.id) == [b])
            try h.allow(a, using: stale)
            try h.permit(.quote(document: a)).check()
            #expect(throws: OnlineAccessError.changed) { try old.check() }
            try db.write { conn in try conn.execute(sql: "UPDATE documentNetworkPermission SET notice = NULL") }
            let next = try h.store.onlineSettings()
            #expect(next.documents.isEmpty && next.needsReview == [a, b])
            let pause = try h.store.setOnlinePaused(true, from: next)
            #expect(pause.documents.isEmpty && pause.needsReview.isEmpty)
            let ready = try h.store.setOnlinePaused(false, from: pause)
            #expect(ready.documents.isEmpty && ready.needsReview.isEmpty)
            #expect(throws: OnlineAccessError.changed) { try h.allow(a, using: stale) }
            #expect(try db.read { try Int.fetchOne($0, sql: "SELECT count(*) FROM documentNetworkPermission") } == 0)
        }
    }

    @Test func migrationAssignsDifferentGrantsOnlyToPreexistingLocalChoices() throws {
        let database = try DatabaseQueue()
        let migrator = Migrations.migrator()
        try migrator.migrate(database, upTo: "v23_custodyLinks")
        let a = UUID()
        let b = UUID()
        let household = UUID()
        try database.write { db in
            for id in [a, b] {
                try db.execute(
                    sql: "INSERT INTO documentNetworkPermission VALUES (?, ?)",
                    arguments: [id.uuidString, household.uuidString])
            }
        }
        try migrator.migrate(database)
        try database.read { db in
            let one = try #require(try historicPermissionID(a, household, db))
            let two = try #require(try historicPermissionID(b, household, db))
            #expect(one != two)
            #expect(try OnlineState.grant(a, household, db) == nil)
            #expect(try OnlineState.grant(b, household, db) == nil)
            #expect(try historicPermissionID(UUID(), household, db) == nil)
            #expect(try historicPermissionID(a, UUID(), db) == nil)
            #expect(try OnlineState.grant(UUID(), household, db) == nil)
            #expect(try OnlineState.grant(a, UUID(), db) == nil)
            #expect(try !OnlineState.fetch(db).paused)
        }
    }
}
