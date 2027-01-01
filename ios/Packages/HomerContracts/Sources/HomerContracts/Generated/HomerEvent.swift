// GENERATED FILE - do not edit.
// Source: schemas/events/HomerEvent.schema.json

import Foundation

/// The discriminated union of every event payload the ledger can store, keyed on `type`. An EventEnvelope's `event` field is always one of these.
public enum HomerEvent: Codable, Hashable, Sendable {
    case homeAdded(HomeAdded)
    case homeAddressSet(HomeAddressSet)
    case householdCreated(HouseholdCreated)
    case moveCreated(MoveCreated)
    case moveDateWindowChanged(MoveDateWindowChanged)
    case roomAdded(RoomAdded)
    case captureAdded(CaptureAdded)
    case captureDeleted(CaptureDeleted)
    case subjectDeleted(SubjectDeleted)
    case documentReceived(DocumentReceived)
    case documentClassified(DocumentClassified)
    case quoteExtracted(QuoteExtracted)
    case quoteFactConfirmed(QuoteFactConfirmed)
    case quoteFactCorrected(QuoteFactCorrected)
    case quoteFigureReviewed(QuoteFigureReviewed)
    case quoteScheduleReviewed(QuoteScheduleReviewed)
    case taskRunRecorded(TaskRunRecorded)
    case itemAdded(ItemAdded)
    case itemCorrected(ItemCorrected)
    case itemPackingSet(ItemPackingSet)
    case observationRecorded(ObservationRecorded)
    case vendorVerified(VendorVerified)
    case quoteAnalyzed(QuoteAnalyzed)
    case homeSizeSet(HomeSizeSet)
    case itemDispositionSet(ItemDispositionSet)
    case messageDrafted(MessageDrafted)
    case messageSent(MessageSent)
    case boxAdded(BoxAdded)
    case boxCorrected(BoxCorrected)
    case boxContentsRecorded(BoxContentsRecorded)
    case boxCustodyRecorded(BoxCustodyRecorded)
    case moveOfferRecorded(MoveOfferRecorded)
    case movePlanSelected(MovePlanSelected)
    case moverCheckRecorded(MoverCheckRecorded)
    case moveStageChanged(MoveStageChanged)
    case moveTaskChanged(MoveTaskChanged)
    case moveMailReviewed(MoveMailReviewed)
    case moveBookingRecorded(MoveBookingRecorded)
    case moveMoneyRecorded(MoveMoneyRecorded)
    case moveConditionRecorded(MoveConditionRecorded)
    case moveJournalRecorded(MoveJournalRecorded)
    case moveRentalRecorded(MoveRentalRecorded)
    case moveShiftRecorded(MoveShiftRecorded)
    case moveReleaseRecorded(MoveReleaseRecorded)
    case moveReleaseContactRecorded(MoveReleaseContactRecorded)
    case moveIssueUpdated(MoveIssueUpdated)
    case moveMeasurementRecorded(MoveMeasurementRecorded)
    case moveHomeItemRecorded(MoveHomeItemRecorded)
    case moveReservationRecorded(MoveReservationRecorded)
    case moveLossValueRecorded(MoveLossValueRecorded)
    case moveRequirementsSet(MoveRequirementsSet)
    case moveScopeRecorded(MoveScopeRecorded)
    case moveBookingChosen(MoveBookingChosen)
    case moveTagsRecorded(MoveTagsRecorded)
    case moveSeparateRecorded(MoveSeparateRecorded)
    case moverLeadRecorded(MoverLeadRecorded)
    case moverLeadChecked(MoverLeadChecked)
    case moverLeadUpdate(MoverLeadUpdate)
    case moverLeadLinked(MoverLeadLinked)
    case moveHomeServiceRecorded(MoveHomeServiceRecorded)
    case moveCostPlanRecorded(MoveCostPlanRecorded)
    case moveErased(MoveErased)
    case unrecognized(type: String, raw: JSONValue)

    private enum DiscriminatorKey: String, CodingKey {
        case type
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: DiscriminatorKey.self)
        let discriminatorValue = try container.decode(String.self, forKey: .type)
        switch discriminatorValue {
        case "home.added":
            self = .homeAdded(try HomeAdded(from: decoder))
        case "home.address_set":
            self = .homeAddressSet(try HomeAddressSet(from: decoder))
        case "household.created":
            self = .householdCreated(try HouseholdCreated(from: decoder))
        case "move.created":
            self = .moveCreated(try MoveCreated(from: decoder))
        case "move.date_window_changed":
            self = .moveDateWindowChanged(try MoveDateWindowChanged(from: decoder))
        case "room.added":
            self = .roomAdded(try RoomAdded(from: decoder))
        case "capture.added":
            self = .captureAdded(try CaptureAdded(from: decoder))
        case "capture.deleted":
            self = .captureDeleted(try CaptureDeleted(from: decoder))
        case "subject.deleted":
            self = .subjectDeleted(try SubjectDeleted(from: decoder))
        case "document.received":
            self = .documentReceived(try DocumentReceived(from: decoder))
        case "document.classified":
            self = .documentClassified(try DocumentClassified(from: decoder))
        case "quote.extracted":
            self = .quoteExtracted(try QuoteExtracted(from: decoder))
        case "quote.fact_confirmed":
            self = .quoteFactConfirmed(try QuoteFactConfirmed(from: decoder))
        case "quote.fact_corrected":
            self = .quoteFactCorrected(try QuoteFactCorrected(from: decoder))
        case "quote.figure_reviewed":
            self = .quoteFigureReviewed(try QuoteFigureReviewed(from: decoder))
        case "quote.schedule_reviewed":
            self = .quoteScheduleReviewed(try QuoteScheduleReviewed(from: decoder))
        case "task.run_recorded":
            self = .taskRunRecorded(try TaskRunRecorded(from: decoder))
        case "item.added":
            self = .itemAdded(try ItemAdded(from: decoder))
        case "item.corrected":
            self = .itemCorrected(try ItemCorrected(from: decoder))
        case "item.packing_set":
            self = .itemPackingSet(try ItemPackingSet(from: decoder))
        case "observation.recorded":
            self = .observationRecorded(try ObservationRecorded(from: decoder))
        case "vendor.verified":
            self = .vendorVerified(try VendorVerified(from: decoder))
        case "quote.analyzed":
            self = .quoteAnalyzed(try QuoteAnalyzed(from: decoder))
        case "home.size_set":
            self = .homeSizeSet(try HomeSizeSet(from: decoder))
        case "item.disposition_set":
            self = .itemDispositionSet(try ItemDispositionSet(from: decoder))
        case "message.drafted":
            self = .messageDrafted(try MessageDrafted(from: decoder))
        case "message.sent":
            self = .messageSent(try MessageSent(from: decoder))
        case "box.added":
            self = .boxAdded(try BoxAdded(from: decoder))
        case "box.corrected":
            self = .boxCorrected(try BoxCorrected(from: decoder))
        case "box.contents_recorded":
            self = .boxContentsRecorded(try BoxContentsRecorded(from: decoder))
        case "box.custody_recorded":
            self = .boxCustodyRecorded(try BoxCustodyRecorded(from: decoder))
        case "move.offer_recorded":
            self = .moveOfferRecorded(try MoveOfferRecorded(from: decoder))
        case "move.plan_selected":
            self = .movePlanSelected(try MovePlanSelected(from: decoder))
        case "mover.check_recorded":
            self = .moverCheckRecorded(try MoverCheckRecorded(from: decoder))
        case "move.stage_changed":
            self = .moveStageChanged(try MoveStageChanged(from: decoder))
        case "move.task_changed":
            self = .moveTaskChanged(try MoveTaskChanged(from: decoder))
        case "move.mail_reviewed":
            self = .moveMailReviewed(try MoveMailReviewed(from: decoder))
        case "move.booking_recorded":
            self = .moveBookingRecorded(try MoveBookingRecorded(from: decoder))
        case "move.money_recorded":
            self = .moveMoneyRecorded(try MoveMoneyRecorded(from: decoder))
        case "move.condition_recorded":
            self = .moveConditionRecorded(try MoveConditionRecorded(from: decoder))
        case "move.journal_recorded":
            self = .moveJournalRecorded(try MoveJournalRecorded(from: decoder))
        case "move.rental_recorded":
            self = .moveRentalRecorded(try MoveRentalRecorded(from: decoder))
        case "move.shift_recorded":
            self = .moveShiftRecorded(try MoveShiftRecorded(from: decoder))
        case "move.release_recorded":
            self = .moveReleaseRecorded(try MoveReleaseRecorded(from: decoder))
        case "move.release_contact_recorded":
            self = .moveReleaseContactRecorded(try MoveReleaseContactRecorded(from: decoder))
        case "move.issue_updated":
            self = .moveIssueUpdated(try MoveIssueUpdated(from: decoder))
        case "move.measurement_recorded":
            self = .moveMeasurementRecorded(try MoveMeasurementRecorded(from: decoder))
        case "move.home_item_recorded":
            self = .moveHomeItemRecorded(try MoveHomeItemRecorded(from: decoder))
        case "move.reservation_recorded":
            self = .moveReservationRecorded(try MoveReservationRecorded(from: decoder))
        case "move.loss_value_recorded":
            self = .moveLossValueRecorded(try MoveLossValueRecorded(from: decoder))
        case "move.requirements_set":
            self = .moveRequirementsSet(try MoveRequirementsSet(from: decoder))
        case "move.scope_recorded":
            self = .moveScopeRecorded(try MoveScopeRecorded(from: decoder))
        case "move.booking_chosen":
            self = .moveBookingChosen(try MoveBookingChosen(from: decoder))
        case "move.tags_recorded":
            self = .moveTagsRecorded(try MoveTagsRecorded(from: decoder))
        case "move.separate_recorded":
            self = .moveSeparateRecorded(try MoveSeparateRecorded(from: decoder))
        case "mover.lead_recorded":
            self = .moverLeadRecorded(try MoverLeadRecorded(from: decoder))
        case "mover.lead_checked":
            self = .moverLeadChecked(try MoverLeadChecked(from: decoder))
        case "mover.lead_update":
            self = .moverLeadUpdate(try MoverLeadUpdate(from: decoder))
        case "mover.lead_linked":
            self = .moverLeadLinked(try MoverLeadLinked(from: decoder))
        case "move.home_service_recorded":
            self = .moveHomeServiceRecorded(try MoveHomeServiceRecorded(from: decoder))
        case "move.cost_plan_recorded":
            self = .moveCostPlanRecorded(try MoveCostPlanRecorded(from: decoder))
        case "move.erased":
            self = .moveErased(try MoveErased(from: decoder))
        default:
            let raw = try JSONValue(from: decoder)
            self = .unrecognized(type: discriminatorValue, raw: raw)
        }
    }

    public func encode(to encoder: Encoder) throws {
        switch self {
        case .homeAdded(let value): try value.encode(to: encoder)
        case .homeAddressSet(let value): try value.encode(to: encoder)
        case .householdCreated(let value): try value.encode(to: encoder)
        case .moveCreated(let value): try value.encode(to: encoder)
        case .moveDateWindowChanged(let value): try value.encode(to: encoder)
        case .roomAdded(let value): try value.encode(to: encoder)
        case .captureAdded(let value): try value.encode(to: encoder)
        case .captureDeleted(let value): try value.encode(to: encoder)
        case .subjectDeleted(let value): try value.encode(to: encoder)
        case .documentReceived(let value): try value.encode(to: encoder)
        case .documentClassified(let value): try value.encode(to: encoder)
        case .quoteExtracted(let value): try value.encode(to: encoder)
        case .quoteFactConfirmed(let value): try value.encode(to: encoder)
        case .quoteFactCorrected(let value): try value.encode(to: encoder)
        case .quoteFigureReviewed(let value): try value.encode(to: encoder)
        case .quoteScheduleReviewed(let value): try value.encode(to: encoder)
        case .taskRunRecorded(let value): try value.encode(to: encoder)
        case .itemAdded(let value): try value.encode(to: encoder)
        case .itemCorrected(let value): try value.encode(to: encoder)
        case .itemPackingSet(let value): try value.encode(to: encoder)
        case .observationRecorded(let value): try value.encode(to: encoder)
        case .vendorVerified(let value): try value.encode(to: encoder)
        case .quoteAnalyzed(let value): try value.encode(to: encoder)
        case .homeSizeSet(let value): try value.encode(to: encoder)
        case .itemDispositionSet(let value): try value.encode(to: encoder)
        case .messageDrafted(let value): try value.encode(to: encoder)
        case .messageSent(let value): try value.encode(to: encoder)
        case .boxAdded(let value): try value.encode(to: encoder)
        case .boxCorrected(let value): try value.encode(to: encoder)
        case .boxContentsRecorded(let value): try value.encode(to: encoder)
        case .boxCustodyRecorded(let value): try value.encode(to: encoder)
        case .moveOfferRecorded(let value): try value.encode(to: encoder)
        case .movePlanSelected(let value): try value.encode(to: encoder)
        case .moverCheckRecorded(let value): try value.encode(to: encoder)
        case .moveStageChanged(let value): try value.encode(to: encoder)
        case .moveTaskChanged(let value): try value.encode(to: encoder)
        case .moveMailReviewed(let value): try value.encode(to: encoder)
        case .moveBookingRecorded(let value): try value.encode(to: encoder)
        case .moveMoneyRecorded(let value): try value.encode(to: encoder)
        case .moveConditionRecorded(let value): try value.encode(to: encoder)
        case .moveJournalRecorded(let value): try value.encode(to: encoder)
        case .moveRentalRecorded(let value): try value.encode(to: encoder)
        case .moveShiftRecorded(let value): try value.encode(to: encoder)
        case .moveReleaseRecorded(let value): try value.encode(to: encoder)
        case .moveReleaseContactRecorded(let value): try value.encode(to: encoder)
        case .moveIssueUpdated(let value): try value.encode(to: encoder)
        case .moveMeasurementRecorded(let value): try value.encode(to: encoder)
        case .moveHomeItemRecorded(let value): try value.encode(to: encoder)
        case .moveReservationRecorded(let value): try value.encode(to: encoder)
        case .moveLossValueRecorded(let value): try value.encode(to: encoder)
        case .moveRequirementsSet(let value): try value.encode(to: encoder)
        case .moveScopeRecorded(let value): try value.encode(to: encoder)
        case .moveBookingChosen(let value): try value.encode(to: encoder)
        case .moveTagsRecorded(let value): try value.encode(to: encoder)
        case .moveSeparateRecorded(let value): try value.encode(to: encoder)
        case .moverLeadRecorded(let value): try value.encode(to: encoder)
        case .moverLeadChecked(let value): try value.encode(to: encoder)
        case .moverLeadUpdate(let value): try value.encode(to: encoder)
        case .moverLeadLinked(let value): try value.encode(to: encoder)
        case .moveHomeServiceRecorded(let value): try value.encode(to: encoder)
        case .moveCostPlanRecorded(let value): try value.encode(to: encoder)
        case .moveErased(let value): try value.encode(to: encoder)
        case .unrecognized(_, let raw): try raw.encode(to: encoder)
        }
    }

    /// Recurses into the active member's own `validate()`, without prefixing its pointer:
    /// a member's fields sit at the same JSON level as the union itself (there is no
    /// wrapper key for the case name). An unrecognized member is always invalid to write,
    /// even though decoding it succeeds (schemas/README.md "Validation in each language").
    public func validate() throws {
        switch self {
        case .homeAdded(let value): try value.validate()
        case .homeAddressSet(let value): try value.validate()
        case .householdCreated(let value): try value.validate()
        case .moveCreated(let value): try value.validate()
        case .moveDateWindowChanged(let value): try value.validate()
        case .roomAdded(let value): try value.validate()
        case .captureAdded(let value): try value.validate()
        case .captureDeleted(let value): try value.validate()
        case .subjectDeleted(let value): try value.validate()
        case .documentReceived(let value): try value.validate()
        case .documentClassified(let value): try value.validate()
        case .quoteExtracted(let value): try value.validate()
        case .quoteFactConfirmed(let value): try value.validate()
        case .quoteFactCorrected(let value): try value.validate()
        case .quoteFigureReviewed(let value): try value.validate()
        case .quoteScheduleReviewed(let value): try value.validate()
        case .taskRunRecorded(let value): try value.validate()
        case .itemAdded(let value): try value.validate()
        case .itemCorrected(let value): try value.validate()
        case .itemPackingSet(let value): try value.validate()
        case .observationRecorded(let value): try value.validate()
        case .vendorVerified(let value): try value.validate()
        case .quoteAnalyzed(let value): try value.validate()
        case .homeSizeSet(let value): try value.validate()
        case .itemDispositionSet(let value): try value.validate()
        case .messageDrafted(let value): try value.validate()
        case .messageSent(let value): try value.validate()
        case .boxAdded(let value): try value.validate()
        case .boxCorrected(let value): try value.validate()
        case .boxContentsRecorded(let value): try value.validate()
        case .boxCustodyRecorded(let value): try value.validate()
        case .moveOfferRecorded(let value): try value.validate()
        case .movePlanSelected(let value): try value.validate()
        case .moverCheckRecorded(let value): try value.validate()
        case .moveStageChanged(let value): try value.validate()
        case .moveTaskChanged(let value): try value.validate()
        case .moveMailReviewed(let value): try value.validate()
        case .moveBookingRecorded(let value): try value.validate()
        case .moveMoneyRecorded(let value): try value.validate()
        case .moveConditionRecorded(let value): try value.validate()
        case .moveJournalRecorded(let value): try value.validate()
        case .moveRentalRecorded(let value): try value.validate()
        case .moveShiftRecorded(let value): try value.validate()
        case .moveReleaseRecorded(let value): try value.validate()
        case .moveReleaseContactRecorded(let value): try value.validate()
        case .moveIssueUpdated(let value): try value.validate()
        case .moveMeasurementRecorded(let value): try value.validate()
        case .moveHomeItemRecorded(let value): try value.validate()
        case .moveReservationRecorded(let value): try value.validate()
        case .moveLossValueRecorded(let value): try value.validate()
        case .moveRequirementsSet(let value): try value.validate()
        case .moveScopeRecorded(let value): try value.validate()
        case .moveBookingChosen(let value): try value.validate()
        case .moveTagsRecorded(let value): try value.validate()
        case .moveSeparateRecorded(let value): try value.validate()
        case .moverLeadRecorded(let value): try value.validate()
        case .moverLeadChecked(let value): try value.validate()
        case .moverLeadUpdate(let value): try value.validate()
        case .moverLeadLinked(let value): try value.validate()
        case .moveHomeServiceRecorded(let value): try value.validate()
        case .moveCostPlanRecorded(let value): try value.validate()
        case .moveErased(let value): try value.validate()
        case .unrecognized(let type, _):
            throw ValidationError(pointer: "", keyword: "discriminator", message: "unrecognized discriminator value \(type)")
        }
    }
}
