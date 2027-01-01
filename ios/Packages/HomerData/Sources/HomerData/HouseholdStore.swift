import CryptoKit
import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// The capture id a tombstone event announces the deletion of, for either tombstone shape a
/// capture gets (`capture.deleted` always; `subject.deleted` only when `subjectType == .capture`
/// - the only subject type this phase has). `nil` for every other event. Shared by
/// `HouseholdStore.appendOne` (item 7's tombstone-aware append and the one-time local purge),
/// `HouseholdSyncer` and `CloudKitSyncTransport` (item 5's "purge the local ciphertext file on
/// whichever device processes either tombstone"), so all three agree on what counts as one.
extension HomerEvent {
    var tombstonedCaptureId: UUID? {
        switch self {
        case .captureDeleted(let payload):
            return payload.captureId
        case .subjectDeleted(let payload) where payload.subjectType == .capture:
            return payload.subjectId
        default:
            return nil
        }
    }

    /// The document id a `subject.deleted(subjectType: .document)` tombstone announces
    /// (docs/briefs/testflight-document-sync-and-household-setup.md) - `nil` for every other
    /// event, including a capture's own tombstones. Unlike `tombstonedCaptureId`, there is only
    /// one shape: a document has no paired `*.deleted` event of its own (`DocumentCommands.
    /// deleteDocument`'s own doc comment explains why one content-free tombstone is enough).
    var tombstonedDocumentId: UUID? {
        guard case .subjectDeleted(let payload) = self, payload.subjectType == .document else { return nil }
        return payload.subjectId
    }

    /// `subject.deleted(subjectType: .box)`'s own box id (docs/briefs/
    /// phase-2d-diy-and-container-moves.md part 2d-2) - `nil` for every other event, including
    /// another subject type's own tombstone. Like a document, a box has no paired `*.deleted`
    /// event of its own; the content-free tombstone is the only announcement.
    var tombstonedBoxId: UUID? {
        guard case .subjectDeleted(let payload) = self, payload.subjectType == .box else { return nil }
        return payload.subjectId
    }
}

/// `HouseholdStore.correctBox`/`recordBoxCustody`'s own existence check (phase 2d-2 fix round 1,
/// finding 1) - distinct from `BoxCommands`' pure envelope-building and from `EventEnvelope.
/// validate()`'s schema-level checks, since this needs to read store state (whether a box exists
/// at all) that no pure command can see. Finding 4's `field: .number`/`.roomId` validation is a
/// `BoxCommands.correctBox` business rule instead (`CommandError.boxNumberOutOfRange`/
/// `.boxRoomNotFound`) - `HouseholdStore.correctBox` below just gathers the one piece of store
/// state (`knownRoomIds`) that rule needs and lets it propagate unchanged.
public enum BoxCommandError: Error, Equatable, Sendable {
    /// `correctBox`/`recordBoxCustody` on a `boxId` this device has no live projection for -
    /// never missing, never deleted. Never a silent no-op (CORRECTNESS_BAR item 6).
    case boxNotFound
}

/// The household's local event log and projections: a GRDB database wrapping the `events` table
/// plus the `households`/`homes`/`moves` projection tables (docs/architecture/domain-model.md).
///
/// `DatabaseQueue` already serializes every read and write onto its own internal queue and is
/// `Sendable` by design, so `HouseholdStore` needs no actor isolation of its own: every method
/// here is a plain, synchronous, thread-safe call onto that queue.
public final class HouseholdStore: Sendable {
    private let dbQueue: DatabaseQueue

    /// Opens (creating if needed) the database file at `path` and migrates it to the current
    /// schema. `path` is expected to live in a directory dedicated to just this database
    /// (`HouseholdStorage`) - `excludeDirectoryFromBackup` excludes that whole
    /// directory, not only this one file.
    public init(path: String) throws {
        dbQueue = try DatabaseQueue(path: path)
        try Migrations.migrator().migrate(dbQueue)
        Self.excludeDirectoryFromBackup(databasePath: path)
    }

    /// Fix round 2 item 9: the local database re-syncs from CloudKit, so an iCloud/device backup
    /// of it is redundant - and, since it is a plaintext cache of content whose privacy promise is
    /// "lives in your iCloud, encrypted," one more copy worth not making. Excludes the database's
    /// whole directory (expected to hold nothing else), which covers the main file and every
    /// journal-mode sibling GRDB ever creates next to it, present or future, rather than
    /// enumerating specific suffixes (Fix round 1 item 12's approach). Best-effort: failing to
    /// flag it is never worth treating as fatal for opening the database itself.
    private static func excludeDirectoryFromBackup(databasePath: String) {
        var directory = URL(fileURLWithPath: databasePath).deletingLastPathComponent()
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try? directory.setResourceValues(resourceValues)
    }

    /// An in-memory database, for tests and previews.
    public init() throws {
        dbQueue = try DatabaseQueue()
        try Migrations.migrator().migrate(dbQueue)
    }

    // --- append ----------------------------------------------------------------------------

    /// Inserts every envelope not already known (by id), updating projections as it goes, all
    /// in one transaction. Used for both locally-authored events (from `Commands`) and events a
    /// sync transport fetched from another device - decoding stays lenient either way; only the
    /// command layer calls `validate()`.
    ///
    /// For an id already known locally, the only thing this can still do is fill in
    /// `recordedAt` once it goes from `nil` to non-`nil` (CloudKit's server creation time
    /// arriving after the fact, either for this device's own upload or a remote fetch) -
    /// everything else about an event is immutable once appended.
    public func append(_ envelopes: [EventEnvelope]) throws {
        guard !envelopes.isEmpty else { return }
        try dbQueue.write { db in
            guard try Self.retirement(db) == nil else { throw HouseholdLaunch.Failure.changed }
            for envelope in envelopes {
                try Self.appendOne(envelope, db: db)
            }
        }
    }

    /// Native commands only. Restore, sync and portable import preserve their
    /// own evidence or lack of it, and use append or appendOne directly.
    public func appendNative(_ commands: [EventEnvelope]) throws {
        guard !commands.isEmpty else { return }
        try dbQueue.write { db in
            guard try Self.retirement(db) == nil else { throw HouseholdLaunch.Failure.changed }
            for event in commands { try Self.appendCommand(event, db: db) }
        }
    }

    /// Read the route, affected children, issue count and identities in one
    /// snapshot. No file or network operation takes place during review.
    public func reviewMoveRemoval(_ id: UUID, in household: UUID) throws -> MoveRemoval {
        try dbQueue.read { db in
            guard try Self.launchState(db).id == household, let board = try Self.readBoard(id: id, db: db),
                  board.move.householdId == household else { throw MoveErasureError.unavailable }
            return try MoveRemoval(board, db: db)
        }
    }

    /// The irreversible step, called only after explicit review. Re-read all
    /// affected facts in the write transaction before appending the marker.
    public func removeMove(_ review: MoveRemoval, context: CommandContext) throws {
        try dbQueue.write { db in
            let id = review.move.id, household = review.move.householdId
            guard try Self.launchState(db).id == household, let board = try Self.readBoard(id: id, db: db),
                  board.move.householdId == household else { throw MoveErasureError.unavailable }
            guard try MoveRemoval(board, db: db) == review else { throw MoveErasureError.changed }
            let marker = try Commands.eraseMove(board.move, context: context)
            try Self.appendOne(marker, db: db)
            guard try MoveRow.fetchOne(db, key: id.uuidString) == nil,
                  try EventRow.fetchOne(db, key: marker.id.uuidString)?.decodeEnvelope().isRemoval(of: review.move) == true,
                  try Self.launchState(db).id == household else { throw MoveErasureError.incomplete }
        }
    }

    /// A new move, both homes and any first record are one local save.
    /// Verify the active household including a stale onboarding sheet. A
    /// retry of the same command must never resurrect a deleted charge.
    public func saveOpening(_ opening: MoveOpening) throws {
        try dbQueue.write { db in
            guard let household = try Self.launchState(db).id,
                  opening.events.allSatisfy({ $0.householdId == household }),
                  try WipedHouseholdRow.fetchOne(db, key: household.uuidString) == nil
            else { throw MoveInputError.reference }
            // A retry may arrive after a change, removal or sync. If we have
            // already created this move, never add a new first record to it.
            let retry = try MoveRow.fetchOne(db, key: opening.id.uuidString) != nil
            for entry in opening.events {
                if !retry { try Self.appendCommand(entry, db: db) }
                guard let stored = try EventRow.fetchOne(db, key: entry.id.uuidString)?.decodeEnvelope(),
                      stored.streamId == entry.streamId, stored.householdId == household, stored.event == entry.event else {
                    if case .moveShiftRecorded = entry.event { throw CrewError.stale }
                    throw MoveInputError.reference
                }
            }
            guard let board = try Self.readBoard(id: opening.id, db: db),
                  board.origin != nil, board.destination != nil, board.move.householdId == household else {
                throw MoveInputError.reference
            }
            for entry in opening.events {
                if case .moveBookingRecorded(let value) = entry.event {
                    guard board.bookings.contains(where: { $0.id == entry.streamId && $0.value == value }) else {
                        throw MoveInputError.reference
                    }
                }
                if case .movePlanSelected(let value) = entry.event, board.plan != value {
                    throw MoveInputError.reference
                }
                if case .moveReleaseRecorded(let value) = entry.event {
                    guard board.releases.contains(where: { $0.id == entry.streamId && $0.value == value }) else {
                        throw MoveInputError.reference
                    }
                }
                if case .moveShiftRecorded(let log) = entry.event {
                    guard board.crewLogs.contains(where: { $0.id == entry.streamId && $0.current?.value == log }) else {
                        throw CrewError.stale
                    }
                }
                if case .moveMoneyRecorded(let money) = entry.event {
                    guard board.charges.contains(where: { $0.id == entry.streamId && $0.value == money }) else {
                        throw MoveInputError.reference
                    }
                }
            }
        }
    }

    /// Check the active household inside the write transaction. An import preview can
    /// outlive a sign-out or a change of household on another device. A rejected save
    /// must not leave either of the new homes, any detached entries or a partial move.
    public func saveSeattleImport(_ batch: SeattleImport) throws {
        try dbQueue.write { db in
            guard let first = batch.events.first,
                  (try? Self.launchState(db).id) == first.householdId,
                  try WipedHouseholdRow.fetchOne(db, key: first.householdId.uuidString) == nil,
                  batch.events.allSatisfy({ $0.householdId == first.householdId })
            else { throw SeattleFileError.account }
            for event in batch.events { try Self.appendOne(event, db: db) }
            guard let move = try MoveRow.fetchOne(db, key: batch.moveID.uuidString),
                  move.householdId == first.householdId.uuidString else { throw SeattleFileError.account }
            // Appending on replay may ignore an ID, a deleted stream or an
            // inactive parent. Check what survived in the *same* transaction.
            try Self.requireCompleteImport(batch, db: db)
        }
    }

    private static func requireCompleteImport(_ batch: SeattleImport, db: Database) throws {
        let ids = batch.events.map { $0.id.uuidString }
        guard Set(ids).count == ids.count else { throw SeattleFileError.incomplete }
        for start in stride(from: 0, to: ids.count, by: 400) {
            let range = start..<min(ids.count, start + 400)
            let retained = try EventRow.filter(ids[range].contains(EventRow.Columns.id)).fetchAll(db)
            guard retained.count == range.count else { throw SeattleFileError.incomplete }
            let stored = Dictionary(uniqueKeysWithValues: retained.map { ($0.id, $0) })
            for entry in batch.events[range] {
                guard let row = stored[entry.id.uuidString],
                      row.householdId == entry.householdId.uuidString, row.streamId == entry.streamId.uuidString,
                      row.streamType == entry.streamType.rawValue
                else { throw SeattleFileError.incomplete }
                let saved = try row.decodeEnvelope().event
                // In-memory dates can carry sub-millisecond fractions. A retry
                // should compare what we persist, including the event's payload,
                // without depending on sync or envelope timestamps.
                if saved != entry.event {
                    let wire = try HomerJSON.encoder.encode(entry.event)
                    guard saved == (try HomerJSON.decoder.decode(HomerEvent.self, from: wire))
                    else { throw SeattleFileError.incomplete }
                }
            }
        }
    }

    /// A *local* media write owns a freshly encrypted file. Commit the event, upload
    /// row and the user's related condition or box review as one SQLite transaction.
    /// Unlike sync replay, a dropped event must fail the save so the caller can remove
    /// the unreferenced file. Never turn a pending deletion back into an upload.
    public func appendLocalMedia(_ first: EventEnvelope, related: [EventEnvelope] = []) throws {
        try commitLocalMedia(first, related: related, observation: nil)
    }

    func reservePDFFile(_ pending: PreparedPDF, attempt: DocumentImportAttempt) throws {
        try dbQueue.write { db in
            try PreparedPDFRow(pending).reserve(pending, attempt: attempt, db: db)
        }
    }

    func recoverPreparedPDFs(_ files: DocumentBlobStore, only pending: PreparedPDF? = nil) throws {
        try dbQueue.write { db in
            try PreparedPDFRow.recover(only: pending, files: files, db: db)
        }
    }

    func keepDocumentImport(
        _ attempt: DocumentImportAttempt, event: EventEnvelope, related: [EventEnvelope],
        destination: SharedDestination?, pending: PreparedPDF
    ) throws {
        try reservePDFFile(pending, attempt: attempt)
        do {
            try pending.access.check()
            try completeDocumentImport(attempt, event: event, related: related, destination: destination, pending: pending)
        } catch {
            // If the database remains unavailable, startup sees the
            // uncommitted row and checks this same fingerprint again.
            try? recoverPreparedPDFs(pending.files, only: pending)
            throw error
        }
    }

    func cancelDocumentImport(_ attempt: DocumentImportAttempt) throws {
        try dbQueue.write { db in try attempt.cancel(db) }
    }

    /// An import reservation can only publish its own bytes to its
    /// original move. The shared preview must still describe this move.
    func completeDocumentImport(
        _ attempt: DocumentImportAttempt, event: EventEnvelope, related: [EventEnvelope] = [],
        destination: SharedDestination? = nil, pending: PreparedPDF? = nil
    ) throws {
        guard case .documentReceived(let value) = event.event,
              event.householdId == attempt.owner, event.streamId == attempt.id,
              value.moveId == attempt.move, value.sha256 == attempt.digest, value.byteCount == attempt.bytes,
              value.channel != .shareSheet || destination != nil
        else { throw MoveInputError.reference }
        try commitLocalMedia(event, related: related, observation: nil, documentAttempt: attempt, destination: destination,
                             pendingPDF: pending)
    }

    /// Build the observation and any associated QR scan in the same transaction
    /// as the capture. Re-read the *current* line after photo processing finishes.
    public func saveObservation(_ edit: ConditionEdit, context: CommandContext) throws {
        try saveObservation(edit, media: nil, context: context)
    }

    /// For prepared capture events held by the data layer. The app uses
    /// confirmObservation for every new photo.
    func saveObservation(_ edit: ConditionEdit, media: EventEnvelope?, context: CommandContext) throws {
        if let media {
            guard case .captureAdded = media.event else { throw CountError.stale }
            try commitLocalMedia(media, related: [], observation: (edit, context))
        } else {
            try dbQueue.write { db in
                let events = try Self.reviewedEvents(edit, captureID: nil, context: context, db: db)
                for event in events {
                    try Self.appendCommand(event, db: db)
                    guard try EventRow.fetchOne(db, key: event.id.uuidString)?.streamId == event.streamId.uuidString
                    else { throw CountError.stale }
                }
                try Self.verifyObservation(edit, events, db: db)
            }
        }
    }

    /// A reviewed action can only add fresh events. Check the result inside
    /// the write transaction as well. An older clock can leave a genuinely
    /// inserted event hidden behind an earlier report or custody scan.
    private static func reviewedEvents(_ edit: ConditionEdit, captureID: UUID?, context: CommandContext,
                                       db: Database) throws -> [EventEnvelope] {
        guard try launchState(db).id == edit.review.householdID,
              let board = try readBoard(id: edit.review.moveID, db: db)
        else { throw CountError.stale }
        let events = try edit.events(on: board, captureID: captureID, context: context)
        for event in events {
            guard try EventRow.fetchOne(db, key: event.id.uuidString) == nil,
                try !streamHasTombstone(streamId: event.streamId, db: db)
            else { throw CountError.stale }
        }
        return events
    }

    private static func verifyObservation(_ edit: ConditionEdit, _ events: [EventEnvelope],
                                           db: Database) throws {
        guard let current = try readBoard(id: edit.review.moveID, db: db)
        else { throw CountError.stale }
        try edit.requireApplied(events, on: current)
    }

    /// Hold encrypted bytes in memory until the reviewed write can claim
    /// a fresh file. A failed transaction or an interrupted launch uses
    /// the same narrow recovery journal as a guided room.
    @concurrent public func confirmCarton(_ edit: BoxContentsEdit, photo: CartonFrame?,
                                         files: CaptureBlobStore, context: CommandContext) async throws {
        try Task.checkCancellation()
        guard edit.frameID == photo?.sourceFrameID else { throw BoxReviewError.photo }
        guard let photo else {
            try saveBoxContents(edit, context: context)
            return
        }
        guard photo.matches(edit.session) else { throw BoxReviewError.photo }
        let prepared = try files.prepareCartonPhoto(photo, session: edit.session, context: context.guidedPhoto(0))
        try savePreparedCarton(edit, prepared: prepared, files: files, context: context)
    }

    /// Keep the photo in memory until this decision has a fresh filename.
    /// The same journal also protects camera additions to a carton.
    @concurrent public func confirmObservation(
        _ edit: ConditionEdit, photo: ConditionDraftPhoto, files: CaptureBlobStore, context: CommandContext
    ) async throws {
        try Task.checkCancellation()
        guard try launchState().id == edit.review.householdID else { throw CountError.stale }
        let prepared = try PreparedObservation(edit, photo: photo, files: files, context: context)
        try savePreparedObservation(prepared, files: files)
    }

    func savePreparedObservation(_ request: PreparedObservation, files: CaptureBlobStore) throws {
        let edit = request.edit
        let review = edit.review
        let media = request.media
        do {
            try withPhotoReservation(media, files: files) { db in
                guard try Self.launchState(db).id == review.householdID,
                    let board = try Self.readBoard(id: review.moveID, db: db)
                else { throw CountError.stale }
                try review.check(on: board)
            } save: {
                try commitLocalMedia(media.photo, related: [], observation: (edit, request.context),
                                     pendingPhoto: (media,files))
            }
        } catch GuidedIssue.missingKey, GuidedIssue.keyConflict, GuidedIssue.frame {
            throw PhotoReviewError.locked
        } catch is GuidedIssue {
            throw CountError.stale
        }
    }

    private func savePreparedCarton(_ edit: BoxContentsEdit, prepared: GuidedMedia,
                                    files: CaptureBlobStore, context: CommandContext) throws {
        try withPhotoReservation(prepared, files: files) { db in
            guard try Self.launchState(db).id == edit.householdID,
                  let board = try Self.readBoard(id: edit.moveID, db: db), board.move.householdId == edit.householdID
            else { throw BoxReviewError.stale }
            try edit.session.validate(board, selection: edit.choices)
        } save: {
            try commitLocalMedia(prepared.photo, related: [], observation: nil, contents: (edit, context),
                                 pendingPhoto: (prepared, files))
        }
    }

    /// Reserve in a separate, durable transaction. Only the writer that
    /// claimed this filename can request recovery after cancellation.
    func withPhotoReservation(_ prepared: GuidedMedia, files: CaptureBlobStore,
                                       validate: (Database) throws -> Void, save: () throws -> Void) throws {
        try Task.checkCancellation()
        try dbQueue.write { db in
            try validate(db)
            try GuidedFile(prepared).reserve(in: files, db: db)
        }
        do {
            try Task.checkCancellation()
            try save()
        } catch {
            try? dbQueue.write { db in
                try GuidedFile.recover(only: [prepared.id.uuidString], files: files, db: db)
            }
            throw error
        }
    }

    /// Revalidate the photographed or typed selection in the same write
    /// that appends the complete reviewed membership and any new label.
    public func saveBoxContents(_ edit: BoxContentsEdit, media: EventEnvelope? = nil, context: CommandContext) throws {
        // A frame attributed to recognition must come from the checked
        // bytes and session in confirmCarton.
        guard edit.frameID == nil else { throw BoxReviewError.photo }
        if let media {
            guard case .captureAdded(let photo) = media.event,
                  media.householdId == edit.householdID, photo.moveId == edit.moveID,
                  photo.homeId == edit.session.box.homeId, photo.roomId == edit.session.box.roomId,
                  photo.custodyPoint == .other else { throw BoxReviewError.photo }
            try commitLocalMedia(media, related: [], observation: nil, contents: (edit, context))
        } else {
            try withBoxWrite(moveID: edit.moveID, householdID: edit.householdID) { board, db in
                try Self.applyContents(edit.events(on: board, context: context), db: db)
                try Self.verifyContents(edit, photoID: nil, db: db)
                try Self.saveChecks(edit, context: context, db: db)
                try Task.checkCancellation()
            }
        }
    }

    private func commitLocalMedia(_ first: EventEnvelope, related: [EventEnvelope],
                                  observation: (ConditionEdit, CommandContext)?,
                                  contents: (BoxContentsEdit, CommandContext)? = nil,
                                  pendingPhoto: (GuidedMedia, CaptureBlobStore)? = nil,
                                  documentAttempt: DocumentImportAttempt? = nil,
                                  destination: SharedDestination? = nil,
                                  pendingPDF: PreparedPDF? = nil) throws {
        try dbQueue.write { db in
            let household = first.householdId.uuidString
            let key = first.streamId.uuidString
            guard try WipedHouseholdRow.fetchOne(db, key: household) == nil,
                  try !Self.streamHasTombstone(streamId: first.streamId, db: db) else { throw MoveInputError.reference }
            switch first.event {
            case .captureAdded(let value):
                guard first.streamType == .capture, value.captureId == first.streamId,
                      let room = try RoomRow.fetchOne(db, key: value.roomId.uuidString),
                      room.householdId == household, room.homeId == value.homeId.uuidString else { throw MoveInputError.reference }
                if let id = value.moveId {
                    guard let move = try MoveRow.fetchOne(db, key: id.uuidString), move.householdId == household,
                          [move.originHomeId, move.destinationHomeId].contains(room.homeId) else { throw MoveInputError.reference }
                }
                if let (edit, _) = observation {
                    guard contents == nil, related.isEmpty,
                          first.householdId == edit.review.householdID, value.moveId == edit.review.moveID,
                          value.homeId == edit.review.originID, value.roomId == edit.review.line.roomId,
                          value.custodyPoint == edit.status.point, [.camera, .photoLibrary].contains(value.source),
                          [.jpeg, .heic].contains(value.mediaType),
                          try EventRow.fetchOne(db, key: first.id.uuidString) == nil,
                          try CaptureRow.fetchOne(db, key: key) == nil,
                          try BlobRow.fetchOne(db, key: key) == nil else { throw CountError.stale }
                }
                try Self.appendCommand(first, db: db)
                guard let saved = try CaptureRow.fetchOne(db, key: key),
                      saved.householdId == household, saved.sha256 == value.sha256,
                      saved.roomId == room.id, saved.moveId == value.moveId?.uuidString else { throw MoveInputError.reference }
                if let blob = try BlobRow.fetchOne(db, key: key) {
                    guard blob.householdId == household, blob.state != BlobSyncState.pendingDeletion.rawValue else {
                        throw MoveInputError.reference
                    }
                } else {
                    try BlobRow(captureId: key, householdId: household,
                        state: BlobSyncState.pendingUpload.rawValue, quotaExceeded: false, missingFile: false,
                        byteCount: saved.byteCount, createdAt: Date()).insert(db)
                }
                let attached: [EventEnvelope]
                if let (edit, context) = observation {
                    attached = try Self.reviewedEvents(edit, captureID: value.captureId, context: context, db: db)
                } else if let (edit, context) = contents {
                    guard try Self.launchState(db).id == edit.householdID, related.isEmpty,
                          let board = try Self.readBoard(id: edit.moveID, db: db),
                          board.move.householdId == edit.householdID else { throw BoxReviewError.stale }
                    attached = try edit.events(on: board, captureID: value.captureId, context: context)
                } else {
                    attached = related
                }
                for next in attached {
                    guard next.householdId == first.householdId, [.moveEntry, .box].contains(next.streamType),
                          try !Self.streamHasTombstone(streamId: next.streamId, db: db) else { throw MoveInputError.reference }
                    switch next.event {
                    case .moveConditionRecorded(let report):
                        guard report.captureId == value.captureId, report.moveId == value.moveId else { throw MoveInputError.reference }
                    case .boxContentsRecorded(let contents):
                        guard contents.captureId == value.captureId, contents.boxId == next.streamId,
                              value.custodyPoint == .other,
                              let box = try BoxRow.fetchOne(db, key: next.streamId.uuidString),
                              box.householdId == household, box.roomId == room.id else { throw MoveInputError.reference }
                    case .boxCorrected(let correction):
                        guard correction.boxId == next.streamId, [.contentsSummary, .fragile].contains(correction.field) else {
                            throw MoveInputError.reference
                        }
                    case .boxCustodyRecorded: break
                    default: throw MoveInputError.reference
                    }
                    let checked = next.streamType == .box ? try ItemCleanup.reviewedBoxEvent(next, db: db) : next
                    try Self.appendCommand(checked, db: db)
                    guard try EventRow.fetchOne(db, key: next.id.uuidString)?.streamId == next.streamId.uuidString else {
                        throw MoveInputError.reference
                    }
                }
                if let (edit, _) = observation {
                    try Self.verifyObservation(edit, attached, db: db)
                }
                if let (edit, context) = contents {
                    try Self.verifyContents(edit, photoID: value.captureId, db: db)
                    try Self.saveChecks(edit, context: context, db: db)
                    try Task.checkCancellation()
                    if pendingPhoto != nil && (value.source != .camera || value.custodyPoint != .other) {
                        throw BoxReviewError.photo
                    }
                }
                if let (photo, files) = pendingPhoto {
                    try Task.checkCancellation()
                    guard photo.photo == first, photo.id == value.captureId, photo.sampleTime == value.takenAt
                    else { throw GuidedIssue.changed }
                    try GuidedFile(photo).publish(photo, files: files, db: db)
                    try Task.checkCancellation()
                }
            case .documentReceived(let value):
                guard first.streamType == .document, value.documentId == first.streamId,
                      related.isEmpty || (value.channel == .paperCopy && related.count == 1),
                      try MoveRow.fetchOne(db, key: value.moveId.uuidString)?.householdId == household else {
                    throw MoveInputError.reference
                }
                if let destination {
                    let live = try Self.helperBoard(value.moveId, first.householdId, db)
                    guard destination.matches(live) else { throw MoveInputError.reference }
                }
                if let documentAttempt {
                    let another = try DocumentRow
                        .filter(Column("moveId") == value.moveId.uuidString)
                        .filter(Column("householdId") == household)
                        .filter(Column("sha256") == value.sha256)
                        .fetchCount(db)
                    guard another == 0 else { throw MoveInputError.reference }
                    try documentAttempt.finish(db)
                }
                try Self.appendCommand(first, db: db)
                guard let saved = try DocumentRow.fetchOne(db, key: key), saved.householdId == household,
                      saved.moveId == value.moveId.uuidString, saved.sha256 == value.sha256 else { throw MoveInputError.reference }
                if let classification = related.first {
                    guard classification.householdId == first.householdId, classification.streamType == .document,
                          classification.streamId == first.streamId, classification.actor.kind == .user,
                          case .documentClassified(let kind) = classification.event,
                          kind.documentId == first.streamId, kind.confidence == 1.0 else { throw MoveInputError.reference }
                    try Self.appendOne(classification, db: db)
                    guard try EventRow.fetchOne(db, key: classification.id.uuidString)?.streamId == key else {
                        throw MoveInputError.reference
                    }
                }
                if let blob = try DocumentBlobRow.fetchOne(db, key: key) {
                    guard blob.householdId == household, blob.state != DocumentBlobSyncState.pendingDeletion.rawValue else {
                        throw MoveInputError.reference
                    }
                } else {
                    try DocumentBlobRow(documentId: key, householdId: household,
                        state: DocumentBlobSyncState.pendingUpload.rawValue, quotaExceeded: false, missingFile: false,
                        byteCount: saved.byteCount, createdAt: Date()).insert(db)
                }
                if let pendingPDF { try PreparedPDFRow(pendingPDF).publish(pendingPDF, db: db) }
            default: throw MoveInputError.invalid
            }
        }
    }

    static func appendOne(_ incoming: EventEnvelope, db: Database) throws {
        var cascade = ItemCleanup.Cascade()
        try appendOne(incoming, db: db, cascade: &cascade)
        while let child = cascade.next() {
            try appendOne(child, db: db, cascade: &cascade)
        }
    }

    private static func appendOne(_ incoming: EventEnvelope, db: Database,
                                  cascade: inout ItemCleanup.Cascade) throws {
        let envelope: EventEnvelope
        switch incoming.event {
        case .moveMailReviewed(let record):
            // Individual questions are absent from this contract. A mail
            // check is never eligible for inclusion in mover evidence.
            guard incoming.streamType == .moveEntry, record.hasValidSteps,
                  !record.previousIds.contains(incoming.streamId) else { return }
            envelope = incoming.custodyLink == nil ? incoming : incoming.withoutCustodyLink
        case .moveSeparateRecorded(let record):
            // A household arrival is private history, outside the mover evidence sequence.
            guard incoming.streamType == .moveEntry, (try? record.validate()) != nil,
                  incoming.streamId != record.pickupId, !record.previousIds.contains(incoming.streamId)
            else { return }
            envelope = incoming.custodyLink == nil ? incoming : incoming.withoutCustodyLink
        case .moveRentalRecorded(let record):
            // Validate on every device, including late downloads. A personal
            // walkthrough has no place in the mover's chain of custody.
            guard incoming.streamType == .moveEntry, record.type == "move.rental_recorded",
                  record.walk.issue == nil else { return }
            envelope = incoming.custodyLink == nil ? incoming : incoming.withoutCustodyLink
        case .moveErased, .subjectDeleted, .captureDeleted:
            envelope = incoming.custodyLink == nil ? incoming : incoming.withoutCustodyLink
        default: envelope = incoming
        }
        guard try ItemCleanup.validTarget(envelope, db: db) else { return }
        if var existing = try EventRow.fetchOne(db, key: envelope.id.uuidString) {
            guard existing.householdId == envelope.householdId.uuidString, existing.streamId == envelope.streamId.uuidString,
                  existing.streamType == envelope.streamType.rawValue else { return }
            if existing.recordedAt == nil, let recordedAt = envelope.recordedAt {
                existing.recordedAt = recordedAt
                existing.envelopeJSON = try HomerJSON.encoder.encode(existing.decodeEnvelope().withRecordedAt(recordedAt))
                existing.syncState = SyncRecordState.synced.rawValue
                try existing.update(db)
            }
            return
        }

        // Fix round 2 (N1, security re-review): a household this device has already wiped
        // (`wipeLocalHouseholdCompletely`) never gets anything appended for it again - closes
        // the window where a task still in flight when the owner switches households (quote
        // extraction, classification, vendor verification, "Find items") appends its result for
        // the *just-wiped* household after the wipe's own snapshot of its rows was taken,
        // regardless of timing. This is the one place every local write - this device's own
        // commands and a sync download alike - passes through, so checking only here (not just
        // before the wipe runs) closes it for every caller at once.
        guard try WipedHouseholdRow.fetchOne(db, key: envelope.householdId.uuidString) == nil else { return }

        // Includes a disconnected phone's late additions. Never base this
        // decision on date order or on the UI's current selection.
        if try MoveCleanup.intercept(envelope, db: db) { return }

        // A late correction or observation contains private content too.
        // Request its removal in case it came from a disconnected device.
        if [.capture, .document, .box].contains(envelope.streamType),
           envelope.event.tombstonedCaptureId == nil, envelope.event.tombstonedDocumentId == nil,
           envelope.event.tombstonedBoxId == nil, try streamHasTombstone(streamId: envelope.streamId, db: db) {
            try ItemCleanup.queue(envelope, db: db)
            return
        }

        if envelope.streamType == .item {
            if case .subjectDeleted = envelope.event {
                // Process a second device's tombstone even when the subject is gone.
            } else if try streamHasTombstone(streamId: envelope.streamId, db: db) {
                try ItemCleanup.queue(envelope, db: db)
                return
            }
        }
        if case .quoteAnalyzed = envelope.event,
           try ItemCleanup.staleAnalysis(envelope, removed: ItemCleanup.removedIDs(envelope.householdId, db: db)) {
            try ItemCleanup.queue(envelope, db: db)
            return
        }

        // A move entry has a single content event in its own stream. A tombstone
        // may arrive first. A malformed deletion must never purge another type of stream.
        if envelope.streamType == .moveEntry {
            if case .subjectDeleted(let tombstone) = envelope.event {
                guard tombstone.subjectType == .moveEntry, tombstone.subjectId == envelope.streamId else { return }
                let rows = try EventRow
                    .filter(EventRow.Columns.householdId == envelope.householdId.uuidString)
                    .filter(EventRow.Columns.streamId == envelope.streamId.uuidString)
                    .filter(EventRow.Columns.streamType == StreamType.moveEntry.rawValue)
                    .filter(EventRow.Columns.type != "subject.deleted")
                    .fetchAll(db)
                for row in rows {
                    try PendingEventDeletionRow(eventId: row.id, subjectId: row.streamId, createdAt: Date(), householdId: row.householdId).save(db)
                    try row.delete(db)
                }
            } else if try streamHasTombstone(streamId: envelope.streamId, db: db) {
                try ItemCleanup.queue(envelope, db: db)
                return
            } else if let parent = try ItemCleanup.parentDeletion(envelope, db: db) {
                try ItemCleanup.queue(envelope, db: db)
                try appendOne(envelope.removingChild(of: parent), db: db)
                return
            }
        }

        try EventRow(envelope: envelope).insert(db)
        try CustodyStorage.index(envelope, db: db)

        if case .subjectDeleted(let value) = envelope.event {
            switch value.subjectType {
            case .item, .moveEntry, .box:
                try ItemCleanup.requireTombstone(envelope, db: db)
                if value.subjectType == .item { try ItemCleanup.removeItem(envelope, db: db) }
                try cascade.follow(envelope, db: db)
            default: break
            }
        }
        if envelope.streamType == .box {
            switch envelope.event {
            case .boxAdded, .boxCorrected, .boxContentsRecorded:
                let removed = try ItemCleanup.removedIDs(envelope.householdId, db: db)
                if try ItemCleanup.cleanBox(envelope.streamId, removed: removed, db: db) { return }
            default: break
            }
        }

        // A one-time physical side effect (ADR-0007), not projection maintenance: the moment this
        // device first sees *either* tombstone shape for a capture - whether it authored it or
        // just received it via sync, and regardless of which one arrives first - the capture's
        // original content is purged and its blob is queued for remote deletion. Checking both
        // shapes (not just `captureDeleted`) is what Fix round 1 item 7 means by "whatever the
        // arrival order": a fetch batch can legally deliver `subject.deleted` before
        // `capture.deleted` even though its `hlc` always sorts after it.
        if let captureId = envelope.event.tombstonedCaptureId {
            try purgeCaptureContent(captureId: captureId, db: db)
            try markBlobPendingDeletion(captureId: captureId, householdId: envelope.householdId, db: db)
        }

        // Same one-time physical side effect for a document's blob, plus (fix round 1, M2,
        // security review - a reversal of the original "no event purge" design: a document's
        // classification, extraction and review events all carry verbatim document content, so
        // ADR-0007's full privacy-deletion promise applies to them exactly as it does to a
        // capture's own content) the rest of its stream and its local proposals/attempt rows.
        if let documentId = envelope.event.tombstonedDocumentId {
            try markDocumentBlobPendingDeletion(documentId: documentId, householdId: envelope.householdId, db: db)
            try purgeDocumentStreamContentEvents(documentId: documentId, tombstoneEventId: envelope.id, db: db)
            try purgeDocumentProposalsAndAttempts(documentId: documentId, db: db)
        }

        // A box has no blob of its own (any contents photo is a separate capture subject,
        // deleted independently), so this is just the document purge's own "every other event on
        // this subject's stream" half, with no blob step (docs/briefs/
        // phase-2d-diy-and-container-moves.md part 2d-2 "Deletion is covered with a tombstone,
        // like other subjects").
        if let boxId = envelope.event.tombstonedBoxId {
            try purgeBoxStreamContentEvents(boxId: boxId, tombstoneEventId: envelope.id, db: db)
        }

        let siblings = try EventOrderingKey.fetchAll(
            db,
            sql: "SELECT id, hlc, deviceId FROM \(EventRow.databaseTableName) WHERE streamId = ?",
            arguments: [envelope.streamId.uuidString],
        )
        let sortsLast = siblings.allSatisfy { sibling in
            sibling.id == envelope.id.uuidString
                || EventOrder.isOrderedBefore(
                    hlc: sibling.hlc, deviceId: sibling.deviceId, id: sibling.id,
                    hlc: envelope.hlc, deviceId: envelope.deviceId.uuidString, id: envelope.id.uuidString,
                )
        }

        if sortsLast {
            try applyIncrementally(envelope, db: db)
        } else {
            try rebuildStream(streamType: envelope.streamType, streamId: envelope.streamId, db: db)
        }
        // A remote receipt can win while a local reader is still open.
        // Only finish() clears importByteCount in a successful local
        // transaction. Do not inherit a failed reader's analysis history.
        if case .documentReceived = envelope.event,
           let pending = try DocumentProcessingAttemptRow.fetchOne(db, key: envelope.streamId.uuidString),
           pending.importByteCount != nil, pending.householdId == envelope.householdId.uuidString,
           try DocumentRow.fetchOne(db, key: envelope.streamId.uuidString) != nil {
            try pending.delete(db)
        }
    }

    private static func applyIncrementally(_ envelope: EventEnvelope, db: Database) throws {
        switch envelope.streamType {
        case .household:
            let currentHousehold = try HouseholdRow.fetchOne(db, key: envelope.streamId.uuidString)?.toProjection()
            if let household = HouseholdProjector.reduce(currentHousehold, applying: envelope) {
                try HouseholdRow(projection: household).save(db)
            }
            if case .homeAdded = envelope.event {
                let homes = HomeProjector.reduce([:], applying: envelope)
                for home in homes.values {
                    try HomeRow(projection: home).save(db)
                }
            }
            // Phase 2b (docs/briefs/phase-2b-make-everything-fit.md): `home.size_set` updates an
            // *existing* home's row - unlike `homeAdded` above, folding from an empty dictionary
            // would find nothing to update, so this seeds the fold with the home's current row
            // first (`HomeProjector.reduce`'s own guard returns the state unchanged when the home
            // isn't in it yet).
            let changedHome: UUID? = switch envelope.event {
            case .homeSizeSet(let payload): payload.homeId
            case .homeAddressSet(let payload): payload.homeId
            default: nil
            }
            if let changedHome {
                if let currentHome = try HomeRow.fetchOne(db, key: changedHome.uuidString)?.toProjection() {
                    let updated = HomeProjector.reduce([changedHome: currentHome], applying: envelope)
                    if let home = updated[changedHome] {
                        try HomeRow(projection: home).save(db)
                    }
                }
            }
            if case .roomAdded = envelope.event {
                let rooms = RoomProjector.reduce([:], applying: envelope)
                for room in rooms.values {
                    try RoomRow(projection: room).save(db)
                }
            }
        case .move:
            let currentMove = try MoveRow.fetchOne(db, key: envelope.streamId.uuidString)?.toProjection()
            if let move = MoveProjector.reduce(currentMove, applying: envelope) {
                try MoveRow(projection: move).save(db)
            }
        case .capture:
            let currentCapture = try CaptureRow.fetchOne(db, key: envelope.streamId.uuidString)?.toProjection()
            let next = CaptureProjector.reduce(currentCapture, applying: envelope)
            if let next {
                try CaptureRow(projection: next).save(db)
            } else {
                try CaptureRow.deleteOne(db, key: envelope.streamId.uuidString)
            }
        case .document:
            let currentDocument = try DocumentRow.fetchOne(db, key: envelope.streamId.uuidString)?.toProjection()
            if let next = DocumentProjector.reduce(currentDocument, applying: envelope) {
                try DocumentRow(projection: next).save(db)
            } else {
                // `DocumentProjector.reduce` returns `nil` once a document's `subject.deleted`
                // tombstone lands - mirroring the `.capture` case just above, the row must
                // actually be removed, not merely left un-updated.
                try DocumentRow.deleteOne(db, key: envelope.streamId.uuidString)
            }
        case .item:
            let currentItem = try ItemRow.fetchOne(db, key: envelope.streamId.uuidString)?.toProjection()
            if let next = ItemProjector.reduce(currentItem, applying: envelope) {
                try ItemRow(projection: next).save(db)
            } else {
                try ItemRow.deleteOne(db, key: envelope.streamId.uuidString)
            }
        case .box:
            let currentBox = try BoxRow.fetchOne(db, key: envelope.streamId.uuidString)?.toProjection()
            if let next = BoxProjector.reduce(currentBox, applying: envelope) {
                try BoxRow(projection: next).save(db)
            } else {
                // `BoxProjector.reduce` returns `nil` once a box's `subject.deleted` tombstone
                // lands - mirroring the `.capture`/`.document` cases above, the row must actually
                // be removed, not merely left un-updated.
                try BoxRow.deleteOne(db, key: envelope.streamId.uuidString)
            }
        case .moveEntry, .claim, .unrecognized:
            break  // not projected in Phase 1a/1b/1c/1c-review
        }
    }

    static func rebuildStream(streamType: StreamType, streamId: UUID, db: Database) throws {
        let rows = try EventRow
            .filter(EventRow.Columns.streamId == streamId.uuidString)
            .fetchAll(db)
        let envelopes = try EventOrder.sorted(rows.map { try $0.decodeEnvelope() })

        switch streamType {
        case .household:
            var state = HouseholdStreamProjector.State()
            for envelope in envelopes {
                state = HouseholdStreamProjector.reduce(state, applying: envelope)
            }
            try HouseholdRow.deleteOne(db, key: streamId.uuidString)
            if let household = state.household {
                try HouseholdRow(projection: household).save(db)
            }
            try HomeRow.filter(HomeRow.Columns.householdId == streamId.uuidString).deleteAll(db)
            for home in state.homesById.values {
                try HomeRow(projection: home).save(db)
            }
            try RoomRow.filter(RoomRow.Columns.householdId == streamId.uuidString).deleteAll(db)
            for room in state.roomsById.values {
                try RoomRow(projection: room).save(db)
            }
        case .move:
            var move: MoveProjection?
            for envelope in envelopes {
                move = MoveProjector.reduce(move, applying: envelope)
            }
            try MoveRow.deleteOne(db, key: streamId.uuidString)
            if let move {
                try MoveRow(projection: move).save(db)
            }
        case .capture:
            var capture: CaptureProjection?
            for envelope in envelopes {
                capture = CaptureProjector.reduce(capture, applying: envelope)
            }
            try CaptureRow.deleteOne(db, key: streamId.uuidString)
            if let capture {
                try CaptureRow(projection: capture).save(db)
            }
        case .document:
            var document: DocumentProjection?
            for envelope in envelopes {
                document = DocumentProjector.reduce(document, applying: envelope)
            }
            try DocumentRow.deleteOne(db, key: streamId.uuidString)
            if let document {
                try DocumentRow(projection: document).save(db)
            }
        case .item:
            var item: ItemProjection?
            for envelope in envelopes {
                item = ItemProjector.reduce(item, applying: envelope)
            }
            try ItemRow.deleteOne(db, key: streamId.uuidString)
            if let item {
                try ItemRow(projection: item).save(db)
            }
        case .box:
            var box: BoxProjection?
            for envelope in envelopes {
                box = BoxProjector.reduce(box, applying: envelope)
            }
            try BoxRow.deleteOne(db, key: streamId.uuidString)
            if let box {
                let removed = try ItemCleanup.removedIDs(box.householdId, db: db)
                try BoxRow(projection: box.excludingRemovedItems(removed)).save(db)
            }
        case .moveEntry, .claim, .unrecognized:
            break
        }
    }

    /// Remove observations as well. Even a link with no text can reveal
    /// when a particular item was photographed. Keep both deletion markers.
    private static func purgeCaptureContent(captureId: UUID, db: Database) throws {
        let rows = try EventRow.filter(EventRow.Columns.streamId == captureId.uuidString)
            .filter(!["capture.deleted", "subject.deleted"].contains(EventRow.Columns.type)).fetchAll(db)
        for row in rows {
            try PendingEventDeletionRow(eventId: row.id, subjectId: row.streamId, createdAt: Date(), householdId: row.householdId).save(db)
            try row.delete(db)
        }
    }

    /// The one-time physical side effect of first seeing a document's `subject.deleted`
    /// tombstone (fix round 1, M2, security review; docs/briefs/testflight-document-sync-and-
    /// household-setup.md "deleting a document removes that subject's events... leaving only
    /// the content-free subject.deleted tombstone"): removes every *other* event already on this
    /// document's own stream - `document.received`, `document.classified`, `quote.extracted`,
    /// `quote.fact_confirmed`/`quote.fact_corrected`, `vendor.verified`, `quote.analyzed`,
    /// whichever of those this document happens to have - and queues each for a remote delete
    /// request. Preserve the tombstone itself.
    private static func purgeDocumentStreamContentEvents(documentId: UUID, tombstoneEventId: UUID, db: Database) throws {
        let rows = try EventRow.filter(EventRow.Columns.streamId == documentId.uuidString).fetchAll(db)
        for row in rows where row.id != tombstoneEventId.uuidString {
            try PendingEventDeletionRow(eventId: row.id, subjectId: documentId.uuidString, createdAt: Date(), householdId: row.householdId).save(db)
            try row.delete(db)
        }
    }

    /// The one-time physical side effect of first seeing a box's `subject.deleted` tombstone
    /// (docs/briefs/phase-2d-diy-and-container-moves.md part 2d-2 "Deletion is covered with a
    /// tombstone, like other subjects"): removes every *other* event already on this box's own
    /// stream - `box.added`, any `box.corrected`/`box.custody_recorded` - and queues each for a
    /// remote delete request, exactly like `purgeDocumentStreamContentEvents` does for a
    /// document, minus the blob step (a box has no blob of its own).
    private static func purgeBoxStreamContentEvents(boxId: UUID, tombstoneEventId: UUID, db: Database) throws {
        let rows = try EventRow.filter(EventRow.Columns.streamId == boxId.uuidString).fetchAll(db)
        for row in rows where row.id != tombstoneEventId.uuidString {
            try PendingEventDeletionRow(eventId: row.id, subjectId: boxId.uuidString, createdAt: Date(), householdId: row.householdId).save(db)
            try row.delete(db)
        }
    }

    /// Fix round 1, M2: a document's Proposal (model classify/extract output - candidates,
    /// review reasons, the arithmetic-inconsistency check) and its
    /// `DocumentProcessingAttemptRow` (`lastError` can quote extraction failures) both carry the
    /// document's own content, local-only bookkeeping that the event purge above doesn't reach -
    /// deleted the same one-time way, alongside it.
    static func purgeDocumentProposalsAndAttempts(documentId: UUID, db: Database) throws {
        try db.execute(sql: "DELETE FROM documentNetworkPermission WHERE documentId = ?", arguments: [documentId.uuidString])
        try ProposalRow.filter(ProposalRow.Columns.documentId == documentId.uuidString).deleteAll(db)
        try DocumentProcessingAttemptRow.deleteOne(db, key: documentId.uuidString)
    }

    /// Idempotent - called once per tombstone event `appendOne` newly processes, and a capture
    /// can have up to two (`capture.deleted` and `subject.deleted`), in either order (item 7).
    /// Whichever runs first inserts or updates the row to `pendingDeletion`; the second finds it
    /// already there and updates it again, harmlessly.
    static func markBlobPendingDeletion(captureId: UUID, householdId: UUID, db: Database) throws {
        if var existing = try BlobRow.fetchOne(db, key: captureId.uuidString) {
            existing.state = BlobSyncState.pendingDeletion.rawValue
            try existing.update(db)
        } else {
            try BlobRow(
                captureId: captureId.uuidString, householdId: householdId.uuidString,
                state: BlobSyncState.pendingDeletion.rawValue, quotaExceeded: false, missingFile: false,
                byteCount: 0, createdAt: Date(),
            ).insert(db)
        }
    }

    /// `markBlobPendingDeletion`'s exact counterpart for a document's blob - idempotent the same
    /// way, for the same reason (a document's single tombstone event is only ever processed once
    /// in practice, but this stays safe to call twice regardless).
    static func markDocumentBlobPendingDeletion(documentId: UUID, householdId: UUID, db: Database) throws {
        if var existing = try DocumentBlobRow.fetchOne(db, key: documentId.uuidString) {
            existing.state = DocumentBlobSyncState.pendingDeletion.rawValue
            try existing.update(db)
        } else {
            try DocumentBlobRow(
                documentId: documentId.uuidString, householdId: householdId.uuidString,
                state: DocumentBlobSyncState.pendingDeletion.rawValue, quotaExceeded: false, missingFile: false,
                byteCount: 0, createdAt: Date(),
            ).insert(db)
        }
    }

    /// Streams with either tombstone event already present - what a late-arriving
    /// `capture.added` must be checked against (Fix round 1 item 7).
    static func streamHasTombstone(streamId: UUID, db: Database) throws -> Bool {
        try EventRow
            .filter(EventRow.Columns.streamId == streamId.uuidString)
            .filter(["capture.deleted", "subject.deleted"].contains(EventRow.Columns.type))
            .fetchCount(db) > 0
    }

    /// Files live outside the transaction. A rejected download or a
    /// colliding envelope ID must not authorize a filesystem deletion.
    func appliedDeletion(_ entry: EventEnvelope) throws -> Bool {
        guard entry.event.tombstonedCaptureId != nil || entry.event.tombstonedDocumentId != nil else { return false }
        return try dbQueue.read { db in
            guard let stored = try EventRow.fetchOne(db, key: entry.id.uuidString)?.decodeEnvelope() else { return false }
            return stored.streamType == entry.streamType && stored.streamId == entry.streamId
                && stored.householdId == entry.householdId && stored.event == entry.event
        }
    }

    // --- reads -------------------------------------------------------------------------------

    /// Read identity and permission in one snapshot. A broken or ambiguous
    /// household row cannot serve as evidence that this is a new installation.
    public func launchState() throws -> HouseholdLaunch {
        try dbQueue.read { db in try Self.launchState(db) }
    }

    static func launchState(_ db: Database) throws -> HouseholdLaunch {
        guard try retirement(db) == nil else { throw HouseholdLaunch.Failure.changed }
        let rows = try HouseholdRow.limit(2).fetchAll(db)
        guard let first = rows.first else { return .empty }
        guard rows.count == 1, let id = first.toProjection()?.id else { throw HouseholdLaunch.Failure.unclear }
        let local = try HouseholdLocalOnlyRow.fetchOne(db, key: first.id) != nil
        return local ? .localOnly(id) : .established(id)
    }

    public func household() throws -> HouseholdProjection? {
        try dbQueue.read { db in try HouseholdRow.fetchOne(db)?.toProjection() }
    }

    public func homes() throws -> [HomeProjection] {
        try dbQueue.read { db in try HomeRow.fetchAll(db).compactMap { try $0.toProjection() } }
    }

    public func move(id: UUID) throws -> MoveProjection? {
        try dbQueue.read { db in try MoveRow.fetchOne(db, key: id.uuidString)?.toProjection() }
    }

    public func moves() throws -> [MoveProjection] {
        try dbQueue.read { db in try MoveRow.fetchAll(db).compactMap { try $0.toProjection() } }
    }

    /// Every envelope not yet confirmed saved by a sync transport (`recordedAt == nil`), in
    /// `EventOrder` - what `HouseholdSyncer` uploads next.
    public func pendingEnvelopes() throws -> [EventEnvelope] {
        try dbQueue.read { db in
            let rows = try EventRow
                .filter(EventRow.Columns.recordedAt == nil)
                .fetchAll(db)
            return EventOrder.sorted(try rows.map { try $0.decodeEnvelope() })
        }
    }

    // A delayed CloudKit request must read the live record, not the
    // snapshot that happened to exist when the request was enqueued.
    func eventForUpload(_ id: UUID, in household: UUID) throws -> EventEnvelope? {
        try dbQueue.read { db in
            guard let record = try EventRow.fetchOne(db, key: id.uuidString),
                  record.recordedAt == nil, record.householdId == household.uuidString else { return nil }
            let entry = try record.decodeEnvelope()
            guard entry.id == id, entry.householdId == household else { return nil }
            return entry
        }
    }

    /// An upload row on its own is never evidence that a household still
    /// owns this file. Replay or removal may have retired its source.
    func pendingDescriptor(_ id: UUID, in household: UUID, document: Bool) throws -> BlobDescriptor? {
        try dbQueue.read { db in
            let owner = household.uuidString, key = id.uuidString
            guard try Self.launchState(db) == .established(household),
                  try WipedHouseholdRow.fetchOne(db, key: owner) == nil,
                  try !Self.streamHasTombstone(streamId: id, db: db) else { return nil }
            if document {
                guard let file = try DocumentBlobRow.fetchOne(db, key: key), file.householdId == owner,
                      file.state == DocumentBlobSyncState.pendingUpload.rawValue,
                      let paper = try DocumentRow.fetchOne(db, key: key)?.toProjection(),
                      paper.householdId == household, file.byteCount == paper.byteCount,
                      try MoveRow.fetchOne(db, key: paper.moveId.uuidString)?.householdId == owner else { return nil }
                return BlobDescriptor(paper)
            }
            guard let file = try BlobRow.fetchOne(db, key: key), file.householdId == owner,
                  file.state == BlobSyncState.pendingUpload.rawValue,
                  let photo = try CaptureRow.fetchOne(db, key: key)?.toProjection(),
                  [.heic, .jpeg, .roomplanSummary].contains(photo.mediaType),
                  photo.householdId == household, file.byteCount == photo.byteCount,
                  let room = try RoomRow.fetchOne(db, key: photo.roomId.uuidString),
                  room.householdId == owner, room.homeId == photo.homeId.uuidString else { return nil }
            if let moveID = photo.moveId {
                guard let move = try MoveRow.fetchOne(db, key: moveID.uuidString),
                      move.householdId == owner, [move.originHomeId, move.destinationHomeId].contains(room.homeId)
                else { return nil }
            }
            return BlobDescriptor(photo)
        }
    }

    func canUploadPhoto(_ id: UUID, in household: UUID) throws -> Bool {
        try pendingDescriptor(id, in: household, document: false)?.valid == true
    }

    func canUploadDocument(_ id: UUID, in household: UUID) throws -> Bool {
        try pendingDescriptor(id, in: household, document: true)?.valid == true
    }

    /// Ephemeral identifiers for a local sync warning. No new event,
    /// filename, digest or household metadata goes into the warning.
    private static func unreadableUploads(_ db: Database) throws -> Set<UUID> {
        guard case .established(let household) = try launchState(db) else { return [] }
        let owner = household.uuidString
        let photos = try BlobRow.filter(BlobRow.Columns.householdId == owner)
            .filter(BlobRow.Columns.state == BlobSyncState.pendingUpload.rawValue)
            .filter(BlobRow.Columns.missingFile == true).fetchAll(db).map(\.captureId)
        let papers = try DocumentBlobRow.filter(DocumentBlobRow.Columns.householdId == owner)
            .filter(DocumentBlobRow.Columns.state == DocumentBlobSyncState.pendingUpload.rawValue)
            .filter(DocumentBlobRow.Columns.missingFile == true).fetchAll(db).map(\.documentId)
        return Set((photos + papers).compactMap(UUID.init(uuidString:)))
    }

    public func uploadsNeedingReview() throws -> Set<UUID> {
        try dbQueue.read { try Self.unreadableUploads($0) }
    }

    public func observeUploadProblems() -> AsyncValueObservation<Set<UUID>> {
        ValueObservation.tracking { db in try Self.unreadableUploads(db) }
            .removeDuplicates().values(in: dbQueue)
    }

    /// Every envelope for a stream, in `EventOrder`. Mainly for tests and debugging; the app
    /// reads projections, not raw events.
    public func envelopes(streamId: UUID) throws -> [EventEnvelope] {
        try dbQueue.read { db in
            let rows = try EventRow
                .filter(EventRow.Columns.streamId == streamId.uuidString)
                .fetchAll(db)
            return EventOrder.sorted(try rows.map { try $0.decodeEnvelope() })
        }
    }

    public func eventCount() throws -> Int {
        try dbQueue.read { db in try EventRow.fetchCount(db) }
    }

    public func rooms(homeId: UUID) throws -> [RoomProjection] {
        try dbQueue.read { db in
            try RoomRow.filter(RoomRow.Columns.homeId == homeId.uuidString).fetchAll(db).compactMap { $0.toProjection() }
        }
    }

    public func capture(id: UUID) throws -> CaptureProjection? {
        try dbQueue.read { db in try CaptureRow.fetchOne(db, key: id.uuidString)?.toProjection() }
    }

    public func captures(roomId: UUID) throws -> [CaptureProjection] {
        try dbQueue.read { db in
            try CaptureRow.filter(CaptureRow.Columns.roomId == roomId.uuidString).fetchAll(db).compactMap { $0.toProjection() }
        }
    }

    /// Every live capture, across every room - what `HouseholdSyncer` checks against local blob
    /// files to find ones still needing a download.
    public func allCaptures() throws -> [CaptureProjection] {
        try dbQueue.read { db in try CaptureRow.fetchAll(db).compactMap { $0.toProjection() } }
    }

    /// Fix round 1 item L1 (security review): the committed plaintext size for a live capture,
    /// if this device knows it at all - `BlobSizeLimit.maxCiphertextBytes`'s "known" case for the
    /// capture asset size check, cheaper than scanning `allCaptures()` per record.
    public func captureByteCount(captureId: UUID) throws -> Int? {
        try dbQueue.read { db in try CaptureRow.fetchOne(db, key: captureId.uuidString)?.byteCount }
    }

    // --- boxes (docs/briefs/phase-2d-diy-and-container-moves.md part 2d-2) --------------------

    public func boxes(roomId: UUID) throws -> [BoxProjection] {
        try dbQueue.read { db in
            try BoxRow.filter(BoxRow.Columns.roomId == roomId.uuidString).fetchAll(db).compactMap { $0.toProjection() }
        }
    }

    /// Every box in a home, across every room - what the box manifest and the crew briefing both
    /// read from, the same "whole home" scope `items(homeId:)` gives its own callers.
    public func boxes(homeId: UUID) throws -> [BoxProjection] {
        try dbQueue.read { db in
            try BoxRow.filter(BoxRow.Columns.homeId == homeId.uuidString).fetchAll(db).compactMap { $0.toProjection() }
        }
    }

    public func box(id: UUID) throws -> BoxProjection? {
        try dbQueue.read { db in try BoxRow.fetchOne(db, key: id.uuidString)?.toProjection() }
    }

    public func observeBoxes(homeId: UUID) -> AsyncValueObservation<[BoxProjection]> {
        ValueObservation
            .tracking { db in
                try BoxRow.filter(BoxRow.Columns.homeId == homeId.uuidString).fetchAll(db).compactMap { $0.toProjection() }
            }
            .values(in: dbQueue)
    }

    /// `BoxCommands.correctBox`, gated on an existence check no pure command can make without
    /// reading store state (phase 2d-2 fix round 1, finding 1): before this, `AppEnvironment.
    /// correctBox` built and committed a `box.corrected` event for *any* `boxId`, including one
    /// that was never added or was already deleted - `BoxProjector.applyCorrection`'s defensive
    /// "ignore rather than fabricate" guard meant the event just silently did nothing, with no
    /// error anywhere. This throws `.boxNotFound` instead, before the event is ever built, so a
    /// correction for a missing box is rejected rather than appended as a pointless orphan event.
    ///
    /// Also gathers `knownRoomIds` - this box's home's current rooms - for `BoxCommands.
    /// correctBox`'s own `field: .roomId` validation (finding 4): that command can't read storage
    /// itself, so this is the one place able to supply it. `field: .number`'s bound check needs
    /// no store state at all and is enforced entirely inside `BoxCommands.correctBox`; either
    /// validation failure propagates here unchanged as a `CommandError`.
    public func correctBox(
        householdId: UUID, boxId: UUID, field: BoxCorrectedField, value: String, previousValue: String?,
        context: CommandContext,
    ) throws -> EventEnvelope {
        guard let current = try box(id: boxId) else { throw BoxCommandError.boxNotFound }
        let knownRoomIds: Set<UUID> = field == .roomId ? Set(try rooms(homeId: current.homeId).map(\.id)) : []
        let envelope = try BoxCommands.correctBox(
            householdId: householdId, boxId: boxId, field: field, value: value, previousValue: previousValue,
            knownRoomIds: knownRoomIds, context: context,
        )
        return try dbQueue.write { db in
            let reviewed = try ItemCleanup.reviewedBoxEvent(envelope, db: db)
            try Self.appendOne(reviewed, db: db)
            return reviewed
        }
    }

    /// For replay fixtures that already have an event sequence.
    /// Interactive edits always go through saveBoxContents.
    func saveBoxReview(_ events: [EventEnvelope], expected: BoxProjection) throws {
        try dbQueue.write { db in
            guard try BoxRow.fetchOne(db, key: expected.id.uuidString)?.toProjection() == expected,
                  let first = events.first, case .boxContentsRecorded(let value) = first.event, value.captureId == nil
            else { throw MoveInputError.reference }
            for event in events {
                guard event.streamId == expected.id, event.householdId == expected.householdId else {
                    throw MoveInputError.reference
                }
                switch event.event {
                case .boxContentsRecorded, .boxCorrected, .boxCustodyRecorded: break
                default: throw MoveInputError.reference
                }
                let reviewed = try ItemCleanup.reviewedBoxEvent(event, db: db)
                try Self.appendCommand(reviewed, db: db)
            }
        }
    }

    /// `recordBoxCustody`'s own counterpart to `correctBox`'s finding-1 existence check: a custody
    /// point recorded for a `boxId` this device has no projection for (unknown, or already
    /// deleted) is rejected the same way, instead of silently committing a `box.custody_recorded`
    /// event `BoxProjector.reduce` would just as defensively ignore.
    public func recordBoxCustody(
        householdId: UUID, boxId: UUID, custodyPoint: BoxCustodyPoint, who: BoxCustodyRecordedWho, occurredAt: Date,
        context: CommandContext,
    ) throws -> EventEnvelope {
        let envelope = try BoxCommands.recordBoxCustody(
            householdId: householdId, boxId: boxId, custodyPoint: custodyPoint, who: who, occurredAt: occurredAt, context: context,
        )
        return try dbQueue.write { db in
            guard let live = try BoxRow.fetchOne(db, key: boxId.uuidString), live.householdId == householdId.uuidString
            else { throw BoxCommandError.boxNotFound }
            // This older scanner has no move parameter. A carton can be
            // shared by moves from one origin. Check every matching move.
            let moves = try String.fetchAll(db,
                sql: "SELECT id FROM moves WHERE householdId = ? AND originHomeId = ?",
                arguments: [live.householdId, live.homeId])
            for id in moves {
                guard let moveID = UUID(uuidString: id), let board = try Self.readBoard(id: moveID, db: db)
                    else { throw BoxCommandError.boxNotFound }
                if Reconciliation(board).lines.contains(where: { $0.subject == .box && $0.id == boxId && $0.reviewSeparate }) {
                    throw BoxHandoffError.held
                }
            }
            try Self.appendCommand(envelope, db: db)
            guard let saved = try EventRow.fetchOne(db, key: envelope.id.uuidString),
                  saved.householdId == live.householdId, saved.streamId == live.id,
                  saved.type == "box.custody_recorded" else { throw BoxCommandError.boxNotFound }
            return try saved.decodeEnvelope()
        }
    }

    // --- documents and proposals (docs/briefs/phase-1b-ios-quote-flow.md) ---------------------

    public func documents(moveId: UUID) throws -> [DocumentProjection] {
        try dbQueue.read { db in
            try DocumentRow.filter(DocumentRow.Columns.moveId == moveId.uuidString).fetchAll(db).compactMap { $0.toProjection() }
        }
    }

    public func document(id: UUID) throws -> DocumentProjection? {
        try dbQueue.read { db in try DocumentRow.fetchOne(db, key: id.uuidString)?.toProjection() }
    }

    /// Every live document, across every move - `allCaptures()`'s exact counterpart, what
    /// `HouseholdSyncer` checks against local blob files to find documents still needing a
    /// download (docs/briefs/testflight-document-sync-and-household-setup.md).
    public func allDocuments() throws -> [DocumentProjection] {
        try dbQueue.read { db in try DocumentRow.fetchAll(db).compactMap { $0.toProjection() } }
    }

    /// `captureByteCount`'s exact counterpart for a document - fix round 1 item L1.
    public func documentByteCount(documentId: UUID) throws -> Int? {
        try dbQueue.read { db in try DocumentRow.fetchOne(db, key: documentId.uuidString)?.byteCount }
    }

    // --- items and inventory proposals (docs/briefs/phase-1c-inventory-review.md) -------------

    /// The write has no network dependency. Prepare images off the UI
    /// actor and bind every storage change to the original room snapshot.
    @concurrent public func confirmGuided(_ review: GuidedReview, choosing preview: GuidedInventory.Preview,
                                        files: CaptureBlobStore, context: CommandContext) async throws -> GuidedReview {
        let batch = try prepareGuided(review, choosing: preview, files: files, context: context)
        return try batch.save(files: files, queue: dbQueue)
    }

    func prepareGuided(_ review: GuidedReview, choosing preview: GuidedInventory.Preview,
                       files: CaptureBlobStore, context: CommandContext) throws -> GuidedWrite {
        try dbQueue.read { db in try review.basis.check(db) }
        return try GuidedWrite(review: review, preview: preview, files: files, context: context)
    }

    func recoverGuidedFiles(_ files: CaptureBlobStore) throws {
        try dbQueue.write { db in try GuidedFile.recover(files: files, db: db) }
    }

    public func observeCaptureAccess(_ basis: WalkthroughRoom) -> AsyncValueObservation<Bool> {
        ValueObservation.tracking { db in (try? basis.permitsCapture(db)) == true }
            .removeDuplicates().values(in: dbQueue)
    }

    /// Watch from the presented camera too. An underlying room screen
    /// may stop observing while a full-screen cover is on top of it.
    public func waitForCaptureEnd(_ basis: WalkthroughRoom) async {
        do {
            for try await allowed in observeCaptureAccess(basis) {
                if !allowed || Task.isCancelled { return }
            }
        } catch {
            // An unreadable store can no longer confirm the current move.
            return
        }
    }

    public func observeWalkthrough(_ basis: WalkthroughRoom) -> AsyncValueObservation<Bool> {
        ValueObservation.tracking { db in (try? basis.check(db)) != nil }
            .removeDuplicates().values(in: dbQueue)
    }

    public func observeUnfinishedReviews(_ target: UnfinishedReviews.Target)
        -> AsyncValueObservation<UnfinishedReviews?>
    {
        ValueObservation.tracking { db in try? UnfinishedReviews(target, db: db) }
            .removeDuplicates().values(in: dbQueue)
    }

    public func observeRoomReviews(_ room: RoomProjection, moveID: UUID) -> AsyncValueObservation<WalkthroughRoom?> {
        ValueObservation.tracking { db in try? WalkthroughRoom(room: room, moveID: moveID, db: db) }
            .removeDuplicates().values(in: dbQueue)
    }

    public func walkthroughRoom(_ room: RoomProjection, moveID: UUID) throws -> WalkthroughRoom {
        try dbQueue.read { db in try WalkthroughRoom(room: room, moveID: moveID, db: db) }
    }

    /// Pin the room and move before opening the camera and check both
    /// again before reserving a file and inside the final write.
    public func roomSurveyBasis(_ room: RoomProjection, moveID: UUID) throws -> WalkthroughRoom {
        try dbQueue.read { db in
            let basis = try WalkthroughRoom(room: room, moveID: moveID, db: db)
            try Self.requireOpenMove(basis, db: db)
            return basis
        }
    }

    private static func requireOpenMove(_ basis: WalkthroughRoom, db: Database) throws {
        guard let board = try readBoard(id: basis.moveID, db: db),
            board.move.householdId == basis.room.householdId, board.stage != .closed
        else { throw GuidedIssue.changed }
    }

    @concurrent public func saveRoomSurvey(_ draft: RoomSurvey, in basis: WalkthroughRoom,
                                          files: CaptureBlobStore, context: CommandContext) async throws
        -> InventoryProposal
    {
        try Task.checkCancellation()
        let request = try RoomSurveyWrite(draft, in: basis, files: files, context: context)
        func validate(_ db: Database) throws {
            try Task.checkCancellation()
            try basis.check(db)
            try Self.requireOpenMove(basis, db: db)
        }
        try withPhotoReservation(request.media, files: files, validate: validate) {
            try dbQueue.write { db in
                try validate(db)
                try request.save(files: files, db: db)
            }
        }
        return request.proposal
    }

    /// Save exactly the reviewed bytes in the room's current move.
    /// No image recognition, suggestion or inventory edit is requested.
    @concurrent public func saveRoomPhoto(_ draft: RoomPhotoDraft, in basis: WalkthroughRoom,
                                         files: CaptureBlobStore, context: CommandContext) async throws -> UUID {
        try Task.checkCancellation()
        let media: GuidedMedia
        do {
            media = try files.prepareRoomPhoto(draft, in: basis, context: context)
        } catch is HouseholdKeyConflict {
            throw GuidedIssue.keyConflict
        }
        guard case .captureAdded(let payload) = media.photo.event else { throw GuidedIssue.frame }
        guard !basis.captures.contains(where: { $0.sha256 == payload.sha256 }) else {
            throw RoomPhotoIssue.duplicate
        }
        func validate(_ db: Database) throws {
            try Task.checkCancellation()
            try basis.check(db)
            try Self.requireOpenMove(basis, db: db)
        }
        try withPhotoReservation(media, files: files, validate: validate) {
            try dbQueue.write { db in
                try validate(db)
                try media.insertSurvey(in: basis, source: draft.source, db: db)
                try Task.checkCancellation()
                try GuidedFile(media).publish(media, files: files, db: db)
                try Task.checkCancellation()
            }
        }
        return media.id
    }

    /// Open a specific local measurement, including older scans. Recheck
    /// membership after decryption in case the household just changed.
    @concurrent public func readRoomSurvey(_ capture: CaptureProjection, room: RoomProjection, moveID: UUID,
                                          files: CaptureBlobStore) async throws -> RoomPlanSummary {
        try Task.checkCancellation()
        guard capture.mediaType == .roomplanSummary,
            try walkthroughRoom(room, moveID: moveID).captures.contains(capture)
        else { throw GuidedIssue.changed }
        guard let bytes = try files.reviewedCapture(capture),
            let value = try? JSONDecoder().decode(RoomPlanSummary.self, from: bytes),
            (try? value.validate()) != nil
        else { throw GuidedIssue.measurement }
        try Task.checkCancellation()
        guard try walkthroughRoom(room, moveID: moveID).captures.contains(capture) else { throw GuidedIssue.changed }
        return value
    }

    public func items(roomId: UUID) throws -> [ItemProjection] {
        try dbQueue.read { db in
            try ItemRow.filter(ItemRow.Columns.roomId == roomId.uuidString).fetchAll(db).compactMap { $0.toProjection() }
        }
    }

    /// Every item in a home, across every room - what move home's own total sums over (brief
    /// deliverable 3: "the move shows its estimated belongings as a range", scoped for now to
    /// the origin home, the only one "Scan my home" can reach - docs/briefs/
    /// phase-1c-inventory-review.md's deliverable 3 note: "Items with disposition other than
    /// 'move' come later; count everything for now").
    public func items(homeId: UUID) throws -> [ItemProjection] {
        try dbQueue.read { db in
            try ItemRow.filter(ItemRow.Columns.homeId == homeId.uuidString).fetchAll(db).compactMap { $0.toProjection() }
        }
    }

    public func item(id: UUID) throws -> ItemProjection? {
        try dbQueue.read { db in try ItemRow.fetchOne(db, key: id.uuidString)?.toProjection() }
    }

    public func observeItems(roomId: UUID) -> AsyncValueObservation<[ItemProjection]> {
        ValueObservation
            .tracking { db in
                try ItemRow.filter(ItemRow.Columns.roomId == roomId.uuidString).fetchAll(db).compactMap { $0.toProjection() }
            }
            .values(in: dbQueue)
    }

    /// For move home's own total, across every room in the home (brief deliverable 3).
    public func observeItems(homeId: UUID) -> AsyncValueObservation<[ItemProjection]> {
        ValueObservation
            .tracking { db in
                try ItemRow.filter(ItemRow.Columns.homeId == homeId.uuidString).fetchAll(db).compactMap { $0.toProjection() }
            }
            .values(in: dbQueue)
    }

    public func scanReview(room: RoomProjection, moveID: UUID) throws -> InventoryScanReview {
        try dbQueue.read { try InventoryScanReview(room: room, moveID: moveID, db: $0) }
    }

    public func checkScan(_ scan: InventoryScan) throws {
        try dbQueue.read { try scan.check(db: $0) }
    }

    public func saveScan(_ scan: InventoryScan, suggestion: InventoryProposal, in basis: WalkthroughRoom? = nil) throws {
        try dbQueue.write { db in
            try scan.check(db: db)
            if let basis {
                guard basis.room == scan.review.room && basis.moveID == scan.review.moveID else { throw GuidedIssue.changed }
                try basis.check(db)
            }
            let room = scan.review.room
            guard suggestion.roomId == room.id, suggestion.householdId == room.householdId,
                  suggestion.homeId == room.homeId, suggestion.roomPlanCaptureId == scan.measured?.id,
                  suggestion.moveId == nil || suggestion.moveId == scan.review.moveID,
                  suggestion.task != "walkthrough_step", !suggestion.candidates.contains(where: { $0.pendingKeyframeId != nil }),
                  suggestion.images.map(\.captureId) == scan.images.map(\.id),
                  suggestion.images.map(\.index) == Array(scan.images.indices),
                  try ItemCleanup.canSave(suggestion, db: db) else { throw MoveInputError.reference }
            try InventoryProposalRow(proposal: suggestion).insert(db)
        }
    }

    /// A space trial stays local until every selected line has a
    /// destination and the resident confirms those choices together.
    public func spaceTicket(moveID: UUID, householdID: UUID) throws -> SpaceTicket {
        try dbQueue.read { db in
            guard let board = try Self.helperBoard(moveID, householdID, db) else { throw SpaceReviewError.changed }
            return try SpaceTicket(board, db: db)
        }
    }

    public func saveSpaceReview(_ draft: SpaceReview, from ticket: SpaceTicket, context: CommandContext) throws {
        try dbQueue.write { db in
            guard let board = try Self.helperBoard(draft.moveID, draft.householdID, db) else {
                throw SpaceReviewError.changed
            }
            try ticket.save(draft, board: board, context: context, db: db)
            guard let result = try Self.helperBoard(draft.moveID, draft.householdID, db), draft.saved(on: result)
            else { throw SpaceReviewError.changed }
        }
    }

    /// The household can update either home. The editor and the commit
    /// must agree about that role and every move that uses this home.
    public func homeSizeTicket(moveID: UUID, householdID: UUID, role: HomeSizeEdit.Role) throws -> HomeSizeTicket {
        try dbQueue.read { db in
            guard let board = try Self.helperBoard(moveID, householdID, db) else { throw HomeSizeIssue.changed }
            return try HomeSizeTicket(board, role: role, db: db)
        }
    }

    public func recordHomeSize(_ draft: HomeSizeEdit, from ticket: HomeSizeTicket, context: CommandContext) throws {
        try dbQueue.write { db in
            guard let board = try Self.helperBoard(draft.moveID, draft.householdID, db) else {
                throw HomeSizeIssue.changed
            }
            try ticket.save(draft, board: board, context: context, db: db)
            guard let result = try Self.helperBoard(draft.moveID, draft.householdID, db),
                  let size = draft.proposed, draft.role.home(on: result)?.size == size,
                  draft.role.home(on: result)?.id == draft.homeID else { throw HomeSizeIssue.changed }
        }
    }

    public func confirmMovingList(_ review: MovingListReview, context: CommandContext) throws -> MovingListReceipt {
        try dbQueue.write { db in
            guard let board = try Self.readBoard(id: review.moveID, db: db),
                  try HouseholdRow.fetchOne(db)?.toProjection()?.id == review.householdID,
                  try WipedHouseholdRow.fetchOne(db, key: review.householdID.uuidString) == nil
            else { throw MovingListError.changed }
            let entries = try review.commands(on: board, context: context)
            let receipt = MovingListReceipt(review, entries: entries)
            try receipt.commit(entries, expected: .move, db: db)
            return receipt
        }
    }

    public func undoMovingList(_ receipt: MovingListReceipt, context: CommandContext) throws {
        try dbQueue.write { db in
            let review = receipt.review
            guard let board = try Self.readBoard(id: review.moveID, db: db),
                  try HouseholdRow.fetchOne(db)?.toProjection()?.id == review.householdID,
                  try WipedHouseholdRow.fetchOne(db, key: review.householdID.uuidString) == nil,
                  try receipt.isLatest(db) else { throw MovingListError.undo }
            let entries = try review.reverse(on: board, context: context)
            try receipt.commit(entries, expected: .undecided, db: db)
        }
    }

    public func updateItem(_ expected: ItemProjection, with events: [EventEnvelope]) throws {
        try dbQueue.write { db in
            guard try ItemRow.fetchOne(db, key: expected.id.uuidString)?.toProjection() == expected,
                  try HouseholdRow.fetchOne(db)?.toProjection()?.id == expected.householdId
            else { throw MoveInputError.reference }
            for entry in events {
                guard entry.householdId == expected.householdId, entry.streamType == .item, entry.streamId == expected.id
                else { throw MoveInputError.reference }
                switch entry.event {
                case .itemCorrected, .itemDispositionSet, .itemPackingSet: break
                default: throw MoveInputError.reference
                }
                try Self.appendOne(entry, db: db)
            }
        }
    }

    /// Only active, owned moves can open a removal review. Re-read the exact
    /// evidence set in the deleting transaction, including scans that repeat
    /// an earlier custody point without changing its visible value.
    public func reviewBoxRemoval(_ box: BoxProjection, in moveID: UUID) throws -> BoxRemoval {
        try dbQueue.read { try Self.boxRemoval(box, in: moveID, db: $0) }
    }

    public func observeBoxRemoval(_ choice: BoxRemoval) -> AsyncValueObservation<Bool> {
        ValueObservation.tracking { db in
            try Self.boxRemoval(choice.box, in: choice.moveID, db: db) == choice
        }.values(in: dbQueue)
    }

    private static func boxRemoval(_ box: BoxProjection, in moveID: UUID, db: Database) throws -> BoxRemoval {
        let state = try launchState(db)
        guard state.id == box.householdId,
              let board = try helperBoard(moveID, box.householdId, db) else { throw BoxRemoval.Error.changed }
        return try BoxRemoval(expected: box, in: board, local: state == .localOnly(box.householdId), db: db)
    }

    public func removeBox(_ choice: BoxRemoval, matched: Bool = false, context: CommandContext) throws {
        try dbQueue.write { db in
            let box = choice.box
            guard try Self.boxRemoval(box, in: choice.moveID, db: db) == choice else { throw BoxRemoval.Error.changed }
            guard choice.canDelete(matched: matched) else { throw BoxRemoval.Error.confirm }
            let marker = try BoxCommands.deleteBox(householdId: box.householdId, boxId: box.id, context: context)
            try Self.appendOne(marker, db: db)
            try choice.verify(marker, db: db)
        }
    }

    public func reviewRemoval(of expected: ItemProjection) throws -> ItemRemoval {
        try dbQueue.read { try ItemRemoval(expected: expected, db: $0) }
    }

    /// One reviewed deletion with an explicit, possibly empty subset of
    /// linked photos. The event log and every affected projection change
    /// atomically. The blob outbox survives interruption after this commit.
    public func removeItem(_ review: ItemRemoval, including photos: Set<UUID>, context: CommandContext) throws {
        try dbQueue.write { db in
            let fresh = try ItemRemoval(expected: review.item, db: db)
            guard fresh == review, photos.isSubset(of: fresh.evidence.map(\.id)) else { throw MoveInputError.reference }
            let events = try ItemCommands.deleteItem(householdId: fresh.item.householdId, itemId: fresh.item.id,
                proposalIDs: fresh.proposalIDs, photos: photos,
                sources: Set(fresh.evidence.filter { $0.capture.custodyPoint == .survey }.map(\.id)), context: context)
            for event in events { try Self.appendOne(event, db: db) }
            guard try ItemRow.fetchOne(db, key: fresh.item.id.uuidString) == nil,
                  try Self.streamHasTombstone(streamId: fresh.item.id, db: db) else { throw MoveInputError.reference }
            for id in photos {
                guard try CaptureRow.fetchOne(db, key: id.uuidString) == nil,
                      try Self.streamHasTombstone(streamId: id, db: db) else { throw MoveInputError.reference }
            }
        }
    }

    /// A review and its resulting facts share one commit. A discarded
    /// candidate cannot be confirmed again by a still-open review sheet.
    /// A new guided session has a separate save path with its own image transaction.
    public func saveReview(_ next: InventoryProposal, replacing original: InventoryProposal,
                           committing events: [EventEnvelope], in basis: WalkthroughRoom? = nil) throws {
        try dbQueue.write { db in
            if let basis {
                try basis.check(db)
                guard basis.reviews.contains(where: { $0.id == original.id }) else { throw GuidedIssue.changed }
            } else if original.moveId != nil {
                // Only old, unscoped importers lack a room snapshot. No
                // move-specific decision may bypass the live period check.
                throw MoveInputError.reference
            }
            guard original.moveId == next.moveId, original.task == next.task, original.runId == next.runId,
                  original.images == next.images, original.roomPlanCaptureId == next.roomPlanCaptureId,
                  original.candidates.map(\.id) == next.candidates.map(\.id),
                  !original.candidates.contains(where: { $0.pendingKeyframeId != nil }),
                  !next.candidates.contains(where: { $0.pendingKeyframeId != nil }),
                  original.householdId == next.householdId, original.id == next.id,
                  original.homeId == next.homeId, original.roomId == next.roomId,
                  try HouseholdRow.fetchOne(db)?.toProjection()?.id == next.householdId,
                  try ItemCleanup.canSave(original, db: db), try ItemCleanup.canSave(next, db: db)
            else { throw MoveInputError.reference }
            guard let prior = try InventoryProposalRow.fetchOne(db, key: original.id.uuidString),
                  let persisted = try InventoryProposalRow(proposal: original).toProposal(), prior.toProposal() == persisted
            else { throw MoveInputError.reference }
            let ids = Set(next.candidates.compactMap(\.committedItemId))
            for event in events {
                guard event.householdId == next.householdId else { throw MoveInputError.reference }
                switch event.event {
                case .itemAdded(let value):
                    guard ids.contains(event.streamId), event.streamType == .item,
                          event.proposalId == next.id, value.itemId == event.streamId,
                          value.roomId == next.roomId, value.homeId == next.homeId else { throw MoveInputError.reference }
                case .itemCorrected(let value):
                    guard ids.contains(value.itemId), event.streamType == .item, event.streamId == value.itemId,
                          let item = try ItemRow.fetchOne(db, key: value.itemId.uuidString),
                          item.householdId == next.householdId.uuidString,
                          let current = item.toProjection(), current.roomId == next.roomId, current.homeId == next.homeId,
                          InventoryReviewPolicy.matches(value, current: current)
                    else { throw MoveInputError.reference }
                case .observationRecorded(let value):
                    guard event.streamType == .capture, value.captureId == event.streamId,
                          Set(value.itemIds).isSubset(of: ids),
                          let capture = try CaptureRow.fetchOne(db, key: event.streamId.uuidString),
                          capture.householdId == next.householdId.uuidString, capture.roomId == next.roomId.uuidString,
                          capture.custodyPoint == CustodyPoint.survey.rawValue else { throw MoveInputError.reference }
                default: throw MoveInputError.reference
                }
                try Self.appendOne(event, db: db)
                guard try EventRow.fetchOne(db, key: event.id.uuidString)?.streamId == event.streamId.uuidString
                else { throw MoveInputError.reference }
            }
            try PriorMeasurements.update(from: next, replacing: original, db: db)
            try InventoryProposalRow(proposal: next).save(db)
        }
    }

    /// Inserts or replaces an InventoryProposal - local only, never synced
    /// (`InventoryProposal`'s own doc comment).
    public func saveInventoryProposal(_ proposal: InventoryProposal) throws {
        try dbQueue.write { db in
            guard proposal.task != "walkthrough_step",
                  !proposal.candidates.contains(where: { $0.pendingKeyframeId != nil }),
                  try ItemCleanup.canSave(proposal, db: db) else { throw MoveInputError.reference }
            try InventoryProposalRow(proposal: proposal).save(db)
        }
    }

    /// The room's current review batch: the newest `InventoryProposal` for this room by
    /// `createdAt`, mirroring `proposal(documentId:task:)`'s own newest-wins tiebreak (fix round
    /// 2 item 6 there) - a room scanned, reviewed partway, then scanned again later gets a fresh
    /// Proposal each time "Find items" runs, and this always resolves to the latest one.
    public func inventoryProposal(roomId: UUID) throws -> InventoryProposal? {
        try dbQueue.read { db in
            try InventoryProposalRow.filter(InventoryProposalRow.Columns.roomId == roomId.uuidString).fetchAll(db)
                .compactMap { $0.toProposal() }
                .max { $0.createdAt < $1.createdAt }
        }
    }

    /// Every `InventoryProposal` this room has ever had, not just the current one (fix round 1
    /// item 7, "Already in your inventory") - a "Find items" run keeps each past run's row
    /// (`inventoryProposal(roomId:)`'s own doc comment: "a room scanned... then scanned again
    /// later gets a fresh Proposal each time"), so a confirmed candidate from an earlier run is
    /// still sitting right there, inside its own now-historical proposal. `AppEnvironment.
    /// findItems` reads this to cross-check a fresh batch's candidates against every item this
    /// room has already confirmed, without needing a dedicated projection for it.
    public func allInventoryProposals(roomId: UUID) throws -> [InventoryProposal] {
        try dbQueue.read { db in
            try InventoryProposalRow.filter(InventoryProposalRow.Columns.roomId == roomId.uuidString).fetchAll(db)
                .compactMap { $0.toProposal() }
        }
    }

    /// Every `observation.recorded` event for this household, re-derived from the event log on
    /// every call rather than kept in its own projection table (docs/briefs/
    /// phase-1c-inventory-review.md). This is deliberately the lazy exception to "the app reads
    /// projections, not raw events" (`envelopes(streamId:)`'s own doc comment): observations are
    /// a low-volume audit trail nothing in this phase's UI re-reads on a hot path (the review
    /// screen's "seen in" thumbnail comes straight from the live `InventoryProposal`, before
    /// anything commits), so a full scan by event type, re-decoded on read, is simpler and always
    /// consistent with the log by construction - not worth a dedicated table and projector until
    /// a later phase actually needs to query it often.
    public func observationsRecorded(householdId: UUID) throws -> [ObservationProjection] {
        try dbQueue.read { db in
            let rows = try EventRow
                .filter(EventRow.Columns.householdId == householdId.uuidString)
                .filter(EventRow.Columns.type == "observation.recorded")
                .fetchAll(db)
            let removed = try ItemCleanup.removedIDs(householdId, db: db)
            return try rows.compactMap { row -> ObservationProjection? in
                let envelope = try row.decodeEnvelope()
                guard case .observationRecorded(let payload) = envelope.event else { return nil }
                let items = payload.itemIds.filter { !removed.contains($0) }
                guard !items.isEmpty else { return nil }
                return ObservationProjection(
                    id: envelope.id, householdId: envelope.householdId, captureId: payload.captureId,
                    itemIds: items, custodyPoint: payload.custodyPoint, takenAt: payload.takenAt,
                )
            }
        }
    }

    /// Inserts or replaces a Proposal - local only, never synced (`Proposal`'s own doc comment).
    /// Fix round 2 (N1, security re-review): dropped, like `appendOne`, if `proposal.householdId`
    /// has already been wiped - the same straggler-task scenario, for a Proposal rather than an
    /// event.
    /// A new automatic reading and the local hints it refers to either
    /// both land on the same live document or neither is retained. The
    /// grant, digest and absence of another reading must still hold at write time.
    public func saveQuoteReading(_ proposal: Proposal, reading: EventEnvelope, using permit: OnlinePermit) throws {
        guard case .quote(let id) = permit.purpose, let move = proposal.moveId, id == proposal.documentId,
              reading.householdId == proposal.householdId, reading.streamType == .document, reading.streamId == id,
              reading.proposalId == proposal.id, proposal.task == "extract_quote", reading.actor.kind == .ai,
              case .quoteExtracted(let payload) = reading.event, payload.documentId == id,
              let source = reading.provenance.first, source.source.kind == .document,
              UUID(uuidString: source.source.id) == id, source.extractor.kind == .model,
              source.extractor.task == proposal.task, source.extractor.runId == proposal.runId,
              source.extractor.model == proposal.model
        else { throw OnlineAccessError.changed }
        try reading.validate()
        try permit.check()
        try dbQueue.write { db in
            let stamp = try OnlineState.check(permit.purpose, household: proposal.householdId, move: move, lookup: nil, db: db) { nil }
            try permit.requireCurrent(stamp)
            guard try Self.retirement(db) == nil,
                  let before = try DocumentRow.fetchOne(db, key: id.uuidString)?.toProjection(),
                  before.kind == .quote, before.quoteExtraction == nil,
                  try ProposalRow.fetchOne(db, key: proposal.id.uuidString) == nil,
                  try EventRow.fetchOne(db, key: reading.id.uuidString) == nil,
                  try !Self.streamHasTombstone(streamId: id, db: db)
            else { throw OnlineAccessError.changed }
            try ProposalRow(proposal: proposal).insert(db)
            try Self.appendOne(reading, db: db)
            guard let after = try DocumentRow.fetchOne(db, key: id.uuidString)?.toProjection(),
                  after.figureHistory.reading == reading.id, after.quoteExtraction == payload.extraction
            else { throw OnlineAccessError.changed }
            try Task.checkCancellation()
        }
    }

    public func saveProposal(_ proposal: Proposal) throws {
        try dbQueue.write { db in
            guard try WipedHouseholdRow.fetchOne(db, key: proposal.householdId.uuidString) == nil,
                  try !Self.streamHasTombstone(streamId: proposal.documentId, db: db) else { return }
            if let move = proposal.moveId,
               try MoveCleanup.isErasedMove(move, household: proposal.householdId, db: db) { return }
            try ProposalRow(proposal: proposal).save(db)
        }
    }

    /// Fix round 1 item 11: looked up by `(documentId, task)`, not `documentId` alone - a
    /// document carries *two* Proposals (one from `classify_document`, one from `extract_quote`),
    /// both sharing the same `documentId`. Without `task`, this returned whichever row GRDB
    /// happened to fetch first with no `ORDER BY` - in practice always `classify_document`'s (it
    /// is always saved first), so a quote's own Proposal - and every "Check this" badge and
    /// inconsistency card that reads it - was unreachable. A document's proposals are few (two,
    /// in this phase), so filtering in Swift after one query needs no new indexed column.
    ///
    /// Fix round 2 item 6: newest `createdAt` wins when more than one Proposal shares the same
    /// `(documentId, task)` - a retried `processDocument` (fix round 1 item 5's attempt cap)
    /// calls `saveProposal` with a *fresh* `Proposal(id: UUID(), ...)` each time, which `save(db)`
    /// inserts as an additional row (it upserts by `id`, not by `(documentId, task)`), never
    /// replacing the stale one from the first attempt. Picking the newest is what makes a retry's
    /// result actually reach the UI, rather than a stale first attempt silently winning forever
    /// (GRDB's own row order with no `ORDER BY` is unspecified, but in practice insertion order -
    /// the *oldest* one).
    public func proposal(documentId: UUID, task: String) throws -> Proposal? {
        try dbQueue.read { db in
            try ProposalRow.filter(ProposalRow.Columns.documentId == documentId.uuidString).fetchAll(db)
                .compactMap { $0.toProposal() }
                .filter { $0.task == task }
                .max { $0.createdAt < $1.createdAt }
        }
    }

    /// Updates just a Proposal's status (confirming/correcting a fact moves it to `.edited`,
    /// never rewriting the candidates themselves - those are the model's original suggestions,
    /// kept for the audit trail `docs/architecture/domain-model.md` "Proposals" describes). Fix
    /// round 1 item 11: same `(documentId, task)` lookup as `proposal(documentId:task:)` above,
    /// for the same reason - updating by `documentId` alone could silently mark the wrong task's
    /// Proposal `.edited`. Fix round 2 item 6: same newest-`createdAt` tiebreak as
    /// `proposal(documentId:task:)` too, so confirming/correcting a fact always affects the
    /// Proposal the UI is actually showing, never a stale duplicate from an earlier attempt.
    public func updateProposalStatus(documentId: UUID, task: String, status: Proposal.Status) throws {
        try dbQueue.write { db in
            let candidates = try ProposalRow.filter(ProposalRow.Columns.documentId == documentId.uuidString).fetchAll(db)
                .compactMap { $0.toProposal() }
                .filter { $0.task == task }
            guard var proposal = candidates.max(by: { $0.createdAt < $1.createdAt }) else { return }
            proposal.status = status
            try ProposalRow(proposal: proposal).update(db)
        }
    }

    // --- document import/processing attempts and quarantine (fix round 1 items 5/8) -----------

    public func reserveDocumentImport(
        documentID: UUID, owner: UUID, moveID: UUID, digest: String, bytes: Int
    ) throws -> DocumentImportAttempt.Start {
        try dbQueue.write { db in
            try DocumentImportAttempt.start(documentID, owner: owner, move: moveID, digest: digest, bytes: bytes, db: db)
        }
    }

    @discardableResult
    public func failDocumentImport(
        _ attempt: DocumentImportAttempt, reason: DocumentQuarantineCardBuilder.Reason
    ) throws -> Bool {
        try dbQueue.write { db in try attempt.fail(reason, db: db) }
    }

    public func resolveImportWarning(_ review: UndeliverableImport, for move: MoveProjection, retry: Bool) throws {
        try dbQueue.write { db in try review.resolve(for: move, retry: retry, db: db) }
    }

    private func fetchOrCreateAttemptRow(documentId: UUID, householdId: UUID, sha256: String?, db: Database) throws -> DocumentProcessingAttemptRow {
        guard try WipedHouseholdRow.fetchOne(db, key: householdId.uuidString) == nil,
              try !Self.streamHasTombstone(streamId: documentId, db: db) else { throw MoveInputError.reference }
        if var existing = try DocumentProcessingAttemptRow.fetchOne(db, key: documentId.uuidString) {
            guard existing.householdId == householdId.uuidString else { throw MoveInputError.reference }
            // A later call's sha256 (there should only ever be one real value per documentId,
            // since the id is itself derived from it, but a caller that doesn't have it handy
            // passes `nil` - never overwrite a previously-recorded hash with that).
            if existing.sha256 == nil { existing.sha256 = sha256 }
            return existing
        }
        return DocumentProcessingAttemptRow(
            documentId: documentId.uuidString, householdId: householdId.uuidString,
            importAttempts: 0, processingAttempts: 0, quarantined: false, lastError: nil, updatedAt: Date(), sha256: sha256,
        )
    }

    /// Compatibility for unscoped local rows. New callers reserve a
    /// move and a fresh revision with reserveDocumentImport.
    @discardableResult
    public func beginImportAttempt(documentId: UUID, householdId: UUID, sha256: String? = nil) throws -> (importAttempts: Int, quarantined: Bool) {
        try dbQueue.write { db in
            var row = try fetchOrCreateAttemptRow(documentId: documentId, householdId: householdId, sha256: sha256, db: db)
            guard row.importMoveId == nil else { throw MoveInputError.reference }
            row.importAttempts += 1
            row.updatedAt = Date()
            try row.save(db)
            return (row.importAttempts, row.quarantined)
        }
    }

    /// Compatibility for unscoped attempts. A scoped import can only be
    /// resolved with the matching reservation, never just a document id.
    public func recordImportFailure(documentId: UUID, error: String, quarantine: Bool) throws {
        try dbQueue.write { db in
            guard var row = try DocumentProcessingAttemptRow.fetchOne(db, key: documentId.uuidString) else { return }
            guard row.importMoveId == nil else { throw MoveInputError.reference }
            row.lastError = DocumentQuarantineCardBuilder.reason(lastError: error).rawValue
            row.quarantined = row.quarantined || quarantine
            row.updatedAt = Date()
            try row.update(db)
        }
    }

    /// Existing unscoped attempts keep their upgrade behavior. A new
    /// in-progress or quarantined import cannot be used by the analyzer.
    private static func checkAnalysisTarget(_ row: DocumentProcessingAttemptRow, db: Database) throws {
        guard let move = row.importMoveId else { return }
        guard let stored = try DocumentRow.fetchOne(db, key: row.documentId),
              stored.moveId == move, stored.householdId == row.householdId,
              row.sha256 == stored.sha256 else { throw MoveInputError.reference }
    }

    /// Fix round 1 item 5 ("classify and extract run as a retryable step... with an attempt
    /// cap"): same increment-before-the-risky-work pattern as `beginImportAttempt`, for the
    /// classify/extract step.
    @discardableResult
    public func beginProcessingAttempt(documentId: UUID, householdId: UUID) throws -> (processingAttempts: Int, quarantined: Bool) {
        try dbQueue.write { db in
            var row = try fetchOrCreateAttemptRow(documentId: documentId, householdId: householdId, sha256: nil, db: db)
            try Self.checkAnalysisTarget(row, db: db)
            row.processingAttempts += 1
            row.updatedAt = Date()
            try row.save(db)
            return (row.processingAttempts, row.quarantined)
        }
    }

    public func recordProcessingFailure(documentId: UUID, error: String) throws {
        try dbQueue.write { db in
            guard var row = try DocumentProcessingAttemptRow.fetchOne(db, key: documentId.uuidString) else { return }
            try Self.checkAnalysisTarget(row, db: db)
            row.lastError = error
            row.updatedAt = Date()
            try row.update(db)
        }
    }

    /// Fix round 1 item 5's "Couldn't read this quote - Retry" state: the user explicitly asked
    /// to try again after every automatic attempt was used. A fresh budget, not one more attempt
    /// squeezed past the cap - never un-quarantines (manual retry is offered only when
    /// `DocumentProcessingPolicy.needsManualRetry` is true, which already excludes a quarantined
    /// document).
    public func resetProcessingAttempts(documentId: UUID) throws {
        try dbQueue.write { db in
            guard var row = try DocumentProcessingAttemptRow.fetchOne(db, key: documentId.uuidString) else { return }
            try Self.checkAnalysisTarget(row, db: db)
            row.processingAttempts = 0
            row.updatedAt = Date()
            try row.update(db)
        }
    }

    /// The quarantine card's "Try again" (docs/briefs/testflight-review-flows.md deliverable 3):
    /// clears both the import attempt count *and* the quarantine flag itself, unlike
    /// `resetProcessingAttempts` (which deliberately never un-quarantines) - only offered in the
    /// first place for a reason `DocumentQuarantineCardBuilder.reason(lastError:).canRetry` says
    /// isn't permanent, where the underlying inbox file was kept around for exactly this. A no-op
    /// if `documentId` has no attempt row at all.
    public func resetImportAttempts(documentId: UUID) throws {
        try dbQueue.write { db in
            guard var row = try DocumentProcessingAttemptRow.fetchOne(db, key: documentId.uuidString) else { return }
            guard row.importMoveId == nil else { throw MoveInputError.reference }
            row.importAttempts = 0
            row.quarantined = false
            row.updatedAt = Date()
            try row.update(db)
        }
    }

    /// Dismiss only this failed-import warning. Discarding a pending
    /// file requires a separate review of that exact copy.
    public func removeUndeliverableImport(documentId: UUID) throws {
        try dbQueue.write { db in
            guard let row = try DocumentProcessingAttemptRow.fetchOne(db, key: documentId.uuidString) else { return }
            guard row.quarantined, try DocumentRow.fetchOne(db, key: documentId.uuidString) == nil else { return }
            guard row.importMoveId == nil else { throw MoveInputError.reference }
            try row.delete(db)
        }
    }

    /// The counts and quarantine flag `DocumentProcessingPolicy` decides against - `nil` for a
    /// document that has never had an import or processing attempt recorded at all (treated the
    /// same as all-zero counts, not quarantined).
    public func documentProcessingAttempts(documentId: UUID) throws -> (importAttempts: Int, processingAttempts: Int, quarantined: Bool)? {
        try dbQueue.read { db in
            guard let row = try DocumentProcessingAttemptRow.fetchOne(db, key: documentId.uuidString) else { return nil }
            return (row.importAttempts, row.processingAttempts, row.quarantined)
        }
    }

    /// A saved document needing another analysis is never an import
    /// warning. Unassigned legacy warnings remain visibly unassigned.
    public func undeliverableImports(householdId: UUID, move: MoveProjection? = nil) throws -> [UndeliverableImport] {
        try dbQueue.read { db in
            if let move {
                guard move.householdId == householdId, try Self.launchState(db).id == householdId,
                      try MoveRow.fetchOne(db, key: move.id.uuidString)?.householdId == householdId.uuidString else {
                    return []
                }
            }
            return try DocumentProcessingAttemptRow
                .filter(DocumentProcessingAttemptRow.Columns.householdId == householdId.uuidString)
                .filter(Column("quarantined") == true)
                .order(Column("updatedAt"), Column("documentId"))
                .fetchAll(db)
                .compactMap { row -> UndeliverableImport? in
                    guard let warning = UndeliverableImport(row),
                          move.map({ warning.applies(to: $0) }) ?? true,
                          try DocumentRow.fetchOne(db, key: row.documentId) == nil else { return nil }
                    return warning
                }
        }
    }

    /// Move-scoped, deterministic even during a retry after deletion.
    /// Use each tombstoned identity only to select the next namespace.
    /// Never append to a deleted stream, reuse an old upload slot, or
    /// create another retry budget after an interruption. Older callers
    /// without a move retain their first command id.
    public func documentReceivedCommandId(
        sha256: String, householdId: UUID, householdKey: SymmetricKey?, moveID: UUID? = nil
    ) throws -> UUID {
        try dbQueue.read { db in
            var salt = moveID.map { "document.received.move.\($0.uuidString)" } ?? "document.received"
            var seen = Set<UUID>()
            while true {
                let command = DeterministicID.deriveFromSHA256(
                    sha256, salt: salt, householdId: householdId, householdKey: householdKey)
                let document = DeterministicID.derive(from: command, index: 0)
                guard try Self.streamHasTombstone(streamId: document, db: db) else { return command }
                guard seen.insert(document).inserted else { throw MoveInputError.reference }
                salt = "document.received.reimport.\(document.uuidString)"
            }
        }
    }

    /// Every document in `householdId` that still needs a processing attempt (resumed on launch
    /// and on foreground - fix round 1 item 6): ingested already (it has a `DocumentRow` at all),
    /// no `quoteExtraction` yet, not quarantined, and under the attempt cap. Oldest first, so a
    /// backlog resumes in the order the documents arrived.
    ///
    /// Deliverable 2 ("low-confidence classification"): `kind == nil` here means one of two
    /// different things - "never classified yet" (keep attempting, as before) or "classify_
    /// document already answered 'needs a question'" (a low-confidence or non-`quote` kind,
    /// `CommitPolicy.decideClassification` never committing `document.classified` for either) -
    /// and only a `classify_document` Proposal already existing for this document tells the two
    /// apart (`DocumentProjection.kind` can't: it's `nil` either way). A "needs a question"
    /// document is waiting on the user's own answer on the "What is this document?" card, not on
    /// another automatic attempt - resuming it anyway would only burn through its attempt cap for
    /// no reason and eventually mislabel it as a failure ("Couldn't read this quote - Retry").
    ///
    /// Fix round 1 finding 4 (testflight-review-flows.md's PR): a document whose `kind` is
    /// already set to something other than `.quote` - the user answered "Contract or bill of
    /// lading" or "Something else" on that same card (`AppEnvironment.
    /// answerDocumentClassification`) - is also skipped, for the same reason: there is nothing
    /// left for an automatic attempt to do with it (Phase 3 for a contract; "keeps the document
    /// and stops processing" for "something else"). Before this, such a document kept being
    /// decrypted and OCR'd again on every launch/foreground - it has a `kind` already, so the
    /// `kind == nil` branch above never even ran its own skip check - until its attempt cap was
    /// spent for no reason.
    public func documentIdsNeedingProcessing(householdId: UUID) throws -> [UUID] {
        try dbQueue.read { db in
            let documents = try DocumentRow.filter(DocumentRow.Columns.householdId == householdId.uuidString)
                .order(Column("receivedAt"))
                .fetchAll(db)
            var ids: [UUID] = []
            for row in documents {
                guard row.quoteExtractionJSON == nil, let documentId = UUID(uuidString: row.id) else { continue }
                if let kind = row.kind {
                    guard kind == DocumentKind.quote.rawValue else { continue }
                } else {
                    let alreadyAskedClassification = try ProposalRow.filter(ProposalRow.Columns.documentId == row.id).fetchAll(db)
                        .compactMap { $0.toProposal() }
                        .contains { $0.task == "classify_document" }
                    if alreadyAskedClassification { continue }
                }
                // Only this device's local intake or explicit processing
                // creates this row. Separate online consent is required
                // again before analysis. Sync alone cannot schedule it.
                guard let attempts = try DocumentProcessingAttemptRow.fetchOne(db, key: row.id) else { continue }
                if DocumentProcessingPolicy.shouldAttemptProcessing(attemptsSoFar: attempts.processingAttempts, quarantined: attempts.quarantined, alreadyProcessed: false) {
                    ids.append(documentId)
                }
            }
            return ids
        }
    }

    // --- blob sync bookkeeping (HouseholdSyncer); the ciphertext itself lives in a file owned
    // by CaptureBlobStore, not here -----------------------------------------------------------

    /// Records that a freshly-encrypted blob is waiting to be uploaded. Called once, right after
    /// `CaptureBlobStore.encryptAndSave` succeeds for a new capture. Fix round 2 (N1, security
    /// re-review): dropped, like `appendOne`, once `householdId` has been wiped - without this,
    /// a straggler capture task could leave a `pendingUpload` row with no event ever appended
    /// for it, which the transport-level household check alone would just leave stuck showing
    /// "syncing" forever rather than actually leaking (see `CloudKitSyncTransport.queueBlobUpload`).
    public func insertPendingBlobUpload(captureId: UUID, householdId: UUID, byteCount: Int) throws {
        try dbQueue.write { db in
            guard try WipedHouseholdRow.fetchOne(db, key: householdId.uuidString) == nil else { return }
            guard try !Self.streamHasTombstone(streamId: captureId, db: db) else { return }
            try BlobRow(
                captureId: captureId.uuidString, householdId: householdId.uuidString,
                state: BlobSyncState.pendingUpload.rawValue, quotaExceeded: false, missingFile: false,
                byteCount: byteCount, createdAt: Date(),
            ).insert(db)
        }
    }

    /// Blobs still awaiting upload - including ones that hit quota last time, since the next
    /// attempt retries them exactly like any other pending upload (`docs/briefs/
    /// phase-1c-capture-and-encrypted-blobs.md` "quotaExceeded keeps everything local").
    public func pendingBlobUploads() throws -> [(captureId: UUID, householdId: UUID)] {
        try dbQueue.read { db in
            try BlobRow
                .filter(BlobRow.Columns.state == BlobSyncState.pendingUpload.rawValue)
                .fetchAll(db)
                .compactMap { row in
                    guard let captureId = UUID(uuidString: row.captureId), let householdId = UUID(uuidString: row.householdId) else {
                        return nil
                    }
                    return (captureId: captureId, householdId: householdId)
                }
        }
    }

    /// Fix round 1 item 6: never moves a blob *out* of `pendingDeletion` - a save confirmation
    /// landing for a capture that has since been deleted (the upload and the deletion raced) must
    /// never resurrect it as `uploaded`, or nothing would ever queue the remote delete that keeps
    /// it from persisting in iCloud. The row simply stays `pendingDeletion`, exactly as
    /// `markBlobPendingDeletion` already left it, so `pendingBlobDeletions()` still finds it.
    public func markBlobUploaded(captureId: UUID) throws {
        try dbQueue.write { db in
            guard var row = try BlobRow.fetchOne(db, key: captureId.uuidString) else { return }
            guard row.state != BlobSyncState.pendingDeletion.rawValue else { return }
            row.state = BlobSyncState.uploaded.rawValue
            row.quotaExceeded = false
            row.missingFile = false
            try row.update(db)
        }
    }

    public func markBlobQuotaExceeded(captureId: UUID) throws {
        try dbQueue.write { db in
            guard var row = try BlobRow.fetchOne(db, key: captureId.uuidString),
                  row.state == BlobSyncState.pendingUpload.rawValue else { return }
            row.quotaExceeded = true
            row.missingFile = false
            try row.update(db)
        }
    }

    /// Fix round 1 item 4: a `pendingUpload` blob whose local file is missing gets this sticky
    /// flag instead of `uploadPendingBlobs` silently skipping it forever - the UI can show
    /// something other than an endless spinner for it (`CaptureThumbnailView`). Idempotent;
    /// `state` is left untouched (still `pendingUpload`), so the very next pass that finds the
    /// file retries the upload normally and `markBlobUploaded`/`markBlobQuotaExceeded` clear it.
    public func markBlobMissingFile(captureId: UUID) throws {
        try dbQueue.write { db in
            guard var row = try BlobRow.fetchOne(db, key: captureId.uuidString),
                  row.state == BlobSyncState.pendingUpload.rawValue, !row.missingFile else { return }
            row.missingFile = true
            try row.update(db)
        }
    }

    public func isBlobMissingFile(captureId: UUID) throws -> Bool {
        try dbQueue.read { db in try BlobRow.fetchOne(db, key: captureId.uuidString)?.missingFile ?? false }
    }

    /// Whether any blob is currently flagged quota-exceeded - `HouseholdSyncer.status` surfaces
    /// this as `.quotaExceeded` ahead of the ordinary `.syncing`/`.synced` distinction.
    public func hasQuotaExceededBlob() throws -> Bool {
        try dbQueue.read { db in try BlobRow.filter(BlobRow.Columns.quotaExceeded == true).fetchCount(db) > 0 }
    }

    /// Whether a capture is still live (has a projection row) - Fix round 1 item 5: re-checked
    /// right before writing a just-downloaded blob to disk, so a capture deleted concurrently
    /// with its own blob's download never leaves ciphertext behind that nothing will purge again.
    public func captureExists(captureId: UUID) throws -> Bool {
        try dbQueue.read { db in try CaptureRow.fetchOne(db, key: captureId.uuidString) != nil }
    }

    /// Whether `captureId`'s own stream carries either tombstone event (`capture.deleted` or
    /// `subject.deleted`) - Fix round 2 items 3/4: true only once a deletion has actually been
    /// processed, false both before a capture's `capture.added` has ever arrived *and* for a
    /// capture that simply hasn't been deleted. Deliberately not the same thing as
    /// `captureExists`, which is also false in the "never added yet" case - the ordinary "blob
    /// arrived before its event" case this must never treat as a deletion.
    public func isCaptureTombstoned(captureId: UUID) throws -> Bool {
        try dbQueue.read { db in try Self.streamHasTombstone(streamId: captureId, db: db) }
    }

    /// Capture ids whose blob record still needs a remote delete request.
    public func pendingBlobDeletions(for owner: UUID? = nil) throws -> [UUID] {
        try dbQueue.read { db in
            try BlobRow
                .filter(BlobRow.Columns.state == BlobSyncState.pendingDeletion.rawValue)
                .filter(sql: "(? IS NULL OR householdId = ?)", arguments: [owner?.uuidString, owner?.uuidString])
                .fetchAll(db)
                .compactMap { UUID(uuidString: $0.captureId) }
        }
    }

    /// Removes a blob's tracking row entirely, once `SyncTransport.deleteBlob` has confirmed the
    /// remote record is gone.
    public func clearBlob(captureId: UUID) throws {
        try dbQueue.write { db in _ = try BlobRow.deleteOne(db, key: captureId.uuidString) }
    }

    // --- document blob sync bookkeeping (HouseholdSyncer); the ciphertext itself lives in a
    // file owned by DocumentBlobStore, not here. `BlobRow`'s whole block above, mirrored exactly
    // for documents (docs/briefs/testflight-document-sync-and-household-setup.md) -------------

    /// Records that a freshly-encrypted document blob is waiting to be uploaded. Called once,
    /// right after `DocumentBlobStore.processAndSave` succeeds for a newly-received document.
    /// Fix round 2 (N1, security re-review): `insertPendingBlobUpload`'s own guard, mirrored for
    /// documents.
    public func insertPendingDocumentBlobUpload(documentId: UUID, householdId: UUID, byteCount: Int) throws {
        try dbQueue.write { db in
            guard try WipedHouseholdRow.fetchOne(db, key: householdId.uuidString) == nil else { return }
            guard try !Self.streamHasTombstone(streamId: documentId, db: db) else { return }
            try DocumentBlobRow(
                documentId: documentId.uuidString, householdId: householdId.uuidString,
                state: DocumentBlobSyncState.pendingUpload.rawValue, quotaExceeded: false, missingFile: false,
                byteCount: byteCount, createdAt: Date(),
            ).insert(db)
        }
    }

    /// Document blobs still awaiting upload - including ones that hit quota last time, mirroring
    /// `pendingBlobUploads()`.
    public func pendingDocumentBlobUploads() throws -> [(documentId: UUID, householdId: UUID)] {
        try dbQueue.read { db in
            try DocumentBlobRow
                .filter(DocumentBlobRow.Columns.state == DocumentBlobSyncState.pendingUpload.rawValue)
                .fetchAll(db)
                .compactMap { row in
                    guard let documentId = UUID(uuidString: row.documentId), let householdId = UUID(uuidString: row.householdId) else {
                        return nil
                    }
                    return (documentId: documentId, householdId: householdId)
                }
        }
    }

    /// Never moves a document blob *out* of `pendingDeletion`, mirroring `markBlobUploaded`'s own
    /// rule for captures.
    public func markDocumentBlobUploaded(documentId: UUID) throws {
        try dbQueue.write { db in
            guard var row = try DocumentBlobRow.fetchOne(db, key: documentId.uuidString) else { return }
            guard row.state != DocumentBlobSyncState.pendingDeletion.rawValue else { return }
            row.state = DocumentBlobSyncState.uploaded.rawValue
            row.quotaExceeded = false
            row.missingFile = false
            try row.update(db)
        }
    }

    public func markDocumentBlobQuotaExceeded(documentId: UUID) throws {
        try dbQueue.write { db in
            guard var row = try DocumentBlobRow.fetchOne(db, key: documentId.uuidString),
                  row.state == DocumentBlobSyncState.pendingUpload.rawValue else { return }
            row.quotaExceeded = true
            row.missingFile = false
            try row.update(db)
        }
    }

    /// Mirrors `markBlobMissingFile`: a `pendingUpload` document blob whose local file is missing
    /// gets this sticky flag instead of being retried silently forever.
    public func markDocumentBlobMissingFile(documentId: UUID) throws {
        try dbQueue.write { db in
            guard var row = try DocumentBlobRow.fetchOne(db, key: documentId.uuidString),
                  row.state == DocumentBlobSyncState.pendingUpload.rawValue, !row.missingFile else { return }
            row.missingFile = true
            try row.update(db)
        }
    }

    public func isDocumentBlobMissingFile(documentId: UUID) throws -> Bool {
        try dbQueue.read { db in try DocumentBlobRow.fetchOne(db, key: documentId.uuidString)?.missingFile ?? false }
    }

    /// Local upload policy, independent of whether the phone can read the file.
    public func isDocumentBlobPendingUpload(documentId: UUID) throws -> Bool {
        try dbQueue.read { db in
            guard let row = try DocumentBlobRow.fetchOne(db, key: documentId.uuidString) else { return false }
            return row.state == DocumentBlobSyncState.pendingUpload.rawValue
        }
    }

    /// Whether any document blob is currently flagged quota-exceeded - checked by
    /// `HouseholdSyncer.status` alongside `hasQuotaExceededBlob()`, so the same "iCloud full -
    /// saved on this device" status covers a stuck document the same way it covers a capture.
    public func hasQuotaExceededDocumentBlob() throws -> Bool {
        try dbQueue.read { db in try DocumentBlobRow.filter(DocumentBlobRow.Columns.quotaExceeded == true).fetchCount(db) > 0 }
    }

    /// Whether `documentId`'s own stream carries its `subject.deleted` tombstone - `isCaptureTombstoned`'s
    /// exact counterpart. `streamHasTombstone` already just matches on event type within a stream id,
    /// so it answers this correctly unmodified: a document's stream never carries `capture.deleted`,
    /// and `subject.deleted` is the one tombstone shape a document can have.
    public func isDocumentTombstoned(documentId: UUID) throws -> Bool {
        try dbQueue.read { db in try Self.streamHasTombstone(streamId: documentId, db: db) }
    }

    /// Document ids whose blob record still needs a remote delete request.
    public func pendingDocumentBlobDeletions(for owner: UUID? = nil) throws -> [UUID] {
        try dbQueue.read { db in
            try DocumentBlobRow
                .filter(DocumentBlobRow.Columns.state == DocumentBlobSyncState.pendingDeletion.rawValue)
                .filter(sql: "(? IS NULL OR householdId = ?)", arguments: [owner?.uuidString, owner?.uuidString])
                .fetchAll(db)
                .compactMap { UUID(uuidString: $0.documentId) }
        }
    }

    /// Removes a document blob's tracking row entirely, once `SyncTransport.
    /// queueDocumentBlobDeletion` has confirmed the remote record is gone.
    public func clearDocumentBlob(documentId: UUID) throws {
        try dbQueue.write { db in _ = try DocumentBlobRow.deleteOne(db, key: documentId.uuidString) }
    }

    // --- pending remote event deletions (HouseholdSyncer) -------------------------------------

    /// Event ids still needing a remote delete request, each with the capture or document they
    /// belonged to (fix round 1, M2: renamed from `captureId` - see `PendingEventDeletionRow`'s
    /// own doc comment).
    public func pendingEventDeletions() throws -> [(eventId: UUID, subjectId: UUID)] {
        try dbQueue.read { db in
            try PendingEventDeletionRow.fetchAll(db).compactMap { row in
                guard let eventId = UUID(uuidString: row.eventId), let subjectId = UUID(uuidString: row.subjectId) else {
                    return nil
                }
                return (eventId: eventId, subjectId: subjectId)
            }
        }
    }

    /// Never withdraw the ownership record until there is a confirmed
    /// marker to reject later content. Independent removals stay eligible.
    func readyEventDeletions(for owner: UUID? = nil) throws -> [UUID] {
        try dbQueue.read { db in
            let ids = try String.fetchAll(db, sql: """
                SELECT p.eventId FROM pendingEventDeletions AS p
                LEFT JOIN events AS m ON m.id = p.afterMarkerId
                WHERE (? IS NULL OR (p.householdId = ? AND p.eventId != p.householdId))
                  AND (p.afterMarkerId IS NULL OR (m.recordedAt IS NOT NULL AND m.householdId = p.householdId))
                ORDER BY p.createdAt, p.eventId
                """, arguments: [owner?.uuidString, owner?.uuidString])
            return ids.compactMap(UUID.init(uuidString:))
        }
    }

    /// One bounded transaction for the subset the server confirmed.
    func clearPendingEventDeletions(_ confirmed: Set<UUID>) throws {
        guard !confirmed.isEmpty else { return }
        let ids = confirmed.map(\.uuidString)
        try dbQueue.write { db in
            _ = try PendingEventDeletionRow.filter(ids.contains(PendingEventDeletionRow.Columns.eventId)).deleteAll(db)
        }
    }

    /// Removes an event's pending-deletion row, once `SyncTransport.deleteEvents` has confirmed
    /// the remote record is gone.
    public func clearPendingEventDeletion(eventId: UUID) throws {
        try dbQueue.write { db in _ = try PendingEventDeletionRow.deleteOne(db, key: eventId.uuidString) }
    }

    // --- observation (SwiftUI) ----------------------------------------------------------------

    /// An `AsyncSequence` of the household's moves, re-emitting whenever any row GRDB tracked
    /// changes. Views consume this via `for await`/`.task`, matching CLAUDE.md's "UI, not chat"
    /// invariant by keeping the view in sync with the store without polling.
    public func observeMoves() -> AsyncValueObservation<[MoveProjection]> {
        ValueObservation
            .tracking { db in try MoveRow.fetchAll(db).compactMap { try $0.toProjection() } }
            .values(in: dbQueue)
    }

    public func observeHousehold() -> AsyncValueObservation<HouseholdProjection?> {
        ValueObservation
            .tracking { db in try HouseholdRow.fetchOne(db)?.toProjection() }
            .values(in: dbQueue)
    }

    public func observeRooms(homeId: UUID) -> AsyncValueObservation<[RoomProjection]> {
        ValueObservation
            .tracking { db in
                try RoomRow.filter(RoomRow.Columns.homeId == homeId.uuidString).fetchAll(db).compactMap { $0.toProjection() }
            }
            .values(in: dbQueue)
    }

    public func observeCaptures(roomId: UUID) -> AsyncValueObservation<[CaptureProjection]> {
        ValueObservation
            .tracking { db in
                try CaptureRow.filter(CaptureRow.Columns.roomId == roomId.uuidString).fetchAll(db).compactMap { $0.toProjection() }
            }
            .values(in: dbQueue)
    }

    // --- sync engine state (CloudKitSyncTransport) --------------------------------------------

    func loadSyncEngineState(for scope: CloudScope) throws -> Data? {
        try dbQueue.read { db in
            guard try scope.allowed(db, receiving: true),
                let row = try SyncEngineStateRow.fetchOne(db, key: SyncEngineStateRow.singletonId),
                row.householdId == scope.household.uuidString, row.accountId == scope.account
            else { return nil }
            return row.stateData
        }
    }

    func saveSyncEngineState(_ data: Data, for scope: CloudScope) throws {
        try dbQueue.write { db in
            guard try scope.allowed(db, receiving: true) else { throw HouseholdLaunch.Failure.changed }
            try SyncEngineStateRow(stateData: data, scope: scope).save(db)
        }
    }

    func hasSyncEngineState() throws -> Bool {
        try dbQueue.read { db in try SyncEngineStateRow.fetchCount(db) > 0 }
    }

    public func boundAccountID(householdId: UUID) throws -> String? {
        try dbQueue.read { db in try HouseholdAccountBindingRow.fetchOne(db, key: householdId.uuidString)?.accountId }
    }

    func allowsSync(_ scope: CloudScope, receiving: Bool = false) throws -> Bool {
        try dbQueue.read { db in try scope.allowed(db, receiving: receiving) }
    }

    /// Raw test transports can start with an established, unbound store.
    /// A production engine only ever reads an existing, explicit selection.
    @discardableResult
    func bindAccountIfNeeded(householdId: UUID, accountID: String) throws -> Bool {
        guard let scope = CloudScope(householdId, accountID) else { return false }
        do {
            try dbQueue.write { db in try scope.claim(db) }
            return true
        } catch HouseholdLaunch.Failure.changed { return false }
    }

    func selectedRestore() throws -> CloudScope? {
        try dbQueue.read { db in try CloudScope.selection(db) }
    }

    func selectForRestore(_ scope: CloudScope) throws {
        try dbQueue.write { db in try scope.selectForRestore(db) }
    }

    /// An earlier offline build may have an established household but no
    /// record of the intended Apple account. Keep it offline until asked.
    func protectUnboundHousehold(_ owner: UUID) throws {
        try dbQueue.write { db in
            guard try Self.launchState(db) == .established(owner),
                try HouseholdAccountBindingRow.fetchOne(db, key: owner.uuidString) == nil
            else { return }
            try HouseholdLocalOnlyRow(householdId: owner.uuidString).insert(db)
        }
    }

    /// Reject the entire batch on a foreign identity. The owner, local
    /// setting and account cannot change between this check and the writes.
    func receive(_ batch: [EventEnvelope], for scope: CloudScope, selecting: Bool = false) throws {
        try dbQueue.write { db in
            if selecting {
                guard batch.contains(where: { if case .householdCreated = $0.event { return true }; return false })
                else { throw HouseholdLaunch.Failure.changed }
                try scope.selectForRestore(db)
            }
            guard try scope.allowed(db, receiving: true), batch.allSatisfy(scope.accepts)
            else { throw HouseholdLaunch.Failure.changed }
            for envelope in batch { try Self.appendOne(envelope, db: db) }
        }
    }

    // --- local-only, unconfirmed households (Fix round 2 item 6) -----------------------------

    /// Flags `householdId` as local-only - `HouseholdSyncer.syncOnce` must never upload anything
    /// for it while this is set. Set once, by `HouseholdBootstrapper.startFreshOnThisDevice`.
    public func markHouseholdLocalOnlyUnconfirmed(householdId: UUID) throws {
        try dbQueue.write { db in try HouseholdLocalOnlyRow(householdId: householdId.uuidString).save(db) }
    }

    public func isHouseholdLocalOnlyUnconfirmed(householdId: UUID) throws -> Bool {
        try dbQueue.read { db in try HouseholdLocalOnlyRow.fetchOne(db, key: householdId.uuidString) != nil }
    }

    /// The local flag and the chosen account change together or both roll back.
    func confirmHouseholdForSync(householdId: UUID, account: String) throws {
        guard let scope = CloudScope(householdId, account) else { throw HouseholdLaunch.Failure.changed }
        try dbQueue.write { db in
            guard try Self.launchState(db) == .localOnly(householdId) else { throw HouseholdLaunch.Failure.changed }
            _ = try HouseholdLocalOnlyRow.deleteOne(db, key: householdId.uuidString)
            try scope.claim(db)
        }
    }

    // --- creating a household (fix round 1, M3's related race) -------------------------------

    /// Fix round 1 (M3's related race, security review): appends a freshly-created household's
    /// envelopes, but only if this store doesn't already have a household - checked and inserted
    /// in one write transaction, which `DatabaseQueue` always serializes, so two concurrent
    /// callers (`HouseholdBootstrapper.discoverThenCreateIfNeeded`'s own single
    /// `Task.isCancelled` check, racing a concurrent `startFreshOnThisDevice`) can never both
    /// pass their own "no household yet" check before either has actually inserted anything -
    /// which is exactly how two households, with two keys, could land in one store before this
    /// fix. Returns whether `envelopes` were actually appended; `false` means a household
    /// already existed and nothing here was touched (the caller's key, created just before this
    /// call in practice, is simply never used - a store never ends up with more than the one key
    /// its one household actually has).
    public func appendHouseholdCreationIfNoneExists(_ envelopes: [EventEnvelope], localOnly: Bool = false, account: String? = nil) throws -> Bool {
        try dbQueue.write { db in
            guard try Self.launchState(db) == .empty, try CloudScope.selection(db) == nil else { return false }
            guard let id = envelopes.first?.householdId, envelopes.allSatisfy({ $0.householdId == id }) else {
                throw HouseholdLaunch.Failure.unclear
            }
            for envelope in envelopes { try Self.appendOne(envelope, db: db) }
            // Losing power between two independent commits could otherwise
            // turn an offline-only choice into an ordinary upload on restart.
            if localOnly { try HouseholdLocalOnlyRow(householdId: id.uuidString).insert(db) }
            if let account {
                guard let scope = CloudScope(id, account) else { throw HouseholdLaunch.Failure.changed }
                try scope.claim(db)
            }
            let expected: HouseholdLaunch = localOnly ? .localOnly(id) : .established(id)
            guard try Self.launchState(db) == expected else { throw HouseholdLaunch.Failure.changed }
            return true
        }
    }

    // --- "multiple households found" chooser: this device's own local household (fix round 1,
    // M3, security review) ----------------------------------------------------------------------

    /// Every event this household has ever recorded locally, across every stream - what
    /// `HouseholdSummaryBuilder.build` needs to fold a *local* household's own summary (the
    /// "This device" row in the chooser), the exact same way a real or fake remote discovery
    /// feeds it a zone's fetched records. Mainly for that purpose; the app otherwise reads
    /// projections, not raw events (`envelopes(streamId:)`'s own doc comment).
    public func allEnvelopes(householdId: UUID) throws -> [EventEnvelope] {
        try dbQueue.read { db in
            try EventRow.filter(EventRow.Columns.householdId == householdId.uuidString).fetchAll(db).compactMap { try? $0.decodeEnvelope() }
        }
    }

    /// The set of other household ids the owner has already chosen to keep using this device's
    /// household *over* - `nil` if no decision has ever been recorded for `householdId`.
    public func dismissedOtherHouseholdIds(forLocalHouseholdId householdId: UUID) throws -> Set<UUID>? {
        try dbQueue.read { db in
            guard let row = try HouseholdChooserDismissalRow.fetchOne(db, key: householdId.uuidString) else { return nil }
            return Set(row.otherIdsCSV.split(separator: ",").compactMap { UUID(uuidString: String($0)) })
        }
    }

    /// Records "keep using this device's household" for `householdId`, scoped to exactly
    /// `otherIds` - a *different* set found later (a new household appears, or one disappears)
    /// will no longer match this row, and the chooser surfaces again.
    public func recordDismissedOtherHouseholdIds(_ otherIds: Set<UUID>, forLocalHouseholdId householdId: UUID) throws {
        let csv = otherIds.map(\.uuidString).sorted().joined(separator: ",")
        try dbQueue.write { db in try HouseholdChooserDismissalRow(householdId: householdId.uuidString, otherIdsCSV: csv).save(db) }
    }

    // --- switching to a discovered household (fix round 1, M3, security review) --------------

    /// Wipes this device's entire local household: every event, projection, proposal, attempt
    /// row and sync-bookkeeping row it has, across every table - plus every capture/document
    /// blob *file* `captureBlobStore`/`documentBlobStore` ever wrote (the whole directory, fix
    /// round 2 N3 - not a list of ids read from projections, which would miss an orphan: a blob
    /// that arrived before its event, one left behind by an ingest that failed right after
    /// saving, or one for a capture/document already tombstoned locally) - and the household's
    /// own local symmetric key in `keyStore`. The one, fully-tested place this decision lives
    /// (CORRECTNESS_BAR item 3), rather than split across this type and the app target.
    ///
    /// Deliberately does **not** touch any remote record: `HouseholdBootstrapper.adopt` only
    /// ever calls this for a household `isHouseholdLocalOnlyUnconfirmed` still reports true for -
    /// one that, by construction, never uploaded anything - so there is nothing remote to
    /// delete, and nothing here needs to. A household that has ever synced anything must never
    /// be wiped this way.
    ///
    /// A device-only receipt guards the gap between committing the
    /// replacement and clearing the file directories and Keychain.
    /// If any step fails, retry it before opening the new household.
    func wipeLocalHouseholdCompletely(
        householdId: UUID, captureBlobStore: CaptureBlobStore, documentBlobStore: DocumentBlobStore, keyStore: any HouseholdKeyStoring,
        replacingWith next: CloudScope? = nil, requireLocalOnly: Bool = false
    ) throws {
        try dbQueue.write { db in
            if let pending = try Self.retirement(db) {
                guard pending == householdId, next == nil else { throw HouseholdLaunch.Failure.changed }
                return
            }
            let state = try Self.launchState(db)
            if state == .empty, try WipedHouseholdRow.fetchOne(db, key: householdId.uuidString) != nil,
                next == nil { return }
            guard state.id == householdId else { throw HouseholdLaunch.Failure.changed }
            if requireLocalOnly || next != nil {
                guard state == .localOnly(householdId) else { throw HouseholdLaunch.Failure.changed }
            }
            try WipedHouseholdRow(householdId: householdId.uuidString).save(db)
            try db.execute(sql: "DELETE FROM documentNetworkPermission WHERE householdId = ?", arguments: [householdId.uuidString])
            try db.execute(sql: "DELETE FROM phoneReminders WHERE householdId = ?", arguments: [householdId.uuidString])
            try db.execute(sql: "DELETE FROM erasedMoves WHERE householdId = ?", arguments: [householdId.uuidString])
            try db.execute(sql: "DELETE FROM erasedMembers WHERE householdId = ?", arguments: [householdId.uuidString])
            try EventRow.filter(EventRow.Columns.householdId == householdId.uuidString).deleteAll(db)
            try HouseholdRow.deleteOne(db, key: householdId.uuidString)
            try HomeRow.filter(HomeRow.Columns.householdId == householdId.uuidString).deleteAll(db)
            try RoomRow.filter(RoomRow.Columns.householdId == householdId.uuidString).deleteAll(db)
            try MoveRow.filter(MoveRow.Columns.householdId == householdId.uuidString).deleteAll(db)
            try CaptureRow.filter(CaptureRow.Columns.householdId == householdId.uuidString).deleteAll(db)
            try DocumentRow.filter(DocumentRow.Columns.householdId == householdId.uuidString).deleteAll(db)
            try ItemRow.filter(ItemRow.Columns.householdId == householdId.uuidString).deleteAll(db)
            try BoxRow.filter(BoxRow.Columns.householdId == householdId.uuidString).deleteAll(db)
            try ProposalRow.filter(ProposalRow.Columns.householdId == householdId.uuidString).deleteAll(db)
            try InventoryProposalRow.filter(InventoryProposalRow.Columns.householdId == householdId.uuidString).deleteAll(db)
            try BlobRow.filter(BlobRow.Columns.householdId == householdId.uuidString).deleteAll(db)
            try DocumentBlobRow.filter(DocumentBlobRow.Columns.householdId == householdId.uuidString).deleteAll(db)
            try DocumentProcessingAttemptRow.filter(DocumentProcessingAttemptRow.Columns.householdId == householdId.uuidString).deleteAll(db)
            try HouseholdAccountBindingRow.deleteOne(db, key: householdId.uuidString)
            try HouseholdLocalOnlyRow.deleteOne(db, key: householdId.uuidString)
            try HouseholdChooserDismissalRow.deleteOne(db, key: householdId.uuidString)
            // A deliberate replacement must retire the entire old
            // deletion queue, including unscoped legacy entries.
            try PendingEventDeletionRow.deleteAll(db)
            try GuidedFile.deleteAll(db)
            try SyncEngineStateRow.deleteAll(db)
            // File cleanup owns the entire device-local directories.
            // Never start if another household still has records here.
            guard try Self.noResidentRecords(db) else { throw HouseholdLaunch.Failure.unclear }
            if let next { try next.selectForRestore(db) }
            try db.execute(sql: "INSERT INTO switchCleanup VALUES (1, ?)", arguments: [householdId.uuidString])
        }
        try finishSwitch(from: householdId, captures: captureBlobStore, documents: documentBlobStore, keys: keyStore)
    }

    private static func noResidentRecords(_ db: Database) throws -> Bool {
        try HouseholdRow.fetchCount(db) == 0 && EventRow.fetchCount(db) == 0
            && BlobRow.fetchCount(db) == 0 && DocumentBlobRow.fetchCount(db) == 0
    }

    private static func retirement(_ db: Database) throws -> UUID? {
        guard let text = try String.fetchOne(db, sql: "SELECT oldHouseholdId FROM switchCleanup WHERE singleton = 1")
        else { return nil }
        guard let owner = UUID(uuidString: text) else { throw HouseholdLaunch.Failure.unclear }
        return owner
    }

    func pendingSwitch() throws -> UUID? {
        try dbQueue.read { db in try Self.retirement(db) }
    }

    /// Run only after a committed, explicitly confirmed change. The write
    /// transaction serializes competing resumes with the next restore. A
    /// failure leaves the receipt in place. File/key removal is idempotent.
    func finishSwitch(from owner: UUID, captures: CaptureBlobStore, documents: DocumentBlobStore,
                      keys: any HouseholdKeyStoring) throws {
        try dbQueue.write { db in
            guard let selected = try Self.retirement(db) else { return }
            guard selected == owner, try WipedHouseholdRow.fetchOne(db, key: owner.uuidString) != nil,
                try Self.noResidentRecords(db)
            else { throw HouseholdLaunch.Failure.changed }
            try captures.removeAllLocalFiles()
            try documents.removeAllLocalFiles()
            try keys.delete(householdId: owner)
            try db.execute(sql: "DELETE FROM switchCleanup WHERE singleton = 1")
        }
    }

    /// Fix round 2 (N1, security re-review): whether `householdId` has ever been wiped by
    /// `wipeLocalHouseholdCompletely` on this device - exposed for tests to assert the deny-list
    /// entry itself, not just its effect on a later append.
    public func isHouseholdWiped(householdId: UUID) throws -> Bool {
        try dbQueue.read { db in try WipedHouseholdRow.fetchOne(db, key: householdId.uuidString) != nil }
    }
}

extension HouseholdStore {
    // All of these preferences live in the same local database. No events,
    // cloud records, exports, logs or credential data.
    public func onlineSettings() throws -> OnlineSettings {
        try dbQueue.read { try OnlineSettings(db: $0) }
    }

    public func observeOnlineSettings() -> AsyncValueObservation<OnlineSettings> {
        ValueObservation.tracking { db in try OnlineSettings(db: db) }
            .removeDuplicates().values(in: dbQueue)
    }

    @discardableResult
    public func setOnlinePaused(_ paused: Bool, from settings: OnlineSettings) throws -> OnlineSettings {
        try dbQueue.write { db in
            let status = try OnlineState.fetch(db)
            // Any screen may stop work. Only a screen showing the actual
            // pause may resume it, even after a second pause in another window.
            if !paused && status.revision != settings.revision { throw OnlineAccessError.changed }
            if paused { try db.execute(sql: "DELETE FROM documentNetworkPermission") }
            if paused != status.paused {
                try db.execute(sql: "UPDATE onlineTools SET paused = ?, revision = ? WHERE singleton = 1",
                               arguments: [paused, UUID().uuidString])
            }
            return try OnlineSettings(db: db)
        }
    }

    public func allowsDocumentNetwork(householdID: UUID, documentID: UUID) throws -> Bool {
        try dbQueue.read { db in
            guard !(try OnlineState.fetch(db)).paused,
                  try OnlineState.liveDocument(documentID, householdID, db) != nil else { return false }
            return try OnlineState.grant(documentID, householdID, db) != nil
        }
    }

    public func setDocumentNetwork(_ allowed: Bool, householdID: UUID, documentID: UUID,
                                   from settings: OnlineSettings? = nil) throws {
        try dbQueue.write { db in
            guard try OnlineState.liveDocument(documentID, householdID, db) != nil else { throw MoveInputError.reference }
            if allowed {
                let state = try OnlineState.fetch(db)
                guard !state.paused else { throw OnlineAccessError.paused }
                if let settings, settings.revision != state.revision || settings.householdID != householdID {
                    throw OnlineAccessError.changed
                }
                // Keep a current grant stable on a repeated tap. A new
                // disclosure requires a fresh grant even for the same PDF.
                if try OnlineState.grant(documentID, householdID, db) == nil {
                    try db.execute(sql: """
                        INSERT INTO documentNetworkPermission(documentId, householdId, grantId, notice)
                        VALUES (?, ?, ?, ?)
                        ON CONFLICT(documentId) DO UPDATE SET
                          grantId = excluded.grantId, notice = excluded.notice, retiredGrant = NULL
                        WHERE householdId = excluded.householdId
                        """, arguments: [documentID.uuidString, householdID.uuidString, UUID().uuidString,
                                         OnlineDisclosure.documentNotice])
                    guard try OnlineState.grant(documentID, householdID, db) != nil else {
                        throw OnlineAccessError.changed
                    }
                }
            } else {
                try db.execute(sql: "DELETE FROM documentNetworkPermission WHERE documentId = ? AND householdId = ?",
                               arguments: [documentID.uuidString, householdID.uuidString])
            }
        }
    }

    /// A mover check stands on its own: no move, and no household for pasted
    /// text. The pause switch still rules, and a saved copy has to still be
    /// the same file in the open household when the reply arrives.
    public func authorizeMoverCheck(_ request: MoverCheckRequest) throws -> OnlinePermit {
        try OnlinePermit(purpose: .moverCheck(request)) { [self] _ in
            try dbQueue.read { db in
                let state = try OnlineState.fetch(db)
                guard !state.paused else { throw OnlineAccessError.paused }
                var stamp = OnlineStamp(revision: state.revision)
                if case .quote(let document, let household, let sha256) = request.source {
                    guard let live = try OnlineState.liveDocument(document, household, db), live.sha256 == sha256
                    else { throw OnlineAccessError.changed }
                    stamp.digest = live.sha256
                }
                return stamp
            }
        }
    }

    /// Capture one operation's authority before asynchronous preparation.
    /// A renewal, replacement or move removal invalidates that same operation.
    public func authorizeOnline(_ purpose: OnlinePurpose, householdID: UUID, moveID: UUID) throws -> OnlinePermit {
        try OnlinePermit(purpose: purpose) { [self] lookup in
            try dbQueue.read { db in
                try OnlineState.check(purpose, household: householdID, move: moveID, lookup: lookup, db: db) {
                    try Self.readBoard(id: moveID, db: db)
                }
            }
        }
    }

    /// Load, validate and append a move command in the same write transaction.
    /// Checking only at sheet presentation would race an incoming sync pass.
    /// The first event is the resident’s command. Any measurement or shortlist
    /// link follows it. Return that exact ID even if another device adds a row.
    @discardableResult
    public func saveMoveAction(_ action: MoveAction, moveID: UUID, householdID: UUID, context: CommandContext,
                               custody: CommandContext, measurement: ShipmentReading? = nil, prospect: LeadSnapshot? = nil,
                               review: TermsReview? = nil) throws -> UUID {
        switch action {
        case .mailReview:
            guard measurement == nil, prospect == nil, review == nil else { throw MailError.stale }
            return try saveMail(action, move: moveID, household: householdID, context: context)
        case .task(let key, _) where MailReminder.recognizes(key):
            guard measurement == nil, prospect == nil, review == nil else { throw MailError.stale }
            return try saveMail(action, move: moveID, household: householdID, context: context)
        case .bagReady:
            guard measurement == nil, prospect == nil, review == nil else { throw OvernightError.stale }
            return try saveOvernight(action, move: moveID, household: householdID, context: context)
        case .task(let key, _) where OvernightReminder.recognizes(key):
            guard measurement == nil, prospect == nil, review == nil else { throw OvernightError.stale }
            return try saveOvernight(action, move: moveID, household: householdID, context: context)
        default: break
        }
        if case .separate(let decision) = action {
            guard measurement == nil, prospect == nil, review == nil, decision.moveID == moveID,
                  decision.householdID == householdID else { throw SeparateError.changed }
            return try saveSeparate(decision, context: context)
        }
        return try dbQueue.write { db in
            guard let board = try Self.readBoard(id: moveID, db: db), board.move.householdId == householdID,
                  try HouseholdRow.fetchOne(db)?.toProjection()?.id == householdID
            else { throw MoveInputError.reference }
            try review?.verify(action, measurement: measurement, on: board)
            let entries = try board.batch(action, context: context, custody: custody, measurement: measurement, prospect: prospect)
            guard let primary = entries.first else { throw MoveInputError.reference }
            for entry in entries { try Self.appendCommand(entry, db: db) }
            if case .delete(let target) = action {
                // A reset must commit with the removal that made it necessary.
                // Otherwise an old confirmation could return on the same day.
                let resets = entries.filter {
                    guard case .moveTaskChanged(let value) = $0.event else { return false }
                    return value.key == MailReminder.task || value.key == OvernightReminder.task
                }
                if !resets.isEmpty {
                    guard let saved = try Self.helperBoard(moveID, householdID, db),
                          !saved.entries.contains(where: { $0.streamId == target }),
                          resets.allSatisfy({ reset in
                              saved.entries.contains { $0.id == reset.id && $0.event == reset.event }
                          })
                    else { throw MoveInputError.reference }
                }
            }
            return primary.streamId
        }
    }

    /// The read, version check, immutable event and projected write are one
    /// transaction for the timeline toggle and the separate review steps.
    private func saveMail(_ action: MoveAction, move: UUID, household: UUID,
                          context: CommandContext) throws -> UUID {
        try dbQueue.write { db in
            guard let board = try Self.helperBoard(move, household, db) else { throw MailError.stale }
            let entry = try board.record(action, context: context)
            guard case .moveMailReviewed(let change) = entry.event,
                  try EventRow.fetchOne(db, key: entry.id.uuidString) == nil,
                  try EventRow.filter(EventRow.Columns.streamId == entry.streamId.uuidString).fetchCount(db) == 0
            else { throw MailError.stale }
            try Self.appendCommand(entry, db: db)
            guard let saved = try Self.helperBoard(move, household, db),
                  saved.entries.contains(where: { $0.id == entry.id && $0.event == entry.event && $0.custodyLink == nil })
            else { throw MailError.stale }
            let applied = MailReminder(saved)
            guard applied.issue == nil, applied.versions.map(\.id) == [entry.streamId],
                  applied.steps == change.steps, applied.manual == change.whole
            else { throw MailError.stale }
            return entry.streamId
        }
    }

    /// The timeline toggle and checklist use the same transaction. Do not
    /// report a bag as ready if a concurrent edit, ignored insert or late
    /// command means the intended check did not become current.
    private func saveOvernight(_ action: MoveAction, move: UUID, household: UUID,
                               context: CommandContext) throws -> UUID {
        try dbQueue.write { db in
            guard let board = try Self.helperBoard(move, household, db) else { throw OvernightError.stale }
            let entry = try board.record(action, context: context)
            guard case .moveTaskChanged(let change) = entry.event,
                  change.key == OvernightReminder(board).completion,
                  try EventRow.fetchOne(db, key: entry.id.uuidString) == nil,
                  try EventRow.filter(EventRow.Columns.streamId == entry.streamId.uuidString).fetchCount(db) == 0
            else { throw OvernightError.stale }
            try Self.appendCommand(entry, db: db)
            guard let saved = try Self.helperBoard(move, household, db),
                  let latest = saved.entries.last(where: {
                      if case .moveTaskChanged(let item) = $0.event { return item.key == change.key }
                      return false
                  }),
                  latest.id == entry.id, latest.event == entry.event,
                  OvernightReminder(saved).done == change.done
            else { throw OvernightError.stale }
            return entry.streamId
        }
    }

    /// Save the transition the household actually reviewed. A clock older
    /// than the live phase, a retired command or a second tap cannot produce
    /// a success receipt for a transition that did not become current.
    @discardableResult
    public func saveTruckStage(_ request: TruckStageReview, context: CommandContext) throws -> UUID {
        try saveVisit(household: request.householdID, move: request.moveID, make: { board in
            try request.event(on: board, context: context)
        }, includes: { board, entry in
            guard case .moveStageChanged(let expected) = entry.event else { return false }
            return board.phases.last?.id == entry.streamId && board.phases.last?.value == expected
        })
    }

    /// Validate the selected offer and current concerns in the same transaction
    /// as the note. A repeated confirmation can only refer to this exact note.
    @discardableResult
    public func saveTruckNote(_ note: TruckNote, context: CommandContext) throws -> UUID {
        try saveVisit(household: note.householdID, move: note.moveID, make: { board in
            try note.event(on: board, context: context)
        }, includes: { board, entry in
            guard case .moveJournalRecorded(let expected) = entry.event else { return false }
            return board.journal.contains { $0.id == entry.streamId && $0.value == expected }
        })
    }

    /// The resident can record another room while a different phone saves
    /// its own visit. Verify the homes, not the number or order of records.
    @discardableResult
    public func saveRental(_ review: RentalReview, context: CommandContext) throws -> UUID {
        try saveVisit(household: review.homes.householdID, move: review.homes.moveID, make: { board in
            try review.event(on: board, context: context)
        }, includes: { board, entry in
            guard case .moveRentalRecorded(let expected) = entry.event else { return false }
            return board.rentalRecords.contains { $0.id == entry.streamId && $0.value == expected }
        })
    }

    /// A delayed confirmation cannot bring back a visit that was removed.
    /// Check the projection both on a retry and after applying tombstones.
    private func saveVisit(household: UUID, move: UUID, make: (MoveBoard) throws -> EventEnvelope,
                           includes: (MoveBoard, EventEnvelope) -> Bool) throws -> UUID {
        try dbQueue.write { db in
            guard try Self.launchState(db).id == household, let board = try Self.readBoard(id: move, db: db),
                  board.move.householdId == household else { throw MoveInputError.reference }
            let entry = try make(board)
            if let old = try EventRow.fetchOne(db, key: entry.id.uuidString) {
                guard old.streamId == entry.streamId.uuidString, includes(board, entry)
                else { throw MoveInputError.reference }
                return entry.streamId
            }
            try Self.appendCommand(entry, db: db)
            guard let saved = try Self.readBoard(id: move, db: db), includes(saved, entry)
            else { throw MoveInputError.reference }
            return entry.streamId
        }
    }

    /// A count and all the labels a resident reviewed are one save.
    /// Even a tombstone or a reused local command ID must not give the
    /// impression that a new piece was added when its event was ignored.
    public func saveQuickRoom(_ review: QuickRoomReview, context: CommandContext) throws {
        try dbQueue.write { db in
            guard try Self.launchState(db).id == review.householdID,
                  try WipedHouseholdRow.fetchOne(db, key: review.householdID.uuidString) == nil,
                  let board = try Self.readBoard(id: review.moveID, db: db)
            else { throw RoomListError(.stale) }
            for entry in try review.events(on: board, context: context) {
                guard try EventRow.fetchOne(db, key: entry.id.uuidString) == nil else { throw RoomListError(.stale) }
                try Self.appendCommand(entry, db: db)
                let key = entry.streamId.uuidString
                guard try EventRow.fetchOne(db, key: entry.id.uuidString)?.streamId == key else {
                    throw RoomListError(.stale)
                }
                switch entry.event {
                case .itemAdded(let item):
                    guard let current = try ItemRow.fetchOne(db, key: key),
                          current.householdId == review.householdID.uuidString, current.roomId == review.room.id.uuidString,
                          current.quantity == item.quantity, current.label == item.label,
                          current.fragile == item.fragile else { throw RoomListError(.stale) }
                case .boxAdded(let box):
                    guard let current = try BoxRow.fetchOne(db, key: key),
                          current.householdId == review.householdID.uuidString, current.roomId == review.room.id.uuidString,
                          current.number == box.number, current.contentsSummary == box.contentsSummary,
                          current.fragile == box.fragile else { throw RoomListError(.stale) }
                default: throw RoomListError(.stale)
                }
            }
        }
    }

    /// A reviewed list is a single local decision, including all new rooms,
    /// per-item plans and empty cartons. A failure leaves no orphan rooms.
    public func saveRoomList(_ review: RoomListReview, context: CommandContext) throws {
        try dbQueue.write { db in
            guard try Self.launchState(db).id == review.householdID,
                  try WipedHouseholdRow.fetchOne(db, key: review.householdID.uuidString) == nil,
                  let board = try Self.readBoard(id: review.moveID, db: db)
            else { throw RoomListError(.stale) }
            let entries = try review.events(on: board, context: context)
            for entry in entries { try Self.appendCommand(entry, db: db) }
        }
    }

    /// Checking against the same transaction that appends is essential when
    /// another device edits details or corrects receipt during a review.
    public func saveHomeChange(_ action: HomeChange, context: CommandContext) throws {
        try dbQueue.write { db in
            guard let board = try Self.readBoard(id: action.moveID, db: db),
                  try HouseholdRow.fetchOne(db)?.toProjection()?.id == board.move.householdId,
                  try WipedHouseholdRow.fetchOne(db, key: board.move.householdId.uuidString) == nil
            else { throw HomeRecordError.stale }
            for entry in try action.entries(on: board, context: context) {
                try Self.appendOne(entry, db: db)
            }
        }
    }

    public func eraseStickerHistory(_ review: StickerReview, context: CommandContext) throws {
        try dbQueue.write { db in
            guard let board = try Self.readBoard(id: review.moveID, db: db),
                  try HouseholdRow.fetchOne(db)?.toProjection()?.id == review.householdID
            else { throw StickerError.stale }
            for entry in try review.eraseHistory(in: board, context: context) {
                try Self.appendOne(entry, db: db)
            }
        }
    }

    public func saveDates(_ proposal: DateChange, reviewed: DatePreview, context: CommandContext) throws {
        try dbQueue.write { db in
            guard let board = try Self.readBoard(id: proposal.moveID, db: db),
                  try HouseholdRow.fetchOne(db)?.toProjection()?.id == board.move.householdId
            else { throw DateChangeError.stale }
            for event in try proposal.events(on: board, reviewed: reviewed, context: context) {
                try Self.appendCommand(event, db: db)
            }
        }
    }

    /// Save the resident’s review, including any edits or erasure of loss values,
    /// against one current snapshot. A concurrent edit must be reviewed first.
    public func saveIssue(_ revision: IssueRevision, context: CommandContext) throws {
        try dbQueue.write { db in
            guard let board = try Self.readBoard(id: revision.moveID, db: db),
                  try HouseholdRow.fetchOne(db)?.toProjection()?.id == board.move.householdId
            else { throw IssueEditError.stale }
            for entry in try revision.changes(in: board, context: context) { try Self.appendCommand(entry, db: db) }
        }
    }

    /// Hold the selected household and the current move still from the
    /// final review through the last event and its outbox row.
    func withBoxWrite<T>(moveID: UUID, householdID: UUID, _ body: (MoveBoard, Database) throws -> T) throws -> T {
        try dbQueue.write { db in
            guard try Self.launchState(db).id == householdID,
                  let board = try Self.readBoard(id: moveID, db: db), board.move.householdId == householdID
            else { throw BoxLabelError.stale }
            return try body(board, db)
        }
    }

    /// Check the basis again under the writer lock. Unlike sync replay, a
    /// dropped local confirmation must leave the prior decision visible.
    @discardableResult
    public func saveSeparate(_ review: SeparateReview, context: CommandContext) throws -> UUID {
        try dbQueue.write { db in
            guard let board = try Self.helperBoard(review.moveID, review.householdID, db),
                  board.move.originHomeId == review.originID
            else { throw SeparateError.changed }
            let entry = try board.record(.separate(review), context: context)
            guard try EventRow.fetchOne(db, key: entry.id.uuidString) == nil,
                  try EventRow.filter(EventRow.Columns.streamId == entry.streamId.uuidString).fetchCount(db) == 0
            else { throw SeparateError.changed }
            try Self.appendCommand(entry, db: db)
            guard try EventRow.fetchOne(db, key: entry.id.uuidString)?.streamId == entry.streamId.uuidString,
                  let saved = try Self.helperBoard(review.moveID, review.householdID, db)
            else { throw SeparateError.timing }
            try review.requireApplied(entry, on: saved)
            return entry.streamId
        }
    }

    /// Inspect a selection as one decision. A replayed key, failed insert
    /// or record not reflected in the load must roll back every new line.
    public func saveInspection(_ review: BoxInspection, checked: Set<UUID>, context: CommandContext) throws {
        try dbQueue.write { db in
            guard let board = try Self.helperBoard(review.moveID, review.householdID, db)
            else { throw InspectionError.stale }
            let entries = try review.checked(checked, in: board, context: context)
            for entry in entries {
                guard try EventRow.fetchOne(db, key: entry.id.uuidString) == nil,
                      try EventRow.filter(EventRow.Columns.streamId == entry.streamId.uuidString).fetchCount(db) == 0
                else { throw InspectionError.stale }
                try Self.appendCommand(entry, db: db)
                guard try EventRow.fetchOne(db, key: entry.id.uuidString)?.streamId == entry.streamId.uuidString
                else { throw InspectionError.stale }
            }
            guard let current = try Self.readBoard(id: review.moveID, db: db) else { throw InspectionError.stale }
            try review.requireApplied(entries, checked: checked, on: current)
        }
    }

    /// Read a single consistent snapshot across all dependent projections.
    public func moveBoard(id: UUID) throws -> MoveBoard? {
        try dbQueue.read { try Self.readBoard(id: id, db: $0) }
    }

    /// Read the active owner and move together immediately before showing
    /// an export. Wiped households and stale windows cannot authorize a copy.
    public func helperBoard(id: UUID, household: UUID?) throws -> MoveBoard? {
        try dbQueue.read { try Self.helperBoard(id, household, $0) }
    }

    public func observeHelperBoard(id: UUID, household: UUID?) -> AsyncValueObservation<MoveBoard?> {
        ValueObservation.tracking { db in try Self.helperBoard(id, household, db) }.values(in: dbQueue)
    }

    private static func helperBoard(_ id: UUID, _ owner: UUID?, _ db: Database) throws -> MoveBoard? {
        guard let owner, (try? launchState(db).id) == owner,
              try WipedHouseholdRow.fetchOne(db, key: owner.uuidString) == nil,
              let board = try readBoard(id: id, db: db), board.move.householdId == owner else { return nil }
        return board
    }

    /// Item history is intentionally read only while checking a request.
    /// Bound the query to surviving origin lines and keep the SQLite read
    /// of the household, both documents and those events consistent.
    private static func shipment(on board: MoveBoard, chargeID: UUID, db: Database) throws -> ShipmentComparison {
        let owner = board.move.householdId
        let keys = board.items.map { $0.id.uuidString }
        var history: [EventEnvelope] = []
        for start in stride(from: 0, to: keys.count, by: 400) {
            let chunk = keys[start..<min(start + 400, keys.count)]
            let rows = try EventRow.filter(EventRow.Columns.householdId == owner.uuidString)
                .filter(EventRow.Columns.streamType == StreamType.item.rawValue)
                .filter(chunk.contains(EventRow.Columns.streamId)).fetchAll(db)
            history.append(contentsOf: try rows.map { try $0.decodeEnvelope() })
        }
        return try ShipmentComparison(board: board, chargeID: chargeID, history: history)
    }

    public func compareShipment(moveID: UUID, chargeID: UUID) throws -> ShipmentComparison {
        try dbQueue.read { db in
            guard let owner = try HouseholdRow.fetchOne(db)?.toProjection()?.id,
                  let board = try Self.helperBoard(moveID, owner, db) else { throw MoveInputError.reference }
            return try Self.shipment(on: board, chargeID: chargeID, db: db)
        }
    }

    /// Also observe events which change the past but leave the present
    /// projection unchanged. A missing request invalidates an open review.
    public func observeShipment(moveID: UUID, householdID: UUID, chargeID: UUID) -> AsyncValueObservation<ShipmentComparison?> {
        ValueObservation.tracking { db -> ShipmentComparison? in
            guard let board = try Self.helperBoard(moveID, householdID, db),
                  board.charges.contains(where: { $0.id == chargeID && $0.value.kind == .extraRequested })
            else { return nil }
            return try Self.shipment(on: board, chargeID: chargeID, db: db)
        }.values(in: dbQueue)
    }

    public func shipmentDraft(_ review: ShipmentComparison, includeRanges: Bool) throws -> String {
        try dbQueue.read { db in
            guard let board = try Self.helperBoard(review.moveID, review.householdID, db),
                  review.current(on: board) else { throw ShipmentEditError.stale }
            let current = try Self.shipment(on: board, chargeID: review.charge.id, db: db)
            guard review.sameEvidence(as: current),
                  !includeRanges || current.history?.draftLabel != nil else { throw ShipmentEditError.stale }
            let text = current.requestText(board, includeRanges: includeRanges)
            guard !text.isEmpty else { throw ShipmentEditError.stale }
            return text
        }
    }

    /// This is a correction of what the resident recorded, never a new
    /// mover offer. An older clock, retired command or concurrent edit
    /// cannot produce a successful correction that is not current.
    @discardableResult
    public func saveShipment(_ edit: ShipmentEdit, context: CommandContext) throws -> UUID {
        let source = edit.source
        return try dbQueue.write { db in
            guard let board = try Self.helperBoard(source.moveID, source.householdID, db) else {
                throw ShipmentEditError.stale
            }
            let event = try edit.event(on: board, context: context)
            guard let original = board.entries.first(where: { $0.streamId == source.id }),
                  EventOrder.isOrderedBefore(original, event),
                  try EventRow.fetchOne(db, key: event.id.uuidString) == nil,
                  try EventRow.filter(EventRow.Columns.streamId == event.streamId.uuidString).fetchCount(db) == 0
            else { throw ShipmentEditError.stale }
            try Self.appendCommand(event, db: db)
            guard let saved = try Self.helperBoard(source.moveID, source.householdID, db),
                  let latest = ShipmentEntry(saved, entry: source.id),
                  latest.includesLatest(event),
                  saved.reading(for: source.id) == latest.reading,
                  saved.measurements[source.id]?.id == (latest.hasFigures ? event.streamId : nil)
            else { throw ShipmentEditError.stale }
            return event.streamId
        }
    }

    /// The OS choice and inventory stay separate. Re-reading the expected
    /// choices also protects a delayed permission prompt from another edit.
    func setPhoneReminders(_ options: PhoneReminderOptions, for id: UUID, household: UUID,
                           expected: PhoneReminderOptions) throws {
        try dbQueue.write { db in
            let holder = household.uuidString
            guard try HouseholdRow.fetchOne(db)?.toProjection()?.id == household,
                  try WipedHouseholdRow.fetchOne(db, key: holder) == nil,
                  try MoveRow.fetchOne(db, key: id.uuidString)?.householdId == holder else {
                throw PhoneReminderError.changed
            }
            let stored = try PhoneOptIn.fetchOne(db, key: id.uuidString)
            guard stored?.householdId == holder || stored == nil,
                  stored?.options ?? .init() == expected else { throw PhoneReminderError.changed }
            if options.active {
                try PhoneOptIn(moveID: id, household: household, options: options).save(db)
            } else {
                try PhoneOptIn.deleteOne(db, key: id.uuidString)
            }
        }
    }

    public func phoneReminders(household: UUID) throws -> PhoneReminderLedger {
        try dbQueue.read { db in try Self.phoneReminders(household: household, db: db) }
    }

    func observePhoneReminders(household: UUID) -> AsyncValueObservation<PhoneReminderLedger> {
        ValueObservation.tracking { db in try Self.phoneReminders(household: household, db: db) }
            .removeDuplicates().values(in: dbQueue)
    }

    /// GRDB expands tracking to the events and projections of moves with
    /// active choices. An untouched installation observes no move records.
    private static func phoneReminders(household: UUID, db: Database) throws -> PhoneReminderLedger {
        guard try HouseholdRow.fetchOne(db)?.toProjection()?.id == household,
              try WipedHouseholdRow.fetchOne(db, key: household.uuidString) == nil else { throw PhoneReminderError.changed }
        var result = PhoneReminderLedger(household: household)
        let active = try PhoneOptIn.filter(Column("householdId") == household.uuidString).fetchAll(db)
        let today = CalendarDate.civil(Date())
        for record in active {
            guard let moveID = UUID(uuidString: record.moveId), record.options.active,
                  let board = try readBoard(id: moveID, db: db), board.move.householdId == household else { continue }
            result.preferences[moveID] = record.options
            result.sources[moveID] = PhoneReminderDates(board, options: record.options, today: today)
        }
        return result
    }

    public func custodyTrail(move: UUID, household: UUID) throws -> CustodyTrail {
        try dbQueue.read { try CustodyStorage.review(move, household: household, db: $0) }
    }

    public func observeCustody(move: UUID, household: UUID) -> AsyncValueObservation<CustodyTrail> {
        ValueObservation.tracking { db in try CustodyStorage.review(move, household: household, db: db) }
            .removeDuplicates().values(in: dbQueue)
    }

    public func observeMoveBoard(id: UUID) -> AsyncValueObservation<MoveBoard?> {
        ValueObservation.tracking { db in try Self.readBoard(id: id, db: db) }.values(in: dbQueue)
    }

    private static func currentPair(_ pair: ConditionPair, draft: InspectionSource?, db: Database) throws -> Bool {
        let review = pair.review
        guard try HouseholdRow.fetchOne(db)?.toProjection()?.id == review.householdID,
              try WipedHouseholdRow.fetchOne(db, key: review.householdID.uuidString) == nil,
              let board = try readBoard(id: review.moveID, db: db) else { return false }
        return (try? pair.check(on: board, draft: draft)) != nil
    }

    func observePair(_ pair: ConditionPair, draft: InspectionSource?) -> AsyncValueObservation<Bool> {
        ValueObservation.tracking { db in try Self.currentPair(pair, draft: draft, db: db) }
            .removeDuplicates().values(in: dbQueue)
    }

    func requireCurrentPair(_ pair: ConditionPair, draft: InspectionSource?) throws {
        guard try dbQueue.read({ db in try Self.currentPair(pair, draft: draft, db: db) })
        else { throw PhotoReviewError.stale }
    }

    private static func readBoard(id: UUID, db: Database) throws -> MoveBoard? {
        guard let move = try MoveRow.fetchOne(db, key: id.uuidString)?.toProjection() else { return nil }
        let household = move.householdId.uuidString
        let home = move.originHomeId.uuidString
        let homes = [home, move.destinationHomeId.uuidString]
        let entries = try EventRow.filter(EventRow.Columns.householdId == household)
            .filter(EventRow.Columns.streamType == StreamType.moveEntry.rawValue)
            .fetchAll(db).map { try $0.decodeEnvelope() }
        // Read revision IDs in the same snapshot as the projected addresses.
        // The board never carries the household's address history.
        let edits = try EventRow.filter(EventRow.Columns.householdId == household)
            .filter(EventRow.Columns.type == "home.address_set" ||
                (EventRow.Columns.type == "move.date_window_changed" && EventRow.Columns.streamId == id.uuidString))
            .fetchAll(db).map { try $0.decodeEnvelope() }
        return try MoveBoard(
            move: move,
            homes: HomeRow.filter(HomeRow.Columns.householdId == household).fetchAll(db).compactMap { try $0.toProjection() },
            rooms: RoomRow.filter(homes.contains(RoomRow.Columns.homeId)).fetchAll(db).compactMap { $0.toProjection() },
            items: ItemRow.filter(homes.contains(ItemRow.Columns.homeId)).fetchAll(db).compactMap { $0.toProjection() },
            boxes: BoxRow.filter(BoxRow.Columns.homeId == home).fetchAll(db).compactMap { $0.toProjection() },
            captures: CaptureRow.filter(homes.contains(CaptureRow.Columns.homeId)).fetchAll(db).compactMap { $0.toProjection() },
            documents: DocumentRow.filter(DocumentRow.Columns.moveId == id.uuidString).fetchAll(db).compactMap { $0.toProjection() },
            events: entries, routeRevision: .init(edits, for: move)
        )
    }
}

/// A new move can start with a selection of received items. Earlier moves
/// already made from that home are visible before committing another copy.
public struct NextMoveStart: Sendable {
    public struct Existing: Identifiable, Hashable, Sendable {
        public let id: UUID
        public let title: String
        public let pickup: DateWindow?
        public let stage: MoveStageChangedStage
    }

    public var draft: NextMoveDraft
    public let existing: [Existing]
    public var createSeparate = false
    public var ready: Bool { draft.canStart && (existing.isEmpty || createSeparate) }

    fileprivate init(_ board: MoveBoard, existing: [Existing]) {
        draft = .init(review: .init(board))
        self.existing = existing
    }
}

extension HouseholdStore {
    private static func priorStarts(from source: UUID, household: UUID, db: Database) throws -> [NextMoveStart.Existing] {
        let created = try EventRow.filter(EventRow.Columns.householdId == household.uuidString)
            .filter(EventRow.Columns.streamType == StreamType.move.rawValue && EventRow.Columns.type == "move.created")
            .fetchAll(db).map { try $0.decodeEnvelope() }
        var options: [NextMoveStart.Existing] = []
        for event in EventOrder.sorted(created).reversed() where event.priorMoveID == source {
            guard let board = try readBoard(id: event.streamId, db: db), board.move.householdId == household else {
                throw NextMoveError.stale
            }
            func area(_ address: Address?, fallback: String) -> String {
                guard let address else { return fallback }
                let text = [address.city, address.region].filter { !$0.isEmpty }.joined(separator: ", ")
                return text.isEmpty ? fallback : text
            }
            let from = area(board.origin?.address, fallback: "Origin open")
            let to = area(board.destination?.address, fallback: "Destination open")
            options.append(.init(id: board.move.id, title: from + " → " + to, pickup: board.pickup, stage: board.stage))
        }
        return options
    }

    public func reviewNextMove(from source: UUID) throws -> NextMoveStart {
        try dbQueue.read { db in
            guard let board = try Self.readBoard(id: source, db: db),
                  try HouseholdRow.fetchOne(db)?.toProjection()?.id == board.move.householdId else { throw NextMoveError.stale }
            return try .init(board, existing: Self.priorStarts(from: source, household: board.move.householdId, db: db))
        }
    }

    /// A double tap, a newly arrived delivery correction and a new start
    /// already synced from another device must all be detected at write time.
    public func openNextMove(_ user: NextMoveStart, origin: Address, destination: Address,
                             when date: DateWindow?, context: CommandContext) throws -> UUID {
        try dbQueue.write { db in
            let review = user.draft.review, household = review.household
            guard let board = try Self.readBoard(id: review.sourceID, db: db),
                  board.move.householdId == household, try HouseholdRow.fetchOne(db)?.toProjection()?.id == household,
                  try WipedHouseholdRow.fetchOne(db, key: household.uuidString) == nil else { throw NextMoveError.stale }
            let previous = try Self.priorStarts(from: review.sourceID, household: household, db: db)
            guard previous == user.existing, previous.isEmpty || user.createSeparate else { throw NextMoveError.alreadyStarted }
            let batch = try user.draft.prepare(on: board, origin: origin, destination: destination, when: date, context: context)
            guard try MoveRow.fetchOne(db, key: batch.id.uuidString) == nil else { throw NextMoveError.alreadyStarted }
            for record in batch.events { try Self.appendOne(record, db: db) }
            guard let created = try Self.readBoard(id: batch.id, db: db), created.move.householdId == household,
                  created.items.count == user.draft.selected.count, created.rooms.count == user.draft.groupCount,
                  created.origin?.address == origin, created.destination?.address == destination
            else { throw NextMoveError.stale }
            return batch.id
        }
    }
}

extension HouseholdStore {
    static func readQuoteReview(_ id: UUID, db: Database) throws -> QuoteReview {
        guard let doc = try DocumentRow.fetchOne(db, key: id.uuidString)?.toProjection(),
            try Self.launchState(db).id == doc.householdId,
            let move = try MoveRow.fetchOne(db, key: doc.moveId.uuidString)?.toProjection(),
            move.householdId == doc.householdId, try !Self.streamHasTombstone(streamId: id, db: db)
        else { throw MoveInputError.reference }
        let types = [
            "quote.extracted", "quote.fact_confirmed", "quote.fact_corrected", "quote.figure_reviewed", "quote.schedule_reviewed", "document.classified",
            "document.received",
        ]
        let rows = try EventRow.filter(EventRow.Columns.householdId == doc.householdId.uuidString)
            .filter(EventRow.Columns.streamId == id.uuidString)
            .filter(EventRow.Columns.streamType == StreamType.document.rawValue)
            .filter(types.contains(EventRow.Columns.type)).fetchAll(db).map { try $0.decodeEnvelope() }
        let review = try QuoteReview(document: doc, readings: rows, proposal: nil)
        guard let p = rows.first(where: { $0.id == review.readingID })?.proposalId,
            let suggestion = try ProposalRow.fetchOne(db, key: p.uuidString)?.toProposal()
        else { return review }
        return try QuoteReview(document: doc, readings: rows, proposal: suggestion)
    }

    /// Read once when opening the sheet. Rechecking the identical snapshot
    /// inside the write catches even a re-extraction with the same values.
    public func quoteReview(_ id: UUID) throws -> QuoteReview {
        try dbQueue.read { try Self.readQuoteReview(id, db: $0) }
    }

    public func saveQuoteReview(_ review: QuoteReview, edit: QuoteEdit, context: CommandContext) throws {
        try dbQueue.write { db in
            let id = review.document.id
            guard try Self.readQuoteReview(id, db: db) == review else { throw MoveInputError.reference }
            let event = try review.event(edit, context: context)
            try Self.appendCommand(event, db: db)
            let path: String
            let value: String
            switch event.event {
            case .quoteFactConfirmed(let e):
                path = e.factPath
                value = e.value
            case .quoteFactCorrected(let e):
                path = e.factPath
                value = e.value
            case .quoteScheduleReviewed(let update):
                guard case .schedule(let dates) = edit, update.readingId == review.readingID,
                    let after = try DocumentRow.fetchOne(db, key: id.uuidString)?.toProjection(),
                    dates.isRecorded(in: after.quoteSchedule)
                else { throw MoveInputError.reference }
                if var proposal = review.proposal, proposal.candidates.contains(where: { candidate in
                    guard let stop = QuoteStop(rawValue: candidate.factPath) else { return false }
                    return stop == .pickup ? update.pickup != nil : update.delivery != nil
                }) {
                    proposal.status = .edited
                    try ProposalRow(proposal: proposal).update(db)
                }
                return
            case .quoteFigureReviewed(let e):
                if e.operation == .checkList {
                    guard let doc = try DocumentRow.fetchOne(db,key:id.uuidString)?.toProjection(),
                          doc.figures.breakdownNote == nil else { throw MoveInputError.reference }
                    return
                }
                path = e.factPath
                value = e.value ?? CommitPolicy.lineItemExcludedValue
            default: throw MoveInputError.invalid
            }
            guard let doc = try DocumentRow.fetchOne(db, key: id.uuidString)?.toProjection(),
                doc.confirmedFacts[path] == value
            else { throw MoveInputError.reference }
            if var proposal = review.proposal,
                event.proposalId == proposal.id || proposal.candidates.contains(where: { $0.factPath == path }) {
                proposal.status = .edited
                try ProposalRow(proposal: proposal).update(db)
            }
        }
    }
}

extension HouseholdStore {
    private static func readQuoteLetter(_ id:UUID, now:Date, db:Database) throws -> QuoteLetter {
        let review = try readQuoteReview(id, db:db)
        guard let board = try readBoard(id:review.document.moveId,db:db),
              let household = try HouseholdRow.fetchOne(db)?.toProjection()
        else { throw MoveInputError.reference }
        return try QuoteLetter(review,board:board,household:household,now:now)
    }

    public func quoteLetter(_ id:UUID, now:Date = Date()) throws -> QuoteLetter {
        try dbQueue.read { try Self.readQuoteLetter(id,now:now,db:$0) }
    }

    public func saveQuoteLetter(_ letter:QuoteLetter, keeping selected:Set<String>, text:String,
                                context:CommandContext) throws -> UUID {
        try dbQueue.write { db in
            guard try Self.readQuoteLetter(letter.documentID,now:Date(),db:db) == letter else {
                throw MoveInputError.reference
            }
            let event = try letter.draft(keeping:selected,text:text,context:context)
            try Self.appendCommand(event,db:db)
            guard case .messageDrafted(let payload) = event.event else { throw MoveInputError.invalid }
            return payload.messageId
        }
    }
}

extension HouseholdStore {
    /// Re-read in one snapshot. A name or a checkmark from a different move
    /// must never carry over, even when two moves use the same old home.
    public func offlineList(move: UUID, household: UUID) throws -> OfflineList {
        try dbQueue.read { db in
            guard try Self.launchState(db).id == household, let board = try Self.readBoard(id: move, db: db),
                board.move.householdId == household
            else { throw FileRecoveryError.changed }
            return OfflineList(board)
        }
    }

    func originalPermission(_ file: OriginalFile) throws -> OriginalPermission {
        try dbQueue.read { try Self.originalPermission(file, db: $0) }
    }

    private static func originalPermission(_ file: OriginalFile, db: Database) throws -> OriginalPermission {
        let scope = file.id
        let household = scope.household.uuidString
        let subject = scope.subject.uuidString
        let active = try launchState(db)
        guard active.id == scope.household, try WipedHouseholdRow.fetchOne(db, key: household) == nil,
            let move = try MoveRow.fetchOne(db, key: scope.move.uuidString)?.toProjection(),
            move.householdId == scope.household, try !streamHasTombstone(streamId: scope.subject, db: db)
        else { throw FileRecoveryError.changed }

        // A received record may have no local upload row. In that case
        // require the server timestamp on the original event to fetch.
        var confirmed: Bool?
        if scope.document {
            guard let current = try DocumentRow.fetchOne(db, key: subject)?.toProjection(),
                OriginalFile(move: move, document: current) == file
            else { throw FileRecoveryError.changed }
            if let row = try DocumentBlobRow.fetchOne(db, key: subject) {
                guard row.householdId == household, row.byteCount == file.bytes,
                    let state = DocumentBlobSyncState(rawValue: row.state), state != .pendingDeletion
                else { throw FileRecoveryError.changed }
                confirmed = state == .uploaded
            }
        } else {
            guard let current = try CaptureRow.fetchOne(db, key: subject)?.toProjection(),
                OriginalFile(move: move, capture: current) == file
            else { throw FileRecoveryError.changed }
            if let row = try BlobRow.fetchOne(db, key: subject) {
                guard row.householdId == household, row.byteCount == file.bytes,
                    let state = BlobSyncState(rawValue: row.state), state != .pendingDeletion
                else { throw FileRecoveryError.changed }
                confirmed = state == .uploaded
            }
        }
        guard active == .established(scope.household) else { return .localOnly }
        if confirmed == nil {
            let discriminator = scope.document ? "document.received" : "capture.added"
            let source = try EventRow.filter(EventRow.Columns.householdId == household)
                .filter(EventRow.Columns.streamId == subject).filter(EventRow.Columns.type == discriminator)
                .limit(2).fetchAll(db)
            confirmed = source.count == 1 && source.first?.recordedAt != nil
        }
        guard confirmed == true else { return .pending }
        guard let account = try HouseholdAccountBindingRow.fetchOne(db, key: household)?.accountId,
            CloudScope.valid(account)
        else { return .unbound }
        return .bound(account)
    }

    /// Serialize final installation with move/subject removal. No events,
    /// grants, new upload rows or revisions. Only an existing missing-file
    /// warning can be cleared. All expensive validation precedes this write.
    func restoreOriginal(_ file: OriginalFile, permission: OriginalPermission,
                         destination: SharedDestination? = nil, install: @Sendable () throws -> Void)
        throws
    {
        try dbQueue.write { db in
            guard try Self.originalPermission(file, db: db) == permission else { throw FileRecoveryError.changed }
            if let destination {
                let live = try Self.helperBoard(file.id.move, file.id.household, db)
                guard destination.matches(live) else { throw DocumentImportIssue.changed }
            }
            let subject = file.id.subject.uuidString
            if file.id.document {
                if var row = try DocumentBlobRow.fetchOne(db, key: subject), row.missingFile {
                    row.missingFile = false
                    try row.update(db)
                }
            } else if var row = try BlobRow.fetchOne(db, key: subject), row.missingFile {
                row.missingFile = false
                try row.update(db)
            }
            try install()
        }
    }
}

extension HouseholdStore {
    /// Approval binds to one household, shipment, source and journal revision.
    /// A note without its own committed entry must never appear as saved.
    public func saveWeightNote(_ note: WeightNote, context: CommandContext) throws -> UUID {
        try dbQueue.write { db in
            guard let board = try Self.helperBoard(note.moveID, note.householdID, db) else {
                throw WeightProblem(.stale)
            }
            let event = try note.event(in: board, context: context)
            guard try EventRow.fetchOne(db, key: event.id.uuidString) == nil else { throw WeightProblem(.stale) }
            try Self.appendCommand(event, db: db)
            guard let saved = try Self.helperBoard(note.moveID, note.householdID, db),
                saved.journal.contains(where: {
                    $0.id == event.streamId && $0.value.kind == .paperwork && $0.value.detail == note.detail
                        && $0.value.captureId == nil
                })
            else { throw WeightProblem(.stale) }
            return event.streamId
        }
    }
}
