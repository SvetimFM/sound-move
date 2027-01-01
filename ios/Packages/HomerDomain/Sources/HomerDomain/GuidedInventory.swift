import Foundation
import HomerContracts

extension CommandContext {
    /// A disjoint command ID for each new photo in a review batch.
    public func guidedPhoto(_ index: Int) -> Self { part(10_000 + index) }
}

public enum GuidedIssue: Error, Equatable, Sendable, LocalizedError {
    case changed, frame, details, count, selection, saving, measurement, missingKey, keyConflict
    public var errorDescription: String? {
        switch self {
        case .changed: "The room or its records changed. Close this review and check Rooms before adding more."
        case .measurement:
            "Couldn’t read that room measurement. Turn it off to walk without it or check the saved file."
        case .missingKey:
            "This device doesn’t have your household key yet. Retry after sync or save an item without its photo."
        case .keyConflict:
            "Your devices disagree about the household key. Check household sync or save an item without its photo."
        case .frame: "Couldn’t keep this photo. Try again or review the item without a photo."
        case .details: "Check the name and notes. Leave out contact details and access codes."
        case .count: "Use 1 to 500 pieces per line. Keep larger groups on separate lines."
        case .selection: "Review the current choices before saving."
        case .saving: "Couldn’t save these items. Check device storage and try again."
        }
    }
}

/// Temporary choices made during one live room review. No image bytes,
/// rejected item or pending suggestion belongs to the durable projection.
public struct GuidedInventory: Equatable, Sendable {
    public typealias Candidate = InventoryProposal.Candidate
    public enum Resolution: Sendable { case same, addCounts }
    public enum Selection: Equatable, Sendable {
        case single(UUID, keepPhoto: Bool)
        case batch
    }
    public struct Line: Identifiable, Sendable, Equatable {
        public let candidate: Candidate
        public var id: UUID { candidate.id }
        /// Candidate IDs in this review and confirmed lines in the household
        /// are deliberately separate. A decision here cannot change a live item.
        public let matches: [UUID]
        public let existing: [ItemProjection]
        public let edited: Bool
        public let photoSaved: Bool
        public var complete: Bool { (try? GuidedInventory.validate(candidate)) != nil }
        public var ready: Bool {
            complete && existing.isEmpty && matches.isEmpty && !edited
                && InventoryReviewPolicy.isEligibleForConfirmAll(candidate)
        }
        public var reasons: [String] {
            let c = candidate
            var result: [String] = []
            if !complete { result.append("Review the name and details") }
            if c.basis == .inferred { result.append("Inferred · " + (c.basisReason ?? "No direct view")) }
            if c.evidenceMissing { result.append("No photo available") }
            if c.quantityIsEstimate { result.append("Approximate count") }
            if c.sizingChanged { result.append("New count · review sizes in Rooms after saving") }
            if !c.plausible || c.implausibilityReason != nil {
                result.append(c.implausibilityReason ?? "Unusual size or weight")
            }
            if !c.structurallyValid { result.append("Check the source") }
            if !(InventoryReviewPolicy.confirmAllConfidenceThreshold...1).contains(c.confidence) {
                result.append("Low confidence")
            }
            if !matches.isEmpty || !c.duplicateOfCandidateIds.isEmpty {
                result.append("Possible repeat in this review")
            }
            if !existing.isEmpty || c.alreadyInInventory { result.append("May already be in this room") }
            if edited && !c.sizingChanged { result.append("You changed this line") }
            return result
        }
    }
    public struct Preview: Equatable, Sendable, Identifiable {
        public let id: UUID
        public let selection: Selection
        public let lines: [Line]
        public let unselected: Int
        public let newFrames: [UUID]
        public let knownFrames: [UUID]
        public let newRuns: [UUID]
        fileprivate let revision: UUID
        public var keepingPhoto: Bool {
            if case .single(_, let keepPhoto) = selection { return keepPhoto }
            return true
        }
        public var pieces: Int { lines.reduce(0) { $0 + $1.candidate.quantity } }
    }
    /// Only room context the resident can reasonably recognize goes
    /// into another online step. Apply privacy checks before shortening it.
    public static func contextLabel(_ name: String) -> String? {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return WalkthroughPrivacy.context(clean, maximum: WalkthroughStep.maxKnownItemLabelLength)
    }

    public static let batchSize = 12
    public private(set) var proposal: InventoryProposal
    public private(set) var existing: [ItemProjection]
    private var revision = UUID()
    private var changed: Set<UUID> = []
    /// A still may support multiple objects, even across separate confirmations.
    /// This lookup exists only while the resident keeps the review open.
    private var retained: [UUID: InventoryProposal.SourceImage] = [:]
    private var usage: [UUID: WalkthroughStep.Usage]

    public init(proposal: InventoryProposal, existing: [ItemProjection], usage: [UUID: WalkthroughStep.Usage] = [:])
        throws
    {
        guard proposal.task == "walkthrough_step", proposal.images.isEmpty,
            Set(proposal.candidates.map(\.id)).count == proposal.candidates.count,
            proposal.candidates.allSatisfy({ candidate in
                guard candidate.status == .pending, candidate.committedItemId == nil,
                    candidate.seenIn.isEmpty, (1...500).contains(candidate.quantity)
                else { return false }
                if candidate.origin == .measured {
                    return candidate.sourceCaptureId != nil && candidate.pendingKeyframeId == nil
                        && candidate.basis == .seen
                }
                if candidate.basis == .inferred {
                    return candidate.basisReason?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                        && candidate.pendingKeyframeId == nil
                }
                return candidate.evidenceMissing == (candidate.pendingKeyframeId == nil)
            }),
            existing.allSatisfy({
                $0.householdId == proposal.householdId && $0.homeId == proposal.homeId && $0.roomId == proposal.roomId
            })
        else { throw GuidedIssue.changed }
        self.proposal = proposal
        self.existing = existing
        self.usage = usage
    }

    public var saved: [Candidate] { proposal.candidates.filter { $0.status == .confirmed } }
    public var pending: [Candidate] { proposal.candidates.filter { $0.status == .pending } }
    public var pendingFrameIDs: Set<UUID> { Set(pending.compactMap(\.pendingKeyframeId)) }
    public var skippedCount: Int {
        proposal.candidates.filter { $0.status == .rejected || $0.status == .mergedAway }.count
    }
    static func key(_ label: String) -> String {
        let folded = label.precomposedStringWithCompatibilityMapping.folding(
            options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        return folded.split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
    }
    public var lines: [Line] {
        Self.reviewLines(proposal, existing: existing, changed: changed, savedFrames: Set(retained.keys))
    }
    /// Both live walkthroughs and stored photo reviews compare with the
    /// current room. A match on either side puts both lines up for review.
    public static func reviewLines(
        _ proposal: InventoryProposal, existing: [ItemProjection],
        changed: Set<UUID> = [], savedFrames: Set<UUID> = []
    ) -> [Line] {
        let candidates = proposal.candidates.filter { $0.status == .pending }
        let households = Dictionary(grouping: existing, by: { Self.key($0.label) })
        let byName = Dictionary(grouping: candidates, by: { Self.key($0.label) })
        let live = Set(candidates.map(\.id))
        var flagged: [UUID: Set<UUID>] = [:]
        for c in candidates {
            for id in c.duplicateOfCandidateIds where live.contains(id) && id != c.id {
                flagged[c.id, default: []].insert(id)
                flagged[id, default: []].insert(c.id)
            }
        }
        return candidates.map { original in
            var c = original
            let key = Self.key(c.label)
            // A measurement alone can match only by name. Refresh the
            // hint when an earlier item has been renamed or removed.
            // Never clear overlap evidence from a photograph.
            if c.origin == .measured && c.seenIn.isEmpty {
                c.alreadyInInventory = !(households[key] ?? []).isEmpty
            }
            var other = flagged[c.id] ?? []
            for entry in byName[key] ?? [] where entry.id != c.id { other.insert(entry.id) }
            return Line(
                candidate: c, matches: other.sorted { $0.uuidString < $1.uuidString },
                existing: households[key] ?? [], edited: changed.contains(c.id),
                photoSaved: c.pendingKeyframeId.map(savedFrames.contains) ?? !c.seenIn.isEmpty)
        }
    }
    public func preview(_ selection: Selection) throws -> Preview {
        let list = lines
        let selected: [Line]
        let keep: Bool
        switch selection {
        case .batch:
            selected = Array(list.lazy.filter(\.ready).prefix(Self.batchSize))
            keep = true
        case .single(let id, let keepPhoto):
            selected = list.filter { $0.id == id }
            keep = keepPhoto
        }
        guard !selected.isEmpty else { throw GuidedIssue.selection }
        var seen = Set<UUID>()
        var frames: [UUID] = []
        var earlier: [UUID] = []
        var newRuns: [UUID] = []
        for line in selected {
            try Self.validate(line.candidate)
            if proposal.moveId != nil, line.candidate.origin == .model, let receipt = line.candidate.receipt,
                usage[receipt.runID]?.receipt == receipt, !newRuns.contains(receipt.runID)
            {
                newRuns.append(receipt.runID)
            }
            guard keep, let frame = line.candidate.pendingKeyframeId, seen.insert(frame).inserted else { continue }
            if retained[frame] != nil { earlier.append(frame) } else { frames.append(frame) }
        }
        return Preview(
            id: UUID(), selection: selection, lines: selected, unselected: list.count - selected.count,
            newFrames: frames, knownFrames: earlier, newRuns: newRuns, revision: revision)
    }
    public func check(_ preview: Preview) throws {
        guard preview.revision == revision else { throw GuidedIssue.selection }
        let expected = try self.preview(preview.selection)
        guard preview.lines == expected.lines, preview.unselected == expected.unselected,
            preview.newFrames == expected.newFrames, preview.knownFrames == expected.knownFrames,
            preview.newRuns == expected.newRuns
        else { throw GuidedIssue.selection }
    }
    private func index(_ id: UUID) throws -> Int {
        guard let i = proposal.index(ofCandidateId: id), proposal.candidates[i].status == .pending else {
            throw GuidedIssue.selection
        }
        return i
    }
    public mutating func skip(_ id: UUID) throws {
        let i = try index(id)
        proposal.candidates[i].status = .rejected
        revision = UUID()
    }
    static func validate(_ c: Candidate) throws {
        guard (1...500).contains(c.quantity) else { throw GuidedIssue.count }
        // A bad score on a legacy scan must not be hidden by normalizing
        // the estimate on the way to an item event.
        guard c.weight.confidence?.isFinite != false, c.volume.confidence?.isFinite != false,
            c.weight.lowLb.isFinite, c.weight.highLb.isFinite,
            c.volume.lowCuFt.isFinite, c.volume.highCuFt.isFinite,
            (try? c.weight.validate()) != nil, (try? c.volume.validate()) != nil
        else { throw GuidedIssue.measurement }
        guard !c.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, c.label.utf16.count <= 200,
            (c.disassemblyNotes?.utf16.count ?? 0) <= 500
        else { throw GuidedIssue.details }
        for text in [
            c.label, c.disassemblyNotes, c.basisReason, c.implausibilityReason, c.weight.method, c.volume.method,
            c.dimensionRange?.method,
        ].compactMap({ $0 }) {
            let normalized = text.precomposedStringWithCompatibilityMapping
            let clean = normalized.components(separatedBy: .newlines).joined(separator: " ")
            guard ClassERedaction.redactClassE(normalized) == normalized,
                MoveTextPrivacy.publicField(clean)
            else { throw GuidedIssue.details }
        }
    }
    public mutating func edit(_ id: UUID, label: String, category: ItemCategory, quantity: Int, notes: String?) throws {
        let i = try index(id)
        var current = proposal.candidates[i]
        current.label = label.trimmingCharacters(in: .whitespacesAndNewlines)
        current.category = category
        if current.quantity != quantity { current.quantityIsEstimate = false }
        current.quantity = quantity
        let detail = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        current.disassemblyNotes = detail?.isEmpty == true ? nil : detail
        try Self.validate(current)
        proposal.candidates[i] = current
        changed.insert(id)
        revision = UUID()
    }

    public func combinedCount(_ first: UUID, into second: UUID) -> Int? {
        guard first != second, let i = try? index(first), let j = try? index(second) else { return nil }
        let a = proposal.candidates[i]
        let b = proposal.candidates[j]
        return InventoryReviewPolicy.bothCounts(a, b)
    }
    /// Two camera sightings are never assumed to be two objects. Only the
    /// chosen target's evidence survives. Added counts need a fresh size.
    public mutating func resolve(_ source: UUID, into target: UUID, as decision: Resolution) throws {
        let i = try index(source)
        let j = try index(target)
        guard i != j, lines.first(where: { $0.id == source })?.matches.contains(target) == true,
            proposal.candidates[i].origin != .measured || proposal.candidates[j].origin == .measured
        else { throw GuidedIssue.selection }
        if decision == .addCounts {
            guard let total = combinedCount(source, into: target) else { throw GuidedIssue.count }
            proposal.candidates[j].quantity = total
            proposal.candidates[j].quantityIsEstimate = true
        }
        proposal.candidates[i].status = .mergedAway
        changed.insert(target)
        revision = UUID()
    }

    public struct StoredPhoto: Equatable, Sendable {
        public let captureID: UUID
        public let sampled: Date
        public init(captureID: UUID, sampled: Date) {
            self.captureID = captureID
            self.sampled = sampled
        }
    }
    public struct Commit: Sendable {
        /// Only the durable projection may go in the local review table.
        public let durable: InventoryProposal
        public let events: [EventEnvelope]
        public let review: GuidedInventory
    }

    public func confirm(_ selection: Preview, newPhotos: [UUID: StoredPhoto], context: CommandContext) throws -> Commit
    {
        try check(selection)
        let captureIDs = Set(newPhotos.values.map(\.captureID))
        guard Set(selection.newFrames) == Set(newPhotos.keys), captureIDs.count == newPhotos.count,
            captureIDs.isDisjoint(with: proposal.images.map(\.captureId))
        else { throw GuidedIssue.frame }
        var next = self
        var events: [EventEnvelope] = []
        var sightings: [InventoryProposal.SourceImage: [UUID]] = [:]
        for (order, line) in selection.lines.enumerated() {
            let i = try next.index(line.id)
            let pending = next.proposal.candidates[i]
            guard pending == line.candidate else { throw GuidedIssue.selection }
            if let frame = pending.pendingKeyframeId {
                if !selection.keepingPhoto {
                    next.proposal = next.proposal.droppingMissingPendingCapture(candidateId: line.id)
                } else {
                    if let fresh = newPhotos[frame], next.retained[frame] == nil {
                        next.retained[frame] = .init(
                            index: next.proposal.images.count,
                            captureId: fresh.captureID, takenAt: fresh.sampled)
                    }
                    guard let image = next.retained[frame] else { throw GuidedIssue.frame }
                    next.proposal = next.proposal.resolvingPendingCapture(
                        candidateId: line.id, captureId: image.captureId, takenAt: image.takenAt)
                }
            }
            var c = next.proposal.candidates[i]
            c.pendingBoundingBox = nil
            c.duplicateOfCandidateIds = []
            let evidence = InventoryProvenanceBuilder.provenance(for: c, proposal: next.proposal)
            let (id, event) = try ItemCommands.confirmItem(
                householdId: proposal.householdId, homeId: proposal.homeId,
                roomId: proposal.roomId, label: c.label, category: c.category, quantity: c.quantity,
                quantityIsEstimate: c.quantityIsEstimate, volume: c.reviewedVolume, weight: c.reviewedWeight,
                dimensionRange: c.reviewedDimensions, fragile: c.fragile, disassemblyNotes: c.disassemblyNotes,
                modelProvenance: evidence, proposalId: proposal.id, context: context.part(order + 1))
            guard let added = ItemProjector.reduce(nil, applying: event) else { throw GuidedIssue.changed }
            next.existing.append(added)
            events.append(event)
            c.status = .confirmed
            c.committedItemId = id
            next.proposal.candidates[i] = c
            for sighting in c.seenIn {
                guard let image = next.proposal.capture(forImageIndex: sighting.imageIndex) else {
                    throw GuidedIssue.frame
                }
                sightings[image, default: []].append(id)
            }
        }
        for image in next.proposal.images {
            guard let ids = sightings[image] else { continue }
            events.append(
                try ItemCommands.recordObservation(
                    householdId: proposal.householdId, captureId: image.captureId,
                    itemIds: ids, custodyPoint: .survey, takenAt: image.takenAt, context: context.part(events.count + 1)
                ))
        }
        for id in selection.newRuns {
            guard let move = proposal.moveId, let record = next.usage.removeValue(forKey: id),
                record.receipt.runID == id
            else { throw GuidedIssue.selection }
            events.append(
                try DocumentCommands.recordTaskRun(
                    householdId: proposal.householdId, moveId: move, documentId: nil, task: "walkthrough_step",
                    runId: id, attempts: record.attempts, context: context.part(events.count + 1)))
        }
        next.revision = UUID()
        let batch = InventoryProposal(
            id: proposal.id, householdId: proposal.householdId, homeId: proposal.homeId,
            roomId: proposal.roomId, task: proposal.task, model: proposal.model, runId: proposal.runId,
            roomNotes: nil, images: next.proposal.images, candidates: next.saved,
            createdAt: proposal.createdAt, totalCapturesInRoom: next.proposal.images.count, moveId: proposal.moveId)
        return Commit(durable: batch, events: events, review: next)
    }
}
