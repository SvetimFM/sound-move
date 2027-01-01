import Foundation
import HomerContracts

/// The household's own fields, projected from its `household`-type stream
/// (docs/architecture/domain-model.md Projections). One per household.
public struct HouseholdProjection: Hashable, Sendable {
    public let id: UUID
    public let name: String?

    public init(id: UUID, name: String?) {
        self.id = id
        self.name = name
    }
}

/// A home, projected from its household's `household`-type stream. Many per household.
/// `size` is `nil` until `home.size_set` commits for this home (docs/briefs/
/// phase-2b-make-everything-fit.md) - "never guess silently": a `nil` size means the capacity
/// estimate has nothing to work from yet, not a fabricated default.
public struct HomeProjection: Hashable, Sendable {
    public let id: UUID
    public let householdId: UUID
    public let address: Address
    public let kind: HomeKind?
    public let size: HomeSizeInfo?

    public init(id: UUID, householdId: UUID, address: Address, kind: HomeKind?, size: HomeSizeInfo? = nil) {
        self.id = id
        self.householdId = householdId
        self.address = address
        self.kind = kind
        self.size = size
    }
}

/// `HomeProjection.size`'s shape, folded from `home.size_set` (docs/briefs/
/// phase-2b-make-everything-fit.md). Plain `Codable` (not generated) so `HomerData` can persist it
/// as one JSON blob column, the same way `HomeRow` already stores `Address` and `ItemRow` stores
/// `VolumeRange`/`WeightRange`/`DimensionRange`.
public struct HomeSizeInfo: Codable, Hashable, Sendable {
    public let bedrooms: Int
    public let floorArea: AreaRange
    public let hasGarage: Bool
    public let hasBasement: Bool
    public let hasStorageUnit: Bool

    public init(bedrooms: Int, floorArea: AreaRange, hasGarage: Bool, hasBasement: Bool, hasStorageUnit: Bool) {
        self.bedrooms = bedrooms
        self.floorArea = floorArea
        self.hasGarage = hasGarage
        self.hasBasement = hasBasement
        self.hasStorageUnit = hasStorageUnit
    }
}

/// A room, projected from its home's household stream. Many per home (docs/architecture/
/// domain-model.md Streams: rooms belong to the household stream, like homes).
public struct RoomProjection: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let householdId: UUID
    public let homeId: UUID
    public let name: String
    public let kind: RoomKind

    public init(id: UUID, householdId: UUID, homeId: UUID, name: String, kind: RoomKind) {
        self.id = id
        self.householdId = householdId
        self.homeId = homeId
        self.name = name
        self.kind = kind
    }
}

/// A capture, projected from its own `capture`-type stream (docs/briefs/
/// phase-1c-capture-and-encrypted-blobs.md: captures get their own stream, keyed by captureId,
/// so one can be deleted without touching any other event). One per capture, until deleted.
/// Holds only metadata - never the image itself, which lives encrypted in `CaptureBlobStore`.
public struct CaptureProjection: Hashable, Sendable {
    public let id: UUID
    public let householdId: UUID
    public let homeId: UUID
    public let roomId: UUID
    public let moveId: UUID?
    public let mediaType: CaptureAddedMediaType
    /// `nil` for a `roomplan_summary` capture, which has no pixels.
    public let widthPx: Int?
    public let heightPx: Int?
    public let byteCount: Int
    public let sha256: String
    public let takenAt: Date
    public let custodyPoint: CustodyPoint
    public let source: CaptureAddedSource

    public init(
        id: UUID, householdId: UUID, homeId: UUID, roomId: UUID, moveId: UUID?,
        mediaType: CaptureAddedMediaType, widthPx: Int?, heightPx: Int?, byteCount: Int,
        sha256: String, takenAt: Date, custodyPoint: CustodyPoint, source: CaptureAddedSource,
    ) {
        self.id = id
        self.householdId = householdId
        self.homeId = homeId
        self.roomId = roomId
        self.moveId = moveId
        self.mediaType = mediaType
        self.widthPx = widthPx
        self.heightPx = heightPx
        self.byteCount = byteCount
        self.sha256 = sha256
        self.takenAt = takenAt
        self.custodyPoint = custodyPoint
        self.source = source
    }
}

/// A document, projected from its own `document`-type stream (docs/briefs/
/// phase-1b-ios-quote-flow.md; documents get their own stream, keyed by documentId, like
/// captures). `kind`/`classificationConfidence` are set once `document.classified` auto-commits;
/// `quoteExtraction` once `quote.extracted` commits. `confirmedFacts` accumulates the user's
/// review decisions (`quote.fact_confirmed`/`quote.fact_corrected`) as plain display text, keyed
/// by factPath - kept separate from `quoteExtraction` itself rather than folded back into its
/// structured fields (which would need parsing arbitrary user-edited text back into a typed
/// value); the UI overlays a confirmed fact's text on top of its original review-item display.
/// `vendorRegistration` is set once `vendor.verified` commits (docs/briefs/phase-1d-wiring.md
/// deliverable 1); `analysis` once `quote.analyzed` commits (deliverable 2) - both `nil` until
/// their event exists, like `quoteExtraction` itself.
public struct DocumentProjection: Hashable, Sendable {
    public let id: UUID
    public let householdId: UUID
    public let moveId: UUID
    public let sha256: String
    public let pageCount: Int
    public let byteCount: Int
    public let channel: DocumentReceivedChannel
    public let receivedAt: Date
    public let kind: DocumentKind?
    public let classificationConfidence: Double?
    public let quoteExtraction: QuoteExtraction?
    /// Printed rows attempted by the local count verifier, including failures.
    public let inventoryRowsChecked: Int?
    /// Missing on earlier readings and when no rendered-page check ran.
    public let figureAudit: QuoteFigureAudit?
    public let figureHistory: QuoteFigureHistory
    public let confirmedFacts: [String: String]
    public let vendorRegistration: VendorRegistration?
    public let analysis: QuoteAnalysis?
    /// Every "Questions to send this mover" draft and send for this quote (docs/briefs/
    /// phase-2c-questions-to-send.md "Negotiation history"), oldest first - `DocumentProjector`
    /// appends a new entry on `message.drafted` and updates the matching one's `sentAt` on
    /// `message.sent`.
    public let messages: [MessageProjection]

    public init(
        id: UUID, householdId: UUID, moveId: UUID, sha256: String, pageCount: Int, byteCount: Int,
        channel: DocumentReceivedChannel, receivedAt: Date, kind: DocumentKind?, classificationConfidence: Double?,
        quoteExtraction: QuoteExtraction?, confirmedFacts: [String: String], inventoryRowsChecked: Int? = nil, figureAudit: QuoteFigureAudit? = nil,
        figureHistory: QuoteFigureHistory = .init(),
        vendorRegistration: VendorRegistration? = nil, analysis: QuoteAnalysis? = nil, messages: [MessageProjection] = [],
    ) {
        self.id = id
        self.householdId = householdId
        self.moveId = moveId
        self.sha256 = sha256
        self.pageCount = pageCount
        self.byteCount = byteCount
        self.channel = channel
        self.receivedAt = receivedAt
        self.kind = kind
        self.classificationConfidence = classificationConfidence
        self.quoteExtraction = quoteExtraction
        self.inventoryRowsChecked = inventoryRowsChecked
        self.figureAudit = figureAudit
        self.figureHistory = figureHistory
        self.confirmedFacts = confirmedFacts
        self.vendorRegistration = vendorRegistration
        self.analysis = analysis
        self.messages = messages
    }
}

/// One "Questions to send this mover" draft, folded from its `message.drafted` event and (once
/// it exists) the matching `message.sent` (docs/briefs/phase-2c-questions-to-send.md). `sentAt`
/// is `nil` until the user's mail composer reports the message as actually sent.
public struct MessageProjection: Identifiable, Hashable, Sendable, Codable {
    public let id: UUID
    public let documentId: UUID
    public let moveId: UUID
    public let vendorName: String?
    public let subject: String
    public let body: String
    public let questionIds: [String]
    public let recipientEmail: String?
    public let draftedAt: Date
    public let sentAt: Date?
    /// The user edited the preview before sending: `body` is the template, and their own words are
    /// only in their mail app.
    public let userEdited: Bool

    public init(
        id: UUID, documentId: UUID, moveId: UUID, vendorName: String?, subject: String, body: String,
        questionIds: [String], recipientEmail: String?, draftedAt: Date, sentAt: Date?, userEdited: Bool = false,
    ) {
        self.id = id
        self.documentId = documentId
        self.moveId = moveId
        self.vendorName = vendorName
        self.subject = subject
        self.body = body
        self.questionIds = questionIds
        self.recipientEmail = recipientEmail
        self.draftedAt = draftedAt
        self.sentAt = sentAt
        self.userEdited = userEdited
    }

    private enum CodingKeys: String, CodingKey {
        case id, documentId, moveId, vendorName, subject, body, questionIds, recipientEmail, draftedAt, sentAt, userEdited
    }

    /// Messages stored before `userEdited` existed decode as not edited.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        documentId = try container.decode(UUID.self, forKey: .documentId)
        moveId = try container.decode(UUID.self, forKey: .moveId)
        vendorName = try container.decodeIfPresent(String.self, forKey: .vendorName)
        subject = try container.decode(String.self, forKey: .subject)
        body = try container.decode(String.self, forKey: .body)
        questionIds = try container.decode([String].self, forKey: .questionIds)
        recipientEmail = try container.decodeIfPresent(String.self, forKey: .recipientEmail)
        draftedAt = try container.decode(Date.self, forKey: .draftedAt)
        sentAt = try container.decodeIfPresent(Date.self, forKey: .sentAt)
        userEdited = try container.decodeIfPresent(Bool.self, forKey: .userEdited) ?? false
    }
}

/// An item, projected from its own `item`-type stream (docs/briefs/phase-1c-inventory-review.md;
/// docs/architecture/domain-model.md Streams: items outlive the move that recorded them, so this
/// carries no `moveId`). One per confirmed inventory item. `volumeRange`/`weightRange` are
/// non-optional: every `item.added` event carries them (an `InventoryCandidateItem` always has
/// both), unlike `InventoryItemSummary.volumeRange`/`weightRange`, which stay optional for a
/// household item this package knows nothing about yet (docs/briefs/phase-1d-diff-and-risk.md's
/// matcher works against household concepts in general, not only items this phase produced).
public struct ItemProjection: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let householdId: UUID
    public let homeId: UUID
    public let roomId: UUID
    public let label: String
    public let category: ItemCategory
    public let quantity: Int
    public let quantityIsEstimate: Bool
    /// Number of pieces for which the recorded group ranges were reviewed.
    public let rangeQuantity: Int
    /// Kept private when building labels, crew sheets and model inputs.
    public let highValue: Bool
    /// Each available range covers the entire current group. A zero
    /// placeholder for an unmeasured group must not shrink the load.
    public var currentVolume: VolumeRange? {
        guard rangeQuantity == quantity, InventoryEstimate.usable(volumeRange) else { return nil }
        return InventoryPrecision.recorded(volumeRange, count: quantity)
    }
    public var currentWeight: WeightRange? {
        guard rangeQuantity == quantity, InventoryEstimate.usable(weightRange) else { return nil }
        return InventoryEstimate.weight(InventoryPrecision.recorded(weightRange, count: quantity))
    }
    public var needsSizing: Bool { currentVolume == nil || currentWeight == nil }
    public let volumeRange: VolumeRange
    public let weightRange: WeightRange
    public let dimensionRange: DimensionRange?
    public let fragile: Bool
    public let disassemblyNotes: String?
    /// `undecided` from the moment `item.added` commits, until `item.disposition_set` says
    /// otherwise (docs/briefs/phase-2b-make-everything-fit.md; docs/glossary.md Manifest). The
    /// default parameter keeps every existing call site (tests, `InventoryCandidateFactory`'s
    /// measured items) compiling unchanged.
    public let disposition: ItemDisposition

    public init(
        id: UUID, householdId: UUID, homeId: UUID, roomId: UUID, label: String, category: ItemCategory,
        quantity: Int, quantityIsEstimate: Bool, volumeRange: VolumeRange, weightRange: WeightRange,
        dimensionRange: DimensionRange?, fragile: Bool, disassemblyNotes: String?, disposition: ItemDisposition = .undecided,
        rangeQuantity: Int? = nil, highValue: Bool = false,
    ) {
        self.id = id
        self.householdId = householdId
        self.homeId = homeId
        self.roomId = roomId
        self.label = label
        self.category = category
        self.quantity = quantity
        self.quantityIsEstimate = quantityIsEstimate
        self.rangeQuantity = rangeQuantity ?? quantity
        self.highValue = highValue
        self.volumeRange = volumeRange
        self.weightRange = weightRange
        self.dimensionRange = dimensionRange
        self.fragile = fragile
        self.disassemblyNotes = disassemblyNotes
        self.disposition = disposition
    }

    /// **The item projection API 1d's wiring reads** (docs/briefs/phase-1c-inventory-review.md;
    /// docs/briefs/phase-1d-diff-and-risk.md's "another builder runs the inventory review UI in
    /// parallel" - that builder's `QuoteInventoryMatcher.matchInventory` takes
    /// `[InventoryItemSummary]`, not a full `[ItemProjection]`, on purpose: this is the one place
    /// that adapts this phase's own projection shape to that narrower contract, so 1d's wiring
    /// never needs to know this type exists at all - it only calls
    /// `environment.store.items(homeId:).map(\.inventorySummary)` (or the equivalent `items(...)`
    /// read HomerData exposes).
    public var inventorySummary: InventoryItemSummary {
        InventoryItemSummary(label: label, category: category, quantity: quantity, volumeRange: currentVolume, weightRange: currentWeight)
    }
}

/// One `observation.recorded` event, read back as a projection (docs/briefs/
/// phase-1c-inventory-review.md). Unlike every other projection here, HomerData derives this one
/// lazily on read rather than keeping a dedicated table - see
/// `HouseholdStore.observationsRecorded(householdId:)`'s own doc comment for why.
public struct ObservationProjection: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let householdId: UUID
    public let captureId: UUID
    public let itemIds: [UUID]
    public let custodyPoint: CustodyPoint
    public let takenAt: Date

    public init(id: UUID, householdId: UUID, captureId: UUID, itemIds: [UUID], custodyPoint: CustodyPoint, takenAt: Date) {
        self.id = id
        self.householdId = householdId
        self.captureId = captureId
        self.itemIds = itemIds
        self.custodyPoint = custodyPoint
        self.takenAt = takenAt
    }
}

/// A move, projected from its own `move`-type stream. One per move.
public struct MoveProjection: Hashable, Sendable {
    public let id: UUID
    public let householdId: UUID
    public let originHomeId: UUID
    public let destinationHomeId: UUID
    public let dateWindow: DateWindow?
    public let captureIntent: CaptureIntent?

    public init(
        id: UUID,
        householdId: UUID,
        originHomeId: UUID,
        destinationHomeId: UUID,
        dateWindow: DateWindow?,
        captureIntent: CaptureIntent?,
    ) {
        self.id = id
        self.householdId = householdId
        self.originHomeId = originHomeId
        self.destinationHomeId = destinationHomeId
        self.dateWindow = dateWindow
        self.captureIntent = captureIntent
    }
}

/// One box's custody record, folded from a `box.custody_recorded` event (docs/briefs/
/// phase-2d-diy-and-container-moves.md part 2d-2). Recording the same `BoxCustodyPoint` again
/// overwrites this - `BoxCustodyRecorded.schema.json`'s own doc comment: "custody state is 'the
/// latest time each point was reached,' not an immutable history of every tap."
public struct BoxCustodyRecord: Hashable, Sendable {
    public let occurredAt: Date
    public let who: BoxCustodyRecordedWho

    public init(occurredAt: Date, who: BoxCustodyRecordedWho) {
        self.occurredAt = occurredAt
        self.who = who
    }
}

/// A labeled moving box, projected from its own `box`-type stream (docs/briefs/
/// phase-2d-diy-and-container-moves.md part 2d-2 "Boxes as subjects"; docs/architecture/
/// domain-model.md Streams: boxes get their own stream, keyed by boxId, like items and captures).
/// `custodyByPoint` is keyed by every `BoxCustodyPoint` this box has ever had recorded - a point
/// missing from the dictionary means "not yet reached," which is exactly what `BoxManifest`'s
/// unaccounted-count logic checks for. `.unrecognized` custody points (a newer app's event an
/// older build doesn't know) are never folded in, the same defensive choice `ItemProjector.
/// applyCorrection` makes for `ItemCorrectedField.unrecognized`.
public struct BoxProjection: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let householdId: UUID
    public let homeId: UUID
    public let roomId: UUID
    public let number: Int
    public let contentsSummary: String?
    public let fragile: Bool
    public let captureIds: [UUID]
    public let itemIds: [UUID]
    public let custodyByPoint: [BoxCustodyPoint: BoxCustodyRecord]

    public init(
        id: UUID, householdId: UUID, homeId: UUID, roomId: UUID, number: Int, contentsSummary: String?,
        fragile: Bool, captureIds: [UUID], itemIds: [UUID], custodyByPoint: [BoxCustodyPoint: BoxCustodyRecord] = [:],
    ) {
        self.id = id
        self.householdId = householdId
        self.homeId = homeId
        self.roomId = roomId
        self.number = number
        self.contentsSummary = contentsSummary
        self.fragile = fragile
        self.captureIds = captureIds
        self.itemIds = itemIds
        self.custodyByPoint = custodyByPoint
    }

    /// Whether this box has ever had `point` recorded - what "3 boxes not yet unloaded" counts
    /// the complement of (`BoxManifest`).
    public func hasReached(_ point: BoxCustodyPoint) -> Bool {
        custodyByPoint[point] != nil
    }
}
