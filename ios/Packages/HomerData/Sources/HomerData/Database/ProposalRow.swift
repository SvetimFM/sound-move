import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// The `proposals` table: one row per `Proposal`, keyed by the document it's for - local only,
/// never synced through CKSyncEngine (docs/briefs/phase-1b-ios-quote-flow.md;
/// docs/architecture/domain-model.md "Proposals and the commit policy" notes this is the first
/// phase to need one at all). The whole `Proposal` is stored as one JSON blob
/// (`proposalJSON`, encoded exactly as `HomerJSON` would), the same way `EventRow.envelopeJSON`
/// stores a full envelope - `documentId`/`status` are their own indexed columns so the common
/// queries (one document's Proposal; every `pending` one, for a review-items badge) don't need
/// to decode JSON for every row.
struct ProposalRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "proposals"

    var id: String
    var householdId: String
    var documentId: String
    var status: String
    var proposalJSON: Data

    enum Columns {
        static let id = Column("id")
        static let householdId = Column("householdId")
        static let documentId = Column("documentId")
        static let status = Column("status")
        static let proposalJSON = Column("proposalJSON")
    }

    init(proposal: Proposal) throws {
        id = proposal.id.uuidString
        householdId = proposal.householdId.uuidString
        documentId = proposal.documentId.uuidString
        status = proposal.status.rawValue
        proposalJSON = try HomerJSON.encoder.encode(proposal)
    }

    func toProposal() -> Proposal? {
        try? HomerJSON.decoder.decode(Proposal.self, from: proposalJSON)
    }
}
