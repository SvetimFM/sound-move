import Foundation
import GRDB

/// The `householdLocalOnlyFlags` table: a household created through "Start fresh on this
/// device" (Fix round 2 item 6, `HouseholdBootstrapper.startFreshOnThisDevice`) has a row here
/// until the owner explicitly confirms it. While a row exists, `HouseholdSyncer.syncOnce` must
/// never upload anything for that household - no zone, no key, no event, no blob - since the
/// owner hasn't yet said this fresh start should actually go to iCloud (it may turn out a
/// household was there all along, once discovery stops erroring or timing out).
struct HouseholdLocalOnlyRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "householdLocalOnlyFlags"

    var householdId: String
}
