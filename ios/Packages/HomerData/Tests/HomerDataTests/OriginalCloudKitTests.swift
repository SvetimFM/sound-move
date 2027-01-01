import CloudKit
import Foundation
import HomerDomain
import Testing

@testable import HomerData

@Suite struct OriginalCloudKitTests {
    /// The real system record and asset types without signing in,
    /// requiring a network, or constructing a CloudKit container.
    @Test(arguments: [true, false])
    func strictRecordIdentityAndStagedAssetRead(document: Bool) throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let file = try document ? h.addPDF().0 : h.capture(Data("Example".utf8))
        let local = h.recovery.local(file)
        let ciphertext = try #require(try local.read())
        let request = OriginalRequest(file, account: "mock")
        let zone = CKRecordZone.ID(zoneName: "household-" + h.owner.uuidString, ownerName: CKCurrentUserDefaultName)
        let name = (document ? "doc-" : "") + file.id.subject.uuidString
        let id = CKRecord.ID(recordName: name, zoneID: zone)
        let type = document ? "DocumentBlob" : "Blob"
        #expect(CloudKitSyncTransport.originalID(request) == id)
        func asset(_ url: URL?, kind: String = "", key: CKRecord.ID? = nil) -> CKRecord {
            let record = CKRecord(recordType: kind.isEmpty ? type : kind, recordID: key ?? id)
            if let url { record["ciphertext"] = CKAsset(fileURL: url) }
            return record
        }
        let exact = try CloudKitSyncTransport.readOriginal(asset(local.url), for: request)
        #expect(exact == ciphertext)
        #expect(try BlobDescriptor(file).verify(exact, key: h.key))

        let differentHousehold = CKRecordZone.ID(
            zoneName: "household-" + UUID().uuidString, ownerName: CKCurrentUserDefaultName)
        let differentOwner = CKRecordZone.ID(zoneName: zone.zoneName, ownerName: "another")
        var rejected: [CKRecord] = [
            asset(nil), asset(local.url, kind: document ? "Blob" : "DocumentBlob"),
            asset(local.url, kind: "HouseholdKey"),
            asset(local.url, key: .init(recordName: name, zoneID: differentHousehold)),
            asset(local.url, key: .init(recordName: name, zoneID: differentOwner)),
            asset(local.url, key: .init(recordName: UUID().uuidString, zoneID: zone)),
            asset(local.url, key: .init(recordName: "doc-" + name, zoneID: zone)),
            asset(local.url, key: .init(recordName: "truncated", zoneID: zone)),
            asset(try h.plain(ciphertext + Data([32]))), asset(try h.plain(Data(ciphertext.dropFirst()))),
            asset(h.folder), asset(h.folder.appendingPathComponent("unavailable")),
        ]
        if document {
            rejected.append(asset(local.url, key: CKRecord.ID(recordName: file.id.subject.uuidString, zoneID: zone)))
        }
        let link = h.folder.appendingPathComponent("substitute")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: local.url)
        rejected.append(asset(link))
        let noFile = asset(nil)
        noFile["ciphertext"] = ciphertext
        rejected.append(noFile)
        for record in rejected {
            #expect(throws: FileRecoveryError.mismatch) {
                try CloudKitSyncTransport.readOriginal(record, for: request)
            }
        }
        #expect(try local.read() == ciphertext)
        #expect(BlobSizeLimit.maxCiphertextBytes(knownPlaintextByteCount: Int.max) == 0)
        #expect(BlobSizeLimit.maxCiphertextBytes(knownPlaintextByteCount: -1) == 0)
    }
}
