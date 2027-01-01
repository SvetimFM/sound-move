import Foundation
import HomerContracts

/// The commands Phase 1c-review adds: confirming an inventory-review candidate as a household
/// item, correcting an already-confirmed item, and recording that a capture showed one or more
/// items (docs/briefs/phase-1c-inventory-review.md). Like `DocumentCommands`, these are
/// AI-sourced in part - `confirmItem`'s provenance always combines the model's original
/// suggestion with the user's confirmation, because domain-model.md's commit policy says items
/// proposed from captures are *always* reviewed: there is no auto-commit path here the way
/// `classify_document`'s confidence threshold gives `DocumentCommands`, so every `item.added`
/// event has `actor = user`, never `actor = ai`.
public enum ItemCommands {
    private static func rejectSecrets(_ value: String) throws {
        let normalized = value.precomposedStringWithCompatibilityMapping
        guard ClassERedaction.redactClassE(normalized) == normalized else { throw MoveInputError.access }
    }

    /// Commits one reviewed candidate as a household item. `modelProvenance` is the candidate's
    /// own grounding - normally one entry per capture/bounding-box pair it was seen in (more than
    /// one only after the user merges a flagged duplicate from a second image into this
    /// candidate) - built by the caller from the `InventoryProposal.Candidate` and the
    /// gateway run's task/model/runId, since this package knows nothing about Proposals (those
    /// are local-only, in HomerData, like `Proposal` itself). This command appends the user's own
    /// confirmation provenance to it and never commits without both.
    public static func confirmItem(
        householdId: UUID,
        homeId: UUID,
        roomId: UUID,
        label: String,
        category: ItemCategory,
        quantity: Int,
        quantityIsEstimate: Bool,
        volume: VolumeRange,
        weight: WeightRange,
        dimensionRange: DimensionRange?,
        fragile: Bool,
        disassemblyNotes: String?,
        modelProvenance: [Provenance],
        proposalId: UUID,
        context: CommandContext,
    ) throws -> (itemId: UUID, envelope: EventEnvelope) {
        try rejectSecrets(label)
        if let disassemblyNotes { try rejectSecrets(disassemblyNotes) }
        let itemId = DeterministicID.derive(from: context.commandId, index: 0)
        let event = ItemAdded(
            type: "item.added", itemId: itemId, label: label, category: category, quantity: quantity,
            quantityIsEstimate: quantityIsEstimate, volume: volume, weight: weight, dimensionRange: dimensionRange,
            fragile: fragile, disassemblyNotes: disassemblyNotes, homeId: homeId, roomId: roomId,
        )
        let provenance = modelProvenance + EventEnvelopeBuilder.userActionProvenance(context: context).1
        let envelope = try EventEnvelopeBuilder.makeEnvelope(
            index: 1, householdId: householdId, streamType: .item, streamId: itemId,
            event: .itemAdded(event), actor: Actor(kind: .user, id: nil, displayName: nil),
            provenance: provenance, proposalId: proposalId, context: context,
        )
        return (itemId, envelope)
    }

    /// The user edited one field of an item already committed by `confirmItem` (docs/briefs/
    /// phase-1c-inventory-review.md: "edit (label, category, quantity)... when the user edits a
    /// confirmed item"). Plain `user_input` provenance, not combined with the model's original
    /// suggestion the way `confirmItem`/`DocumentCommands.correctQuoteFact` are: the model's role
    /// in this item's history is already recorded on its own `item.added` event, so re-citing it
    /// here would only repeat that, not add anything a reader following provenance couldn't
    /// already see by walking the item's stream.
    public static func correctItem(
        householdId: UUID,
        itemId: UUID,
        field: ItemCorrectedField,
        value: String,
        previousValue: String?,
        context: CommandContext,
    ) throws -> EventEnvelope {
        if field == .label || field == .disassemblyNotes { try rejectSecrets(value) }
        let previous = previousValue.map { ClassERedaction.redactClassE($0.precomposedStringWithCompatibilityMapping) }
        let event = ItemCorrected(type: "item.corrected", itemId: itemId, field: field, value: value, previousValue: previous)
        let (actor, provenance) = EventEnvelopeBuilder.userActionProvenance(context: context)
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: householdId, streamType: .item, streamId: itemId,
            event: .itemCorrected(event), actor: actor, provenance: provenance, proposalId: nil, context: context,
        )
    }

    /// Sets (or changes) an item's disposition for this move - move, sell, donate, storage,
    /// discard or undecided (docs/briefs/phase-2b-make-everything-fit.md "Make everything fit"'s
    /// one-tap row actions). Plain `user_input` provenance, like `correctItem`: this is always a
    /// direct choice the user taps, never AI-sourced.
    public static func setDisposition(
        householdId: UUID,
        itemId: UUID,
        disposition: ItemDisposition,
        context: CommandContext,
    ) throws -> EventEnvelope {
        let event = ItemDispositionSet(type: "item.disposition_set", itemId: itemId, disposition: disposition)
        let (actor, provenance) = EventEnvelopeBuilder.userActionProvenance(context: context)
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: householdId, streamType: .item, streamId: itemId,
            event: .itemDispositionSet(event), actor: actor, provenance: provenance, proposalId: nil, context: context,
        )
    }

    /// Records that `itemIds` were seen together in `captureId` (docs/briefs/
    /// phase-1c-inventory-review.md: "observation.recorded... custody point survey"). On the
    /// capture's own stream, not any one item's (see `ObservationRecorded.schema.json`'s own
    /// doc comment for why) - `actor = system` and `extractor.kind = rule`, like
    /// `DocumentCommands.recordTaskRun`, since this is bookkeeping the app assembles from already-
    /// confirmed facts (which items, which capture, when it was taken) rather than something a
    /// person typed or a model proposed in this step.
    public static func recordObservation(
        householdId: UUID,
        captureId: UUID,
        itemIds: [UUID],
        custodyPoint: CustodyPoint,
        takenAt: Date,
        context: CommandContext,
    ) throws -> EventEnvelope {
        let event = ObservationRecorded(type: "observation.recorded", itemIds: itemIds, captureId: captureId, custodyPoint: custodyPoint, takenAt: takenAt)
        let provenance = [
            Provenance(
                source: SourceRef(kind: .capture, id: captureId.uuidString, locator: nil),
                extractor: Extractor(kind: .rule, task: nil, taskVersion: nil, model: nil, promptVersion: nil, runId: nil),
                confidence: nil,
            )
        ]
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: householdId, streamType: .capture, streamId: captureId,
            event: .observationRecorded(event), actor: Actor(kind: .system, id: nil, displayName: nil),
            provenance: provenance, proposalId: nil, context: context,
        )
    }
}
