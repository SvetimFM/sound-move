import Foundation
import HomerContracts

/// AI-suggested events awaiting the commit policy or the user (docs/glossary.md: Proposal;
/// docs/architecture/domain-model.md "Proposals and the commit policy"):
/// `candidates: [{ event, provenance, confidence }], risk, task, model, runId`.
///
/// **Local only for now** (docs/briefs/phase-1b-ios-quote-flow.md): kept in HomerData's SQLite
/// database so the app can show "Check this" review items and keep the audit trail domain-
/// model.md promises, but never synced through CKSyncEngine. Phase 1b-iOS is the first phase to
/// need a Proposal at all; a cross-device sync design (so a review started on one device can be
/// finished on another) is deferred to a later phase. docs/architecture/domain-model.md's
/// Proposals section should be read with this in mind until that lands.
public struct Proposal: Identifiable, Hashable, Sendable, Codable {
    public enum Status: String, Hashable, Sendable, Codable {
        case pending, committed, edited, rejected, superseded, expired
    }

    /// One candidate fact: a value the task suggested, under its `factPath` (matching
    /// `FactSpanCheck.factPath`), whether its span re-verified on this device, and a
    /// human-readable rendering of the suggested value for the review UI and for
    /// `quote.fact_confirmed`/`quote.fact_corrected`'s `value`/`previousValue` fields.
    public struct Candidate: Hashable, Sendable, Codable {
        public let factPath: String
        public let displayValue: String
        public let verified: Bool
        public let reason: String?
        /// The model's own cited quote and page for this fact (`FactSpanCheck.quote`/`.page`),
        /// kept regardless of whether the span verified - `CommitPolicy.decideQuoteExtraction`
        /// downgrades the committed extraction's own span to `nil` for every forced-review
        /// categorical fact, and drops an unverified line item from the committed event entirely,
        /// so this is the only place that citation survives for the review UI's source sheet.
        /// `nil` when the model gave no span at all, or for `classify_document`'s own single
        /// "kind" candidate, which never had one.
        public let quote: String?
        public let page: Int?

        public init(factPath: String, displayValue: String, verified: Bool, reason: String?, quote: String? = nil, page: Int? = nil) {
            self.factPath = factPath
            self.displayValue = displayValue
            self.verified = verified
            self.reason = reason
            self.quote = quote
            self.page = page
        }
    }

    public let id: UUID
    public let householdId: UUID
    public let documentId: UUID
    public let moveId: UUID?
    /// The `packages/ai` task name that produced this Proposal (for example "extract_quote").
    public let task: String
    public let model: String
    public let runId: UUID
    /// Every candidate fact this Proposal carries. For `classify_document` this has exactly one
    /// entry (`factPath: "kind"`). For `extract_quote` this is exactly `CommitPolicy.
    /// QuoteExtractionDecision.reviewItems` (fix round 1, structural lead decision: previously
    /// built independently from `VerificationReport.spans`, which both duplicated and - for a
    /// forced-review fact like a verified `quoteType: binding` - disagreed with `CommitPolicy`'s
    /// own verdict) - every path here is an actual review item, always `verified == false`.
    public let candidates: [Candidate]
    /// Non-nil when the line items don't add up to the stated total within tolerance - surfaces
    /// as the "Line items don't add up to the total" card. Always nil for `classify_document`.
    public let arithmeticInconsistency: ArithmeticCheck?
    public var status: Status
    public let createdAt: Date

    public init(
        id: UUID,
        householdId: UUID,
        documentId: UUID,
        moveId: UUID?,
        task: String,
        model: String,
        runId: UUID,
        candidates: [Candidate],
        arithmeticInconsistency: ArithmeticCheck?,
        status: Status,
        createdAt: Date,
    ) {
        self.id = id
        self.householdId = householdId
        self.documentId = documentId
        self.moveId = moveId
        self.task = task
        self.model = model
        self.runId = runId
        self.candidates = candidates
        self.arithmeticInconsistency = arithmeticInconsistency
        self.status = status
        self.createdAt = createdAt
    }

    /// Candidates whose span did not re-verify - the "Check this" review items.
    public var reviewItems: [Candidate] {
        candidates.filter { !$0.verified }
    }
}
