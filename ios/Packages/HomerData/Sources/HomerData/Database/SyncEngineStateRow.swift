import Foundation
import GRDB

/// Persists `CKSyncEngine`'s own opaque state blob (`CKSyncEngine.State.Serialization`, encoded
/// as plain JSON via `JSONEncoder` - it's `Codable`, not `NSCoding`/`NSObject`, so there's no
/// `NSKeyedArchiver` involved) so engine state survives a relaunch instead of starting from
/// scratch. One scoped row for the current household.
struct SyncEngineStateRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "syncEngineState"

    /// The one row this table ever has.
    static let singletonId = "default"

    var id: String
    var stateData: Data?
    var householdId: String
    var accountId: String

    init(stateData: Data, scope: CloudScope) {
        householdId = scope.household.uuidString
        accountId = scope.account
        id = Self.singletonId
        self.stateData = stateData
    }
}
