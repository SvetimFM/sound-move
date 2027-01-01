import CryptoKit
import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// A materialized review, prepared before entering the write queue. Up
/// to twelve already-encrypted images, no decrypted files or pending rows.
struct GuidedMedia: Sendable {
    let frameID: UUID
    let photo: EventEnvelope
    let sampleTime: Date
    let bytes: Data
    var id: UUID { photo.streamId }
    var digest: Data { Data(SHA256.hash(data: bytes)) }

    func insertSurvey(in basis: WalkthroughRoom, source: CaptureAddedSource, db: Database) throws {
        let entry = photo
        let key = id.uuidString
        guard entry.householdId == basis.room.householdId,
            case .captureAdded(let record) = entry.event, record.source == source,
            ([.camera, .photoLibrary].contains(source) && [.heic, .jpeg].contains(record.mediaType))
                || (source == .roomplanScan && record.mediaType == .roomplanSummary),
            try EventRow.fetchOne(db, key: entry.id.uuidString) == nil,
            record.captureId == id, record.moveId == basis.moveID, record.custodyPoint == .survey,
            record.homeId == basis.room.homeId, record.roomId == basis.room.id, record.takenAt == sampleTime,
            try CaptureRow.fetchOne(db, key: key) == nil, try BlobRow.fetchOne(db, key: key) == nil,
            try !HouseholdStore.streamHasTombstone(streamId: id, db: db)
        else { throw GuidedIssue.changed }
        try HouseholdStore.appendCommand(entry, db: db)
        guard let saved = try CaptureRow.fetchOne(db, key: key), saved.sha256 == record.sha256,
            saved.householdId == entry.householdId.uuidString, saved.byteCount == record.byteCount,
            saved.roomId == record.roomId.uuidString
        else { throw GuidedIssue.changed }
        try BlobRow(
            captureId: key, householdId: saved.householdId,
            state: BlobSyncState.pendingUpload.rawValue, quotaExceeded: false, missingFile: false,
            byteCount: saved.byteCount, createdAt: Date()
        ).insert(db)
    }
}

/// Each row reserves a fresh filename between preparing and committing.
/// It is independent of the upload queue and carries no image or household.
struct GuidedFile: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "guidedFiles"
    let id: String
    let digest: Data

    init(_ attachment: GuidedMedia) {
        id = attachment.id.uuidString
        digest = attachment.digest
    }

    func reserve(in files: CaptureBlobStore, db: Database) throws {
        guard let key = UUID(uuidString: id),
            try CaptureRow.fetchOne(db, key: id) == nil, try BlobRow.fetchOne(db, key: id) == nil,
            try !HouseholdStore.streamHasTombstone(streamId: key, db: db),
            ProtectedBlob(url: files.fileURL(captureId: key)).position == .absent
        else { throw GuidedIssue.changed }
        try insert(db)
    }

    func publish(_ media: GuidedMedia, files: CaptureBlobStore, db: Database,
                 measurement: RoomPlanSummary? = nil) throws {
        guard let mark = try Self.fetchOne(db, key: id), mark.digest == digest,
            media.id.uuidString == id && media.digest == digest
        else { throw GuidedIssue.changed }
        try ProtectedBlob(url: files.fileURL(captureId: media.id)).install(media.bytes, replacing: .absent)
        // The household key or file may have changed during preparation.
        // Read through the same checked path the resident will use. Keep
        // the reservation live until this file and all siblings pass.
        guard let saved = try CaptureRow.fetchOne(db, key: id)?.toProjection(),
            saved.householdId == media.photo.householdId, saved.id == media.id
        else { throw GuidedIssue.changed }
        do {
            try autoreleasepool {
                if let measurement {
                    guard saved.mediaType == .roomplanSummary, saved.source == .roomplanScan,
                        let bytes = try files.reviewedCapture(saved),
                        try JSONDecoder().decode(RoomPlanSummary.self, from: bytes) == measurement
                    else { throw GuidedIssue.measurement }
                } else {
                    guard try files.reviewedImage(saved) != nil else { throw GuidedIssue.frame }
                }
            }
        } catch CaptureBlobStore.Error.householdKeyUnavailable {
            throw GuidedIssue.missingKey
        } catch is HouseholdKeyConflict {
            throw GuidedIssue.keyConflict
        } catch BlobCipher.Error.decryptionFailed {
            throw GuidedIssue.frame
        }
        // Rolled back with the remainder of the transaction on any failure.
        guard try Self.deleteOne(db, key: id) else { throw GuidedIssue.changed }
    }

    static func recover(only ids: Set<String>? = nil, files: CaptureBlobStore, db: Database) throws {
        for row in try fetchAll(db) where ids == nil || ids?.contains(row.id) == true {
            guard let key = UUID(uuidString: row.id), key.uuidString == row.id else { continue }
            // A committed or downloaded file always wins. Never perform a
            // directory sweep, or remove repairs and quarantine copies.
            if try CaptureRow.fetchOne(db, key: row.id) == nil, try BlobRow.fetchOne(db, key: row.id) == nil {
                try ProtectedBlob(url: files.fileURL(captureId: key)).removePreparation(digest: row.digest)
            }
            try deleteOne(db, key: row.id)
        }
    }
}

struct GuidedWrite: Sendable {
    let review: GuidedReview
    let media: [GuidedMedia]
    let commit: GuidedInventory.Commit

    init(review: GuidedReview, preview: GuidedInventory.Preview, files: CaptureBlobStore, context: CommandContext)
        throws
    {
        try Task.checkCancellation()
        try review.inventory.check(preview)
        var mapping = [UUID: GuidedInventory.StoredPhoto]()
        var prepared = [GuidedMedia]()
        for (index, frame) in preview.newFrames.enumerated() {
            try Task.checkCancellation()
            guard let sample = review.image(frame) else { throw GuidedIssue.frame }
            let image: GuidedMedia
            do {
                image = try autoreleasepool {
                    try files.prepareGuidedFrame(sample, room: review.basis, context: context.guidedPhoto(index))
                }
            } catch CaptureBlobStore.Error.householdKeyUnavailable {
                throw GuidedIssue.missingKey
            } catch is HouseholdKeyConflict {
                throw GuidedIssue.keyConflict
            } catch { throw GuidedIssue.frame }
            prepared.append(image)
            mapping[frame] = .init(captureID: image.id, sampled: image.sampleTime)
        }
        self.review = review
        self.media = prepared
        self.commit = try review.inventory.confirm(preview, newPhotos: mapping, context: context)
    }

    func save(files: CaptureBlobStore, queue: DatabaseQueue) throws -> GuidedReview {
        try Task.checkCancellation()
        if !media.isEmpty {
            try queue.write { db in
                try review.basis.check(db)
                for file in media { try GuidedFile(file).reserve(in: files, db: db) }
            }
        }
        do {
            try Task.checkCancellation()
            return try queue.write { db in
                try review.basis.check(db)
                let owner = review.basis.room.householdId
                let batch = commit.durable
                guard batch.householdId == owner, batch.roomId == review.basis.room.id,
                    batch.homeId == review.basis.room.homeId, batch.roomNotes == nil,
                    try ItemCleanup.canSave(batch, db: db)
                else { throw GuidedIssue.changed }
                // Revisions include all earlier reviews in the room. Require
                // a genuinely new ID on first write and our own ID thereafter.
                let previous = try InventoryProposalRow.fetchOne(db, key: batch.id.uuidString)
                if review.inventory.saved.isEmpty {
                    guard previous == nil else { throw GuidedIssue.changed }
                } else {
                    guard let old = previous?.toProposal(), old.task == batch.task, old.runId == batch.runId,
                        old.householdId == owner, old.roomId == batch.roomId, old.homeId == batch.homeId
                    else { throw GuidedIssue.changed }
                }
                for file in media {
                    try Task.checkCancellation()
                    try file.insertSurvey(in: review.basis, source: .camera, db: db)
                }
                try addItems(db)
                try PriorMeasurements.update(from: batch, replacing: review.inventory.proposal, db: db)
                try InventoryProposalRow(proposal: batch).save(db)
                let next = try review.refreshed(after: commit, db: db)
                for file in media {
                    try Task.checkCancellation()
                    try GuidedFile(file).publish(file, files: files, db: db)
                }
                try Task.checkCancellation()
                return next
            }
        } catch {
            if !media.isEmpty {
                let mine = Set(media.map { $0.id.uuidString })
                // A failed cleanup has a durable retry at next launch.
                try? queue.write { db in try GuidedFile.recover(only: mine, files: files, db: db) }
            }
            throw error
        }
    }

    private func addItems(_ db: Database) throws {
        let basis = review.basis
        var new = Set<UUID>()
        var recorded = Set(review.inventory.saved.compactMap(\.receipt?.runID))
        for entry in commit.events {
            guard entry.householdId == basis.room.householdId,
                try EventRow.fetchOne(db, key: entry.id.uuidString) == nil,
                try !HouseholdStore.streamHasTombstone(streamId: entry.streamId, db: db)
            else { throw GuidedIssue.changed }
            switch entry.event {
            case .itemAdded(let item):
                guard entry.proposalId == commit.durable.id, item.roomId == basis.room.id,
                    item.homeId == basis.room.homeId, item.itemId == entry.streamId,
                    try ItemRow.fetchOne(db, key: item.itemId.uuidString) == nil,
                    new.insert(item.itemId).inserted
                else { throw GuidedIssue.changed }
            case .taskRunRecorded(let record):
                guard entry.streamId == basis.moveID, record.moveId == basis.moveID, record.documentId == nil,
                    record.task == "walkthrough_step", recorded.insert(record.runId).inserted,
                    let line = commit.durable.candidates.first(where: {
                        $0.receipt?.runID == record.runId && ($0.committedItemId.map(new.contains) ?? false)
                    }), WalkthroughStep.Usage(receipt: line.receipt, attempts: record.attempts) != nil
                else { throw GuidedIssue.changed }
            case .observationRecorded(let row):
                guard let photo = try CaptureRow.fetchOne(db, key: row.captureId.uuidString)?.toProjection(),
                    photo.roomId == basis.room.id, photo.householdId == basis.room.householdId,
                    photo.homeId == basis.room.homeId, photo.custodyPoint == .survey, photo.moveId == basis.moveID,
                    row.captureId == entry.streamId, Set(row.itemIds).isSubset(of: new),
                    abs(photo.takenAt.timeIntervalSince(row.takenAt)) < 0.002
                else { throw GuidedIssue.changed }
            default: throw GuidedIssue.changed
            }
            try HouseholdStore.appendOne(entry, db: db)
            guard try EventRow.fetchOne(db, key: entry.id.uuidString)?.streamId == entry.streamId.uuidString
            else { throw GuidedIssue.changed }
        }
        guard !new.isEmpty else { throw GuidedIssue.selection }
    }

    /// A pending measurement may be carried through several scans. Link
    /// its existing review entries, without replacing unrelated candidates.
}

enum PriorMeasurements {
    /// A carried measurement has a single decision, even when visible in
    /// several older batches. Never copy photo indices between batches.
    static func update(from batch: InventoryProposal, replacing before: InventoryProposal, db: Database) throws {
        let chosen = batch.candidates.filter { candidate in
            guard candidate.origin == .measured, let i = before.index(ofCandidateId: candidate.id) else { return false }
            return before.candidates[i].status == .pending && candidate != before.candidates[i]
        }
        guard !chosen.isEmpty else { return }
        let rows = try InventoryProposalRow.filter(
            InventoryProposalRow.Columns.roomId == batch.roomId.uuidString
        )
        .filter(InventoryProposalRow.Columns.householdId == batch.householdId.uuidString).fetchAll(db)
        for row in rows {
            guard var other = row.toProposal(), other.id != batch.id, other.homeId == batch.homeId,
                other.moveId == nil || batch.moveId == nil || other.moveId == batch.moveId
            else { continue }
            var touched = false
            for candidate in chosen {
                guard let index = other.index(ofCandidateId: candidate.id),
                    other.candidates[index].status == .pending, other.candidates[index].origin == .measured,
                    other.candidates[index].sourceCaptureId == candidate.sourceCaptureId
                else { continue }
                other.candidates[index] = try StoredInventory.carrying(candidate, to: other.candidates[index])
                touched = true
            }
            if touched { try InventoryProposalRow(proposal: other).update(db) }
        }
    }
}
