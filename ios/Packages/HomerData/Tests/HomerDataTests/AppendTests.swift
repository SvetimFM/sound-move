import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

private let deviceId = UUID()
private let clockBase: Int64 = 1_790_000_000_000

private func ctx(_ millis: Int64 = clockBase, counter: Int32 = 0) -> CommandContext {
    CommandContext(deviceId: deviceId, hlc: HLC(millis: millis, counter: counter))
}

private let springfield = Address(
    line1: "742 Evergreen Terrace", line2: nil, city: "Springfield", region: "OR",
    postalCode: "97403", country: "US", latitude: nil, longitude: nil,
)

@Test func appendAndProjectHouseholdInOneCall() throws {
    let store = try HouseholdStore()
    let envelopes = try Commands.createHousehold(context: ctx())
    try store.append(envelopes)

    let household = try store.household()
    #expect(household?.id == envelopes[0].householdId)
    #expect(try store.eventCount() == 1)
}

@Test func appendIgnoresAnEnvelopeWithAnIdAlreadyKnown() throws {
    let store = try HouseholdStore()
    let envelopes = try Commands.createHousehold(context: ctx())
    try store.append(envelopes)
    try store.append(envelopes)  // retry with the exact same envelopes: must be a no-op

    #expect(try store.eventCount() == 1)
}

@Test func appendAndProjectAHome() throws {
    let store = try HouseholdStore()
    let householdEnvelopes = try Commands.createHousehold(context: ctx())
    try store.append(householdEnvelopes)
    let householdId = householdEnvelopes[0].householdId

    let homeEnvelopes = try Commands.addHome(
        householdId: householdId, address: springfield, kind: .house, context: ctx(clockBase + 1000),
    )
    try store.append(homeEnvelopes)

    let homes = try store.homes()
    #expect(homes.count == 1)
    #expect(homes[0].address == springfield)
    #expect(homes[0].kind == .house)
}

@Test func appendAndProjectAMove() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let origin = UUID()
    let destination = UUID()

    let moveEnvelopes = try Commands.createMove(
        householdId: householdId, originHomeId: origin, destinationHomeId: destination,
        dateWindow: nil, captureIntent: .haveInventory, context: ctx(),
    )
    try store.append(moveEnvelopes)

    guard case .moveCreated(let payload) = moveEnvelopes[0].event else {
        Issue.record("expected moveCreated")
        return
    }
    let move = try store.move(id: payload.moveId)
    #expect(move?.originHomeId == origin)
    #expect(move?.destinationHomeId == destination)
    #expect(move?.captureIntent == .haveInventory)
}

@Test func changeDateWindowUpdatesTheMoveProjectionInPlace() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let moveEnvelopes = try Commands.createMove(
        householdId: householdId, originHomeId: UUID(), destinationHomeId: UUID(),
        dateWindow: nil, captureIntent: nil, context: ctx(),
    )
    try store.append(moveEnvelopes)
    guard case .moveCreated(let created) = moveEnvelopes[0].event else {
        Issue.record("expected moveCreated")
        return
    }

    let newWindow = DateWindow(
        earliestOn: CalendarDate(year: 2026, month: 11, day: 10),
        latestOn: CalendarDate(year: 2026, month: 11, day: 10),
        flexibility: .exact,
    )
    let changeEnvelopes = try Commands.changeDateWindow(
        householdId: householdId, moveId: created.moveId, dateWindow: newWindow, reason: "confirmed",
        context: ctx(clockBase + 1000),
    )
    try store.append(changeEnvelopes)

    let move = try store.move(id: created.moveId)
    #expect(move?.dateWindow == newWindow)
}

@Test func pendingEnvelopesAreThoseWithoutARecordedAtYet() throws {
    let store = try HouseholdStore()
    let envelopes = try Commands.createHousehold(context: ctx())
    try store.append(envelopes)

    let pending = try store.pendingEnvelopes()
    #expect(pending.map(\.id) == envelopes.map(\.id))

    let recordedAt = Date()
    try store.append([envelopes[0].withRecordedAt(recordedAt)])

    #expect(try store.pendingEnvelopes().isEmpty)
}

/// Fix round 1 item 12 / Fix round 2 item 9: the on-disk database re-syncs from CloudKit, so it
/// must be excluded from iCloud/device backups rather than doubling up on them - now by
/// excluding its whole directory (expected to hold nothing else), which covers whatever
/// journal-mode file GRDB creates next to the main one, present or future, in one call.
@Test func onDiskDatabaseDirectoryIsExcludedFromBackup() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let path = directory.appendingPathComponent("household.sqlite").path
    defer { try? FileManager.default.removeItem(at: directory) }
    // `HouseholdStore.init(path:)` opens the file but, like the real app's own
    // `AppEnvironment.databasePath()`, expects the directory to exist already.
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

    _ = try HouseholdStore(path: path)

    let resourceValues = try directory.resourceValues(forKeys: [.isExcludedFromBackupKey])
    #expect(resourceValues.isExcludedFromBackup == true)
}

/// Fix round 2 item 9 (L8 residual): an existing install's database file - living directly in a
/// shared directory, the old layout - must move into its own dedicated directory before it's
/// ever opened there, not appear to have vanished.
@Test func migrateLegacyDatabaseMovesAnExistingFileAndItsJournalSiblings() throws {
    let sharedDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: sharedDirectory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: sharedDirectory) }

    let legacyPath = sharedDirectory.appendingPathComponent("household.sqlite").path
    // A real file, written through GRDB (not just a placeholder), plus a WAL sibling - GRDB's
    // default journal mode - to prove both move together.
    _ = try HouseholdStore(path: legacyPath)
    try Data("fake-wal-contents".utf8).write(to: URL(fileURLWithPath: legacyPath + "-wal"))

    let newDirectory = sharedDirectory.appendingPathComponent("HouseholdDatabase", isDirectory: true)
    let newPath = newDirectory.appendingPathComponent("household.sqlite").path

    try HouseholdStore.migrateLegacyDatabaseIfNeeded(fromLegacyPath: legacyPath, toNewPath: newPath)

    #expect(!FileManager.default.fileExists(atPath: legacyPath))
    #expect(!FileManager.default.fileExists(atPath: legacyPath + "-wal"))
    #expect(FileManager.default.fileExists(atPath: newPath))
    #expect(FileManager.default.fileExists(atPath: newPath + "-wal"))

    // The moved file is a real, openable, writable database - not corrupted by the move.
    let moved = try HouseholdStore(path: newPath)
    try moved.append(try Commands.createHousehold(context: ctx()))
    #expect(try moved.eventCount() == 1)
}

/// A fresh install (no legacy file at all) is a no-op - the new path is simply opened normally.
@Test func migrateLegacyDatabaseIsANoOpWhenThereIsNoLegacyFile() throws {
    let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: base) }
    let legacyPath = base.appendingPathComponent("household.sqlite").path
    let newPath = base.appendingPathComponent("HouseholdDatabase/household.sqlite").path

    try HouseholdStore.migrateLegacyDatabaseIfNeeded(fromLegacyPath: legacyPath, toNewPath: newPath)

    #expect(!FileManager.default.fileExists(atPath: legacyPath))
    #expect(!FileManager.default.fileExists(atPath: newPath))  // nothing to migrate; not created either.
}
