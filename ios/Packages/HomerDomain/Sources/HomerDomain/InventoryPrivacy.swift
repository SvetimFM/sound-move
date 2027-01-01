import Foundation
import HomerContracts

/// Exact, ID-only inputs to derived results. Older versions have no list.
/// A single reference avoids a separate envelope-sized provenance record for
/// each plate or book. No human labels go into these references.
public enum InventoryReferences: String, Sendable {
    case quote = "quote_inventory/1"
    case reviewedAfter = "box_label_after_removal/1"
    case suggestions = "inventory_reviews_removed/1"
    case sources = "inventory_sources_review/1"

    public func source(_ ids: Set<UUID>) -> Provenance {
        let keys = ids.map(\.uuidString).sorted().joined(separator: ",")
        return Self.rule(rawValue + "/" + keys)
    }

    public func ids(in envelope: EventEnvelope) -> Set<UUID>? {
        let prefix = rawValue + "/"
        let records = envelope.provenance.filter {
            $0.source.kind == .derived && $0.extractor.kind == .rule && $0.source.id.hasPrefix(prefix)
        }
        guard records.count == 1, let match = records.first else { return nil }
        let body = match.source.id.dropFirst(prefix.count)
        if body.isEmpty { return [] }
        let keys = body.split(separator: ",", omittingEmptySubsequences: false)
        let ids = Set(keys.compactMap { UUID(uuidString: String($0)) })
        guard keys.count == ids.count else { return nil }
        return ids
    }

    static func rule(_ key: String) -> Provenance {
        .init(source: .init(kind: .derived, id: key, locator: nil),
              extractor: .init(kind: .rule, task: nil, taskVersion: nil, model: nil, promptVersion: nil, runId: nil),
              confidence: nil)
    }
}

public extension ItemCommands {
    /// The confirmation snapshot and cross-stream consequences are checked
    /// inside the database transaction. A capture is a separate choice.
    static func deleteItem(householdId: UUID, itemId: UUID, proposalIDs: Set<UUID> = [],
                           photos: Set<UUID> = [], sources: Set<UUID> = [], context: CommandContext) throws -> [EventEnvelope] {
        let (actor, source) = EventEnvelopeBuilder.userActionProvenance(context: context)
        let deletion = try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: householdId, streamType: .item, streamId: itemId,
            event: .subjectDeleted(.init(type: "subject.deleted", subjectType: .item, subjectId: itemId)),
            actor: actor, provenance: source
                + (proposalIDs.isEmpty ? [] : [InventoryReferences.suggestions.source(proposalIDs)])
                + (sources.isEmpty ? [] : [InventoryReferences.sources.source(sources)]),
            proposalId: nil, context: context
        )
        let captures = try photos.sorted { $0.uuidString < $1.uuidString }.enumerated().flatMap { index, id in
            try Commands.deleteCapture(householdId: householdId, captureId: id, context: context.part(index + 1))
        }
        return [deletion] + captures
    }
}

public extension EventEnvelope {
    /// Only direct personal records are children. Independent paperwork,
    /// payments, correspondence and history with ID-only links survive.
    var privacyParent: (type: StreamType, id: UUID)? {
        guard streamType == .moveEntry else { return nil }
        switch event {
        case .moveSeparateRecorded(let value) where value.subject == .item: return (.item, value.subjectId)
        case .moveSeparateRecorded(let value) where value.subject == .box: return (.box, value.subjectId)
        case .moveTagsRecorded(let value) where value.subject == .item: return (.item, value.subjectId)
        case .moveTagsRecorded(let value) where value.subject == .box: return (.box, value.subjectId)
        case .moveConditionRecorded(let value) where value.subject == .item: return (.item, value.subjectId)
        case .moveHomeItemRecorded(let value): return (.item, value.itemId)
        case .moveHomeServiceRecorded(let value): return (.item, value.itemId)
        case .moveTaskChanged(let task) where task.homeReminder: return task.homeOwner
        case .moveTaskChanged(let task) where task.key.hasPrefix("lead-survey-") || task.key.hasPrefix("lead-follow-"):
            guard let id = UUID(uuidString: String(task.key.dropFirst("lead-survey-".count))) else { return nil }
            return (.moveEntry, id)
        case .moveTaskChanged(let task) where task.key.hasPrefix("packed-"):
            guard let id = UUID(uuidString: String(task.key.dropFirst("packed-".count))) else { return nil }
            return (.item, id)
        case .moveShiftRecorded(let value): return value.seriesId.map { (.moveEntry, $0) }
        case .moveCostPlanRecorded(let value): return value.seriesId.map { (.moveEntry, $0) }
        case .moverLeadRecorded(let value): return value.leadId.map { (.moveEntry, $0) }
        case .moverLeadChecked(let value): return (.moveEntry, value.leadId)
        case .moverLeadUpdate(let value): return (.moveEntry, value.leadId)
        case .moverLeadLinked(let value): return (.moveEntry, value.leadId)
        case .moveReleaseContactRecorded(let value): return (.moveEntry, value.reportId)
        case .moveIssueUpdated(let value): return (.moveEntry, value.entryId)
        case .moveLossValueRecorded(let value): return (.moveEntry, value.entryId)
        default: return nil
        }
    }

    /// A service can be removed with its item, with the private history
    /// that owns it, or with an earlier erased version of that same job.
    var privacyParents: [(type: StreamType, id: UUID)] {
        guard let primary = privacyParent else { return [] }
        var parents = [primary]
        switch event {
        case .moveSeparateRecorded(let v):
            parents.append((.moveEntry, v.pickupId))
        case .moveHomeItemRecorded(let v):
            if let root = v.seriesId, root != streamId { parents.append((.moveEntry, root)) }
        case .moveHomeServiceRecorded(let v):
            var refs = Set(v.previousIds)
            refs.insert(v.cardId)
            refs.remove(streamId)
            for id in refs.sorted(by: { $0.uuidString < $1.uuidString }) { parents.append((.moveEntry, id)) }
        default: break
        }
        return parents
    }

    /// This also works for a disconnected device's late report. Every replica
    /// seeing this parent deletion and child derives the same tombstone.
    func removingChild(of deletion: EventEnvelope) throws -> EventEnvelope {
        guard let parent = privacyParents.first(where: { deletion.streamType == $0.type && deletion.streamId == $0.id }),
              householdId == deletion.householdId, case .subjectDeleted(let target) = deletion.event,
              target.subjectId == parent.id, target.subjectType.rawValue == parent.type.rawValue
        else { throw MoveInputError.reference }
        let removed = EventEnvelope(
            id: DeterministicID.derive(from: id, index: 21_001),
            householdId: householdId, streamType: .moveEntry, streamId: streamId,
            hlc: deletion.hlc, deviceId: deletion.deviceId,
            event: .subjectDeleted(.init(type: "subject.deleted", subjectType: .moveEntry, subjectId: streamId)),
            schemaVersion: 1, actor: .init(kind: .system, id: nil, displayName: nil),
            provenance: [InventoryReferences.rule("remove_dependent_record/1")], proposalId: nil,
            causationId: deletion.id, correlationId: deletion.correlationId,
            occurredAt: deletion.occurredAt, recordedAt: nil
        )
        try removed.validate()
        return removed
    }

    /// Keep a box's stable identity, membership provenance, printed QR and
    /// custody. Remove the entire free-text field, even when it also describes
    /// other contents. A new ID allows the cloud to delete the original event.
    func boxWithoutSummary() throws -> EventEnvelope {
        guard streamType == .box, case .boxAdded(let v) = event, v.boxId == streamId else { throw MoveInputError.reference }
        let safe = BoxAdded(type: v.type, boxId: v.boxId, number: v.number, homeId: v.homeId,
                            roomId: v.roomId, contentsSummary: nil, fragile: v.fragile,
                            captureIds: v.captureIds, itemIds: v.itemIds)
        let result = EventEnvelope(
            id: DeterministicID.derive(from: id, index: 21_002),
            householdId: householdId, streamType: .box, streamId: streamId, hlc: hlc, deviceId: deviceId,
            event: .boxAdded(safe), schemaVersion: 1, actor: .init(kind: .system, id: nil, displayName: nil),
            provenance: [InventoryReferences.rule("clear_box_summary/1")], proposalId: nil,
            causationId: id, correlationId: correlationId, occurredAt: occurredAt, recordedAt: nil
        )
        try result.validate()
        return result
    }

    /// Used only for a local, reviewed label, before its first insertion.
    func reviewingBoxLabel(after removed: Set<UUID>) throws -> EventEnvelope {
        guard !removed.isEmpty else { return self }
        guard streamType == .box, recordedAt == nil, case .boxCorrected(let value) = event,
              value.boxId == streamId, value.field == .contentsSummary,
              InventoryReferences.reviewedAfter.ids(in: self) == nil else { throw MoveInputError.reference }
        let result = EventEnvelope(
            id: id, householdId: householdId, streamType: .box, streamId: streamId, hlc: hlc,
            deviceId: deviceId, event: event, schemaVersion: schemaVersion, actor: actor,
            provenance: provenance + [InventoryReferences.reviewedAfter.source(removed)],
            proposalId: proposalId, causationId: causationId, correlationId: correlationId,
            occurredAt: occurredAt, recordedAt: nil
        )
        try result.validate()
        return result
    }
}

public extension BoxProjection {
    func excludingRemovedItems(_ removed: Set<UUID>) -> BoxProjection {
        guard !removed.isDisjoint(with: itemIds) else { return self }
        return .init(id: id, householdId: householdId, homeId: homeId, roomId: roomId,
                     number: number, contentsSummary: contentsSummary, fragile: fragile,
                     captureIds: captureIds, itemIds: itemIds.filter { !removed.contains($0) }, custodyByPoint: custodyByPoint)
    }
}
