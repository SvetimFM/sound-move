import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing
@testable import HomerData

private let pacific = TimeZone(identifier: "America/Los_Angeles")!
private let clockDay = CalendarDate(year: 2028, month: 2, day: 20)
private let onlyService = PhoneReminderOptions(service: true)

@MainActor private final class TestReminderCenter: PhoneReminderCenter {
    var status = PhoneAuthorization.notDetermined
    var answer = PhoneAuthorization.enabled
    var asks = 0
    var tried = 0
    var additions: [String: PhoneNotice] = [:]
    var other: Set<String> = ["other.feature"]
    var delivered: Set<String> = ["other.message"]
    var failing = false
    var blockPrompt = false
    var blockAdd = false
    var promptGate: CheckedContinuation<Void, Never>?
    var addGate: CheckedContinuation<Void, Never>?
    var zone = pacific
    var instant = clockDay.noon(zone: pacific)

    func permission() async -> PhoneAuthorization { status }
    func askPermission() async throws {
        asks += 1
        if blockPrompt { await withCheckedContinuation { promptGate = $0 } }
        status = answer
    }
    func pendingIDs() async -> Set<String> { Set(additions.keys).union(other) }
    func deliveredIDs() async -> Set<String> { delivered }
    func cancel(_ pending: Set<String>) {
        for id in pending { additions.removeValue(forKey: id) }
        other.subtract(pending)
    }
    func dismiss(_ received: Set<String>) { delivered.subtract(received) }
    func schedule(_ notice: PhoneNotice) async throws {
        tried += 1
        if blockAdd { await withCheckedContinuation { addGate = $0 } }
        if failing { throw PhoneReminderError.unavailable }
        additions[notice.id] = notice
    }

    func instance(_ h: SeattleTestMove) -> PhoneReminders {
        let hub = PhoneReminders(store: h.store, center: self, now: { self.instant }, zone: { self.zone })
        hub.monitor(h.householdID)
        return hub
    }
}

private extension SeattleTestMove {
    @MainActor func choose(_ hub: PhoneReminders, _ next: PhoneReminderOptions, expected: PhoneReminderOptions = .init()) async throws {
        try await hub.save(next, for: moveID, household: householdID, expected: expected)
    }
    func bookVisit(_ days: Int) throws {
        let day = clockDay.shifted(days)
        try act(.book(.homeCare, "Sensitive maintenance", day, day))
    }
}

@MainActor private func waitForReminder(_ ready: () -> Bool) async throws {
    let deadline = ContinuousClock.now + .seconds(20)
    while !ready() {
        guard ContinuousClock.now < deadline else { throw PhoneReminderError.unavailable }
        try await Task.sleep(for: .milliseconds(7))
    }
}

@MainActor @Suite struct SeattlePhoneReminderTests {
    @Test func noPromptDuringSetupAndDenialLeavesUsefulCalendar() async throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.bookVisit(3)
        let count = try h.store.eventCount()
        let center = TestReminderCenter()
        center.answer = .denied
        center.other.insert(PhoneNotice.prefix + "obsolete")
        center.delivered.insert(PhoneNotice.prefix + "expired")
        let hub = center.instance(h)
        try await waitForReminder { !hub.updating }
        #expect(center.asks == 0 && center.delivered == ["other.message"] && center.other == ["other.feature"])
        hub.refresh()
        try await waitForReminder { !hub.updating }
        #expect(center.asks == 0 && hub.source?.preferences.isEmpty == true)
        await #expect(throws: PhoneReminderError.permission) { try await h.choose(hub, onlyService) }
        try await waitForReminder { !hub.updating }
        await #expect(throws: PhoneReminderError.permission) { try await h.choose(hub, onlyService) }
        try await waitForReminder { !hub.updating }
        #expect(center.asks == 1 && center.additions.isEmpty)
        #expect(try h.store.phoneReminders(household: h.householdID).preferences.isEmpty)
        #expect(try h.store.eventCount() == count)
        #expect(try h.board.schedule(today: clockDay).contains { $0.title == "Sensitive maintenance" })
        #expect(try MoveCalendar(board: h.board, today: clockDay).events.contains { $0.start == clockDay.shifted(3) })
    }

    @Test func editsChecksAndUndoReconcileWithoutNewPrompts() async throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.bookVisit(8)
        try h.bookVisit(8)
        let center = TestReminderCenter()
        let hub = center.instance(h)
        try await waitForReminder { !hub.updating }
        let log = try h.store.pendingEnvelopes()
        try await h.choose(hub, onlyService)
        try await waitForReminder { !hub.updating && center.additions.count == 1 }
        #expect(center.asks == 1 && center.tried == 1)
        #expect(try h.store.pendingEnvelopes() == log)
        let prior = try #require(center.additions.keys.first)
        let first = try #require(try h.board.bookings.first)
        try h.act(.task(first.taskKey, done: true))
        let last = try #require(try h.board.bookings.last)
        let next = clockDay.shifted(12)
        try h.act(.book(.homeCare, "New time", next, next, replaces: last.id))
        try await waitForReminder { !hub.updating && center.additions.values.map(\.day) == [next] }
        #expect(!center.additions.keys.contains(prior))
        let current = try #require(try h.board.bookings.last)
        try h.act(.task(current.taskKey, done: true))
        try await waitForReminder { !hub.updating && center.additions.isEmpty }
        try h.act(.task(current.taskKey, done: false))
        try await waitForReminder { !hub.updating && center.additions.count == 1 }
        let key = try #require(center.additions.keys.first)
        center.zone = TimeZone(identifier: "America/New_York")!
        hub.refresh()
        try await waitForReminder { !hub.updating && !center.additions.keys.contains(key) }
        let east = try #require(center.additions.values.first)
        #expect(east.components.timeZone == center.zone && east.day == next)
        let before = center.tried
        hub.refresh()
        try await waitForReminder { !hub.updating }
        #expect(center.tried == before && center.asks == 1)
        center.status = .denied
        center.delivered.insert(east.id)
        hub.refresh()
        try await waitForReminder { !hub.updating && center.additions.isEmpty }
        #expect(center.delivered == ["other.message"] && hub.report?.permission == .denied)
        try await h.choose(hub, .init(), expected: onlyService)
        try await waitForReminder { !hub.updating && hub.source?.preferences.isEmpty == true }
        center.status = .enabled
        hub.refresh()
        try await waitForReminder { !hub.updating }
        #expect(center.additions.isEmpty && center.asks == 1)
    }

    @Test func aLatePromptCannotWriteAfterSwitchOrOptOut() async throws {
        for switchHousehold in [false, true] {
            let h = try SeattleTestMove(HouseholdStore())
            try h.bookVisit(1)
            let center = TestReminderCenter()
            center.blockPrompt = true
            let hub = center.instance(h)
            try await waitForReminder { !hub.updating }
            let choice = Task { try await h.choose(hub, onlyService) }
            try await waitForReminder { center.promptGate != nil }
            if switchHousehold {
                hub.monitor(nil)
                hub.monitor(h.householdID)
            } else {
                try await h.choose(hub, .init())
            }
            center.promptGate?.resume()
            await #expect(throws: PhoneReminderError.changed) { try await choice.value }
            try await waitForReminder { !hub.updating }
            #expect(center.asks == 1 && center.additions.isEmpty)
            #expect(try h.store.phoneReminders(household: h.householdID).preferences.isEmpty)
        }
    }

    @Test func staleAddsCannotFollowAnOptOutOrSignOut() async throws {
        for switchHousehold in [false, true] {
            let h = try SeattleTestMove(HouseholdStore())
            try h.bookVisit(10)
            let center = TestReminderCenter()
            center.blockAdd = true
            let hub = center.instance(h)
            try await waitForReminder { !hub.updating }
            try await h.choose(hub, onlyService)
            try await waitForReminder { center.addGate != nil }
            if switchHousehold { hub.monitor(nil) }
            else { try await h.choose(hub, .init(), expected: onlyService) }
            center.blockAdd = false
            center.addGate?.resume()
            try await waitForReminder { !hub.updating }
            #expect(center.additions.isEmpty && center.tried == 1 && center.other == ["other.feature"])
        }
    }

    @Test func realStoreSurvivesRestartButChoiceNeverReachesReplicaOrNewAccount() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("home.sqlite").path
        let h = try SeattleTestMove(HouseholdStore(path: file))
        try h.bookVisit(2)
        try h.store.setPhoneReminders(onlyService, for: h.moveID, household: h.householdID, expected: .init())
        #expect(throws: PhoneReminderError.changed) {
            try h.store.setPhoneReminders(.init(warranty: true), for: h.moveID, household: h.householdID, expected: .init())
        }
        #expect(throws: PhoneReminderError.changed) {
            try h.store.setPhoneReminders(.init(), for: h.moveID, household: UUID(), expected: onlyService)
        }
        let copy = try HouseholdStore()
        try copy.append(Array(try h.store.pendingEnvelopes().reversed()))
        #expect(try copy.phoneReminders(household: h.householdID).preferences.isEmpty)
        let reopened = try HouseholdStore(path: file)
        let center = TestReminderCenter()
        center.status = .quiet
        let hub = PhoneReminders(store: reopened, center: center, now: { center.instant }, zone: { center.zone })
        hub.monitor(h.householdID)
        try await waitForReminder { !hub.updating && center.additions.count == 1 }
        #expect(hub.report?.permission == .quiet && center.asks == 0)
        try reopened.wipeLocalHouseholdCompletely(householdId: h.householdID, captureBlobStore: try makeTestBlobStore(),
            documentBlobStore: try makeTestDocumentBlobStore(), keyStore: InMemoryHouseholdKeyStore())
        try await waitForReminder { !hub.updating && center.additions.isEmpty }
        let check = try DatabaseQueue(path: file)
        let remaining = try await check.read { db in try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM phoneReminders") }
        #expect(remaining == 0 && hub.source == nil && center.other == ["other.feature"])
    }

    @Test func twoMovesShareOnlyTheirChosenDaysAndErasureRemovesUnneededAlerts() async throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.act(.stage(.closed))
        var add = try HomeAcquisition(h.board)
        add.line = .init("New possession")
        add.fields.room = "Private place"
        add.fields.care = clockDay.shifted(16)
        add.fields.warranty = clockDay.shifted(65)
        add.confirmed = true
        try h.store.saveHomeChange(.acquire(add), context: h.command())
        var home = try h.store.reviewNextMove(from: h.moveID)
        let old = try #require(try h.board.additions.first)
        home.draft.selected = [old.id]
        let next = try h.store.openNextMove(home, origin: MoveAddress.locality(city: "Bellevue", state: "WA"),
                                              destination: MoveAddress.locality(city: "Tacoma", state: "WA"),
                                              when: nil, context: h.command())
        for days in [16, 37] {
            let value = clockDay.shifted(days)
            try h.store.saveMoveAction(.book(.homeCare, "Other sensitive note", value, value),
                moveID: next, householdID: h.householdID, context: h.command(), custody: h.command(), measurement: nil)
        }
        let center = TestReminderCenter()
        let hub = center.instance(h)
        try await waitForReminder { !hub.updating }
        try await h.choose(hub, .init(service: true, warranty: true))
        try await waitForReminder { !hub.updating && center.additions.count == 3 }
        #expect(Set(center.additions.values.map(\.day)) == [clockDay.shifted(16), clockDay.shifted(35), clockDay.shifted(65)])
        try await hub.save(onlyService, for: next, household: h.householdID, expected: .init())
        try await waitForReminder { !hub.updating && center.additions.count == 4 }
        let held = try #require(try h.board.homeSnapshot(old.id))
        try h.store.saveHomeChange(.erase(held), context: h.command())
        try await waitForReminder { !hub.updating && center.additions.count == 2 }
        #expect(Set(center.additions.values.map(\.day)) == [clockDay.shifted(16), clockDay.shifted(37)])
        #expect(hub.source?.preferences.count == 2 && hub.source?.sources[h.moveID]?.days.isEmpty == true)
        try await hub.save(.init(), for: next, household: h.householdID, expected: onlyService)
        try await waitForReminder { !hub.updating && center.additions.isEmpty }
        #expect(center.asks == 1 && hub.source?.preferences.count == 1)
        #expect(try h.store.moveBoard(id: next)?.items.first?.label == "New possession")
    }

    @Test func fullCenterAndTemporarySchedulingFailuresStayVisible() async throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.bookVisit(7)
        let center = TestReminderCenter()
        center.status = .enabled
        center.failing = true
        let hub = center.instance(h)
        try await waitForReminder { !hub.updating }
        try await h.choose(hub, onlyService)
        try await waitForReminder { !hub.updating && hub.report?.needsRetry == true }
        #expect(center.additions.isEmpty && center.asks == 0 && hub.report?.scheduled == 0)
        center.failing = false
        hub.refresh()
        try await waitForReminder { !hub.updating && center.additions.count == 1 }
        #expect(hub.report?.needsRetry == false && hub.report?.scheduled == 1)
        center.other.formUnion((1...50).map { "unrelated-\($0)" })
        hub.refresh()
        try await waitForReminder { !hub.updating && center.additions.isEmpty }
        #expect(hub.report?.deferred == 1 && center.other.count == 51)
        center.status = .unavailable
        hub.refresh()
        try await waitForReminder { !hub.updating }
        #expect(hub.report?.permission == .unavailable && center.asks == 0)
    }
}
