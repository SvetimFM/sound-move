import Foundation
import GRDB

/// The `householdAccountBindings` table: binds a household to the iCloud account id
/// (`SyncTransport.currentAccountID`) it was created or adopted under - Fix round 2 item 7
/// ("Apple ID switch"). One row per household, written once (`HouseholdStore.bindAccountIfNeeded`
/// never overwrites) and compared against on every sync pass, by both `HouseholdSyncer` (the
/// transport-agnostic, testable gate) and `CloudKitSyncTransport` itself (the defense against
/// `CKSyncEngine`'s own autonomous background syncing, which no amount of gating at the
/// `HouseholdSyncer` level alone can stop).
struct HouseholdAccountBindingRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "householdAccountBindings"

    var householdId: String
    var accountId: String
}
