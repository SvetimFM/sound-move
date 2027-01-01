import Foundation
import HomerContracts

/// Every projector here is a pure fold, `reduce(state, event) -> state`: deterministic under
/// `EventOrder`, and, critically, *the same operation* whether it's folding one new event onto
/// an already-built projection (the common append case) or folding an entire stream's events
/// from scratch in order (the rebuild case, after an out-of-order insert). Because folding in
/// order always lets the later event's write stand, "a later conflicting date window wins"
/// (docs/architecture/domain-model.md) falls out for free - no per-field bookkeeping needed.
///
/// HomerData (ios/Packages/HomerData) owns *when* to call these (incrementally vs. rebuilding)
/// and persists the results; nothing here touches storage.

/// Reduces a `household`-type stream's events into the household's own projection. Ignores any
/// event this stream can't produce (there is exactly one relevant event: `household.created`).
public enum HouseholdProjector {
    public static func reduce(_ state: HouseholdProjection?, applying envelope: EventEnvelope) -> HouseholdProjection? {
        guard case .householdCreated(let payload) = envelope.event else { return state }
        return HouseholdProjection(id: envelope.streamId, name: payload.name)
    }
}

/// Reduces a `household`-type stream's events into the homes it has added, keyed by home id
/// (one household stream can add many homes over its lifetime). `home.size_set` (docs/briefs/
/// phase-2b-make-everything-fit.md) only ever updates a home this fold has already seen
/// `home.added` for - a `homeSizeSet` for an unknown home is ignored rather than fabricating one
/// from a partial payload, the same defensive choice `ItemProjector`/`DocumentProjector` make for
/// their own follow-on events (shouldn't happen under `EventOrder`, since `homeAdded` always sorts
/// first within this stream).
public enum HomeProjector {
    public static func reduce(
        _ state: [UUID: HomeProjection],
        applying envelope: EventEnvelope,
    ) -> [UUID: HomeProjection] {
        switch envelope.event {
        case .homeAdded(let payload):
            var next = state
            next[payload.homeId] = HomeProjection(
                id: payload.homeId,
                householdId: envelope.householdId,
                address: payload.address,
                kind: payload.kind,
            )
            return next
        case .homeAddressSet(let payload):
            guard let current = state[payload.homeId], current.householdId == envelope.householdId,
                  envelope.householdId == envelope.streamId else { return state }
            var next = state
            next[payload.homeId] = HomeProjection(id: current.id, householdId: current.householdId,
                address: payload.address, kind: current.kind, size: current.size)
            return next
        case .homeSizeSet(let payload):
            guard let current = state[payload.homeId], current.householdId == envelope.householdId else { return state }
            var next = state
            next[payload.homeId] = HomeProjection(
                id: current.id,
                householdId: current.householdId,
                address: current.address,
                kind: current.kind,
                size: HomeSizeInfo(
                    bedrooms: payload.bedrooms, floorArea: payload.floorArea, hasGarage: payload.hasGarage,
                    hasBasement: payload.hasBasement, hasStorageUnit: payload.hasStorageUnit,
                ),
            )
            return next
        default:
            return state
        }
    }
}

/// Reduces a `household`-type stream's events into the rooms it has added, keyed by room id
/// (rooms belong to the household stream, like homes - docs/architecture/domain-model.md
/// Streams).
public enum RoomProjector {
    public static func reduce(
        _ state: [UUID: RoomProjection],
        applying envelope: EventEnvelope,
    ) -> [UUID: RoomProjection] {
        guard case .roomAdded(let payload) = envelope.event else { return state }
        var next = state
        next[payload.roomId] = RoomProjection(
            id: payload.roomId,
            householdId: envelope.householdId,
            homeId: payload.homeId,
            name: payload.name,
            kind: payload.kind,
        )
        return next
    }
}

/// Reduces a `capture`-type stream's events into that capture's projection. Either tombstone
/// event - `captureDeleted` or `subjectDeleted` (for a capture subject) - removes the projection
/// (returns `nil`) rather than marking it some "deleted" state: deletion is physical (ADR-0007),
/// so by the time this stream's row is rebuilt there is nothing left to show.
///
/// Both tombstone cases return `nil`, not just `captureDeleted`, because CloudKit delivers a
/// fetch batch's records in no particular order: `subjectDeleted` can arrive (and so be folded)
/// before `captureDeleted` even though its `hlc` always sorts after it (Fix round 1 item 7 -
/// "tombstone-aware append... whatever the arrival order"). If only `captureDeleted` cleared the
/// projection, a stream folded in the order [added, subjectDeleted, captureDeleted] would show a
/// live capture again after the fold's last step - `captureDeleted` still returns `nil` too, but
/// the one event that actually arrives/sorts last decides, and either one must give the same,
/// correct answer.
public enum CaptureProjector {
    public static func reduce(_ state: CaptureProjection?, applying envelope: EventEnvelope) -> CaptureProjection? {
        switch envelope.event {
        case .captureAdded(let payload):
            return CaptureProjection(
                id: payload.captureId,
                householdId: envelope.householdId,
                homeId: payload.homeId,
                roomId: payload.roomId,
                moveId: payload.moveId,
                mediaType: payload.mediaType,
                widthPx: payload.widthPx,
                heightPx: payload.heightPx,
                byteCount: payload.byteCount,
                sha256: payload.sha256,
                takenAt: payload.takenAt,
                custodyPoint: payload.custodyPoint,
                source: payload.source,
            )
        case .captureDeleted:
            return nil
        case .subjectDeleted(let payload) where payload.subjectType == .capture:
            return nil
        default:
            return state
        }
    }
}

/// Reduces a `document`-type stream's events into that document's projection (docs/briefs/
/// phase-1b-ios-quote-flow.md). `document.classified`/`quote.extracted`/`quote.fact_confirmed`/
/// `quote.fact_corrected`/`vendor.verified`/`quote.analyzed`/`message.drafted`/`message.sent` all
/// update an *existing* projection only (a document.received this fold hasn't seen yet shouldn't
/// happen under `EventOrder`, since `documentReceived` always sorts first, but defensive either
/// way - ignored rather than fabricating a document from a partial payload, the same choice
/// `MoveProjector.moveDateWindowChanged` makes). `message.drafted`/`message.sent` (docs/briefs/
/// phase-2c-questions-to-send.md) accumulate into `messages`, oldest first, the same "fold always
/// appends/updates in order" shape `confirmedFacts` already uses for its own follow-on events.
///
/// `subjectDeleted` (for a document subject - docs/briefs/testflight-document-sync-and-
/// household-setup.md) removes the projection (returns `nil`), the same choice `CaptureProjector`
/// makes for its own tombstone - unlike a capture, a document has no paired `*.deleted` event of
/// its own; the content-free `subject.deleted` tombstone is the only announcement. Fix round 1
/// (M2, security review): deleting a document removes its *whole* event history too (every event
/// on its stream but this tombstone itself - `HouseholdStore.appendOne`'s own purge), not just the
/// blob - classification, extraction and review events all carry verbatim document content, so
/// CLAUDE.md invariant 3's privacy-deletion exception applies to them exactly as it does to a
/// photo's own events.
public enum DocumentProjector {
    public static func reduce(_ state: DocumentProjection?, applying envelope: EventEnvelope) -> DocumentProjection? {
        switch envelope.event {
        case .subjectDeleted(let payload) where payload.subjectType == .document:
            return nil
        case .documentReceived(let payload):
            return DocumentProjection(
                id: payload.documentId, householdId: envelope.householdId, moveId: payload.moveId,
                sha256: payload.sha256, pageCount: payload.pageCount, byteCount: payload.byteCount,
                channel: payload.channel, receivedAt: payload.receivedAt, kind: nil, classificationConfidence: nil,
                quoteExtraction: nil, confirmedFacts: [:],
            )
        case .documentClassified(let payload):
            guard let current = state else { return state }
            return DocumentProjection(
                id: current.id, householdId: current.householdId, moveId: current.moveId, sha256: current.sha256,
                pageCount: current.pageCount, byteCount: current.byteCount, channel: current.channel,
                receivedAt: current.receivedAt, kind: payload.kind, classificationConfidence: payload.confidence,
                quoteExtraction: current.quoteExtraction, confirmedFacts: current.confirmedFacts,
                inventoryRowsChecked: current.inventoryRowsChecked, figureAudit: current.figureAudit, figureHistory: current.figureHistory,
                vendorRegistration: current.vendorRegistration, analysis: current.analysis, messages: current.messages,
            )
        case .quoteExtracted(let payload):
            guard let current = state, payload.documentId == current.id, envelope.householdId == current.householdId,
                envelope.streamId == current.id, envelope.streamType == .document
            else { return state }
            let checked = InventoryEvidence.checks(envelope, for: current)
            var history = current.figureHistory
            history.read(envelope.id)
            return DocumentProjection(
                id: current.id, householdId: current.householdId, moveId: current.moveId, sha256: current.sha256,
                pageCount: current.pageCount, byteCount: current.byteCount, channel: current.channel,
                receivedAt: current.receivedAt, kind: current.kind, classificationConfidence: current.classificationConfidence,
                quoteExtraction: payload.extraction, confirmedFacts: history.overlay(current.confirmedFacts),
                inventoryRowsChecked: checked.inventory, figureAudit: checked.figures, figureHistory: history,
                vendorRegistration: current.vendorRegistration, analysis: current.analysis, messages: current.messages,
            )
        case .quoteScheduleReviewed(let payload):
            guard let current = state,
                payload.documentId == current.id, envelope.streamId == current.id,
                envelope.householdId == current.householdId, envelope.streamType == .document,
                QuoteSchedule.hasHumanSource(envelope, document: current.id)
            else { return state }
            var history = current.figureHistory
            guard history.apply(payload, id: envelope.id, pageCount: current.pageCount) else { return state }
            return DocumentProjection(
                id: current.id, householdId: current.householdId, moveId: current.moveId, sha256: current.sha256,
                pageCount: current.pageCount, byteCount: current.byteCount, channel: current.channel,
                receivedAt: current.receivedAt, kind: current.kind, classificationConfidence: current.classificationConfidence,
                quoteExtraction: current.quoteExtraction, confirmedFacts: current.confirmedFacts,
                inventoryRowsChecked: current.inventoryRowsChecked, figureAudit: current.figureAudit, figureHistory: history,
                vendorRegistration: current.vendorRegistration, analysis: current.analysis, messages: current.messages)
        case .quoteFigureReviewed(let payload):
            guard let current = state, payload.documentId == current.id, envelope.streamId == current.id,
                envelope.streamType == .document, envelope.householdId == current.householdId,
                envelope.actor.kind == .user,
                envelope.provenance.contains(where: {
                    $0.source.kind == .document && UUID(uuidString:$0.source.id) == current.id && $0.extractor.kind == .human
                })
            else { return state }
            var history = current.figureHistory
            guard history.apply(payload,id:envelope.id) else { return state }
            return DocumentProjection(
                id: current.id, householdId: current.householdId, moveId: current.moveId, sha256: current.sha256,
                pageCount: current.pageCount, byteCount: current.byteCount, channel: current.channel,
                receivedAt: current.receivedAt, kind: current.kind, classificationConfidence: current.classificationConfidence,
                quoteExtraction: current.quoteExtraction, confirmedFacts: history.overlay(current.confirmedFacts,key:payload.factPath),
                inventoryRowsChecked: current.inventoryRowsChecked, figureAudit: current.figureAudit, figureHistory: history,
                vendorRegistration: current.vendorRegistration, analysis: current.analysis, messages: current.messages)
        case .quoteFactConfirmed(let payload):
            // A dated directory lookup was once also materialized as a
            // permanent confirmation of the role stated on the quote.
            // The lookup stays in vendor.verified and expires at read time.
            guard let current = state, payload.documentId == current.id,
                envelope.streamId == current.id, envelope.streamType == .document, envelope.householdId == current.householdId,
                (payload.factPath != "vendor.role" && payload.factPath != "valuation" && !CommitPolicy.isFigure(payload.factPath)
                    && QuoteStop(rawValue: payload.factPath) == nil)
                    || envelope.actor.kind == .user
            else { return state }
            var confirmedFacts = current.confirmedFacts
            confirmedFacts[payload.factPath] = payload.value
            var history = current.figureHistory
            history.legacy(envelope.id, path:payload.factPath,value:payload.value)
            return DocumentProjection(
                id: current.id, householdId: current.householdId, moveId: current.moveId, sha256: current.sha256,
                pageCount: current.pageCount, byteCount: current.byteCount, channel: current.channel,
                receivedAt: current.receivedAt, kind: current.kind, classificationConfidence: current.classificationConfidence,
                quoteExtraction: current.quoteExtraction, confirmedFacts: history.overlay(confirmedFacts,key:payload.factPath),
                inventoryRowsChecked: current.inventoryRowsChecked, figureAudit: current.figureAudit, figureHistory: history,
                vendorRegistration: current.vendorRegistration, analysis: current.analysis, messages: current.messages,
            )
        case .quoteFactCorrected(let payload):
            guard let current = state, payload.documentId == current.id,
                envelope.streamId == current.id, envelope.streamType == .document, envelope.householdId == current.householdId,
                (payload.factPath != "vendor.role" && payload.factPath != "valuation" && !CommitPolicy.isFigure(payload.factPath)
                    && QuoteStop(rawValue: payload.factPath) == nil)
                    || envelope.actor.kind == .user
            else { return state }
            var confirmedFacts = current.confirmedFacts
            confirmedFacts[payload.factPath] = payload.value
            var history = current.figureHistory
            history.legacy(envelope.id, path:payload.factPath,value:payload.value)
            return DocumentProjection(
                id: current.id, householdId: current.householdId, moveId: current.moveId, sha256: current.sha256,
                pageCount: current.pageCount, byteCount: current.byteCount, channel: current.channel,
                receivedAt: current.receivedAt, kind: current.kind, classificationConfidence: current.classificationConfidence,
                quoteExtraction: current.quoteExtraction, confirmedFacts: history.overlay(confirmedFacts,key:payload.factPath),
                inventoryRowsChecked: current.inventoryRowsChecked, figureAudit: current.figureAudit, figureHistory: history,
                vendorRegistration: current.vendorRegistration, analysis: current.analysis, messages: current.messages,
            )
        case .vendorVerified(let payload):
            guard let current = state else { return state }
            return DocumentProjection(
                id: current.id, householdId: current.householdId, moveId: current.moveId, sha256: current.sha256,
                pageCount: current.pageCount, byteCount: current.byteCount, channel: current.channel,
                receivedAt: current.receivedAt, kind: current.kind, classificationConfidence: current.classificationConfidence,
                quoteExtraction: current.quoteExtraction, confirmedFacts: current.confirmedFacts,
                inventoryRowsChecked: current.inventoryRowsChecked, figureAudit: current.figureAudit, figureHistory: current.figureHistory,
                vendorRegistration: payload.registration, analysis: current.analysis, messages: current.messages,
            )
        case .quoteAnalyzed(let payload):
            guard let current = state else { return state }
            return DocumentProjection(
                id: current.id, householdId: current.householdId, moveId: current.moveId, sha256: current.sha256,
                pageCount: current.pageCount, byteCount: current.byteCount, channel: current.channel,
                receivedAt: current.receivedAt, kind: current.kind, classificationConfidence: current.classificationConfidence,
                quoteExtraction: current.quoteExtraction, confirmedFacts: current.confirmedFacts,
                inventoryRowsChecked: current.inventoryRowsChecked, figureAudit: current.figureAudit, figureHistory: current.figureHistory,
                vendorRegistration: current.vendorRegistration, analysis: payload.analysis, messages: current.messages,
            )
        case .messageDrafted(let payload):
            guard let current = state else { return state }
            let message = MessageProjection(
                id: payload.messageId, documentId: payload.documentId, moveId: payload.moveId, vendorName: payload.vendorName,
                subject: payload.subject, body: payload.body, questionIds: payload.questionIds, recipientEmail: payload.recipientEmail,
                draftedAt: envelope.occurredAt, sentAt: nil, userEdited: payload.userEdited,
            )
            return DocumentProjection(
                id: current.id, householdId: current.householdId, moveId: current.moveId, sha256: current.sha256,
                pageCount: current.pageCount, byteCount: current.byteCount, channel: current.channel,
                receivedAt: current.receivedAt, kind: current.kind, classificationConfidence: current.classificationConfidence,
                quoteExtraction: current.quoteExtraction, confirmedFacts: current.confirmedFacts,
                inventoryRowsChecked: current.inventoryRowsChecked, figureAudit: current.figureAudit, figureHistory: current.figureHistory,
                vendorRegistration: current.vendorRegistration, analysis: current.analysis, messages: current.messages + [message],
            )
        case .messageSent(let payload):
            guard let current = state else { return state }
            // Defensive, like every other follow-on event here: a `message.sent` whose
            // `message.drafted` this fold hasn't seen yet (shouldn't happen under `EventOrder`,
            // since both live on this same document stream and drafted always sorts first)
            // leaves `messages` unchanged rather than fabricating a message from a partial
            // payload.
            guard let index = current.messages.firstIndex(where: { $0.id == payload.messageId }) else { return current }
            var messages = current.messages
            let draft = messages[index]
            messages[index] = MessageProjection(
                id: draft.id, documentId: draft.documentId, moveId: draft.moveId, vendorName: draft.vendorName,
                subject: draft.subject, body: draft.body, questionIds: draft.questionIds, recipientEmail: draft.recipientEmail,
                draftedAt: draft.draftedAt, sentAt: payload.sentAt, userEdited: draft.userEdited,
            )
            return DocumentProjection(
                id: current.id, householdId: current.householdId, moveId: current.moveId, sha256: current.sha256,
                pageCount: current.pageCount, byteCount: current.byteCount, channel: current.channel,
                receivedAt: current.receivedAt, kind: current.kind, classificationConfidence: current.classificationConfidence,
                quoteExtraction: current.quoteExtraction, confirmedFacts: current.confirmedFacts,
                inventoryRowsChecked: current.inventoryRowsChecked, figureAudit: current.figureAudit, figureHistory: current.figureHistory,
                vendorRegistration: current.vendorRegistration, analysis: current.analysis, messages: messages,
            )
        default:
            return state
        }
    }
}

/// Reduces an `item`-type stream's events into that item's projection (docs/briefs/
/// phase-1c-inventory-review.md). `item.corrected` updates one field of an *existing* projection
/// only - an `item.added` this fold hasn't seen yet shouldn't happen under `EventOrder` (added
/// always sorts first), but defensive either way, the same choice `DocumentProjector`/
/// `MoveProjector` make for their own follow-on events.
public enum ItemProjector {
    public static func reduce(_ state: ItemProjection?, applying envelope: EventEnvelope) -> ItemProjection? {
        switch envelope.event {
        case .subjectDeleted(let value) where value.subjectType == .item && value.subjectId == envelope.streamId:
            return nil
        case .itemAdded(let payload):
            guard payload.itemId == envelope.streamId else { return state }
            return ItemProjection(
                id: payload.itemId, householdId: envelope.householdId, homeId: payload.homeId, roomId: payload.roomId,
                label: payload.label, category: payload.category, quantity: payload.quantity,
                quantityIsEstimate: payload.quantityIsEstimate, volumeRange: payload.volume, weightRange: payload.weight,
                dimensionRange: payload.dimensionRange, fragile: payload.fragile, disassemblyNotes: payload.disassemblyNotes,
            )
        case .itemPackingSet(let p):
            guard let current = state, current.id == p.itemId, envelope.streamId == current.id,
                  (try? p.validate()) != nil, p.volume.lowCuFt <= p.volume.highCuFt,
                  p.weight.lowLb <= p.weight.highLb, p.volume.highCuFt > 0, p.weight.highLb > 0,
                  p.dimensionRange.map({ $0.lowIn <= $0.highIn && $0.highIn > 0 }) ?? true else { return state }
            return ItemProjection(
                id: current.id, householdId: current.householdId, homeId: current.homeId, roomId: current.roomId,
                label: current.label, category: current.category, quantity: p.quantity,
                quantityIsEstimate: p.quantityIsEstimate, volumeRange: p.volume, weightRange: p.weight,
                dimensionRange: p.dimensionRange, fragile: p.fragile, disassemblyNotes: current.disassemblyNotes,
                disposition: current.disposition, rangeQuantity: p.quantity, highValue: p.highValue
            )
        case .itemCorrected(let payload):
            guard let current = state else { return state }
            return Self.applyCorrection(payload, to: current)
        case .itemDispositionSet(let payload):
            // Same defensive guard as `itemCorrected` above: a disposition set on an item this
            // fold hasn't seen `itemAdded` for yet shouldn't happen under `EventOrder`.
            guard let current = state else { return state }
            return ItemProjection(
                id: current.id, householdId: current.householdId, homeId: current.homeId, roomId: current.roomId,
                label: current.label, category: current.category, quantity: current.quantity,
                quantityIsEstimate: current.quantityIsEstimate, volumeRange: current.volumeRange,
                weightRange: current.weightRange, dimensionRange: current.dimensionRange, fragile: current.fragile,
                disassemblyNotes: current.disassemblyNotes, disposition: payload.disposition,
                rangeQuantity: current.rangeQuantity, highValue: current.highValue,
            )
        default:
            return state
        }
    }

    private static func applyCorrection(_ payload: ItemCorrected, to current: ItemProjection) -> ItemProjection {
        var label = current.label
        var category = current.category
        var quantity = current.quantity
        var disassemblyNotes = current.disassemblyNotes
        switch payload.field {
        case .label:
            label = payload.value
        case .category:
            category = ItemCategory(rawValue: payload.value)
        case .quantity:
            if let corrected = Int(payload.value), (1...500).contains(corrected) { quantity = corrected }
        case .disassemblyNotes:
            // Fix round 1 item 1: the edit sheet lets the user edit or clear an already-
            // confirmed item's notes - an empty `value` (the one field allowed to be empty;
            // schemas/events/ItemCorrected.schema.json) means "cleared to no notes".
            disassemblyNotes = payload.value.isEmpty ? nil : payload.value
        case .unrecognized:
            // A correction field this build doesn't know about yet (a newer app wrote it) -
            // leave every known field as-is rather than guessing which one it meant
            // (schemas/README.md "Swift, reading": an older app survives data a newer one wrote).
            break
        }
        return ItemProjection(
            id: current.id, householdId: current.householdId, homeId: current.homeId, roomId: current.roomId,
            label: label, category: category, quantity: quantity, quantityIsEstimate: current.quantityIsEstimate,
            volumeRange: current.volumeRange, weightRange: current.weightRange, dimensionRange: current.dimensionRange,
            fragile: current.fragile, disassemblyNotes: disassemblyNotes, disposition: current.disposition,
            rangeQuantity: current.rangeQuantity, highValue: current.highValue,
        )
    }
}

/// Reduces a `move`-type stream's events into that move's projection.
public enum MoveProjector {
    public static func reduce(_ state: MoveProjection?, applying envelope: EventEnvelope) -> MoveProjection? {
        switch envelope.event {
        case .moveCreated(let payload):
            return MoveProjection(
                id: payload.moveId,
                householdId: envelope.householdId,
                originHomeId: payload.originHomeId,
                destinationHomeId: payload.destinationHomeId,
                dateWindow: payload.dateWindow,
                captureIntent: payload.captureIntent,
            )
        case .moveErased(let payload):
            guard let current = state, envelope.isRemoval(of: current), payload.moveId == current.id else { return state }
            return nil
        case .moveDateWindowChanged(let payload):
            // A date-window change for a move this fold hasn't seen `move.created` for yet
            // (shouldn't happen under `EventOrder`, since `moveCreated` always sorts first - its
            // hlc is assigned before any later change - but defensive either way): ignored rather
            // than fabricating a move from a partial payload.
            guard let current = state else { return state }
            return MoveProjection(
                id: current.id,
                householdId: current.householdId,
                originHomeId: current.originHomeId,
                destinationHomeId: current.destinationHomeId,
                dateWindow: payload.dateWindow,
                captureIntent: current.captureIntent,
            )
        default:
            return state
        }
    }
}

/// Reduces a `box`-type stream's events into that box's projection (docs/briefs/
/// phase-2d-diy-and-container-moves.md part 2d-2 "Boxes as subjects"). `box.corrected` updates one
/// field of an *existing* projection only, and `box.custody_recorded` adds/overwrites one entry of
/// `custodyByPoint` - both the same defensive "ignore rather than fabricate" guard `ItemProjector`
/// uses for `item.corrected`/`item.disposition_set`, since `box.added` always sorts first within
/// this stream under `EventOrder`.
///
/// `subject.deleted` (for a box subject) removes the projection (returns `nil`), the same choice
/// `DocumentProjector`/`CaptureProjector` make for their own tombstones (ADR-0007 physical
/// deletion) - a box has no paired `*.deleted` event of its own, like a document.
public enum BoxProjector {
    public static func reduce(_ state: BoxProjection?, applying envelope: EventEnvelope) -> BoxProjection? {
        switch envelope.event {
        case .subjectDeleted(let payload) where payload.subjectType == .box:
            return nil
        case .boxAdded(let payload):
            return BoxProjection(
                id: payload.boxId, householdId: envelope.householdId, homeId: payload.homeId, roomId: payload.roomId,
                number: payload.number, contentsSummary: payload.contentsSummary, fragile: payload.fragile,
                captureIds: payload.captureIds, itemIds: payload.itemIds,
            )
        case .boxCorrected(let payload):
            guard let current = state else { return state }
            return Self.applyCorrection(payload, to: current)
        case .boxContentsRecorded(let payload):
            guard let current = state, current.id == payload.boxId, current.householdId == envelope.householdId,
                  payload.itemIds.count == Set(payload.itemIds).count else { return state }
            var photos = current.captureIds
            if let photo = payload.captureId, !photos.contains(photo) { photos.append(photo) }
            return BoxProjection(
                id: current.id, householdId: current.householdId, homeId: current.homeId, roomId: current.roomId,
                number: current.number, contentsSummary: current.contentsSummary, fragile: current.fragile,
                captureIds: photos, itemIds: payload.itemIds, custodyByPoint: current.custodyByPoint
            )
        case .boxCustodyRecorded(let payload):
            guard let current = state else { return state }
            guard case .unrecognized = payload.custodyPoint else {
                var custodyByPoint = current.custodyByPoint
                custodyByPoint[payload.custodyPoint] = BoxCustodyRecord(occurredAt: payload.occurredAt, who: payload.who)
                return BoxProjection(
                    id: current.id, householdId: current.householdId, homeId: current.homeId, roomId: current.roomId,
                    number: current.number, contentsSummary: current.contentsSummary, fragile: current.fragile,
                    captureIds: current.captureIds, itemIds: current.itemIds, custodyByPoint: custodyByPoint,
                )
            }
            return state
        default:
            return state
        }
    }

    private static func applyCorrection(_ payload: BoxCorrected, to current: BoxProjection) -> BoxProjection {
        var number = current.number
        var roomId = current.roomId
        var contentsSummary = current.contentsSummary
        var fragile = current.fragile
        switch payload.field {
        case .number:
            number = Int(payload.value) ?? current.number
        case .roomId:
            roomId = UUID(uuidString: payload.value) ?? current.roomId
        case .contentsSummary:
            // Fix-round-1-style guard, mirroring `ItemProjector.applyCorrection`'s own
            // `disassemblyNotes` case: an empty `value` (the one field allowed to be empty -
            // schemas/events/BoxCorrected.schema.json) means "cleared to no summary".
            contentsSummary = payload.value.isEmpty ? nil : payload.value
        case .fragile:
            fragile = payload.value == "true"
        case .unrecognized:
            // A correction field this build doesn't know about yet - leave every known field
            // as-is rather than guessing which one it meant (schemas/README.md "Swift, reading").
            break
        }
        return BoxProjection(
            id: current.id, householdId: current.householdId, homeId: current.homeId, roomId: roomId,
            number: number, contentsSummary: contentsSummary, fragile: fragile, captureIds: current.captureIds,
            itemIds: current.itemIds, custodyByPoint: current.custodyByPoint,
        )
    }
}

/// Convenience for HomerData: folds every one of a `household`-type stream's projections (the
/// household row, its homes-by-id map and its rooms-by-id map) in one call, since all three are
/// derived from the same stream's events.
public enum HouseholdStreamProjector {
    public struct State: Hashable, Sendable {
        public var household: HouseholdProjection?
        public var homesById: [UUID: HomeProjection]
        public var roomsById: [UUID: RoomProjection]

        public init(
            household: HouseholdProjection? = nil,
            homesById: [UUID: HomeProjection] = [:],
            roomsById: [UUID: RoomProjection] = [:],
        ) {
            self.household = household
            self.homesById = homesById
            self.roomsById = roomsById
        }
    }

    public static func reduce(_ state: State, applying envelope: EventEnvelope) -> State {
        State(
            household: HouseholdProjector.reduce(state.household, applying: envelope),
            homesById: HomeProjector.reduce(state.homesById, applying: envelope),
            roomsById: RoomProjector.reduce(state.roomsById, applying: envelope),
        )
    }
}
