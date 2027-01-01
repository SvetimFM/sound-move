import Foundation
import GRDB

/// The `wipedHouseholds` table (N1, security re-review round 2 of PR #24): a deny-list of
/// household ids `HouseholdStore.wipeLocalHouseholdCompletely` has ever wiped from this device.
/// Once a row exists, `HouseholdStore.appendOne`/`saveProposal` drop anything for that household
/// id outright, rather than letting it land locally - closing the window where a task still in
/// flight when the owner switches households (`runQuoteExtraction`, `runClassification`, vendor
/// verification, "Find items") appends its result for the *just-wiped* household after the
/// wipe's own snapshot was taken. Rows are never removed: household ids are random UUIDs, so a
/// device never has a legitimate reason to see the same id again once it's been wiped, and the
/// table stays at most a few rows for the life of the app.
struct WipedHouseholdRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "wipedHouseholds"

    var householdId: String
}
