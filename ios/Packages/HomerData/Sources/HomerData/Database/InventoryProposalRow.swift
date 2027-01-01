import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// The `inventory_proposals` table: one row per `InventoryProposal`, keyed by the room it's for -
/// local only, never synced through CKSyncEngine, mirroring `ProposalRow`'s own reasoning. The
/// whole `InventoryProposal` is stored as one JSON blob, like `ProposalRow.proposalJSON`;
/// `roomId` is its own indexed column so "the room's current review batch" doesn't need to decode
/// JSON for every row.
struct InventoryProposalRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "inventory_proposals"

    var id: String
    var householdId: String
    var roomId: String
    var inventoryProposalJSON: Data

    enum Columns {
        static let id = Column("id")
        static let householdId = Column("householdId")
        static let roomId = Column("roomId")
    }

    init(proposal: InventoryProposal) throws {
        id = proposal.id.uuidString
        householdId = proposal.householdId.uuidString
        roomId = proposal.roomId.uuidString
        inventoryProposalJSON = try HomerJSON.encoder.encode(proposal)
    }

    func toProposal() -> InventoryProposal? {
        guard var proposal = try? HomerJSON.decoder.decode(InventoryProposal.self, from: inventoryProposalJSON),
              proposal.id.uuidString == id, proposal.householdId.uuidString == householdId, proposal.roomId.uuidString == roomId,
              Set(proposal.candidates.map(\.id)).count == proposal.candidates.count,
              Set(proposal.images.map(\.index)).count == proposal.images.count
        else { return nil }
        // Older versions sometimes saved a reference into a live camera
        // buffer. This pointer is meaningless after relaunch. Never match it
        // to a different frame or count it as physical evidence.
        for index in proposal.candidates.indices where proposal.candidates[index].pendingKeyframeId != nil {
            proposal.candidates[index].pendingKeyframeId = nil
            proposal.candidates[index].pendingBoundingBox = nil
            proposal.candidates[index].evidenceMissing = true
        }
        for index in proposal.candidates.indices { proposal.candidates[index].pendingBoundingBox = nil }
        return proposal
    }
}
