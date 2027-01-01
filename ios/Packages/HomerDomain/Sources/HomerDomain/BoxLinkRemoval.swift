import Foundation
import HomerContracts

/// Remove just one explicitly checked membership. Never select a
/// winning location, fabricate a transfer, delete the inventory entry
/// or count any of the items. Works even when the only link is wrong.
public struct BoxLinkRemoval: Identifiable, Sendable {
    public var id: UUID { piece.id }
    public let moveID: UUID
    public let householdID: UUID
    public let carton: BoxFinder.Carton
    public let piece: BoxFinder.Piece
    public let remainingIDs: [UUID]
    public let suggested: String
    public var proposed: String {
        didSet { if oldValue != proposed { checked = false } }
    }
    public var checked = false
    public var otherRecords: [BoxFinder.Location] { piece.links.filter { $0.id != carton.id } }
    public func otherNote(_ record: BoxFinder.Location) -> String? {
        guard record.id != carton.id else { return nil }
        return snapshot.locations.first { $0.id == record.id }?.contentsSummary
    }
    public var remaining: [BoxFinder.Piece] { carton.pieces.filter { $0.id != piece.id } }
    public var revisedNote: String? {
        if proposed == carton.note { return carton.note }
        let value = proposed.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
    private let snapshot: Snapshot

    public init(_ board: MoveBoard, boxID: UUID, itemID: UUID) throws {
        let state = try Snapshot(board, boxID: boxID, itemID: itemID)
        snapshot = state
        carton = state.carton
        piece = state.piece
        moveID = board.move.id
        householdID = board.move.householdId
        remainingIDs = state.box.itemIds.filter { $0 != itemID }
        suggested = Self.description(afterRemoving: itemID, from: state)
        proposed = suggested
    }

    /// Use a generated label only when it can be reproduced exactly
    /// from the previous order. Otherwise leave the resident's own
    /// description editable. It can contain details outside the links.
    private static func description(afterRemoving id: UUID, from state: Snapshot) -> String {
        let box = state.box
        guard let summary = box.contentsSummary else { return "" }
        let all = state.contents
        let kept = all.filter { $0.id != id }
        for style in CartonStyle.allCases {
            func label(_ rows: [ItemProjection]) -> String {
                Carton(id: box.id, roomId: box.roomId, style: style, contents: rows).summary
            }
            if summary == label(all) { return kept.isEmpty ? "" : label(kept) }
        }
        let before = all.map(BoxPackingSession.itemText).joined(separator: ", ")
        guard summary == before || summary.hasPrefix(before + ", ") else { return summary }
        let extra = String(summary.dropFirst(before.count + 2))
        return (kept.map(BoxPackingSession.itemText) + (extra.isEmpty ? [] : [extra])).joined(separator: ", ")
    }

    public func events(on board: MoveBoard, context: CommandContext) throws -> [EventEnvelope] {
        guard checked else { throw BoxLabelError.confirm }
        guard board.move.id == moveID, board.move.householdId == householdID,
            (try? Snapshot(board, boxID: carton.id, itemID: piece.id)) == snapshot
        else { throw BoxReviewError.stale }
        try BoxCommands.checkSummary(revisedNote)
        let (actor, human) = EventEnvelopeBuilder.userActionProvenance(context: context)
        let update = BoxContentsRecorded(
            type: "box.contents_recorded", boxId: carton.id, itemIds: remainingIDs, captureId: nil)
        var changes = [
            try EventEnvelopeBuilder.makeEnvelope(
                index: 0, householdId: householdID, streamType: .box,
                streamId: carton.id, event: .boxContentsRecorded(update), actor: actor, provenance: human,
                proposalId: nil, context: context)
        ]
        if revisedNote != carton.note {
            changes.append(
                try BoxCommands.correctBox(
                    householdId: householdID, boxId: carton.id,
                    field: .contentsSummary, value: revisedNote ?? "",
                    previousValue: BoxCommands.summaryForHistory(carton.note),
                    context: context.part(1)))
        }
        return changes
    }

    private struct Snapshot: Equatable, Sendable {
        let carton: BoxFinder.Carton
        let piece: BoxFinder.Piece
        let box: BoxProjection
        let contents: [ItemProjection]
        let line: LoadLine
        let stage: UUID?
        let locations: [BoxProjection]
        let evidence: [UUID]
        init(_ board: MoveBoard, boxID: UUID, itemID: UUID) throws {
            let index = BoxFinder(board)
            guard let view = index.box(boxID), view.unavailable == 0, let target = index.item(itemID),
                let original = board.boxes.first(where: { $0.id == boxID }), original.itemIds.contains(itemID),
                let condition = index.cargo.lines.first(where: { $0.id == boxID && $0.subject == .box })
            else { throw BoxReviewError.stale }
            let byID = Dictionary(board.items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            carton = view
            piece = target
            box = original
            contents = original.itemIds.compactMap { byID[$0] }
            line = condition
            stage = board.phases.last?.id
            let linked = Set(target.links.map(\.id))
            locations = board.boxes.filter { linked.contains($0.id) }
            let affected = linked.union([itemID])
            evidence =
                board.observations.filter { affected.contains($0.value.subjectId) }.map(\.id)
                + board.stickers.filter { affected.contains($0.value.subjectId) }.map(\.id)
        }
    }
}
