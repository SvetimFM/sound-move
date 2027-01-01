import Foundation
import GRDB

/// The `householdChooserDismissals` table: fix round 1 (M3, security review) - remembers that
/// the owner chose "keep using this device's household" for a particular set of other household
/// ids, so `HouseholdBootstrapper.recheckForOtherHouseholdsIfLocalOnly` doesn't surface the
/// chooser again on every foreground for that exact same set. Keyed by the *local* household id
/// (there is only ever one local household to remember a decision for); `otherIdsCSV` is the
/// comma-joined, sorted set of other household ids the owner was shown and dismissed. If
/// discovery later finds a genuinely *different* set (a new household appears, or one
/// disappears), the comparison in `HouseholdBootstrapper` fails and the chooser surfaces again -
/// this row is never a blanket "never ask again."
struct HouseholdChooserDismissalRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "householdChooserDismissals"

    var householdId: String
    var otherIdsCSV: String
}
