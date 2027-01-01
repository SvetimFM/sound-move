import Foundation
import HomerContracts

public enum MoveErasureError: Error, LocalizedError, Equatable {
    case changed, sharedHome, unavailable, incomplete

    public var errorDescription: String? {
        switch self {
        case .changed: "This move changed. Review what would be erased again."
        case .sharedHome:
            "Another move uses one of these same home records. Erasing it here could affect that move. You can remove records individually."
        case .unavailable: "This move is no longer open in this household. Check your moves again."
        case .incomplete: "Homer can’t separate all of these records safely. Let sync finish and check the move again."
        }
    }
}

extension Commands {
    /// The store checks the complete, current scope inside the same transaction
    /// as the deletion. No address, issue text or other free text belongs here.
    public static func eraseMove(_ move: MoveProjection, context: CommandContext) throws -> EventEnvelope {
        let (actor, user) = EventEnvelopeBuilder.userActionProvenance(context: context)
        let entry = try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: move.householdId, streamType: .move, streamId: move.id,
            event: .moveErased(
                .init(
                    type: "move.erased", moveId: move.id, originHomeId: move.originHomeId,
                    destinationHomeId: move.destinationHomeId)),
            actor: actor, provenance: user, proposalId: nil, context: context)
        guard entry.isRemoval(of: move) else { throw MoveErasureError.incomplete }
        return entry
    }
}

extension EventEnvelope {
    /// Validate the stream, IDs and content-free shape before treating
    /// a downloaded event as a removal. Scope checks also happen in storage.
    public var moveErasure: MoveErased? {
        let action = causationId
        guard case .moveErased(let e) = event, e.type == "move.erased",
            streamType == .move, streamId == e.moveId,
            Set([householdId, e.moveId, e.originHomeId, e.destinationHomeId]).count == 4,
            actor == Actor(kind: .user, id: nil, displayName: nil), proposalId == nil,
            action == correlationId,
            id == DeterministicID.derive(from: action, index: 0),
            provenance.count == 1, let source = provenance.first,
            source.source.kind == .userInput, UUID(uuidString: source.source.id) == action,
            source.source.locator == nil, source.confidence == nil,
            source.extractor
                == Extractor(
                    kind: .human, task: nil, taskVersion: nil, model: nil,
                    promptVersion: nil, runId: nil)
        else { return nil }
        return e
    }

    public func isRemoval(of move: MoveProjection) -> Bool {
        guard let e = moveErasure else { return false }
        return householdId == move.householdId && e.moveId == move.id && e.originHomeId == move.originHomeId
            && e.destinationHomeId == move.destinationHomeId
    }

    /// Every other entry with private content on a shared stream carries
    /// one of these two parents. Other event streams have their own stable ID.
    public var homeRecordID: UUID? {
        switch event {
        case .homeAdded(let v): v.homeId
        case .homeAddressSet(let v): v.homeId
        case .homeSizeSet(let v): v.homeId
        case .roomAdded(let v): v.homeId
        default: nil
        }
    }

    /// Accept only a creation record as evidence of the owner's identity.
    /// A random mention of a move or item in provenance grants no rights.
    public var memberHomeID: UUID? {
        switch event {
        case .itemAdded(let v) where streamType == .item && v.itemId == streamId: v.homeId
        case .boxAdded(let v) where streamType == .box && v.boxId == streamId: v.homeId
        case .captureAdded(let v) where streamType == .capture && v.captureId == streamId: v.homeId
        default: nil
        }
    }

    public var memberMoveID: UUID? {
        switch event {
        case .documentReceived(let v) where streamType == .document && v.documentId == streamId: v.moveId
        case .captureAdded(let v) where streamType == .capture && v.captureId == streamId: v.moveId
        default: nil
        }
    }

    /// Separate ordinary subject tombstones keep late edits and blobs out
    /// after their creation record has already been physically removed.
    public func memberTombstone(for creation: EventEnvelope) throws -> EventEnvelope {
        guard let e = moveErasure, householdId == creation.householdId,
            let type = SubjectDeletedSubjectType.allKnown.first(where: { $0.rawValue == creation.streamType.rawValue })
        else { throw MoveErasureError.incomplete }
        if let home = creation.memberHomeID {
            guard [e.originHomeId, e.destinationHomeId].contains(home),
                creation.memberMoveID == nil || creation.memberMoveID == e.moveId
            else { throw MoveErasureError.incomplete }
        } else if type != .document || creation.memberMoveID != e.moveId {
            throw MoveErasureError.incomplete
        }
        let marker = EventEnvelope(
            id: DeterministicID.deriveFromSHA256(
                creation.streamId.uuidString,
                salt: "erase_member/1/" + id.uuidString, householdId: householdId, householdKey: nil),
            householdId: householdId, streamType: creation.streamType, streamId: creation.streamId,
            hlc: hlc, deviceId: deviceId,
            event: .subjectDeleted(.init(type: "subject.deleted", subjectType: type, subjectId: creation.streamId)),
            schemaVersion: 1, actor: .init(kind: .system, id: nil, displayName: nil),
            provenance: [InventoryReferences.rule("erase_member/1/" + e.moveId.uuidString)], proposalId: nil,
            causationId: id, correlationId: correlationId, occurredAt: occurredAt, recordedAt: nil)
        try marker.validate()
        return marker
    }

    /// Allows a replica to process a member deletion before the parent arrives
    /// without invalidating a different move's inventory analysis or box labels.
    public var erasingMoveID: UUID? {
        let parent = causationId
        guard case .subjectDeleted(let gone) = event, gone.subjectId == streamId,
            gone.subjectType.rawValue == streamType.rawValue, [.item, .capture, .document, .box].contains(streamType),
            actor == Actor(kind: .system, id: nil, displayName: nil), proposalId == nil,
            parent == DeterministicID.derive(from: correlationId, index: 0),
            id
                == DeterministicID.deriveFromSHA256(
                    streamId.uuidString,
                    salt: "erase_member/1/" + parent.uuidString, householdId: householdId, householdKey: nil),
            let source = provenance.first, provenance.count == 1,
            let move = UUID(uuidString: String(source.source.id.suffix(36))),
            source == InventoryReferences.rule("erase_member/1/" + move.uuidString)
        else { return nil }
        return move
    }
}
