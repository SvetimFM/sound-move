import Foundation
import HomerContracts

extension BoxPackingSession {
    /// Strip only a label we can reproduce from saved IDs, in its original order. Anything
    /// else may be a person's correction. Keep that text editable, never re-select the items.
    public func startReview() -> BoxReviewSelection {
        var draft = BoxReviewSelection(box: box)
        guard let summary = box.contentsSummary, !box.itemIds.isEmpty else { return draft }
        let lookup = Dictionary(uniqueKeysWithValues: planned.map { ($0.id, $0) })
        let original = box.itemIds.compactMap { lookup[$0] }
        if original.count == box.itemIds.count {
            if CartonStyle.allCases.contains(where: {
                Carton(id: box.id, roomId: box.roomId, style: $0, contents: original).summary == summary
            }) {
                return draft
            }
            let known = original.map(Self.itemText).joined(separator: ", ")
            if summary == known { return draft }
            if summary.hasPrefix(known + ", ") {
                draft.extra = String(summary.dropFirst(known.count + 2))
                return draft
            }
        }
        draft.extra = summary
        return draft
    }

    internal static func itemText(_ item: ItemProjection) -> String {
        item.quantity == 1 ? item.label : "\(item.quantity) × \(item.label)"
    }

    public func selectedItems(_ choice: BoxReviewSelection) -> [ItemProjection] {
        (planned + available).filter { choice.itemIDs.contains($0.id) }
    }

    public func label(_ choice: BoxReviewSelection) -> String {
        var parts = selectedItems(choice).map(Self.itemText)
        parts.append(contentsOf: descriptionChoices.filter { choice.looseIDs.contains($0.id) }.map(\.label))
        let extra = choice.extra.trimmingCharacters(in: .whitespacesAndNewlines)
        if !extra.isEmpty { parts.append(extra) }
        return parts.joined(separator: ", ")
    }

    /// A user's unsaved checks and typed description are never part
    /// of the camera context. They can also pause the camera locally.
    public func reasons(for choice: BoxReviewSelection) -> [PackingReason] {
        let extra = PackingReason.check(choice.extra)
        let newlyChosen = choice.itemIDs.flatMap { availableClues[$0] ?? [] }
        return PackingReason.ordered(reviewReasons + extra + newlyChosen)
    }

    public func reviewWarnings(_ choice: BoxReviewSelection) -> [String] {
        var result = warnings
        let matches = reasons(for: choice)
        if !matches.isEmpty {
            result.append("This saves your account of the contents. Check restrictions and what should stay private before using a label.")
        }
        if !Set(box.itemIds).isSubset(of: choice.itemIDs) {
            result.append("Unchecked planned lines will leave this box and remain in inventory.")
        }
        let selected = selectedItems(choice)
        let weights = selected.compactMap { $0.currentWeight?.highLb }
        if weights.count < selected.count {
            result.append("Some weights are unknown for this count. Weigh the box and check its rating.")
        }
        if matches.isEmpty && weights.reduce(0, +) > 35 {
            result.append("These items may be heavy. Weigh the box and check its rating.")
        }
        let names = Set(selected.map { Self.identity($0.label) })
        let loose = descriptionChoices.filter { choice.looseIDs.contains($0.id) }
        if loose.contains(where: { names.contains(Self.identity($0.observation.label)) }) {
            result.append(
                "A description and an inventory line have the same name. Check that you meant to include both.")
        }
        if loose.contains(where: { $0.itemID != nil }) {
            result.append("The description goes on this label. The whole inventory group stays outside this box.")
        }
        if omitted > 0 { result.append("Some suggestions could not be verified. Check for missing contents.") }
        var included = Set<String>()
        return result.filter { included.insert($0).inserted }
    }

    /// Returns one ordered batch. The references are an additive typed event so the legacy
    /// text correction can remain a text field on disk. A partial group is never split into
    /// two inventory identities or silently treated as the entire group.
    public func confirm(
        _ choice: BoxReviewSelection, on board: MoveBoard, reviewedWarnings: Bool,
        photoID: UUID? = nil, photoFrameID: UUID? = nil, context: CommandContext
    ) throws -> [EventEnvelope] {
        try validate(board, selection: choice)
        let summary = label(choice)
        guard !summary.isEmpty else { throw BoxReviewError.noContents }
        try BoxCommands.checkSummary(summary)
        guard reviewedWarnings || reviewWarnings(choice).isEmpty else { throw BoxReviewError.review }
        guard photoID != nil || photoFrameID == nil else { throw BoxReviewError.photo }
        if let photoFrameID, !includes(frameID: photoFrameID) { throw BoxReviewError.photo }
        if let photoID {
            guard let capture = board.captures.first(where: { $0.id == photoID }),
                capture.custodyPoint == .other, capture.moveId == moveID, capture.roomId == room.id,
                [.jpeg, .heic].contains(capture.mediaType),
                !board.boxes.contains(where: { $0.captureIds.contains(photoID) })
            else { throw BoxReviewError.photo }
        }

        let (actor, human) = EventEnvelopeBuilder.userActionProvenance(context: context)
        let suggestions = acceptedFindings(choice).map { $0.provenance(keptFrameID: photoFrameID, captureID: photoID) }
        var events: [EventEnvelope] = []
        func append(_ event: HomerEvent, inferred: Bool = false) throws {
            let envelope = try EventEnvelopeBuilder.makeEnvelope(
                index: events.count, householdId: box.householdId,
                streamType: .box, streamId: box.id, event: event, actor: actor,
                provenance: inferred ? human + suggestions : human, proposalId: nil, context: context)
            events.append(envelope)
        }

        let items = selectedItems(choice)
        try append(
            .boxContentsRecorded(
                .init(
                    type: "box.contents_recorded", boxId: box.id,
                    itemIds: items.map(\.id), captureId: photoID)), inferred: true)
        if summary != box.contentsSummary {
            try append(
                .boxCorrected(
                    .init(
                        type: "box.corrected", boxId: box.id, field: .contentsSummary,
                        value: summary, previousValue: BoxCommands.summaryForHistory(box.contentsSummary))),
                inferred: true)
        }
        let fragile = choice.fragile || items.contains(where: \.fragile)
        if fragile != box.fragile {
            try append(
                .boxCorrected(
                    .init(
                        type: "box.corrected", boxId: box.id, field: .fragile,
                        value: String(fragile), previousValue: String(box.fragile))))
        }
        if choice.sealed && !box.hasReached(.packed) {
            try append(
                .boxCustodyRecorded(
                    .init(
                        type: "box.custody_recorded", boxId: box.id,
                        custodyPoint: .packed, occurredAt: context.occurredAt, who: .me)))
        }
        return events
    }
}

extension BoxPackingStatusFullness {
    public var descriptionForReview: String {
        switch self {
        case .empty: "Looks empty"
        case .started: "Partly filled"
        case .halfFull: "About half full"
        case .nearlyFull: "Nearly full"
        case .full: "Looks full"
        case .unknown, .unrecognized: "Fullness unknown"
        }
    }
}
