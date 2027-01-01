import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

struct GuidedInventoryTests {
    typealias Candidate = InventoryProposal.Candidate
    typealias Review = GuidedInventory
    let owner = UUID(), room = UUID(), home = UUID(), frame = UUID(), stored = UUID()
    let recorded = Date(timeIntervalSince1970: 1_762_508_000)
    let taken = Date(timeIntervalSince1970: 1_762_408_000)
    let bounds = BoundingBox(x: 0, y: 0.1, width: 0.2, height: 0.4)

    func candidate(
        _ name: String, image: UUID? = nil, reason: String? = nil, missing: Bool = false,
        estimate: Bool = false, confidence: Double = 0.9, count: Int = 1, flag: String? = nil,
        measured: UUID? = nil, duplicates: [UUID] = []
    ) -> Candidate {
        let direct = reason == nil && !missing && measured == nil
        return Candidate(
            id: UUID(), label: name, category: .furniture, quantity: count, quantityIsEstimate: estimate,
            volume: .init(lowCuFt: 1, highCuFt: 2, confidence: 0.5, method: "test"),
            weight: .init(lowLb: 1, highLb: 2, confidence: 0.5, method: "test"),
            dimensionRange: nil, seenIn: [], fragile: false, disassemblyNotes: nil,
            confidence: confidence, plausible: flag == nil, implausibilityReason: flag,
            duplicateOfCandidateIds: duplicates, status: .pending, committedItemId: nil,
            origin: measured == nil ? .model : .measured, sourceCaptureId: measured,
            basis: reason == nil ? .seen : .inferred, basisReason: reason,
            pendingKeyframeId: direct ? image ?? frame : nil, pendingBoundingBox: direct ? bounds : nil,
            evidenceMissing: missing)
    }
    var context: CommandContext {
        .init(deviceId: UUID(), hlcGenerator: HLCGenerator(), occurredAt: recorded)
    }
    func review(_ entries: [Candidate], existing: [ItemProjection] = []) throws -> Review {
        try Review(
            proposal: .init(
                id: UUID(), householdId: owner, homeId: home, roomId: room, task: "walkthrough_step",
                model: "practice", runId: UUID(), roomNotes: "This summary should disappear", images: [],
                candidates: entries, createdAt: recorded), existing: existing)
    }
    var photos: [UUID: Review.StoredPhoto] { [frame: .init(captureID: stored, sampled: taken)] }

    @Test func guessesApproximationMissingEvidenceAndWarningsNeedSeparateDecisions() throws {
        let articles = [
            candidate("Packed books", estimate: true), candidate("Contents", reason: "Closed cabinet"),
            candidate("No image", missing: true), candidate("Vase", confidence: 0.74),
            candidate("Painting", flag: "Looks heavy"), candidate("Desk"),
        ]
        let value = try review(articles)
        #expect(value.lines.filter(\.ready).map(\.candidate.label) == ["Desk"])
        #expect(value.lines.dropLast().allSatisfy { !$0.reasons.isEmpty })
        let group = try value.preview(.batch)
        #expect(group.pieces == 1)
        #expect(group.unselected == 5)
        #expect(group.newFrames == [frame])
        let result = try value.confirm(group, newPhotos: photos, context: context)
        #expect(result.review.pending.count == 5)
        #expect(result.durable.roomNotes == nil)
        #expect(result.durable.candidates.map(\.label) == ["Desk"])
        #expect(result.durable.candidates.first?.pendingKeyframeId == nil)
        #expect(result.durable.candidates.first?.pendingBoundingBox == nil)
        #expect(result.durable.images.count == 1)
        #expect(
            try HomerJSON.decoder.decode(InventoryProposal.self, from: HomerJSON.encoder.encode(result.durable))
                == result.durable)
        #expect(throws: GuidedIssue.selection) { try result.review.check(group) }
    }

    @Test func saveADecisionAboutAnInferenceWithoutInventingAnImage() throws {
        let inferred = candidate("Dishes", reason: "Typical contents of a cupboard")
        let value = try review([inferred])
        #expect(throws: GuidedIssue.selection) { try value.preview(.batch) }
        let one = try value.preview(.single(inferred.id, keepPhoto: true))
        #expect(one.newFrames.isEmpty)
        let result = try value.confirm(one, newPhotos: [:], context: context)
        #expect(result.events.count == 1)
        #expect(result.durable.images.isEmpty)
        let origin = try #require(result.events.first?.provenance.first { $0.extractor.kind == .model })
        #expect(origin.source.kind == .derived)
        #expect(origin.source.locator?.section == inferred.basisReason)
        #expect(origin.confidence == inferred.confidence)
        #expect(result.durable.candidates.first?.basis == .inferred)
    }

    @Test func twoCitationsUseTheSameSavedFrameAndActualTime() throws {
        let a = candidate("Cabinet")
        var b = candidate("Lamp")
        b.pendingBoundingBox = BoundingBox(x: 0.5, y: 0, width: 0.5, height: 0.6)
        let value = try review([a, b])
        let batch = try value.preview(.batch)
        #expect(batch.newFrames == [frame])
        let result = try value.confirm(batch, newPhotos: photos, context: context)
        #expect(result.events.count == 3)
        #expect(result.durable.images.map(\.captureId) == [stored])
        #expect(result.durable.images.map(\.takenAt) == [taken])
        #expect(result.durable.candidates.compactMap { $0.seenIn.first?.imageIndex } == [0, 0])
        #expect(result.durable.candidates[1].seenIn.first?.boundingBox == b.pendingBoundingBox)
        for (entry, original) in zip(result.events, [a, b]) {
            let provenance = try #require(entry.provenance.first { $0.source.kind == .capture })
            #expect(provenance.source.id == stored.uuidString)
            #expect(provenance.source.locator?.boundingBox == original.pendingBoundingBox)
            #expect(entry.occurredAt == recorded)
        }
        guard case .observationRecorded(let seen) = result.events.last?.event else {
            Issue.record("No observation")
            return
        }
        #expect(seen.takenAt == taken)
        #expect(seen.captureId == stored)
        #expect(seen.itemIds == result.durable.candidates.compactMap(\.committedItemId))
    }

    @Test func separateDecisionsReuseAndCanDeclineEvidenceWithoutRemovingTheOriginal() throws {
        let a = candidate("Cabinet")
        let b = candidate("Lamp")
        let value = try review([a, b])
        let first = try value.confirm(
            value.preview(.single(a.id, keepPhoto: true)), newPhotos: photos, context: context)
        let later = first.review
        let both = try later.preview(.batch)
        #expect(later.lines.first?.photoSaved == true)
        #expect(both.knownFrames == [frame])
        #expect(both.newFrames.isEmpty)
        #expect(throws: GuidedIssue.frame) { try later.confirm(both, newPhotos: photos, context: context) }
        let result = try later.confirm(both, newPhotos: [:], context: context)
        #expect(result.durable.images == first.durable.images)
        #expect(result.durable.candidates.count == 2)
        #expect(result.durable.candidates.allSatisfy { $0.seenIn.first?.imageIndex == 0 })
        let decline = try later.preview(.single(b.id, keepPhoto: false))
        let choice = try later.confirm(decline, newPhotos: [:], context: context)
        #expect(choice.events.count == 1)
        #expect(choice.durable.images == first.durable.images)
        #expect(choice.durable.candidates.last?.evidenceMissing == true)
        #expect(choice.events.first?.provenance.contains { $0.source.kind == .capture } == false)
    }

    @Test func selectionRejectsSubstitutionAndUnexpectedFiles() throws {
        let other = UUID()
        let value = try review([candidate("Chair"), candidate("Bench", image: other)])
        let batch = try value.preview(.batch)
        #expect(batch.newFrames == [frame, other])
        #expect(throws: GuidedIssue.frame) { try value.confirm(batch, newPhotos: photos, context: context) }
        var swapped = photos
        swapped[other] = photos[frame]
        #expect(throws: GuidedIssue.frame) { try value.confirm(batch, newPhotos: swapped, context: context) }
        swapped[other] = .init(captureID: UUID(), sampled: taken)
        #expect(try value.confirm(batch, newPhotos: swapped, context: context).durable.images.count == 2)
        var edited = value
        try edited.skip(value.pending[1].id)
        #expect(throws: GuidedIssue.selection) { try edited.check(batch) }
        let one = try edited.preview(.batch)
        #expect(throws: GuidedIssue.frame) { try edited.confirm(one, newPhotos: swapped, context: context) }
        #expect(try edited.confirm(one, newPhotos: photos, context: context).durable.candidates.count == 1)
    }
    @Test func resolveRepeatedNamesBeforeCombiningOrKeepingTheCount() throws {
        let a = candidate("Sillón", count: 3)
        let b = candidate("  SILLON  ", count: 4)
        let value = try review([a, b])
        #expect(value.lines.allSatisfy { !$0.ready })
        #expect(value.lines.first?.matches == [b.id])
        let pending = try value.preview(.single(a.id, keepPhoto: true))
        var same = value
        try same.resolve(a.id, into: b.id, as: .same)
        #expect(same.pending.first?.quantity == 4)
        #expect(same.pending.first?.sizingChanged == false)
        #expect(throws: GuidedIssue.selection) { try same.check(pending) }
        var combined = value
        try combined.resolve(a.id, into: b.id, as: .addCounts)
        #expect(combined.pending.first?.quantity == 7)
        #expect(combined.lines.first?.ready == false)
        let total = try combined.preview(.single(b.id, keepPhoto: true))
        let result = try combined.confirm(total, newPhotos: photos, context: context)
        #expect(result.durable.candidates.count == 1)
        #expect(result.durable.candidates.first?.duplicateOfCandidateIds.isEmpty == true)
        #expect(result.review.existing.first?.quantity == 7)
        #expect(result.review.existing.first?.needsSizing == true)
        #expect(result.review.existing.first?.currentWeight == nil)
        let large = candidate("Sillón", count: 499)
        var tooMany = try review([a, large])
        let original = tooMany
        #expect(tooMany.combinedCount(large.id, into: a.id) == nil)
        do {
            try tooMany.resolve(a.id, into: large.id, as: .addCounts)
            Issue.record("Unexpected sum")
        } catch { #expect(error as? GuidedIssue == .count) }
        #expect(tooMany == original)
    }
    @Test func existingAndMeasuredItemsCountEvenWhenTheyDoNotHaveAPhoto() throws {
        let source = UUID()
        let measured = candidate("RoomPlan storage", measured: source)
        let duplicate = candidate("Wooden cabinet", duplicates: [measured.id])
        var value = try review([measured, duplicate])
        #expect(value.lines.allSatisfy { !$0.ready })
        #expect(value.combinedCount(duplicate.id, into: measured.id) == nil)
        try value.resolve(duplicate.id, into: measured.id, as: .same)
        let result = try value.confirm(
            value.preview(.single(measured.id, keepPhoto: true)), newPhotos: [:], context: context)
        #expect(result.durable.images.isEmpty)
        #expect(result.events[0].provenance.first?.source.id == source.uuidString)
        var later = try review([candidate("RoomPlan - storage"), candidate("New")], existing: result.review.existing)
        #expect(later.lines.first?.existing.count == 1)
        let previous = try later.preview(.batch)
        #expect(previous.lines.count == 1)
        let id = try #require(previous.lines.first?.id)
        try later.edit(id, label: "roomplan    STORAGE", category: .furniture, quantity: 7, notes: nil)
        #expect(later.lines.last?.matches.isEmpty == false)
        #expect(later.lines.last?.existing.count == 1)
        #expect(throws: GuidedIssue.selection) { try later.check(previous) }
        #expect(throws: GuidedIssue.selection) { try later.preview(.batch) }
    }
    @Test func privateChangesCanBeCorrectedAndCannotHideInANote() throws {
        let a = candidate("Piano")
        var value = try review([a])
        let original = value
        for text in ["Gate code 1234", "CALL 206 555 0123", "name@example.test", String(repeating: "X", count: 501)] {
            do {
                try value.edit(a.id, label: "Piano", category: .furniture, quantity: 2, notes: text)
                Issue.record("Expected a private note warning")
            } catch { #expect(error as? GuidedIssue == .details) }
            #expect(value == original)
        }
        let before = try value.preview(.batch)
        try value.edit(a.id, label: " Piano ", category: .furniture, quantity: 2, notes: "Take off legs")
        #expect(throws: GuidedIssue.selection) { try value.check(before) }
        #expect(value.pending[0].label == "Piano")
        #expect(value.pending[0].disassemblyNotes == "Take off legs")
        #expect(value.lines[0].edited)
        #expect(value.lines[0].candidate.sizingChanged)
    }
    @Test func everyBatchHasAFinitePreviewAndTheNextDecisionAdvances() throws {
        let value = try review((1...31).map { candidate("Line \($0)") } + [candidate("Maybe", reason: "Unseen")])
        var current = value
        for (offset, expected) in [12, 12, 7].enumerated() {
            let batch = try current.preview(.batch)
            #expect(batch.lines.count == expected)
            #expect(batch.lines[0].candidate.label == "Line \(1 + offset * 12)")
            let result = try current.confirm(batch, newPhotos: offset == 0 ? photos : [:], context: context)
            current = result.review
        }
        #expect(current.saved.count == 31)
        #expect(current.pending.map(\.label) == ["Maybe"])
        #expect(throws: GuidedIssue.selection) { try current.preview(.batch) }
    }
}
