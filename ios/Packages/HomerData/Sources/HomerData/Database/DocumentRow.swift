import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// The `documents` table: one row per document, mirroring `DocumentProjection` (docs/briefs/
/// phase-1b-ios-quote-flow.md). `quoteExtraction`/`confirmedFacts`/`vendorRegistration`/
/// `analysis`/`messages` are stored as JSON blobs (`HomerJSON`, the same encoding
/// `EventRow.envelopeJSON` and `ProposalRow.proposalJSON` use) - the only fields of this
/// projection complex enough to warrant it. `vendorRegistrationJSON`/`analysisJSON` (docs/briefs/
/// phase-1d-wiring.md) are nullable the same way `quoteExtractionJSON` is - `nil` until their
/// event commits. `messagesJSON` (docs/briefs/phase-2c-questions-to-send.md) is non-null, like
/// `confirmedFactsJSON`: an empty array, not null, when the quote has no drafts yet.
struct DocumentRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "documents"

    var id: String
    var householdId: String
    var moveId: String
    var sha256: String
    var pageCount: Int
    var byteCount: Int
    var channel: String
    var receivedAt: Date
    var kind: String?
    var classificationConfidence: Double?
    var quoteExtractionJSON: Data?
    var confirmedFactsJSON: Data
    var vendorRegistrationJSON: Data?
    var analysisJSON: Data?
    var messagesJSON: Data

    enum Columns {
        static let id = Column("id")
        static let householdId = Column("householdId")
        static let moveId = Column("moveId")
    }

    init(projection: DocumentProjection) throws {
        id = projection.id.uuidString
        householdId = projection.householdId.uuidString
        moveId = projection.moveId.uuidString
        sha256 = projection.sha256
        pageCount = projection.pageCount
        byteCount = projection.byteCount
        channel = projection.channel.rawValue
        receivedAt = projection.receivedAt
        kind = projection.kind?.rawValue
        classificationConfidence = projection.classificationConfidence
        quoteExtractionJSON = try projection.quoteExtraction.map { extraction in
            if projection.inventoryRowsChecked != nil || projection.figureAudit != nil {
                return try HomerJSON.encoder.encode(CheckedReading(
                    extraction: extraction, inventoryRowsChecked: projection.inventoryRowsChecked, figureAudit: projection.figureAudit))
            }
            return try HomerJSON.encoder.encode(extraction)
        }
        confirmedFactsJSON = try HomerJSON.encoder.encode(ReviewedFacts(
            entries: projection.confirmedFacts, history: projection.figureHistory))
        vendorRegistrationJSON = try projection.vendorRegistration.map { try HomerJSON.encoder.encode($0) }
        analysisJSON = try projection.analysis.map { try HomerJSON.encoder.encode($0) }
        messagesJSON = try HomerJSON.encoder.encode(projection.messages)
    }

    // Keep the local verifier count atomic with the reading that produced
    // it. Raw projection blobs from older versions remain readable. Both
    // shapes are private to this cache. The wire event is unchanged.
    private struct CheckedReading: Codable {
        let extraction: QuoteExtraction
        let inventoryRowsChecked: Int?
        let figureAudit: QuoteFigureAudit?
    }

    // Store the decision history even if a prior reading has not synced
    // yet. An older dictionary of entries has no history and is rebuilt
    // from the stream by the upgrade.
    private struct ReviewedFacts: Codable {
        let entries: [String: String]
        let history: QuoteFigureHistory
    }

    func toProjection() -> DocumentProjection? {
        guard let id = UUID(uuidString: id), let householdId = UUID(uuidString: householdId),
            let moveId = UUID(uuidString: moveId)
        else {
            return nil
        }
        let reading = quoteExtractionJSON.flatMap { try? HomerJSON.decoder.decode(CheckedReading.self, from: $0) }
        let quoteExtraction = reading?.extraction ?? quoteExtractionJSON.flatMap {
            try? HomerJSON.decoder.decode(QuoteExtraction.self, from: $0)
        }
        // In the old two-pass reader only pages with a candidate were
        // checked. A previous cache cannot establish that other images
        // lacked a duplicated or excluded item. Preserve the text itself.
        let allowsCounts = pageCount == 1 || reading?.figureAudit?.review?.count == pageCount
        let facts = try? HomerJSON.decoder.decode(ReviewedFacts.self, from: confirmedFactsJSON)
        guard let confirmedFacts = facts?.entries ?? (try? HomerJSON.decoder.decode([String:String].self,from:confirmedFactsJSON)) else { return nil }
        let vendorRegistration = vendorRegistrationJSON.flatMap { try? HomerJSON.decoder.decode(VendorRegistration.self, from: $0) }
        let analysis = analysisJSON.flatMap { try? HomerJSON.decoder.decode(QuoteAnalysis.self, from: $0) }
        let messages = (try? HomerJSON.decoder.decode([MessageProjection].self, from: messagesJSON)) ?? []
        return DocumentProjection(
            id: id, householdId: householdId, moveId: moveId, sha256: sha256, pageCount: pageCount,
            byteCount: byteCount, channel: DocumentReceivedChannel(rawValue: channel), receivedAt: receivedAt,
            kind: kind.map { DocumentKind(rawValue: $0) }, classificationConfidence: classificationConfidence,
            quoteExtraction: quoteExtraction, confirmedFacts: confirmedFacts,
            inventoryRowsChecked: allowsCounts ? reading?.inventoryRowsChecked : nil,
            figureAudit: reading?.figureAudit, figureHistory: facts?.history ?? .init(),
            vendorRegistration: vendorRegistration, analysis: analysis, messages: messages,
        )
    }
}
