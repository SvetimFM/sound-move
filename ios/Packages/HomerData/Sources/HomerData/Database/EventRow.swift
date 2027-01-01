import Foundation
import GRDB
import HomerContracts

/// The `events` table: one row per `EventEnvelope`, immutable except for `recordedAt` (filled in
/// once a sync transport confirms CloudKit's server creation time -
/// docs/architecture/domain-model.md). `hlc`/`deviceId` are their own indexed columns (not just
/// buried in `envelopeJSON`) so ordering and stream lookups don't require decoding JSON for every
/// row; `envelopeJSON` is the full envelope, encoded exactly as `HomerJSON` would send it to
/// CloudKit (ADR-0007's `encryptedValues["envelope"]`).
struct EventRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "events"

    var id: String
    var householdId: String
    var streamType: String
    var streamId: String
    var hlc: String
    var deviceId: String
    var occurredAt: Date
    var recordedAt: Date?
    var type: String
    var envelopeJSON: Data
    var syncState: String

    enum Columns {
        static let id = Column("id")
        static let householdId = Column("householdId")
        static let streamType = Column("streamType")
        static let streamId = Column("streamId")
        static let hlc = Column("hlc")
        static let deviceId = Column("deviceId")
        static let occurredAt = Column("occurredAt")
        static let recordedAt = Column("recordedAt")
        static let type = Column("type")
        static let envelopeJSON = Column("envelopeJSON")
        static let syncState = Column("syncState")
    }

    init(envelope: EventEnvelope, syncState: SyncRecordState = .pending) throws {
        id = envelope.id.uuidString
        householdId = envelope.householdId.uuidString
        streamType = envelope.streamType.rawValue
        streamId = envelope.streamId.uuidString
        hlc = envelope.hlc
        deviceId = envelope.deviceId.uuidString
        occurredAt = envelope.occurredAt
        recordedAt = envelope.recordedAt
        type = Self.discriminator(for: envelope.event)
        envelopeJSON = try HomerJSON.encoder.encode(envelope)
        self.syncState = syncState.rawValue
    }

    func decodeEnvelope() throws -> EventEnvelope {
        try HomerJSON.decoder.decode(EventEnvelope.self, from: envelopeJSON)
    }

    private static func discriminator(for event: HomerEvent) -> String {
        switch event {
        case .homeAdded: return "home.added"
        case .homeAddressSet: return "home.address_set"
        case .householdCreated: return "household.created"
        case .moveCreated: return "move.created"
        case .moveErased: return "move.erased"
        case .moveDateWindowChanged: return "move.date_window_changed"
        case .roomAdded: return "room.added"
        case .captureAdded: return "capture.added"
        case .captureDeleted: return "capture.deleted"
        case .subjectDeleted: return "subject.deleted"
        case .documentReceived: return "document.received"
        case .documentClassified: return "document.classified"
        case .quoteExtracted: return "quote.extracted"
        case .quoteFactConfirmed: return "quote.fact_confirmed"
        case .quoteFactCorrected: return "quote.fact_corrected"
        case .quoteFigureReviewed: return "quote.figure_reviewed"
        case .quoteScheduleReviewed: return "quote.schedule_reviewed"
        case .taskRunRecorded: return "task.run_recorded"
        case .itemAdded: return "item.added"
        case .itemCorrected: return "item.corrected"
        case .itemPackingSet: return "item.packing_set"
        case .observationRecorded: return "observation.recorded"
        case .vendorVerified: return "vendor.verified"
        case .quoteAnalyzed: return "quote.analyzed"
        case .homeSizeSet: return "home.size_set"
        case .itemDispositionSet: return "item.disposition_set"
        case .messageDrafted: return "message.drafted"
        case .messageSent: return "message.sent"
        case .boxAdded: return "box.added"
        case .boxCorrected: return "box.corrected"
        case .boxContentsRecorded: return "box.contents_recorded"
        case .boxCustodyRecorded: return "box.custody_recorded"
        case .moveOfferRecorded: return "move.offer_recorded"
        case .movePlanSelected: return "move.plan_selected"
        case .moverCheckRecorded: return "mover.check_recorded"
        case .moveStageChanged: return "move.stage_changed"
        case .moveTaskChanged: return "move.task_changed"
        case .moveMailReviewed: return "move.mail_reviewed"
        case .moveBookingRecorded: return "move.booking_recorded"
        case .moveBookingChosen: return "move.booking_chosen"
        case .moveMoneyRecorded: return "move.money_recorded"
        case .moveTagsRecorded: return "move.tags_recorded"
        case .moverLeadRecorded: return "mover.lead_recorded"
        case .moverLeadChecked: return "mover.lead_checked"
        case .moverLeadUpdate: return "mover.lead_update"
        case .moverLeadLinked: return "mover.lead_linked"
        case .moveConditionRecorded: return "move.condition_recorded"
        case .moveSeparateRecorded: return "move.separate_recorded"
        case .moveJournalRecorded: return "move.journal_recorded"
        case .moveRentalRecorded: return "move.rental_recorded"
        case .moveShiftRecorded: return "move.shift_recorded"
        case .moveReleaseRecorded: return "move.release_recorded"
        case .moveReleaseContactRecorded: return "move.release_contact_recorded"
        case .moveIssueUpdated: return "move.issue_updated"
        case .moveRequirementsSet: return "move.requirements_set"
        case .moveScopeRecorded: return "move.scope_recorded"
        case .moveLossValueRecorded: return "move.loss_value_recorded"
        case .moveMeasurementRecorded: return "move.measurement_recorded"
        case .moveHomeItemRecorded: return "move.home_item_recorded"
        case .moveHomeServiceRecorded: return "move.home_service_recorded"
        case .moveCostPlanRecorded: return "move.cost_plan_recorded"
        case .moveReservationRecorded: return "move.reservation_recorded"
        case .unrecognized(let type, _): return type
        }
    }
}

/// Whether an event still needs to be uploaded to the sync transport. Distinct from
/// `recordedAt == nil`, which means "not yet *confirmed* saved" - the two agree in this phase
/// (there's no in-flight-but-unconfirmed state to tell apart), but keeping them as separate
/// concepts leaves room for that later without a column meaning two things at once.
enum SyncRecordState: String {
    case pending
    case synced
}

/// Just the columns needed to order events within a stream (`EventOrder`), without decoding
/// every row's full JSON - what `HouseholdStore.append` uses to tell an in-order append from one
/// that requires rebuilding the stream's projections.
struct EventOrderingKey: FetchableRecord {
    let id: String
    let hlc: String
    let deviceId: String

    init(row: Row) throws {
        id = row[EventRow.Columns.id]
        hlc = row[EventRow.Columns.hlc]
        deviceId = row[EventRow.Columns.deviceId]
    }
}
