import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// The household database's schema. One migration per phase; a later phase adds a new
/// migration, and never edits an earlier one, per GRDB's migrator contract.
enum Migrations {
    static func migrator() -> DatabaseMigrator {
        var migrator = DatabaseMigrator()

        migrator.registerMigration("v1_eventsAndProjections") { db in
            try db.create(table: EventRow.databaseTableName) { t in
                t.column("id", .text).primaryKey()
                t.column("householdId", .text).notNull().indexed()
                t.column("streamType", .text).notNull()
                t.column("streamId", .text).notNull().indexed()
                t.column("hlc", .text).notNull()
                t.column("deviceId", .text).notNull()
                t.column("occurredAt", .datetime).notNull()
                t.column("recordedAt", .datetime)
                t.column("type", .text).notNull()
                t.column("envelopeJSON", .blob).notNull()
                t.column("syncState", .text).notNull()
            }

            try db.create(table: HouseholdRow.databaseTableName) { t in
                t.column("id", .text).primaryKey()
                t.column("name", .text)
            }

            try db.create(table: HomeRow.databaseTableName) { t in
                t.column("id", .text).primaryKey()
                t.column("householdId", .text).notNull().indexed()
                t.column("addressJSON", .blob).notNull()
                t.column("kind", .text)
            }

            try db.create(table: MoveRow.databaseTableName) { t in
                t.column("id", .text).primaryKey()
                t.column("householdId", .text).notNull().indexed()
                t.column("originHomeId", .text).notNull()
                t.column("destinationHomeId", .text).notNull()
                t.column("dateWindowJSON", .blob)
                t.column("captureIntent", .text)
            }

            // CKSyncEngine's own opaque state (CKSyncEngine.State.Serialization), persisted so a
            // relaunch resumes sync instead of re-fetching everything. One row per container;
            // `CloudKitSyncTransport` is the only reader/writer.
            try db.create(table: SyncEngineStateRow.databaseTableName) { t in
                t.column("id", .text).primaryKey()
                t.column("stateData", .blob)
            }
        }

        // Phase 1c: rooms, captures and their encrypted blobs (docs/briefs/
        // phase-1c-capture-and-encrypted-blobs.md).
        migrator.registerMigration("v2_roomsCapturesAndBlobs") { db in
            try db.create(table: RoomRow.databaseTableName) { t in
                t.column("id", .text).primaryKey()
                t.column("householdId", .text).notNull().indexed()
                t.column("homeId", .text).notNull().indexed()
                t.column("name", .text).notNull()
                t.column("kind", .text).notNull()
            }

            try db.create(table: CaptureRow.databaseTableName) { t in
                t.column("id", .text).primaryKey()
                t.column("householdId", .text).notNull().indexed()
                t.column("homeId", .text).notNull()
                t.column("roomId", .text).notNull().indexed()
                t.column("moveId", .text)
                t.column("mediaType", .text).notNull()
                t.column("widthPx", .integer).notNull()
                t.column("heightPx", .integer).notNull()
                t.column("byteCount", .integer).notNull()
                t.column("sha256", .text).notNull()
                t.column("takenAt", .datetime).notNull()
                t.column("custodyPoint", .text).notNull()
                t.column("source", .text).notNull()
            }

            // Sync-state bookkeeping for encrypted blobs; the ciphertext itself lives in a local
            // file owned by `CaptureBlobStore`, keyed by captureId, not in this database.
            try db.create(table: BlobRow.databaseTableName) { t in
                t.column("captureId", .text).primaryKey()
                t.column("householdId", .text).notNull().indexed()
                t.column("state", .text).notNull()
                t.column("quotaExceeded", .boolean).notNull().defaults(to: false)
                t.column("byteCount", .integer).notNull()
                t.column("createdAt", .datetime).notNull()
            }

            // Event ids still awaiting a remote CloudKit delete request (physical deletion,
            // ADR-0007), populated when a `capture.deleted` event is first processed and drained
            // once `SyncTransport.deleteEvents` confirms it.
            try db.create(table: PendingEventDeletionRow.databaseTableName) { t in
                t.column("eventId", .text).primaryKey()
                t.column("captureId", .text).notNull().indexed()
                t.column("createdAt", .datetime).notNull()
            }
        }

        // Fix round 1 item 4: a `pendingUpload` blob with no local file gets a distinct, UI-
        // visible `missingFile` flag instead of `uploadPendingBlobs` looping over it silently
        // forever. A new migration, per GRDB's "never edit an earlier one" contract - v2 already
        // shipped in PR #5.
        migrator.registerMigration("v3_blobMissingFileFlag") { db in
            try db.alter(table: BlobRow.databaseTableName) { t in
                t.add(column: "missingFile", .boolean).notNull().defaults(to: false)
            }
        }

        // Fix round 2 item 7 ("Apple ID switch"): binds a household to the iCloud account id it
        // was created or adopted under, so a later sign-out or switch to a different account can
        // be detected rather than silently uploading into the wrong account.
        migrator.registerMigration("v4_householdAccountBinding") { db in
            try db.create(table: HouseholdAccountBindingRow.databaseTableName) { t in
                t.column("householdId", .text).primaryKey()
                t.column("accountId", .text).notNull()
            }
        }

        // Fix round 2 item 6 ("discovery never guesses"): a household created through the
        // "Start fresh on this device" escape hatch is flagged until the owner explicitly
        // confirms it - presence of a row means `HouseholdSyncer.syncOnce` must not upload
        // anything for it yet.
        migrator.registerMigration("v5_householdLocalOnlyUnconfirmed") { db in
            try db.create(table: HouseholdLocalOnlyRow.databaseTableName) { t in
                t.column("householdId", .text).primaryKey()
            }
        }

        // Phase 1b-iOS: the Proposal/commit-policy machinery (docs/briefs/
        // phase-1b-ios-quote-flow.md). Local only, like v5's table above - never synced.
        migrator.registerMigration("v6_proposals") { db in
            try db.create(table: ProposalRow.databaseTableName) { t in
                t.column("id", .text).primaryKey()
                t.column("householdId", .text).notNull().indexed()
                t.column("documentId", .text).notNull().indexed()
                t.column("status", .text).notNull().indexed()
                t.column("proposalJSON", .blob).notNull()
            }

            try db.create(table: DocumentRow.databaseTableName) { t in
                t.column("id", .text).primaryKey()
                t.column("householdId", .text).notNull().indexed()
                t.column("moveId", .text).notNull().indexed()
                t.column("sha256", .text).notNull()
                t.column("pageCount", .integer).notNull()
                t.column("byteCount", .integer).notNull()
                t.column("channel", .text).notNull()
                t.column("receivedAt", .datetime).notNull()
                t.column("kind", .text)
                t.column("classificationConfidence", .double)
                t.column("quoteExtractionJSON", .blob)
                t.column("confirmedFactsJSON", .blob).notNull()
            }
        }

        // Fix round 1 items 5/8: per-document import/processing attempt counters and quarantine
        // state - local only, like v5/v6 above, never synced. Keyed by documentId alone (not a
        // composite key) since a document's id is itself deterministic from its content
        // (DeterministicID.deriveFromSHA256), so retrying the same file always targets the same
        // row rather than creating a new one.
        migrator.registerMigration("v7_documentProcessingAttempts") { db in
            try db.create(table: DocumentProcessingAttemptRow.databaseTableName) { t in
                t.column("documentId", .text).primaryKey()
                t.column("householdId", .text).notNull().indexed()
                t.column("importAttempts", .integer).notNull().defaults(to: 0)
                t.column("processingAttempts", .integer).notNull().defaults(to: 0)
                t.column("quarantined", .boolean).notNull().defaults(to: false)
                t.column("lastError", .text)
                t.column("updatedAt", .datetime).notNull()
            }
        }

        // Fix round 2 item 4 ("keep only the hash plus the error"): the plaintext's SHA-256,
        // recorded as soon as it's known - once an undeliverable file is removed from the
        // inbox, this is the only thing left that identifies what it was. Nullable: an existing
        // row from before this column existed simply has no hash to show.
        migrator.registerMigration("v8_documentProcessingAttemptSha256") { db in
            try db.alter(table: DocumentProcessingAttemptRow.databaseTableName) { t in
                t.add(column: "sha256", .text)
            }
        }

        // Phase 1c-review: confirmed inventory items (docs/briefs/phase-1c-inventory-review.md).
        // `InventoryProposal`s are local only, like `v6_proposals`' table above - never synced.
        migrator.registerMigration("v9_itemsAndInventoryProposals") { db in
            try db.create(table: ItemRow.databaseTableName) { t in
                t.column("id", .text).primaryKey()
                t.column("householdId", .text).notNull().indexed()
                t.column("homeId", .text).notNull().indexed()
                t.column("roomId", .text).notNull().indexed()
                t.column("label", .text).notNull()
                t.column("category", .text).notNull()
                t.column("quantity", .integer).notNull()
                t.column("quantityIsEstimate", .boolean).notNull()
                t.column("volumeJSON", .blob).notNull()
                t.column("weightJSON", .blob).notNull()
                t.column("dimensionRangeJSON", .blob)
                t.column("fragile", .boolean).notNull()
                t.column("disassemblyNotes", .text)
            }

            try db.create(table: InventoryProposalRow.databaseTableName) { t in
                t.column("id", .text).primaryKey()
                t.column("householdId", .text).notNull().indexed()
                t.column("roomId", .text).notNull().indexed()
                t.column("inventoryProposalJSON", .blob).notNull()
            }
        }

        // Phase 1d-wiring: a quote's FMCSA vendor registration (`vendor.verified`) and its full
        // analysis (`quote.analyzed`) - docs/briefs/phase-1d-wiring.md. Nullable, like
        // `quoteExtractionJSON` above: `nil` until their event commits.
        migrator.registerMigration("v10_documentVendorAndAnalysis") { db in
            try db.alter(table: DocumentRow.databaseTableName) { t in
                t.add(column: "vendorRegistrationJSON", .blob)
                t.add(column: "analysisJSON", .blob)
            }
        }

        // RoomPlan 1 (docs/briefs/roomplan-1-capture-per-room.md): a `roomplan_summary` capture
        // has no pixels, so `widthPx`/`heightPx` become nullable - honest for what they are
        // (schemas/events/CaptureAdded.schema.json's own change), never a fabricated 0x0. SQLite
        // has no `ALTER COLUMN`, and GRDB's own `TableAlteration` only ever adds/renames/drops a
        // column (never relaxes `NOT NULL`), so this is the standard SQLite table-recreation
        // migration: a fresh table with the new, nullable columns, copy every existing row across
        // (every current row has a real width/height, so nothing here is lossy), drop the old
        // table, rename the new one into its place. A new migration, per this file's own "never
        // edit an earlier one" rule - v2 already shipped.
        migrator.registerMigration("v11_captureDimensionsNullable") { db in
            try db.create(table: "captures_v11") { t in
                t.column("id", .text).primaryKey()
                t.column("householdId", .text).notNull().indexed()
                t.column("homeId", .text).notNull()
                t.column("roomId", .text).notNull().indexed()
                t.column("moveId", .text)
                t.column("mediaType", .text).notNull()
                t.column("widthPx", .integer)
                t.column("heightPx", .integer)
                t.column("byteCount", .integer).notNull()
                t.column("sha256", .text).notNull()
                t.column("takenAt", .datetime).notNull()
                t.column("custodyPoint", .text).notNull()
                t.column("source", .text).notNull()
            }
            try db.execute(
                sql: """
                    INSERT INTO captures_v11
                        (id, householdId, homeId, roomId, moveId, mediaType, widthPx, heightPx, byteCount, sha256, takenAt, custodyPoint, source)
                    SELECT id, householdId, homeId, roomId, moveId, mediaType, widthPx, heightPx, byteCount, sha256, takenAt, custodyPoint, source
                    FROM captures
                    """
            )
            try db.drop(table: CaptureRow.databaseTableName)
            try db.rename(table: "captures_v11", to: CaptureRow.databaseTableName)
        }

        // TestFlight brief (docs/briefs/testflight-document-sync-and-household-setup.md):
        // documents' encrypted blobs get the same CloudKit lifecycle captures already have -
        // `documentBlobs` is `BlobRow`'s exact counterpart, a separate table so a document id and
        // a capture id can never collide on one primary key. Renumbered to v12 (was v11) when
        // merging with main's v11_captureDimensionsNullable (#25) - nothing had shipped, so the
        // rename was safe.
        migrator.registerMigration("v12_documentBlobs") { db in
            try db.create(table: DocumentBlobRow.databaseTableName) { t in
                t.column("documentId", .text).primaryKey()
                t.column("householdId", .text).notNull().indexed()
                t.column("state", .text).notNull()
                t.column("quotaExceeded", .boolean).notNull().defaults(to: false)
                t.column("missingFile", .boolean).notNull().defaults(to: false)
                t.column("byteCount", .integer).notNull()
                t.column("createdAt", .datetime).notNull()
            }
        }

        // Fix round 1 (M2/M3, security review, PR #24 fix round). Renumbered to v13 (was v12)
        // for the same reason as v12 above.
        // - `pendingEventDeletions.captureId` is renamed to `subjectId` - it was never actually
        //   specific to captures (`PendingEventDeletionRow`'s own doc comment), and M2 now also
        //   uses this table for a document's content events, not just a capture's own
        //   `capture.added`.
        // - `householdChooserDismissals` remembers an owner's "keep using this device's
        //   household" decision (M3), keyed by the local household id, so the chooser doesn't
        //   come back on every foreground for the exact same set of other household ids.
        migrator.registerMigration("v13_pendingEventDeletionSubjectIdAndChooserDismissals") { db in
            try db.alter(table: PendingEventDeletionRow.databaseTableName) { t in
                t.rename(column: "captureId", to: "subjectId")
            }
            try db.create(table: HouseholdChooserDismissalRow.databaseTableName) { t in
                t.column("householdId", .text).primaryKey()
                t.column("otherIdsCSV", .text).notNull()
            }
        }

        // Fix round 2 (N1, security re-review): `wipedHouseholds` is the deny-list
        // `WipedHouseholdRow`'s own doc comment describes - populated by
        // `HouseholdStore.wipeLocalHouseholdCompletely`, checked by `appendOne`/`saveProposal`.
        migrator.registerMigration("v14_wipedHouseholds") { db in
            try db.create(table: WipedHouseholdRow.databaseTableName) { t in
                t.column("householdId", .text).primaryKey()
            }
        }

        // Phase 2b ("Make everything fit", docs/briefs/phase-2b-make-everything-fit.md): a home's
        // approximate size (`home.size_set`, nullable until that event commits) and an item's
        // move disposition (`item.disposition_set`, defaulting to "undecided" for every existing
        // row - the same default `ItemProjection.disposition` uses when no such event has ever
        // been written). Fix round 1: renumbered to v15 (was v12) and registered after v14 -
        // main had already shipped v12_documentBlobs, v13_pendingEventDeletionSubjectIdAnd-
        // ChooserDismissals and v14_wipedHouseholds (PR #24) by the time this merged.
        migrator.registerMigration("v15_homeSizeAndItemDisposition") { db in
            try db.alter(table: HomeRow.databaseTableName) { t in
                t.add(column: "sizeJSON", .blob)
            }
            try db.alter(table: ItemRow.databaseTableName) { t in
                t.add(column: "disposition", .text).notNull().defaults(to: "undecided")
            }
        }

        // Phase 2c (docs/briefs/phase-2c-questions-to-send.md): "Questions to send this mover"
        // drafts and sends, folded into each document's own `messages` (`DocumentProjector`), the
        // same JSON-blob-column shape `v10_documentVendorAndAnalysis` uses for
        // `vendorRegistrationJSON`/`analysisJSON` - non-null, like `confirmedFactsJSON`: an empty
        // array, not null, when a quote has no drafts yet. Registered after v15 (Phase 2b, "Make
        // everything fit") - per this phase's own brief, a parallel phase might land v15 first;
        // it did (PR #31), so this one is v16.
        migrator.registerMigration("v16_documentMessages") { db in
            try db.alter(table: DocumentRow.databaseTableName) { t in
                t.add(column: "messagesJSON", .blob).notNull().defaults(to: Data("[]".utf8))
            }
        }

        // Phase 2d-2 (docs/briefs/phase-2d-diy-and-container-moves.md "Boxes as subjects"):
        // labeled moving boxes get their own table, mirroring `BoxProjection`. `captureIdsJSON`/
        // `itemIdsJSON`/`custodyJSON` are encoded blobs, like `ItemRow`'s own range columns -
        // GRDB has no native array/map column type. Named v18 per this phase's own brief (v16 is
        // Phase 2c's migration, landed first as PR #35; v17 is Phase 2d-1's, a parallel branch
        // not yet merged - this reserves v18 rather than v17 so a later v17 merge doesn't need to
        // renumber this one).
        migrator.registerMigration("v18_boxes") { db in
            try db.create(table: BoxRow.databaseTableName) { t in
                t.column("id", .text).primaryKey()
                t.column("householdId", .text).notNull().indexed()
                t.column("homeId", .text).notNull().indexed()
                t.column("roomId", .text).notNull().indexed()
                t.column("number", .integer).notNull()
                t.column("contentsSummary", .text)
                t.column("fragile", .boolean).notNull()
                t.column("captureIdsJSON", .blob).notNull()
                t.column("itemIdsJSON", .blob).notNull()
                t.column("custodyJSON", .blob).notNull()
            }
        }

        // A person's choice applies to this device and this document only. Import, sync
        // and earlier processing attempts are never evidence of consent.
        migrator.registerMigration("v19_documentNetworkPermission") { db in
            try db.create(table: "documentNetworkPermission") { t in
                t.column("documentId", .text).primaryKey()
                t.column("householdId", .text).notNull().indexed()
            }
        }

        migrator.registerMigration("v20_itemPackingReview") { db in
            try db.alter(table: ItemRow.databaseTableName) { t in
                t.add(column: "rangeQuantity", .integer).notNull().defaults(to: 0)
                t.add(column: "highValue", .boolean).notNull().defaults(to: false)
            }
            // Earlier edits changed the count alone. Backfill from the original item rather
            // than assuming its current count describes the ranges on that record.
            let additions = try EventRow.filter(EventRow.Columns.type == "item.added").fetchCursor(db)
            while let row = try additions.next() {
                guard let event = try? row.decodeEnvelope(), case .itemAdded(let added) = event.event,
                      added.itemId == event.streamId else { continue }
                try db.execute(sql: "UPDATE items SET rangeQuantity = ? WHERE id = ? AND householdId = ?",
                               arguments: [added.quantity, row.streamId, row.householdId])
            }
        }

        // Device-local consent. Never part of event upload, export or replay.
        migrator.registerMigration("v21_phoneReminders") { db in
            try db.create(table: "phoneReminders") { t in
                t.column("moveId", .text).primaryKey()
                t.column("householdId", .text).notNull().indexed()
                t.column("service", .boolean).notNull()
                t.column("warranty", .boolean).notNull()
                t.column("timeline", .boolean).notNull()
            }
        }

        // Content-free index over move.erased. Each member with subsequent
        // edits also has a normal subject tombstone. No personal text here.
        migrator.registerMigration("v22_moveErasure") { db in
            try db.create(table: "erasedMoves") { t in
                t.column("moveId", .text).primaryKey()
                t.column("householdId", .text).notNull().indexed()
                t.column("originHomeId", .text).notNull().indexed()
                t.column("destinationHomeId", .text).notNull().indexed()
                t.column("markerId", .text).notNull()
            }
            try db.create(table: "erasedMembers") { t in
                t.column("streamId", .text).primaryKey()
                t.column("householdId", .text).notNull().indexed()
                t.column("moveId", .text).notNull().indexed()
                t.column("streamType", .text).notNull()
                t.column("markerId", .text).notNull()
            }
            try db.alter(table: PendingEventDeletionRow.databaseTableName) { t in
                t.add(column: "afterMarkerId", .text)
            }
            // Older versions kept observation times even after the photo
            // disappeared. There may be no parent move ID left to find later.
            let linked = try Row.fetchAll(db, sql: """
                SELECT e.id, e.streamId FROM events e
                WHERE e.streamType = 'capture' AND e.type = 'observation.recorded' AND EXISTS (
                    SELECT 1 FROM events t WHERE t.streamId = e.streamId AND t.householdId = e.householdId
                    AND t.streamType = 'capture' AND t.type IN ('capture.deleted', 'subject.deleted'))
                """)
            for row in linked {
                let id: String = row["id"]
                let stream: String = row["streamId"]
                try db.execute(sql: """
                    INSERT OR REPLACE INTO pendingEventDeletions(eventId, subjectId, createdAt, afterMarkerId)
                    VALUES (?, ?, ?, NULL)
                    """, arguments: [id, stream, Date()])
                try EventRow.deleteOne(db, key: id)
            }
        }

        // Indexed projections of an optional link in the original envelope.
        // They live on the same row as the content so ordinary deletion
        // removes them. Existing entries intentionally have no link.
        migrator.registerMigration("v23_custodyLinks") { db in
            try db.alter(table: EventRow.databaseTableName) { table in
                table.add(column: "custodyMoveId", .text)
                table.add(column: "custodyPosition", .integer)
            }
            try db.execute(sql: """
                CREATE INDEX custodyByWriter
                ON events(householdId, custodyMoveId, deviceId, custodyPosition DESC, id DESC)
                WHERE custodyMoveId IS NOT NULL
                """)
        }

        // Local only. Give each standing permission a fresh identity. A
        // revoke/regrant never validates a request made with the old one.
        migrator.registerMigration("v24_onlineTools") { db in
            try db.execute(sql: """
                CREATE TABLE onlineTools (
                    singleton INTEGER PRIMARY KEY CHECK (singleton = 1),
                    paused INTEGER NOT NULL CHECK (paused IN (0, 1)),
                    revision TEXT NOT NULL
                )
                """)
            try db.execute(sql: "INSERT INTO onlineTools VALUES (1, 0, ?)", arguments: [UUID().uuidString])
            try db.alter(table: "documentNetworkPermission") { t in
                t.add(column: "grantId", .text)
            }
            for id in try String.fetchAll(db, sql: "SELECT documentId FROM documentNetworkPermission") {
                try db.execute(sql: "UPDATE documentNetworkPermission SET grantId = ? WHERE documentId = ?",
                               arguments: [UUID().uuidString, id])
            }
        }

        // Reproject the small subset with old automated confirmations.
        // Keep the event history, manual edits, attachments and grants intact.
        migrator.registerMigration("v25_reviewedQuoteRoles") { db in
            let kinds = ["quote.fact_confirmed", "quote.fact_corrected"]
            let facts = try EventRow.filter(EventRow.Columns.streamType == StreamType.document.rawValue)
                .filter(kinds.contains(EventRow.Columns.type)).fetchAll(db)
            var ids = Set<UUID>()
            for row in facts {
                let event = try row.decodeEnvelope()
                guard event.actor.kind != .user else { continue }
                let path: String
                switch event.event {
                case .quoteFactConfirmed(let f): path = f.factPath
                case .quoteFactCorrected(let f): path = f.factPath
                default: continue
                }
                if path == "vendor.role" || path == "valuation" { ids.insert(event.streamId) }
            }
            for id in ids where try DocumentRow.fetchOne(db, key: id.uuidString) != nil {
                try HouseholdStore.rebuildStream(streamType: .document, streamId: id, db: db)
            }
        }

        // A cursor saved before the household and account were recorded
        // together cannot authorize a later engine. Re-fetch idempotently.
        migrator.registerMigration("v26_scopedCloudState") { db in
            try SyncEngineStateRow.deleteAll(db)
            try db.alter(table: SyncEngineStateRow.databaseTableName) { table in
                table.add(column: "householdId", .text)
                table.add(column: "accountId", .text)
            }
        }

        // Use a surviving marker rather than whoever happens to be
        // signed in at upgrade. An ambiguous queue row stays local.
        migrator.registerMigration("v27_deletionOwner") { db in
            try db.alter(table: PendingEventDeletionRow.databaseTableName) { table in
                table.add(column: "householdId", .text)
            }
            try db.execute(sql: """
                UPDATE pendingEventDeletions AS p SET householdId = (
                    SELECT MIN(m.householdId) FROM events AS m
                    WHERE (m.id = p.afterMarkerId OR (p.afterMarkerId IS NULL AND m.streamId = p.subjectId))
                    AND m.type IN ('capture.deleted', 'subject.deleted', 'move.erased')
                    HAVING COUNT(DISTINCT m.householdId) = 1
                )
                """)
            try db.create(index: "pendingOwned", on: PendingEventDeletionRow.databaseTableName,
                          columns: ["householdId", "createdAt", "eventId"])
        }

        // Device-only checkpoint. Keep it until the previous household's
        // encrypted files and key have both been removed successfully.
        migrator.registerMigration("v28_switchCleanup") { db in
            try db.execute(sql: """
                CREATE TABLE switchCleanup (
                    singleton INTEGER PRIMARY KEY CHECK (singleton = 1),
                    oldHouseholdId TEXT NOT NULL
                )
                """)
        }

        // Recover reading identities and older household decisions from the
        // log. No new log entries or changes to document or sync permissions.
        migrator.registerMigration("v29_reviewedPrices") { db in
            let documents = try String.fetchAll(db, sql:
                "SELECT id FROM documents WHERE quoteExtractionJSON IS NOT NULL")
            for raw in documents {
                guard let id = UUID(uuidString:raw) else { continue }
                try HouseholdStore.rebuildStream(streamType:.document,streamId:id,db:db)
            }
        }

        // Include the IDs of older free-text date corrections in a
        // household's first typed answer. Rebuild only the affected
        // live document streams. No new events, grants or network work.
        migrator.registerMigration("v30_reviewedQuoteDates") { db in
            let kinds = ["quote.fact_confirmed", "quote.fact_corrected"]
            let changes = try EventRow.filter(EventRow.Columns.streamType == StreamType.document.rawValue)
                .filter(kinds.contains(EventRow.Columns.type)).fetchAll(db)
            var documents = Set<UUID>()
            for row in changes {
                let event = try row.decodeEnvelope()
                let key: String
                switch event.event {
                case .quoteFactConfirmed(let old): key = old.factPath
                case .quoteFactCorrected(let old): key = old.factPath
                default: continue
                }
                if QuoteStop(rawValue: key) != nil { documents.insert(event.streamId) }
            }
            for id in documents where try DocumentRow.fetchOne(db, key: id.uuidString) != nil {
                try HouseholdStore.rebuildStream(streamType: .document, streamId: id, db: db)
            }
        }

        // An interrupted guided review can leave encrypted files prepared
        // for a rolled-back write. No household, label, media or sync data.
        migrator.registerMigration("v31_guidedFiles") { db in
            try db.create(table: "guidedFiles") { t in
                t.column("id", .text).primaryKey()
                t.column("digest", .blob).notNull()
            }
        }

        // Pending files are not documents. Older failures cannot safely
        // be assigned to a move based on a filename or content match.
        migrator.registerMigration("v32_importReview") { db in
            try db.alter(table: DocumentProcessingAttemptRow.databaseTableName) { table in
                table.add(column: "importMoveId", .text)
                table.add(column: "importRevision", .text)
                table.add(column: "importByteCount", .integer)
            }
            // Only raw import failures. A document already saved may have
            // an unrelated analysis error, with its own retry history.
            try db.execute(sql: """
                UPDATE document_processing_attempts
                SET lastError = 'local document import failed'
                WHERE lastError IS NOT NULL
                    AND lastError NOT IN ('tooLong', 'emptyDocument', 'unreadablePDF', 'lockedPDF')
                    AND NOT EXISTS (
                        SELECT 1 FROM documents WHERE documents.id = document_processing_attempts.documentId
                    )
                """)
        }

        // A crash between file installation and transaction commit must
        // never authorize a sweep of the household's original documents.
        migrator.registerMigration("v33_preparedPDFs") { db in
            try db.create(table: PreparedPDFRow.databaseTableName) { table in
                table.column("id", .text).primaryKey()
                table.column("digest", .blob).notNull()
            }
        }

        // A previous grant to an unnamed service is historical only.
        // Keep its ID for upgrade integrity, with no permission to retry
        // until this device confirms the named recipient and purpose.
        migrator.registerMigration("v34_documentDisclosure") { db in
            try db.alter(table: "documentNetworkPermission") { table in
                table.add(column: "notice", .text)
                table.add(column: "retiredGrant", .text)
            }
            // A v24–v33 client reads the live grantId without checking
            // the notice. Never leave it a usable UUID on upgrade.
            try db.execute(sql: "UPDATE documentNetworkPermission SET retiredGrant = grantId, grantId = NULL")
        }

        return migrator
    }
}
