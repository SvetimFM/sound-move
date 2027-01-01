import CloudKit
import CryptoKit
import Foundation
import HomerContracts

/// A CKRecord.ID includes a zone even when the record names happen to
/// match. Bind each recognized name to the current household's exact zone.
struct CloudRecords {
    let selected: CloudScope

    var zone: CKRecordZone.ID {
        CKRecordZone.ID(zoneName: "household-\(selected.household.uuidString)", ownerName: CKCurrentUserDefaultName)
    }

    func keyMatches(_ id: CKRecord.ID) -> Bool {
        id.zoneID == zone && id.recordName == selected.household.uuidString
    }

    func eventMatches(_ id: CKRecord.ID, _ value: EventEnvelope) -> Bool {
        id.zoneID == zone && id.recordName == value.id.uuidString && selected.accepts(value)
    }

    func keyAvailable(_ pending: HouseholdKeyUpload, for id: CKRecord.ID, in keys: any HouseholdKeyStoring) -> Bool {
        guard keyMatches(id), pending.householdId == selected.household, pending.keyData.count == 32,
            let key = try? keys.loadKey(householdId: pending.householdId)
        else { return false }
        return key.withUnsafeBytes { Data($0) } == pending.keyData
    }

    /// Pending changes may have survived an earlier engine. Rebuild
    /// authorization from the live outbox, including marker dependencies.
    func permittedDeletions(in store: HouseholdStore) throws -> Set<CKRecord.ID> {
        guard try store.allowsSync(selected) else { return [] }
        let owner = selected.household
        let names =
            try store.readyEventDeletions(for: owner).map(\.uuidString)
            + store.pendingBlobDeletions(for: owner).map(\.uuidString)
            + store.pendingDocumentBlobDeletions(for: owner).map { "doc-" + $0.uuidString }
        return Set(names.filter { $0 != owner.uuidString }.map { CKRecord.ID(recordName: $0, zoneID: zone) })
    }

    /// Sign-in on an initial engine can identify the expected user.
    /// A transition or a sign-out always retires the previous engine.
    func keepsSession(_ change: CKSyncEngine.Event.AccountChange.ChangeType) -> Bool {
        switch change {
        case .signIn(let current): return current.recordName == selected.account
        case .signOut, .switchAccounts: return false
        @unknown default: return false
        }
    }
}
