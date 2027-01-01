import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

private actor DiscoveryAccount: AccountDiscovery {
    var account: String? = "first"
    var homes = [UUID]()
    var city = "Seattle"
    var changeDuringLookup = false
    var changeDuringSummary = false
    var unreadable = false
    var searches = 0

    func signedInAccount() throws -> String {
        guard let account else { throw HouseholdLaunch.Failure.changed }
        return account
    }
    func use(_ name: String?) { account = name }
    func offer(_ ids: [UUID]) { homes = ids }
    func renameCity() { city = "Tacoma" }
    func onNextLookup() { changeDuringLookup = true }
    func onNextSummary() { changeDuringSummary = true }
    func hideSummary() { unreadable = true }
    func discoverExistingHouseholds() -> [UUID] {
        searches += 1
        if changeDuringLookup {
            account = "second"
            changeDuringLookup = false
        }
        return homes
    }

    func summarize(householdId: UUID) throws -> HouseholdSummary {
        if changeDuringSummary {
            account = "second"
            changeDuringSummary = false
        }
        if unreadable { throw HouseholdLaunch.Failure.unclear }
        return HouseholdSummary(
            householdId: householdId, createdAt: Date(timeIntervalSince1970: 1_752_000_000),
            destinationCity: city, latestMoveDateOn: nil, roomCount: 3, documentCount: 2)
    }

    nonisolated func startup(_ store: HouseholdStore, keys: any HouseholdKeyStoring) -> HouseholdBootstrapper {
        HouseholdBootstrapper(store: store, keyStore: keys, discovery: self, timeoutSeconds: 2, retryDelaySeconds: 0.01)
        {
            CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator())
        }
    }
}

extension OfflineHouse {
    fileprivate func database() throws -> DatabaseQueue {
        try DatabaseQueue(path: folder.appendingPathComponent("HouseholdDatabase/household.sqlite").path)
    }
}

@Suite struct AccountSelectionTests {
    @Test func twoFirstWritersOnlyAllowTheSuccessfulAccount() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let winners = try await withThrowingTaskGroup(of: String?.self, returning: [String].self) { group in
            for i in 0..<12 {
                group.addTask {
                    let id = "account-\(i)"
                    let claimed = try h.store.bindAccountIfNeeded(householdId: h.owner, accountID: id)
                    return claimed ? id : nil
                }
            }
            var result = [String]()
            for try await value in group { if let value { result.append(value) } }
            return result
        }
        #expect(winners.count == 1)
        let chosen = try #require(winners.first)
        #expect(try h.store.boundAccountID(householdId: h.owner) == chosen)
        #expect(try h.store.bindAccountIfNeeded(householdId: h.owner, accountID: chosen))
        #expect(try !h.store.bindAccountIfNeeded(householdId: h.owner, accountID: "another"))
        #expect(try !h.store.bindAccountIfNeeded(householdId: UUID(), accountID: chosen))
    }

    @Test func neverAuthorizesAReadOrInsertFailureOrAnInvalidRecordName() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        for bad in ["", "   ", "\t", "\n", "abc\n", " 123", "the\u{200B}id"] {
            #expect(try !h.store.bindAccountIfNeeded(householdId: h.owner, accountID: bad))
        }
        let db = try h.database()
        try await db.write { db in
            try db.execute(
                sql: """
                    CREATE TRIGGER refuse BEFORE INSERT ON householdAccountBindings
                    BEGIN SELECT RAISE(ABORT, 'Binding not saved'); END
                    """)
        }
        let scope = try #require(CloudScope(h.owner, "first"))
        #expect(throws: DatabaseError.self) {
            try h.store.bindAccountIfNeeded(householdId: h.owner, accountID: scope.account)
        }
        #expect(try !h.store.allowsSync(scope))
        #expect(try h.store.boundAccountID(householdId: h.owner) == nil)
        try await db.write { db in
            try db.execute(sql: "DROP TRIGGER refuse")
            try db.execute(sql: "ALTER TABLE householdAccountBindings RENAME TO blocked")
        }
        #expect(throws: DatabaseError.self) { try h.store.allowsSync(scope) }
        #expect(throws: DatabaseError.self) {
            try h.store.bindAccountIfNeeded(householdId: h.owner, accountID: scope.account)
        }
        #expect(try h.store.moveBoard(id: h.move) != nil)
    }

    @Test func startingFreshOrReturningFromAnUnentitledBuildNeedsExplicitConsent() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let account = DiscoveryAccount()
        let flow = account.startup(h.store, keys: h.keys)
        #expect(await flow.bootstrap() == .ready(householdId: h.owner))
        #expect(try h.store.launchState() == .localOnly(h.owner))
        #expect(try !h.store.bindAccountIfNeeded(householdId: h.owner, accountID: "first"))
        #expect(try h.store.boundAccountID(householdId: h.owner) == nil)
        let closed = try await flow.prepareSync(h.owner)
        let reopened = account.startup(h.store, keys: h.keys)
        #expect(await reopened.bootstrap() == .ready(householdId: h.owner))
        await #expect(throws: HouseholdLaunch.Failure.changed) {
            try await reopened.confirmSync(closed, householdId: h.owner)
        }
        let canceled = try await reopened.prepareSync(h.owner)
        reopened.cancelSync(canceled)
        await #expect(throws: HouseholdLaunch.Failure.changed) {
            try await reopened.confirmSync(canceled, householdId: h.owner)
        }
        let replaced = try await reopened.prepareSync(h.owner)
        let current = try await reopened.prepareSync(h.owner)
        await #expect(throws: HouseholdLaunch.Failure.changed) {
            try await reopened.confirmSync(replaced, householdId: h.owner)
        }
        #expect(try h.store.launchState() == .localOnly(h.owner))
        try await reopened.confirmSync(current, householdId: h.owner)
        #expect(try h.store.boundAccountID(householdId: h.owner) == "first")
        #expect(try h.store.launchState() == .established(h.owner))
        await #expect(throws: HouseholdLaunch.Failure.changed) {
            try await reopened.confirmSync(current, householdId: h.owner)
        }
        #expect(try h.store.moveBoard(id: h.move) != nil)
    }

    @Test(arguments: ["second", "", "  ", nil] as [String?])
    func changeDuringConfirmationLeavesLocalAndCannotReuseSelection(name: String?) async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let account = DiscoveryAccount()
        let flow = account.startup(h.store, keys: h.keys)
        _ = await flow.bootstrap()
        let selection = try await flow.prepareSync(h.owner)
        await account.use(name)
        await #expect(throws: HouseholdLaunch.Failure.changed) {
            try await flow.confirmSync(selection, householdId: h.owner)
        }
        await account.use("first")
        await #expect(throws: HouseholdLaunch.Failure.changed) {
            try await flow.confirmSync(selection, householdId: h.owner)
        }
        #expect(try h.store.launchState() == .localOnly(h.owner))
        #expect(try h.store.boundAccountID(householdId: h.owner) == nil)
    }

    @Test func failedBindingRollsBackAnExplicitChoice() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let flow = DiscoveryAccount().startup(h.store, keys: h.keys)
        _ = await flow.bootstrap()
        let selection = try await flow.prepareSync(h.owner)
        try await h.database().write { db in
            try db.execute(
                sql: """
                    CREATE TRIGGER refuse BEFORE INSERT ON householdAccountBindings
                    BEGIN SELECT RAISE(ABORT, 'Disk full'); END
                    """)
        }
        await #expect(throws: DatabaseError.self) { try await flow.confirmSync(selection, householdId: h.owner) }
        #expect(try h.store.launchState() == .localOnly(h.owner))
        #expect(try h.store.boundAccountID(householdId: h.owner) == nil)
        #expect(try h.store.moveBoard(id: h.move) != nil)
    }

    @Test func failedDiscoveryIsRetriedAndTheFinalIdentityOwnsCreation() async throws {
        let store = try HouseholdStore()
        let account = DiscoveryAccount()
        await account.onNextLookup()
        let flow = account.startup(store, keys: InMemoryHouseholdKeyStore())
        let status = await flow.bootstrap()
        let owner = try #require(try store.launchState().id)
        #expect(status == .ready(householdId: owner))
        #expect(await account.searches == 2)
        #expect(try store.boundAccountID(householdId: owner) == "second")
        #expect(try store.eventCount() == 1)
    }
}

extension AccountSelectionTests {
    enum Changed: CaseIterable, Sendable {
        case accountDuringSummary, accountBeforeApproval, accountDuringApproval, accountDuringFinalSummary
        case zoneRemoved, city, unreadable, differentChoice, writeFailure
    }

    @Test(arguments: Changed.allCases)
    func noStaleChoiceCanRemoveThisDevicesOnlyCopy(change: Changed) async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let (paper, _) = try h.addPDF()
        let file = h.recovery.local(paper)
        let sealed = try #require(try file.read())
        let remote = UUID()
        let account = DiscoveryAccount()
        await account.offer([remote])
        let flow = account.startup(h.store, keys: h.keys)
        _ = await flow.bootstrap()
        let pending = await flow.recheckForOtherHouseholdsIfLocalOnly()
        #expect(pending == .multipleHouseholdsFound([h.owner, remote]))
        if change == .accountDuringSummary { await account.onNextSummary() }
        let choices = await flow.summaries(for: [remote])
        #expect(choices.count == 1)
        if change == .accountDuringSummary {
            #expect(choices == [.unavailable(householdId: remote)])
            await account.use("first")
        }
        switch change {
        case .accountBeforeApproval: await account.use("second")
        case .accountDuringApproval: await account.onNextLookup()
        case .accountDuringFinalSummary: await account.onNextSummary()
        case .zoneRemoved: await account.offer([])
        case .city: await account.renameCity()
        case .unreadable: await account.hideSummary()
        case .writeFailure:
            try await h.database().write { db in
                try db.execute(
                    sql: """
                        CREATE TRIGGER refuse BEFORE INSERT ON householdAccountBindings
                        BEGIN SELECT RAISE(ABORT, 'Disk full'); END
                        """)
            }
        case .differentChoice, .accountDuringSummary: break
        }
        let picked = change == .differentChoice ? UUID() : remote
        let result = await flow.adopt(picked, captureBlobStore: h.files.captures, documentBlobStore: h.files.documents)
        #expect(result == pending)
        #expect(flow.lastError != nil)
        #expect(try h.store.launchState() == .localOnly(h.owner))
        #expect(try !h.store.isHouseholdWiped(householdId: h.owner))
        #expect(try h.store.boundAccountID(householdId: remote) == nil)
        #expect(try h.store.moveBoard(id: h.move) != nil)
        #expect(try h.keys.loadKey(householdId: h.owner) != nil)
        #expect(try file.read() == sealed)
    }

    @Test func selectedRemoteHouseholdSurvivesAnEmptyFirstPassAndARestart() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let account = DiscoveryAccount()
        let flow = account.startup(h.store, keys: h.keys)
        let context = CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator())
        let remote = try Commands.createHousehold(context: context)
        let id = remote[0].householdId
        let other = try Commands.createHousehold(
            context: CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator()))
        await account.offer([id])
        _ = await flow.bootstrap()
        _ = await flow.recheckForOtherHouseholdsIfLocalOnly()
        _ = await flow.summaries(for: [id])
        let chosen = await flow.adopt(id, captureBlobStore: h.files.captures, documentBlobStore: h.files.documents)
        #expect(chosen == .ready(householdId: id))
        #expect(try h.store.isHouseholdWiped(householdId: h.owner))
        let scope = try #require(CloudScope(id, "first"))
        #expect(try h.store.selectedRestore() == scope)
        #expect(try h.store.launchState() == .empty)
        #expect(try !h.store.allowsSync(scope))
        #expect(try h.store.allowsSync(scope, receiving: true))
        #expect(try !h.store.appendHouseholdCreationIfNoneExists(other))
        let reopened = try HouseholdStorage(root: h.folder, keyStore: h.keys)
        let next = account.startup(reopened.store, keys: h.keys)
        await account.use("second")
        await account.offer([])
        #expect(await next.bootstrap() == chosen)
        #expect(await next.startFreshOnThisDevice() == chosen)
        #expect(try reopened.store.launchState() == .empty)
        let wrong = try #require(CloudScope(id, "second"))
        #expect(throws: HouseholdLaunch.Failure.changed) { try reopened.store.receive(remote, for: wrong) }
        #expect(throws: HouseholdLaunch.Failure.changed) { try reopened.store.receive(remote + other, for: scope) }
        #expect(try reopened.store.eventCount() == 0)
        try reopened.store.receive(remote, for: scope)
        #expect(try reopened.store.launchState() == .established(id))
        #expect(try reopened.store.selectedRestore() == nil)
        #expect(try reopened.store.allowsSync(scope))
        #expect(try reopened.store.boundAccountID(householdId: id) == "first")
    }

    @Test func cursorIsVisibleOnlyUnderItsSelectedAccountAndHousehold() async throws {
        let store = try HouseholdStore()
        let account = DiscoveryAccount()
        let id = UUID()
        await account.offer([id])
        #expect(await account.startup(store, keys: InMemoryHouseholdKeyStore()).bootstrap() == .ready(householdId: id))
        let scope = try #require(CloudScope(id, "first"))
        let saved = Data("only the selected owner".utf8)
        try store.saveSyncEngineState(saved, for: scope)
        for other in [CloudScope(id, "other"), CloudScope(UUID(), "first")].compactMap({ $0 }) {
            #expect(try store.loadSyncEngineState(for: other) == nil)
            #expect(throws: HouseholdLaunch.Failure.changed) { try store.saveSyncEngineState(Data(), for: other) }
            #expect(throws: HouseholdLaunch.Failure.changed) { try store.selectForRestore(other) }
        }
        #expect(try store.loadSyncEngineState(for: scope) == saved)
        try store.markHouseholdLocalOnlyUnconfirmed(householdId: id)
        #expect(try store.loadSyncEngineState(for: scope) == nil)
        #expect(throws: HouseholdLaunch.Failure.changed) { try store.saveSyncEngineState(Data(), for: scope) }
    }
}

extension AccountSelectionTests {
    @Test func accountNotificationCancelsUnfinishedDecisionsEvenIfSignedBackIn() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let account = DiscoveryAccount()
        let flow = account.startup(h.store, keys: h.keys)
        _ = await flow.bootstrap()
        let before = try await flow.prepareSync(h.owner)
        flow.accountChanged()
        await #expect(throws: HouseholdLaunch.Failure.changed) {
            try await flow.confirmSync(before, householdId: h.owner)
        }
        let other = UUID()
        await account.offer([other])
        let prompt = await flow.recheckForOtherHouseholdsIfLocalOnly()
        _ = await flow.summaries(for: [other])
        flow.accountChanged()
        let result = await flow.adopt(other, captureBlobStore: h.files.captures, documentBlobStore: h.files.documents)
        #expect(result == prompt)
        #expect(try h.store.launchState() == .localOnly(h.owner))
        #expect(try h.store.moveBoard(id: h.move) != nil)
    }
}
