import Foundation
import GRDB
import HomerContracts

/// The pair authorizing one engine. Neither component can be changed in
/// place. The account ID is the opaque record name for this container.
/// Keep it out of events, diagnostics and exported files.
struct CloudScope: Sendable, Equatable {
    let household: UUID
    let account: String

    init?(_ household: UUID, _ value: String?) {
        guard let value, Self.valid(value) else { return nil }
        self.household = household
        self.account = value
    }

    static func valid(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.count <= 1024
            && value.rangeOfCharacter(from: .whitespacesAndNewlines.union(.controlCharacters)) == nil
    }

    /// Reads never create a binding. A selected restore is allowed to
    /// receive the very first event before household.created has arrived.
    func allowed(_ db: Database, receiving: Bool) throws -> Bool {
        let state = try HouseholdStore.launchState(db)
        guard state == .established(household) || (receiving && state == .empty),
            try WipedHouseholdRow.fetchOne(db, key: household.uuidString) == nil,
            try HouseholdLocalOnlyRow.fetchOne(db, key: household.uuidString) == nil,
            try HouseholdAccountBindingRow.fetchOne(db, key: household.uuidString)?.accountId == account
        else { return false }
        if state != .empty { return true }
        return try HouseholdAccountBindingRow.fetchCount(db) == 1
    }

    /// Must run in a write transaction. A failed insert, failed re-read
    /// or previous choice for a different owner never grants access.
    func claim(_ db: Database, receiving: Bool = false) throws {
        guard try HouseholdAccountBindingRow.filter(Column("householdId") != household.uuidString).fetchCount(db) == 0
        else { throw HouseholdLaunch.Failure.changed }
        if try HouseholdAccountBindingRow.fetchOne(db, key: household.uuidString) == nil {
            try HouseholdAccountBindingRow(householdId: household.uuidString, accountId: account).insert(db)
        }
        guard try allowed(db, receiving: receiving) else { throw HouseholdLaunch.Failure.changed }
    }

    func selectForRestore(_ db: Database) throws {
        guard try HouseholdStore.launchState(db) == .empty,
            try EventRow.filter(EventRow.Columns.householdId != household.uuidString).fetchCount(db) == 0
        else { throw HouseholdLaunch.Failure.changed }
        try claim(db, receiving: true)
    }

    static func selection(_ db: Database) throws -> CloudScope? {
        guard try HouseholdStore.launchState(db) == .empty else { return nil }
        let bindings = try HouseholdAccountBindingRow.limit(2).fetchAll(db)
        guard let chosen = bindings.first else { return nil }
        guard bindings.count == 1, let owner = UUID(uuidString: chosen.householdId),
            let scope = CloudScope(owner, chosen.accountId), try scope.allowed(db, receiving: true),
            try EventRow.filter(EventRow.Columns.householdId != chosen.householdId).fetchCount(db) == 0
        else { throw HouseholdLaunch.Failure.unclear }
        return scope
    }

    func accepts(_ envelope: EventEnvelope) -> Bool {
        guard envelope.householdId == household else { return false }
        if envelope.streamType == .household && envelope.streamId != household { return false }
        if case .householdCreated = envelope.event {
            return envelope.streamType == .household
        }
        return true
    }
}

/// Only discovery services backed by an actual signed-in account can
/// provide proof for an explicit local-to-cloud switch.
protocol AccountDiscovery: HouseholdDiscovery {
    func signedInAccount() async throws -> String
}
