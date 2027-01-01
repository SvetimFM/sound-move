// GENERATED FILE - do not edit.
// One type guard and one parser per schema title, built on ../ajv.ts.

import { SchemaValidationError, validate } from "../ajv";
import type { Actor } from "./types/Actor";
import type { Address } from "./types/Address";
import type { AreaRange } from "./types/AreaRange";
import type { ArithmeticCheck } from "./types/ArithmeticCheck";
import type { AuthAttestRequest } from "./types/AuthAttestRequest";
import type { AuthChallengeResponse } from "./types/AuthChallengeResponse";
import type { AuthCredentials } from "./types/AuthCredentials";
import type { AuthError } from "./types/AuthError";
import type { AuthErrorCode } from "./types/AuthErrorCode";
import type { AuthRefreshRequest } from "./types/AuthRefreshRequest";
import type { BoundingBox } from "./types/BoundingBox";
import type { BoxAdded } from "./types/BoxAdded";
import type { BoxContentsRecorded } from "./types/BoxContentsRecorded";
import type { BoxContentsReport } from "./types/BoxContentsReport";
import type { BoxContentsStepInput } from "./types/BoxContentsStepInput";
import type { BoxContentsStepOutput } from "./types/BoxContentsStepOutput";
import type { BoxContentsStepResponse } from "./types/BoxContentsStepResponse";
import type { BoxCorrected } from "./types/BoxCorrected";
import type { BoxCustodyPoint } from "./types/BoxCustodyPoint";
import type { BoxCustodyRecorded } from "./types/BoxCustodyRecorded";
import type { BoxObservation } from "./types/BoxObservation";
import type { BoxPackingQuestion } from "./types/BoxPackingQuestion";
import type { BoxPackingStatus } from "./types/BoxPackingStatus";
import type { BoxPlannedItem } from "./types/BoxPlannedItem";
import type { BuildingAccess } from "./types/BuildingAccess";
import type { CaptureAdded } from "./types/CaptureAdded";
import type { CaptureDeleted } from "./types/CaptureDeleted";
import type { CaptureIntent } from "./types/CaptureIntent";
import type { ClassifyDocumentOutput } from "./types/ClassifyDocumentOutput";
import type { ClassifyDocumentResponse } from "./types/ClassifyDocumentResponse";
import type { CompanyInquiry } from "./types/CompanyInquiry";
import type { CountRange } from "./types/CountRange";
import type { CrewBill } from "./types/CrewBill";
import type { CrewShift } from "./types/CrewShift";
import type { CrewStamp } from "./types/CrewStamp";
import type { CustodyLink } from "./types/CustodyLink";
import type { CustodyPoint } from "./types/CustodyPoint";
import type { DateCheck } from "./types/DateCheck";
import type { DateWindow } from "./types/DateWindow";
import type { DimensionRange } from "./types/DimensionRange";
import type { DocumentClassified } from "./types/DocumentClassified";
import type { DocumentKind } from "./types/DocumentKind";
import type { DocumentReceived } from "./types/DocumentReceived";
import type { DocumentText } from "./types/DocumentText";
import type { DurationRange } from "./types/DurationRange";
import type { EventEnvelope } from "./types/EventEnvelope";
import type { Extractor } from "./types/Extractor";
import type { ExtractQuoteResponse } from "./types/ExtractQuoteResponse";
import type { ExtractRentalReservationResponse } from "./types/ExtractRentalReservationResponse";
import type { FactSpanCheck } from "./types/FactSpanCheck";
import type { FmcsaLookupInput } from "./types/FmcsaLookupInput";
import type { GatewayAttempt } from "./types/GatewayAttempt";
import type { GatewayAttemptOutcome } from "./types/GatewayAttemptOutcome";
import type { GuidanceAskUserAction } from "./types/GuidanceAskUserAction";
import type { GuidanceCard } from "./types/GuidanceCard";
import type { GuidanceMaterialsAction } from "./types/GuidanceMaterialsAction";
import type { GuidanceNoteAction } from "./types/GuidanceNoteAction";
import type { GuidanceTechniqueAction } from "./types/GuidanceTechniqueAction";
import type { GuidanceTimeEstimateAction } from "./types/GuidanceTimeEstimateAction";
import type { GuidanceWarningAction } from "./types/GuidanceWarningAction";
import type { HomeAdded } from "./types/HomeAdded";
import type { HomeAddressSet } from "./types/HomeAddressSet";
import type { HomeKind } from "./types/HomeKind";
import type { HomerEvent } from "./types/HomerEvent";
import type { HomeSizeSet } from "./types/HomeSizeSet";
import type { HouseholdCreated } from "./types/HouseholdCreated";
import type { InventoryCandidateItem } from "./types/InventoryCandidateItem";
import type { InventoryCandidates } from "./types/InventoryCandidates";
import type { InventoryCheck } from "./types/InventoryCheck";
import type { InventoryFromCaptureImage } from "./types/InventoryFromCaptureImage";
import type { InventoryFromCaptureInput } from "./types/InventoryFromCaptureInput";
import type { InventoryFromCaptureResponse } from "./types/InventoryFromCaptureResponse";
import type { InventoryVerificationReport } from "./types/InventoryVerificationReport";
import type { ItemAdded } from "./types/ItemAdded";
import type { ItemCategory } from "./types/ItemCategory";
import type { ItemCorrected } from "./types/ItemCorrected";
import type { ItemDisposition } from "./types/ItemDisposition";
import type { ItemDispositionSet } from "./types/ItemDispositionSet";
import type { ItemPackingSet } from "./types/ItemPackingSet";
import type { MailReviewStep } from "./types/MailReviewStep";
import type { MessageDrafted } from "./types/MessageDrafted";
import type { MessageSent } from "./types/MessageSent";
import type { Money } from "./types/Money";
import type { MoveBookingChosen } from "./types/MoveBookingChosen";
import type { MoveBookingRecorded } from "./types/MoveBookingRecorded";
import type { MoveConditionRecorded } from "./types/MoveConditionRecorded";
import type { MoveCostCategory } from "./types/MoveCostCategory";
import type { MoveCostContext } from "./types/MoveCostContext";
import type { MoveCostLine } from "./types/MoveCostLine";
import type { MoveCostPlanRecorded } from "./types/MoveCostPlanRecorded";
import type { MoveCostSheet } from "./types/MoveCostSheet";
import type { MoveCreated } from "./types/MoveCreated";
import type { MoveDateWindowChanged } from "./types/MoveDateWindowChanged";
import type { MoveErased } from "./types/MoveErased";
import type { MoveHomeItemRecorded } from "./types/MoveHomeItemRecorded";
import type { MoveHomeServiceRecorded } from "./types/MoveHomeServiceRecorded";
import type { MoveIssueUpdated } from "./types/MoveIssueUpdated";
import type { MoveJournalRecorded } from "./types/MoveJournalRecorded";
import type { MoveLossValueRecorded } from "./types/MoveLossValueRecorded";
import type { MoveMailReviewed } from "./types/MoveMailReviewed";
import type { MoveMeasurementRecorded } from "./types/MoveMeasurementRecorded";
import type { MoveMoneyRecorded } from "./types/MoveMoneyRecorded";
import type { MoveOfferRecorded } from "./types/MoveOfferRecorded";
import type { MovePlanSelected } from "./types/MovePlanSelected";
import type { MovePreferences } from "./types/MovePreferences";
import type { MoverCheckInput } from "./types/MoverCheckInput";
import type { MoverCheckPlan } from "./types/MoverCheckPlan";
import type { MoverCheckRecorded } from "./types/MoverCheckRecorded";
import type { MoverCheckResponse } from "./types/MoverCheckResponse";
import type { MoveReleaseContactRecorded } from "./types/MoveReleaseContactRecorded";
import type { MoveReleaseRecorded } from "./types/MoveReleaseRecorded";
import type { MoveRentalRecorded } from "./types/MoveRentalRecorded";
import type { MoveRequirementsSet } from "./types/MoveRequirementsSet";
import type { MoveReservationRecorded } from "./types/MoveReservationRecorded";
import type { MoverFlag } from "./types/MoverFlag";
import type { MoverFlagCode } from "./types/MoverFlagCode";
import type { MoverLeadChecked } from "./types/MoverLeadChecked";
import type { MoverLeadLinked } from "./types/MoverLeadLinked";
import type { MoverLeadRecorded } from "./types/MoverLeadRecorded";
import type { MoverLeadUpdate } from "./types/MoverLeadUpdate";
import type { MoverProfile } from "./types/MoverProfile";
import type { MoverRecord } from "./types/MoverRecord";
import type { MoverStepRequest } from "./types/MoverStepRequest";
import type { MoverStepResult } from "./types/MoverStepResult";
import type { MoverStepTool } from "./types/MoverStepTool";
import type { MoveScopeRecorded } from "./types/MoveScopeRecorded";
import type { MoveSeparateRecorded } from "./types/MoveSeparateRecorded";
import type { MoveShiftRecorded } from "./types/MoveShiftRecorded";
import type { MoveStageChanged } from "./types/MoveStageChanged";
import type { MoveTagsRecorded } from "./types/MoveTagsRecorded";
import type { MoveTaskChanged } from "./types/MoveTaskChanged";
import type { MoveTerms } from "./types/MoveTerms";
import type { MovingService } from "./types/MovingService";
import type { ObservationRecorded } from "./types/ObservationRecorded";
import type { OfferPieceCount } from "./types/OfferPieceCount";
import type { OfferServiceTerm } from "./types/OfferServiceTerm";
import type { PackingAskUserAction } from "./types/PackingAskUserAction";
import type { PackingCheck } from "./types/PackingCheck";
import type { PackingGuidanceImage } from "./types/PackingGuidanceImage";
import type { PackingGuidanceInput } from "./types/PackingGuidanceInput";
import type { PackingGuidanceItem } from "./types/PackingGuidanceItem";
import type { PackingGuidanceOutput } from "./types/PackingGuidanceOutput";
import type { PackingGuidanceResponse } from "./types/PackingGuidanceResponse";
import type { PackingInventoryItem } from "./types/PackingInventoryItem";
import type { PackingMaterialsAction } from "./types/PackingMaterialsAction";
import type { PackingNoteAction } from "./types/PackingNoteAction";
import type { PackingPlan } from "./types/PackingPlan";
import type { PackingRoomGroup } from "./types/PackingRoomGroup";
import type { PackingVerificationReport } from "./types/PackingVerificationReport";
import type { PaymentWay } from "./types/PaymentWay";
import type { PieceTally } from "./types/PieceTally";
import type { PlanBoxAction } from "./types/PlanBoxAction";
import type { PlanPackingInput } from "./types/PlanPackingInput";
import type { PlanPackingResponse } from "./types/PlanPackingResponse";
import type { Provenance } from "./types/Provenance";
import type { QuantityRange } from "./types/QuantityRange";
import type { QuoteAnalysis } from "./types/QuoteAnalysis";
import type { QuoteAnalysisCheckNote } from "./types/QuoteAnalysisCheckNote";
import type { QuoteAnalysisCostRange } from "./types/QuoteAnalysisCostRange";
import type { QuoteAnalysisExtraItem } from "./types/QuoteAnalysisExtraItem";
import type { QuoteAnalysisFlag } from "./types/QuoteAnalysisFlag";
import type { QuoteAnalysisInventoryComparison } from "./types/QuoteAnalysisInventoryComparison";
import type { QuoteAnalysisInventoryCount } from "./types/QuoteAnalysisInventoryCount";
import type { QuoteAnalysisRiskRule } from "./types/QuoteAnalysisRiskRule";
import type { QuoteAnalyzed } from "./types/QuoteAnalyzed";
import type { QuoteBasis } from "./types/QuoteBasis";
import type { QuoteExtracted } from "./types/QuoteExtracted";
import type { QuoteExtraction } from "./types/QuoteExtraction";
import type { QuoteFactConfirmed } from "./types/QuoteFactConfirmed";
import type { QuoteFactCorrected } from "./types/QuoteFactCorrected";
import type { QuoteFigureReviewed } from "./types/QuoteFigureReviewed";
import type { QuoteInventoryItem } from "./types/QuoteInventoryItem";
import type { QuoteLineItem } from "./types/QuoteLineItem";
import type { QuoteScheduleReviewed } from "./types/QuoteScheduleReviewed";
import type { QuoteService } from "./types/QuoteService";
import type { QuoteStopDecision } from "./types/QuoteStopDecision";
import type { QuoteType } from "./types/QuoteType";
import type { QuoteVendor } from "./types/QuoteVendor";
import type { ReleaseContact } from "./types/ReleaseContact";
import type { ReleaseReport } from "./types/ReleaseReport";
import type { RentalArea } from "./types/RentalArea";
import type { RentalConcern } from "./types/RentalConcern";
import type { RentalReservationExtraction } from "./types/RentalReservationExtraction";
import type { RentalWalk } from "./types/RentalWalk";
import type { ReservationTerms } from "./types/ReservationTerms";
import type { RoomAdded } from "./types/RoomAdded";
import type { RoomKind } from "./types/RoomKind";
import type { RoomPlanDimensions } from "./types/RoomPlanDimensions";
import type { RoomPlanObject } from "./types/RoomPlanObject";
import type { RoomPlanSummary } from "./types/RoomPlanSummary";
import type { RoomPlanSurface } from "./types/RoomPlanSurface";
import type { SeattleBook } from "./types/SeattleBook";
import type { SeattleBooking } from "./types/SeattleBooking";
import type { SeattleCall } from "./types/SeattleCall";
import type { SeattleCharge } from "./types/SeattleCharge";
import type { SeattleCheck } from "./types/SeattleCheck";
import type { SeattleChoices } from "./types/SeattleChoices";
import type { SeattleContact } from "./types/SeattleContact";
import type { SeattleCost } from "./types/SeattleCost";
import type { SeattleCount } from "./types/SeattleCount";
import type { SeattleDecisionFile } from "./types/SeattleDecisionFile";
import type { SeattleDeliveryReports } from "./types/SeattleDeliveryReports";
import type { SeattleGroup } from "./types/SeattleGroup";
import type { SeattleGuide } from "./types/SeattleGuide";
import type { SeattleJournal } from "./types/SeattleJournal";
import type { SeattleLead } from "./types/SeattleLead";
import type { SeattleMailFile } from "./types/SeattleMailFile";
import type { SeattleMeasurement } from "./types/SeattleMeasurement";
import type { SeattleNeeds } from "./types/SeattleNeeds";
import type { SeattleObservation } from "./types/SeattleObservation";
import type { SeattleOffer } from "./types/SeattleOffer";
import type { SeattleOutcome } from "./types/SeattleOutcome";
import type { SeattlePiece } from "./types/SeattlePiece";
import type { SeattlePlacement } from "./types/SeattlePlacement";
import type { SeattlePlanner } from "./types/SeattlePlanner";
import type { SeattlePlanning } from "./types/SeattlePlanning";
import type { SeattlePriorDate } from "./types/SeattlePriorDate";
import type { SeattleProfile } from "./types/SeattleProfile";
import type { SeattleProtectedCopy } from "./types/SeattleProtectedCopy";
import type { SeattleProtectedList } from "./types/SeattleProtectedList";
import type { SeattleRelease } from "./types/SeattleRelease";
import type { SeattleReleaseContact } from "./types/SeattleReleaseContact";
import type { SeattleReleaseFile } from "./types/SeattleReleaseFile";
import type { SeattleRental } from "./types/SeattleRental";
import type { SeattleRentalFile } from "./types/SeattleRentalFile";
import type { SeattleReservation } from "./types/SeattleReservation";
import type { SeattleScope } from "./types/SeattleScope";
import type { SeattleSeparate } from "./types/SeattleSeparate";
import type { SeattleSeparateFile } from "./types/SeattleSeparateFile";
import type { SeattleServiceFile } from "./types/SeattleServiceFile";
import type { SeattleShift } from "./types/SeattleShift";
import type { SeattleShiftFile } from "./types/SeattleShiftFile";
import type { SeattleSize } from "./types/SeattleSize";
import type { SeattleStickers } from "./types/SeattleStickers";
import type { SeattleValue } from "./types/SeattleValue";
import type { SeattleWorksheets } from "./types/SeattleWorksheets";
import type { SeparateChoice } from "./types/SeparateChoice";
import type { SourcedDateWindow } from "./types/SourcedDateWindow";
import type { SourcedMoney } from "./types/SourcedMoney";
import type { SourcedNumber } from "./types/SourcedNumber";
import type { SourcedQuoteBasis } from "./types/SourcedQuoteBasis";
import type { SourcedQuoteType } from "./types/SourcedQuoteType";
import type { SourcedReservationKind } from "./types/SourcedReservationKind";
import type { SourcedText } from "./types/SourcedText";
import type { SourcedValuationType } from "./types/SourcedValuationType";
import type { SourcedVendorRole } from "./types/SourcedVendorRole";
import type { SourceLocator } from "./types/SourceLocator";
import type { SourceRef } from "./types/SourceRef";
import type { Span } from "./types/Span";
import type { StreamType } from "./types/StreamType";
import type { SubjectDeleted } from "./types/SubjectDeleted";
import type { TaskRunRecorded } from "./types/TaskRunRecorded";
import type { TryCheckInput } from "./types/TryCheckInput";
import type { TryPaper } from "./types/TryPaper";
import type { TryPaperId } from "./types/TryPaperId";
import type { TryPapersResponse } from "./types/TryPapersResponse";
import type { ValuationType } from "./types/ValuationType";
import type { VendorRegistration } from "./types/VendorRegistration";
import type { VendorRegistrationAuthority } from "./types/VendorRegistrationAuthority";
import type { VendorRole } from "./types/VendorRole";
import type { VendorVerified } from "./types/VendorVerified";
import type { VerificationReport } from "./types/VerificationReport";
import type { VolumeRange } from "./types/VolumeRange";
import type { WalkthroughAction } from "./types/WalkthroughAction";
import type { WalkthroughAnswer } from "./types/WalkthroughAnswer";
import type { WalkthroughAskUserAction } from "./types/WalkthroughAskUserAction";
import type { WalkthroughCheck } from "./types/WalkthroughCheck";
import type { WalkthroughFrame } from "./types/WalkthroughFrame";
import type { WalkthroughGuidanceKind } from "./types/WalkthroughGuidanceKind";
import type { WalkthroughGuidanceRecord } from "./types/WalkthroughGuidanceRecord";
import type { WalkthroughGuideAction } from "./types/WalkthroughGuideAction";
import type { WalkthroughKnownItem } from "./types/WalkthroughKnownItem";
import type { WalkthroughNoteAction } from "./types/WalkthroughNoteAction";
import type { WalkthroughProposeItemAction } from "./types/WalkthroughProposeItemAction";
import type { WalkthroughRoomStatusAction } from "./types/WalkthroughRoomStatusAction";
import type { WalkthroughStepInput } from "./types/WalkthroughStepInput";
import type { WalkthroughStepOutput } from "./types/WalkthroughStepOutput";
import type { WalkthroughStepResponse } from "./types/WalkthroughStepResponse";
import type { WalkthroughVerificationReport } from "./types/WalkthroughVerificationReport";
import type { WeightRange } from "./types/WeightRange";

export function isActor(value: unknown): value is Actor {
  return validate<Actor>("Actor", value).valid;
}

export function parseActor(value: unknown): Actor {
  const result = validate<Actor>("Actor", value);
  if (!result.valid) {
    throw new SchemaValidationError("Actor", result.errors);
  }
  return result.data;
}

export function isAddress(value: unknown): value is Address {
  return validate<Address>("Address", value).valid;
}

export function parseAddress(value: unknown): Address {
  const result = validate<Address>("Address", value);
  if (!result.valid) {
    throw new SchemaValidationError("Address", result.errors);
  }
  return result.data;
}

export function isAreaRange(value: unknown): value is AreaRange {
  return validate<AreaRange>("AreaRange", value).valid;
}

export function parseAreaRange(value: unknown): AreaRange {
  const result = validate<AreaRange>("AreaRange", value);
  if (!result.valid) {
    throw new SchemaValidationError("AreaRange", result.errors);
  }
  return result.data;
}

export function isArithmeticCheck(value: unknown): value is ArithmeticCheck {
  return validate<ArithmeticCheck>("ArithmeticCheck", value).valid;
}

export function parseArithmeticCheck(value: unknown): ArithmeticCheck {
  const result = validate<ArithmeticCheck>("ArithmeticCheck", value);
  if (!result.valid) {
    throw new SchemaValidationError("ArithmeticCheck", result.errors);
  }
  return result.data;
}

export function isAuthAttestRequest(value: unknown): value is AuthAttestRequest {
  return validate<AuthAttestRequest>("AuthAttestRequest", value).valid;
}

export function parseAuthAttestRequest(value: unknown): AuthAttestRequest {
  const result = validate<AuthAttestRequest>("AuthAttestRequest", value);
  if (!result.valid) {
    throw new SchemaValidationError("AuthAttestRequest", result.errors);
  }
  return result.data;
}

export function isAuthChallengeResponse(value: unknown): value is AuthChallengeResponse {
  return validate<AuthChallengeResponse>("AuthChallengeResponse", value).valid;
}

export function parseAuthChallengeResponse(value: unknown): AuthChallengeResponse {
  const result = validate<AuthChallengeResponse>("AuthChallengeResponse", value);
  if (!result.valid) {
    throw new SchemaValidationError("AuthChallengeResponse", result.errors);
  }
  return result.data;
}

export function isAuthCredentials(value: unknown): value is AuthCredentials {
  return validate<AuthCredentials>("AuthCredentials", value).valid;
}

export function parseAuthCredentials(value: unknown): AuthCredentials {
  const result = validate<AuthCredentials>("AuthCredentials", value);
  if (!result.valid) {
    throw new SchemaValidationError("AuthCredentials", result.errors);
  }
  return result.data;
}

export function isAuthError(value: unknown): value is AuthError {
  return validate<AuthError>("AuthError", value).valid;
}

export function parseAuthError(value: unknown): AuthError {
  const result = validate<AuthError>("AuthError", value);
  if (!result.valid) {
    throw new SchemaValidationError("AuthError", result.errors);
  }
  return result.data;
}

export function isAuthErrorCode(value: unknown): value is AuthErrorCode {
  return validate<AuthErrorCode>("AuthErrorCode", value).valid;
}

export function parseAuthErrorCode(value: unknown): AuthErrorCode {
  const result = validate<AuthErrorCode>("AuthErrorCode", value);
  if (!result.valid) {
    throw new SchemaValidationError("AuthErrorCode", result.errors);
  }
  return result.data;
}

export function isAuthRefreshRequest(value: unknown): value is AuthRefreshRequest {
  return validate<AuthRefreshRequest>("AuthRefreshRequest", value).valid;
}

export function parseAuthRefreshRequest(value: unknown): AuthRefreshRequest {
  const result = validate<AuthRefreshRequest>("AuthRefreshRequest", value);
  if (!result.valid) {
    throw new SchemaValidationError("AuthRefreshRequest", result.errors);
  }
  return result.data;
}

export function isBoundingBox(value: unknown): value is BoundingBox {
  return validate<BoundingBox>("BoundingBox", value).valid;
}

export function parseBoundingBox(value: unknown): BoundingBox {
  const result = validate<BoundingBox>("BoundingBox", value);
  if (!result.valid) {
    throw new SchemaValidationError("BoundingBox", result.errors);
  }
  return result.data;
}

export function isBoxAdded(value: unknown): value is BoxAdded {
  return validate<BoxAdded>("BoxAdded", value).valid;
}

export function parseBoxAdded(value: unknown): BoxAdded {
  const result = validate<BoxAdded>("BoxAdded", value);
  if (!result.valid) {
    throw new SchemaValidationError("BoxAdded", result.errors);
  }
  return result.data;
}

export function isBoxContentsRecorded(value: unknown): value is BoxContentsRecorded {
  return validate<BoxContentsRecorded>("BoxContentsRecorded", value).valid;
}

export function parseBoxContentsRecorded(value: unknown): BoxContentsRecorded {
  const result = validate<BoxContentsRecorded>("BoxContentsRecorded", value);
  if (!result.valid) {
    throw new SchemaValidationError("BoxContentsRecorded", result.errors);
  }
  return result.data;
}

export function isBoxContentsReport(value: unknown): value is BoxContentsReport {
  return validate<BoxContentsReport>("BoxContentsReport", value).valid;
}

export function parseBoxContentsReport(value: unknown): BoxContentsReport {
  const result = validate<BoxContentsReport>("BoxContentsReport", value);
  if (!result.valid) {
    throw new SchemaValidationError("BoxContentsReport", result.errors);
  }
  return result.data;
}

export function isBoxContentsStepInput(value: unknown): value is BoxContentsStepInput {
  return validate<BoxContentsStepInput>("BoxContentsStepInput", value).valid;
}

export function parseBoxContentsStepInput(value: unknown): BoxContentsStepInput {
  const result = validate<BoxContentsStepInput>("BoxContentsStepInput", value);
  if (!result.valid) {
    throw new SchemaValidationError("BoxContentsStepInput", result.errors);
  }
  return result.data;
}

export function isBoxContentsStepOutput(value: unknown): value is BoxContentsStepOutput {
  return validate<BoxContentsStepOutput>("BoxContentsStepOutput", value).valid;
}

export function parseBoxContentsStepOutput(value: unknown): BoxContentsStepOutput {
  const result = validate<BoxContentsStepOutput>("BoxContentsStepOutput", value);
  if (!result.valid) {
    throw new SchemaValidationError("BoxContentsStepOutput", result.errors);
  }
  return result.data;
}

export function isBoxContentsStepResponse(value: unknown): value is BoxContentsStepResponse {
  return validate<BoxContentsStepResponse>("BoxContentsStepResponse", value).valid;
}

export function parseBoxContentsStepResponse(value: unknown): BoxContentsStepResponse {
  const result = validate<BoxContentsStepResponse>("BoxContentsStepResponse", value);
  if (!result.valid) {
    throw new SchemaValidationError("BoxContentsStepResponse", result.errors);
  }
  return result.data;
}

export function isBoxCorrected(value: unknown): value is BoxCorrected {
  return validate<BoxCorrected>("BoxCorrected", value).valid;
}

export function parseBoxCorrected(value: unknown): BoxCorrected {
  const result = validate<BoxCorrected>("BoxCorrected", value);
  if (!result.valid) {
    throw new SchemaValidationError("BoxCorrected", result.errors);
  }
  return result.data;
}

export function isBoxCustodyPoint(value: unknown): value is BoxCustodyPoint {
  return validate<BoxCustodyPoint>("BoxCustodyPoint", value).valid;
}

export function parseBoxCustodyPoint(value: unknown): BoxCustodyPoint {
  const result = validate<BoxCustodyPoint>("BoxCustodyPoint", value);
  if (!result.valid) {
    throw new SchemaValidationError("BoxCustodyPoint", result.errors);
  }
  return result.data;
}

export function isBoxCustodyRecorded(value: unknown): value is BoxCustodyRecorded {
  return validate<BoxCustodyRecorded>("BoxCustodyRecorded", value).valid;
}

export function parseBoxCustodyRecorded(value: unknown): BoxCustodyRecorded {
  const result = validate<BoxCustodyRecorded>("BoxCustodyRecorded", value);
  if (!result.valid) {
    throw new SchemaValidationError("BoxCustodyRecorded", result.errors);
  }
  return result.data;
}

export function isBoxObservation(value: unknown): value is BoxObservation {
  return validate<BoxObservation>("BoxObservation", value).valid;
}

export function parseBoxObservation(value: unknown): BoxObservation {
  const result = validate<BoxObservation>("BoxObservation", value);
  if (!result.valid) {
    throw new SchemaValidationError("BoxObservation", result.errors);
  }
  return result.data;
}

export function isBoxPackingQuestion(value: unknown): value is BoxPackingQuestion {
  return validate<BoxPackingQuestion>("BoxPackingQuestion", value).valid;
}

export function parseBoxPackingQuestion(value: unknown): BoxPackingQuestion {
  const result = validate<BoxPackingQuestion>("BoxPackingQuestion", value);
  if (!result.valid) {
    throw new SchemaValidationError("BoxPackingQuestion", result.errors);
  }
  return result.data;
}

export function isBoxPackingStatus(value: unknown): value is BoxPackingStatus {
  return validate<BoxPackingStatus>("BoxPackingStatus", value).valid;
}

export function parseBoxPackingStatus(value: unknown): BoxPackingStatus {
  const result = validate<BoxPackingStatus>("BoxPackingStatus", value);
  if (!result.valid) {
    throw new SchemaValidationError("BoxPackingStatus", result.errors);
  }
  return result.data;
}

export function isBoxPlannedItem(value: unknown): value is BoxPlannedItem {
  return validate<BoxPlannedItem>("BoxPlannedItem", value).valid;
}

export function parseBoxPlannedItem(value: unknown): BoxPlannedItem {
  const result = validate<BoxPlannedItem>("BoxPlannedItem", value);
  if (!result.valid) {
    throw new SchemaValidationError("BoxPlannedItem", result.errors);
  }
  return result.data;
}

export function isBuildingAccess(value: unknown): value is BuildingAccess {
  return validate<BuildingAccess>("BuildingAccess", value).valid;
}

export function parseBuildingAccess(value: unknown): BuildingAccess {
  const result = validate<BuildingAccess>("BuildingAccess", value);
  if (!result.valid) {
    throw new SchemaValidationError("BuildingAccess", result.errors);
  }
  return result.data;
}

export function isCaptureAdded(value: unknown): value is CaptureAdded {
  return validate<CaptureAdded>("CaptureAdded", value).valid;
}

export function parseCaptureAdded(value: unknown): CaptureAdded {
  const result = validate<CaptureAdded>("CaptureAdded", value);
  if (!result.valid) {
    throw new SchemaValidationError("CaptureAdded", result.errors);
  }
  return result.data;
}

export function isCaptureDeleted(value: unknown): value is CaptureDeleted {
  return validate<CaptureDeleted>("CaptureDeleted", value).valid;
}

export function parseCaptureDeleted(value: unknown): CaptureDeleted {
  const result = validate<CaptureDeleted>("CaptureDeleted", value);
  if (!result.valid) {
    throw new SchemaValidationError("CaptureDeleted", result.errors);
  }
  return result.data;
}

export function isCaptureIntent(value: unknown): value is CaptureIntent {
  return validate<CaptureIntent>("CaptureIntent", value).valid;
}

export function parseCaptureIntent(value: unknown): CaptureIntent {
  const result = validate<CaptureIntent>("CaptureIntent", value);
  if (!result.valid) {
    throw new SchemaValidationError("CaptureIntent", result.errors);
  }
  return result.data;
}

export function isClassifyDocumentOutput(value: unknown): value is ClassifyDocumentOutput {
  return validate<ClassifyDocumentOutput>("ClassifyDocumentOutput", value).valid;
}

export function parseClassifyDocumentOutput(value: unknown): ClassifyDocumentOutput {
  const result = validate<ClassifyDocumentOutput>("ClassifyDocumentOutput", value);
  if (!result.valid) {
    throw new SchemaValidationError("ClassifyDocumentOutput", result.errors);
  }
  return result.data;
}

export function isClassifyDocumentResponse(value: unknown): value is ClassifyDocumentResponse {
  return validate<ClassifyDocumentResponse>("ClassifyDocumentResponse", value).valid;
}

export function parseClassifyDocumentResponse(value: unknown): ClassifyDocumentResponse {
  const result = validate<ClassifyDocumentResponse>("ClassifyDocumentResponse", value);
  if (!result.valid) {
    throw new SchemaValidationError("ClassifyDocumentResponse", result.errors);
  }
  return result.data;
}

export function isCompanyInquiry(value: unknown): value is CompanyInquiry {
  return validate<CompanyInquiry>("CompanyInquiry", value).valid;
}

export function parseCompanyInquiry(value: unknown): CompanyInquiry {
  const result = validate<CompanyInquiry>("CompanyInquiry", value);
  if (!result.valid) {
    throw new SchemaValidationError("CompanyInquiry", result.errors);
  }
  return result.data;
}

export function isCountRange(value: unknown): value is CountRange {
  return validate<CountRange>("CountRange", value).valid;
}

export function parseCountRange(value: unknown): CountRange {
  const result = validate<CountRange>("CountRange", value);
  if (!result.valid) {
    throw new SchemaValidationError("CountRange", result.errors);
  }
  return result.data;
}

export function isCrewBill(value: unknown): value is CrewBill {
  return validate<CrewBill>("CrewBill", value).valid;
}

export function parseCrewBill(value: unknown): CrewBill {
  const result = validate<CrewBill>("CrewBill", value);
  if (!result.valid) {
    throw new SchemaValidationError("CrewBill", result.errors);
  }
  return result.data;
}

export function isCrewShift(value: unknown): value is CrewShift {
  return validate<CrewShift>("CrewShift", value).valid;
}

export function parseCrewShift(value: unknown): CrewShift {
  const result = validate<CrewShift>("CrewShift", value);
  if (!result.valid) {
    throw new SchemaValidationError("CrewShift", result.errors);
  }
  return result.data;
}

export function isCrewStamp(value: unknown): value is CrewStamp {
  return validate<CrewStamp>("CrewStamp", value).valid;
}

export function parseCrewStamp(value: unknown): CrewStamp {
  const result = validate<CrewStamp>("CrewStamp", value);
  if (!result.valid) {
    throw new SchemaValidationError("CrewStamp", result.errors);
  }
  return result.data;
}

export function isCustodyLink(value: unknown): value is CustodyLink {
  return validate<CustodyLink>("CustodyLink", value).valid;
}

export function parseCustodyLink(value: unknown): CustodyLink {
  const result = validate<CustodyLink>("CustodyLink", value);
  if (!result.valid) {
    throw new SchemaValidationError("CustodyLink", result.errors);
  }
  return result.data;
}

export function isCustodyPoint(value: unknown): value is CustodyPoint {
  return validate<CustodyPoint>("CustodyPoint", value).valid;
}

export function parseCustodyPoint(value: unknown): CustodyPoint {
  const result = validate<CustodyPoint>("CustodyPoint", value);
  if (!result.valid) {
    throw new SchemaValidationError("CustodyPoint", result.errors);
  }
  return result.data;
}

export function isDateCheck(value: unknown): value is DateCheck {
  return validate<DateCheck>("DateCheck", value).valid;
}

export function parseDateCheck(value: unknown): DateCheck {
  const result = validate<DateCheck>("DateCheck", value);
  if (!result.valid) {
    throw new SchemaValidationError("DateCheck", result.errors);
  }
  return result.data;
}

export function isDateWindow(value: unknown): value is DateWindow {
  return validate<DateWindow>("DateWindow", value).valid;
}

export function parseDateWindow(value: unknown): DateWindow {
  const result = validate<DateWindow>("DateWindow", value);
  if (!result.valid) {
    throw new SchemaValidationError("DateWindow", result.errors);
  }
  return result.data;
}

export function isDimensionRange(value: unknown): value is DimensionRange {
  return validate<DimensionRange>("DimensionRange", value).valid;
}

export function parseDimensionRange(value: unknown): DimensionRange {
  const result = validate<DimensionRange>("DimensionRange", value);
  if (!result.valid) {
    throw new SchemaValidationError("DimensionRange", result.errors);
  }
  return result.data;
}

export function isDocumentClassified(value: unknown): value is DocumentClassified {
  return validate<DocumentClassified>("DocumentClassified", value).valid;
}

export function parseDocumentClassified(value: unknown): DocumentClassified {
  const result = validate<DocumentClassified>("DocumentClassified", value);
  if (!result.valid) {
    throw new SchemaValidationError("DocumentClassified", result.errors);
  }
  return result.data;
}

export function isDocumentKind(value: unknown): value is DocumentKind {
  return validate<DocumentKind>("DocumentKind", value).valid;
}

export function parseDocumentKind(value: unknown): DocumentKind {
  const result = validate<DocumentKind>("DocumentKind", value);
  if (!result.valid) {
    throw new SchemaValidationError("DocumentKind", result.errors);
  }
  return result.data;
}

export function isDocumentReceived(value: unknown): value is DocumentReceived {
  return validate<DocumentReceived>("DocumentReceived", value).valid;
}

export function parseDocumentReceived(value: unknown): DocumentReceived {
  const result = validate<DocumentReceived>("DocumentReceived", value);
  if (!result.valid) {
    throw new SchemaValidationError("DocumentReceived", result.errors);
  }
  return result.data;
}

export function isDocumentText(value: unknown): value is DocumentText {
  return validate<DocumentText>("DocumentText", value).valid;
}

export function parseDocumentText(value: unknown): DocumentText {
  const result = validate<DocumentText>("DocumentText", value);
  if (!result.valid) {
    throw new SchemaValidationError("DocumentText", result.errors);
  }
  return result.data;
}

export function isDurationRange(value: unknown): value is DurationRange {
  return validate<DurationRange>("DurationRange", value).valid;
}

export function parseDurationRange(value: unknown): DurationRange {
  const result = validate<DurationRange>("DurationRange", value);
  if (!result.valid) {
    throw new SchemaValidationError("DurationRange", result.errors);
  }
  return result.data;
}

export function isEventEnvelope(value: unknown): value is EventEnvelope {
  return validate<EventEnvelope>("EventEnvelope", value).valid;
}

export function parseEventEnvelope(value: unknown): EventEnvelope {
  const result = validate<EventEnvelope>("EventEnvelope", value);
  if (!result.valid) {
    throw new SchemaValidationError("EventEnvelope", result.errors);
  }
  return result.data;
}

export function isExtractor(value: unknown): value is Extractor {
  return validate<Extractor>("Extractor", value).valid;
}

export function parseExtractor(value: unknown): Extractor {
  const result = validate<Extractor>("Extractor", value);
  if (!result.valid) {
    throw new SchemaValidationError("Extractor", result.errors);
  }
  return result.data;
}

export function isExtractQuoteResponse(value: unknown): value is ExtractQuoteResponse {
  return validate<ExtractQuoteResponse>("ExtractQuoteResponse", value).valid;
}

export function parseExtractQuoteResponse(value: unknown): ExtractQuoteResponse {
  const result = validate<ExtractQuoteResponse>("ExtractQuoteResponse", value);
  if (!result.valid) {
    throw new SchemaValidationError("ExtractQuoteResponse", result.errors);
  }
  return result.data;
}

export function isExtractRentalReservationResponse(value: unknown): value is ExtractRentalReservationResponse {
  return validate<ExtractRentalReservationResponse>("ExtractRentalReservationResponse", value).valid;
}

export function parseExtractRentalReservationResponse(value: unknown): ExtractRentalReservationResponse {
  const result = validate<ExtractRentalReservationResponse>("ExtractRentalReservationResponse", value);
  if (!result.valid) {
    throw new SchemaValidationError("ExtractRentalReservationResponse", result.errors);
  }
  return result.data;
}

export function isFactSpanCheck(value: unknown): value is FactSpanCheck {
  return validate<FactSpanCheck>("FactSpanCheck", value).valid;
}

export function parseFactSpanCheck(value: unknown): FactSpanCheck {
  const result = validate<FactSpanCheck>("FactSpanCheck", value);
  if (!result.valid) {
    throw new SchemaValidationError("FactSpanCheck", result.errors);
  }
  return result.data;
}

export function isFmcsaLookupInput(value: unknown): value is FmcsaLookupInput {
  return validate<FmcsaLookupInput>("FmcsaLookupInput", value).valid;
}

export function parseFmcsaLookupInput(value: unknown): FmcsaLookupInput {
  const result = validate<FmcsaLookupInput>("FmcsaLookupInput", value);
  if (!result.valid) {
    throw new SchemaValidationError("FmcsaLookupInput", result.errors);
  }
  return result.data;
}

export function isGatewayAttempt(value: unknown): value is GatewayAttempt {
  return validate<GatewayAttempt>("GatewayAttempt", value).valid;
}

export function parseGatewayAttempt(value: unknown): GatewayAttempt {
  const result = validate<GatewayAttempt>("GatewayAttempt", value);
  if (!result.valid) {
    throw new SchemaValidationError("GatewayAttempt", result.errors);
  }
  return result.data;
}

export function isGatewayAttemptOutcome(value: unknown): value is GatewayAttemptOutcome {
  return validate<GatewayAttemptOutcome>("GatewayAttemptOutcome", value).valid;
}

export function parseGatewayAttemptOutcome(value: unknown): GatewayAttemptOutcome {
  const result = validate<GatewayAttemptOutcome>("GatewayAttemptOutcome", value);
  if (!result.valid) {
    throw new SchemaValidationError("GatewayAttemptOutcome", result.errors);
  }
  return result.data;
}

export function isGuidanceAskUserAction(value: unknown): value is GuidanceAskUserAction {
  return validate<GuidanceAskUserAction>("GuidanceAskUserAction", value).valid;
}

export function parseGuidanceAskUserAction(value: unknown): GuidanceAskUserAction {
  const result = validate<GuidanceAskUserAction>("GuidanceAskUserAction", value);
  if (!result.valid) {
    throw new SchemaValidationError("GuidanceAskUserAction", result.errors);
  }
  return result.data;
}

export function isGuidanceCard(value: unknown): value is GuidanceCard {
  return validate<GuidanceCard>("GuidanceCard", value).valid;
}

export function parseGuidanceCard(value: unknown): GuidanceCard {
  const result = validate<GuidanceCard>("GuidanceCard", value);
  if (!result.valid) {
    throw new SchemaValidationError("GuidanceCard", result.errors);
  }
  return result.data;
}

export function isGuidanceMaterialsAction(value: unknown): value is GuidanceMaterialsAction {
  return validate<GuidanceMaterialsAction>("GuidanceMaterialsAction", value).valid;
}

export function parseGuidanceMaterialsAction(value: unknown): GuidanceMaterialsAction {
  const result = validate<GuidanceMaterialsAction>("GuidanceMaterialsAction", value);
  if (!result.valid) {
    throw new SchemaValidationError("GuidanceMaterialsAction", result.errors);
  }
  return result.data;
}

export function isGuidanceNoteAction(value: unknown): value is GuidanceNoteAction {
  return validate<GuidanceNoteAction>("GuidanceNoteAction", value).valid;
}

export function parseGuidanceNoteAction(value: unknown): GuidanceNoteAction {
  const result = validate<GuidanceNoteAction>("GuidanceNoteAction", value);
  if (!result.valid) {
    throw new SchemaValidationError("GuidanceNoteAction", result.errors);
  }
  return result.data;
}

export function isGuidanceTechniqueAction(value: unknown): value is GuidanceTechniqueAction {
  return validate<GuidanceTechniqueAction>("GuidanceTechniqueAction", value).valid;
}

export function parseGuidanceTechniqueAction(value: unknown): GuidanceTechniqueAction {
  const result = validate<GuidanceTechniqueAction>("GuidanceTechniqueAction", value);
  if (!result.valid) {
    throw new SchemaValidationError("GuidanceTechniqueAction", result.errors);
  }
  return result.data;
}

export function isGuidanceTimeEstimateAction(value: unknown): value is GuidanceTimeEstimateAction {
  return validate<GuidanceTimeEstimateAction>("GuidanceTimeEstimateAction", value).valid;
}

export function parseGuidanceTimeEstimateAction(value: unknown): GuidanceTimeEstimateAction {
  const result = validate<GuidanceTimeEstimateAction>("GuidanceTimeEstimateAction", value);
  if (!result.valid) {
    throw new SchemaValidationError("GuidanceTimeEstimateAction", result.errors);
  }
  return result.data;
}

export function isGuidanceWarningAction(value: unknown): value is GuidanceWarningAction {
  return validate<GuidanceWarningAction>("GuidanceWarningAction", value).valid;
}

export function parseGuidanceWarningAction(value: unknown): GuidanceWarningAction {
  const result = validate<GuidanceWarningAction>("GuidanceWarningAction", value);
  if (!result.valid) {
    throw new SchemaValidationError("GuidanceWarningAction", result.errors);
  }
  return result.data;
}

export function isHomeAdded(value: unknown): value is HomeAdded {
  return validate<HomeAdded>("HomeAdded", value).valid;
}

export function parseHomeAdded(value: unknown): HomeAdded {
  const result = validate<HomeAdded>("HomeAdded", value);
  if (!result.valid) {
    throw new SchemaValidationError("HomeAdded", result.errors);
  }
  return result.data;
}

export function isHomeAddressSet(value: unknown): value is HomeAddressSet {
  return validate<HomeAddressSet>("HomeAddressSet", value).valid;
}

export function parseHomeAddressSet(value: unknown): HomeAddressSet {
  const result = validate<HomeAddressSet>("HomeAddressSet", value);
  if (!result.valid) {
    throw new SchemaValidationError("HomeAddressSet", result.errors);
  }
  return result.data;
}

export function isHomeKind(value: unknown): value is HomeKind {
  return validate<HomeKind>("HomeKind", value).valid;
}

export function parseHomeKind(value: unknown): HomeKind {
  const result = validate<HomeKind>("HomeKind", value);
  if (!result.valid) {
    throw new SchemaValidationError("HomeKind", result.errors);
  }
  return result.data;
}

export function isHomerEvent(value: unknown): value is HomerEvent {
  return validate<HomerEvent>("HomerEvent", value).valid;
}

export function parseHomerEvent(value: unknown): HomerEvent {
  const result = validate<HomerEvent>("HomerEvent", value);
  if (!result.valid) {
    throw new SchemaValidationError("HomerEvent", result.errors);
  }
  return result.data;
}

export function isHomeSizeSet(value: unknown): value is HomeSizeSet {
  return validate<HomeSizeSet>("HomeSizeSet", value).valid;
}

export function parseHomeSizeSet(value: unknown): HomeSizeSet {
  const result = validate<HomeSizeSet>("HomeSizeSet", value);
  if (!result.valid) {
    throw new SchemaValidationError("HomeSizeSet", result.errors);
  }
  return result.data;
}

export function isHouseholdCreated(value: unknown): value is HouseholdCreated {
  return validate<HouseholdCreated>("HouseholdCreated", value).valid;
}

export function parseHouseholdCreated(value: unknown): HouseholdCreated {
  const result = validate<HouseholdCreated>("HouseholdCreated", value);
  if (!result.valid) {
    throw new SchemaValidationError("HouseholdCreated", result.errors);
  }
  return result.data;
}

export function isInventoryCandidateItem(value: unknown): value is InventoryCandidateItem {
  return validate<InventoryCandidateItem>("InventoryCandidateItem", value).valid;
}

export function parseInventoryCandidateItem(value: unknown): InventoryCandidateItem {
  const result = validate<InventoryCandidateItem>("InventoryCandidateItem", value);
  if (!result.valid) {
    throw new SchemaValidationError("InventoryCandidateItem", result.errors);
  }
  return result.data;
}

export function isInventoryCandidates(value: unknown): value is InventoryCandidates {
  return validate<InventoryCandidates>("InventoryCandidates", value).valid;
}

export function parseInventoryCandidates(value: unknown): InventoryCandidates {
  const result = validate<InventoryCandidates>("InventoryCandidates", value);
  if (!result.valid) {
    throw new SchemaValidationError("InventoryCandidates", result.errors);
  }
  return result.data;
}

export function isInventoryCheck(value: unknown): value is InventoryCheck {
  return validate<InventoryCheck>("InventoryCheck", value).valid;
}

export function parseInventoryCheck(value: unknown): InventoryCheck {
  const result = validate<InventoryCheck>("InventoryCheck", value);
  if (!result.valid) {
    throw new SchemaValidationError("InventoryCheck", result.errors);
  }
  return result.data;
}

export function isInventoryFromCaptureImage(value: unknown): value is InventoryFromCaptureImage {
  return validate<InventoryFromCaptureImage>("InventoryFromCaptureImage", value).valid;
}

export function parseInventoryFromCaptureImage(value: unknown): InventoryFromCaptureImage {
  const result = validate<InventoryFromCaptureImage>("InventoryFromCaptureImage", value);
  if (!result.valid) {
    throw new SchemaValidationError("InventoryFromCaptureImage", result.errors);
  }
  return result.data;
}

export function isInventoryFromCaptureInput(value: unknown): value is InventoryFromCaptureInput {
  return validate<InventoryFromCaptureInput>("InventoryFromCaptureInput", value).valid;
}

export function parseInventoryFromCaptureInput(value: unknown): InventoryFromCaptureInput {
  const result = validate<InventoryFromCaptureInput>("InventoryFromCaptureInput", value);
  if (!result.valid) {
    throw new SchemaValidationError("InventoryFromCaptureInput", result.errors);
  }
  return result.data;
}

export function isInventoryFromCaptureResponse(value: unknown): value is InventoryFromCaptureResponse {
  return validate<InventoryFromCaptureResponse>("InventoryFromCaptureResponse", value).valid;
}

export function parseInventoryFromCaptureResponse(value: unknown): InventoryFromCaptureResponse {
  const result = validate<InventoryFromCaptureResponse>("InventoryFromCaptureResponse", value);
  if (!result.valid) {
    throw new SchemaValidationError("InventoryFromCaptureResponse", result.errors);
  }
  return result.data;
}

export function isInventoryVerificationReport(value: unknown): value is InventoryVerificationReport {
  return validate<InventoryVerificationReport>("InventoryVerificationReport", value).valid;
}

export function parseInventoryVerificationReport(value: unknown): InventoryVerificationReport {
  const result = validate<InventoryVerificationReport>("InventoryVerificationReport", value);
  if (!result.valid) {
    throw new SchemaValidationError("InventoryVerificationReport", result.errors);
  }
  return result.data;
}

export function isItemAdded(value: unknown): value is ItemAdded {
  return validate<ItemAdded>("ItemAdded", value).valid;
}

export function parseItemAdded(value: unknown): ItemAdded {
  const result = validate<ItemAdded>("ItemAdded", value);
  if (!result.valid) {
    throw new SchemaValidationError("ItemAdded", result.errors);
  }
  return result.data;
}

export function isItemCategory(value: unknown): value is ItemCategory {
  return validate<ItemCategory>("ItemCategory", value).valid;
}

export function parseItemCategory(value: unknown): ItemCategory {
  const result = validate<ItemCategory>("ItemCategory", value);
  if (!result.valid) {
    throw new SchemaValidationError("ItemCategory", result.errors);
  }
  return result.data;
}

export function isItemCorrected(value: unknown): value is ItemCorrected {
  return validate<ItemCorrected>("ItemCorrected", value).valid;
}

export function parseItemCorrected(value: unknown): ItemCorrected {
  const result = validate<ItemCorrected>("ItemCorrected", value);
  if (!result.valid) {
    throw new SchemaValidationError("ItemCorrected", result.errors);
  }
  return result.data;
}

export function isItemDisposition(value: unknown): value is ItemDisposition {
  return validate<ItemDisposition>("ItemDisposition", value).valid;
}

export function parseItemDisposition(value: unknown): ItemDisposition {
  const result = validate<ItemDisposition>("ItemDisposition", value);
  if (!result.valid) {
    throw new SchemaValidationError("ItemDisposition", result.errors);
  }
  return result.data;
}

export function isItemDispositionSet(value: unknown): value is ItemDispositionSet {
  return validate<ItemDispositionSet>("ItemDispositionSet", value).valid;
}

export function parseItemDispositionSet(value: unknown): ItemDispositionSet {
  const result = validate<ItemDispositionSet>("ItemDispositionSet", value);
  if (!result.valid) {
    throw new SchemaValidationError("ItemDispositionSet", result.errors);
  }
  return result.data;
}

export function isItemPackingSet(value: unknown): value is ItemPackingSet {
  return validate<ItemPackingSet>("ItemPackingSet", value).valid;
}

export function parseItemPackingSet(value: unknown): ItemPackingSet {
  const result = validate<ItemPackingSet>("ItemPackingSet", value);
  if (!result.valid) {
    throw new SchemaValidationError("ItemPackingSet", result.errors);
  }
  return result.data;
}

export function isMailReviewStep(value: unknown): value is MailReviewStep {
  return validate<MailReviewStep>("MailReviewStep", value).valid;
}

export function parseMailReviewStep(value: unknown): MailReviewStep {
  const result = validate<MailReviewStep>("MailReviewStep", value);
  if (!result.valid) {
    throw new SchemaValidationError("MailReviewStep", result.errors);
  }
  return result.data;
}

export function isMessageDrafted(value: unknown): value is MessageDrafted {
  return validate<MessageDrafted>("MessageDrafted", value).valid;
}

export function parseMessageDrafted(value: unknown): MessageDrafted {
  const result = validate<MessageDrafted>("MessageDrafted", value);
  if (!result.valid) {
    throw new SchemaValidationError("MessageDrafted", result.errors);
  }
  return result.data;
}

export function isMessageSent(value: unknown): value is MessageSent {
  return validate<MessageSent>("MessageSent", value).valid;
}

export function parseMessageSent(value: unknown): MessageSent {
  const result = validate<MessageSent>("MessageSent", value);
  if (!result.valid) {
    throw new SchemaValidationError("MessageSent", result.errors);
  }
  return result.data;
}

export function isMoney(value: unknown): value is Money {
  return validate<Money>("Money", value).valid;
}

export function parseMoney(value: unknown): Money {
  const result = validate<Money>("Money", value);
  if (!result.valid) {
    throw new SchemaValidationError("Money", result.errors);
  }
  return result.data;
}

export function isMoveBookingChosen(value: unknown): value is MoveBookingChosen {
  return validate<MoveBookingChosen>("MoveBookingChosen", value).valid;
}

export function parseMoveBookingChosen(value: unknown): MoveBookingChosen {
  const result = validate<MoveBookingChosen>("MoveBookingChosen", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveBookingChosen", result.errors);
  }
  return result.data;
}

export function isMoveBookingRecorded(value: unknown): value is MoveBookingRecorded {
  return validate<MoveBookingRecorded>("MoveBookingRecorded", value).valid;
}

export function parseMoveBookingRecorded(value: unknown): MoveBookingRecorded {
  const result = validate<MoveBookingRecorded>("MoveBookingRecorded", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveBookingRecorded", result.errors);
  }
  return result.data;
}

export function isMoveConditionRecorded(value: unknown): value is MoveConditionRecorded {
  return validate<MoveConditionRecorded>("MoveConditionRecorded", value).valid;
}

export function parseMoveConditionRecorded(value: unknown): MoveConditionRecorded {
  const result = validate<MoveConditionRecorded>("MoveConditionRecorded", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveConditionRecorded", result.errors);
  }
  return result.data;
}

export function isMoveCostCategory(value: unknown): value is MoveCostCategory {
  return validate<MoveCostCategory>("MoveCostCategory", value).valid;
}

export function parseMoveCostCategory(value: unknown): MoveCostCategory {
  const result = validate<MoveCostCategory>("MoveCostCategory", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveCostCategory", result.errors);
  }
  return result.data;
}

export function isMoveCostContext(value: unknown): value is MoveCostContext {
  return validate<MoveCostContext>("MoveCostContext", value).valid;
}

export function parseMoveCostContext(value: unknown): MoveCostContext {
  const result = validate<MoveCostContext>("MoveCostContext", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveCostContext", result.errors);
  }
  return result.data;
}

export function isMoveCostLine(value: unknown): value is MoveCostLine {
  return validate<MoveCostLine>("MoveCostLine", value).valid;
}

export function parseMoveCostLine(value: unknown): MoveCostLine {
  const result = validate<MoveCostLine>("MoveCostLine", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveCostLine", result.errors);
  }
  return result.data;
}

export function isMoveCostPlanRecorded(value: unknown): value is MoveCostPlanRecorded {
  return validate<MoveCostPlanRecorded>("MoveCostPlanRecorded", value).valid;
}

export function parseMoveCostPlanRecorded(value: unknown): MoveCostPlanRecorded {
  const result = validate<MoveCostPlanRecorded>("MoveCostPlanRecorded", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveCostPlanRecorded", result.errors);
  }
  return result.data;
}

export function isMoveCostSheet(value: unknown): value is MoveCostSheet {
  return validate<MoveCostSheet>("MoveCostSheet", value).valid;
}

export function parseMoveCostSheet(value: unknown): MoveCostSheet {
  const result = validate<MoveCostSheet>("MoveCostSheet", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveCostSheet", result.errors);
  }
  return result.data;
}

export function isMoveCreated(value: unknown): value is MoveCreated {
  return validate<MoveCreated>("MoveCreated", value).valid;
}

export function parseMoveCreated(value: unknown): MoveCreated {
  const result = validate<MoveCreated>("MoveCreated", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveCreated", result.errors);
  }
  return result.data;
}

export function isMoveDateWindowChanged(value: unknown): value is MoveDateWindowChanged {
  return validate<MoveDateWindowChanged>("MoveDateWindowChanged", value).valid;
}

export function parseMoveDateWindowChanged(value: unknown): MoveDateWindowChanged {
  const result = validate<MoveDateWindowChanged>("MoveDateWindowChanged", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveDateWindowChanged", result.errors);
  }
  return result.data;
}

export function isMoveErased(value: unknown): value is MoveErased {
  return validate<MoveErased>("MoveErased", value).valid;
}

export function parseMoveErased(value: unknown): MoveErased {
  const result = validate<MoveErased>("MoveErased", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveErased", result.errors);
  }
  return result.data;
}

export function isMoveHomeItemRecorded(value: unknown): value is MoveHomeItemRecorded {
  return validate<MoveHomeItemRecorded>("MoveHomeItemRecorded", value).valid;
}

export function parseMoveHomeItemRecorded(value: unknown): MoveHomeItemRecorded {
  const result = validate<MoveHomeItemRecorded>("MoveHomeItemRecorded", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveHomeItemRecorded", result.errors);
  }
  return result.data;
}

export function isMoveHomeServiceRecorded(value: unknown): value is MoveHomeServiceRecorded {
  return validate<MoveHomeServiceRecorded>("MoveHomeServiceRecorded", value).valid;
}

export function parseMoveHomeServiceRecorded(value: unknown): MoveHomeServiceRecorded {
  const result = validate<MoveHomeServiceRecorded>("MoveHomeServiceRecorded", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveHomeServiceRecorded", result.errors);
  }
  return result.data;
}

export function isMoveIssueUpdated(value: unknown): value is MoveIssueUpdated {
  return validate<MoveIssueUpdated>("MoveIssueUpdated", value).valid;
}

export function parseMoveIssueUpdated(value: unknown): MoveIssueUpdated {
  const result = validate<MoveIssueUpdated>("MoveIssueUpdated", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveIssueUpdated", result.errors);
  }
  return result.data;
}

export function isMoveJournalRecorded(value: unknown): value is MoveJournalRecorded {
  return validate<MoveJournalRecorded>("MoveJournalRecorded", value).valid;
}

export function parseMoveJournalRecorded(value: unknown): MoveJournalRecorded {
  const result = validate<MoveJournalRecorded>("MoveJournalRecorded", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveJournalRecorded", result.errors);
  }
  return result.data;
}

export function isMoveLossValueRecorded(value: unknown): value is MoveLossValueRecorded {
  return validate<MoveLossValueRecorded>("MoveLossValueRecorded", value).valid;
}

export function parseMoveLossValueRecorded(value: unknown): MoveLossValueRecorded {
  const result = validate<MoveLossValueRecorded>("MoveLossValueRecorded", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveLossValueRecorded", result.errors);
  }
  return result.data;
}

export function isMoveMailReviewed(value: unknown): value is MoveMailReviewed {
  return validate<MoveMailReviewed>("MoveMailReviewed", value).valid;
}

export function parseMoveMailReviewed(value: unknown): MoveMailReviewed {
  const result = validate<MoveMailReviewed>("MoveMailReviewed", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveMailReviewed", result.errors);
  }
  return result.data;
}

export function isMoveMeasurementRecorded(value: unknown): value is MoveMeasurementRecorded {
  return validate<MoveMeasurementRecorded>("MoveMeasurementRecorded", value).valid;
}

export function parseMoveMeasurementRecorded(value: unknown): MoveMeasurementRecorded {
  const result = validate<MoveMeasurementRecorded>("MoveMeasurementRecorded", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveMeasurementRecorded", result.errors);
  }
  return result.data;
}

export function isMoveMoneyRecorded(value: unknown): value is MoveMoneyRecorded {
  return validate<MoveMoneyRecorded>("MoveMoneyRecorded", value).valid;
}

export function parseMoveMoneyRecorded(value: unknown): MoveMoneyRecorded {
  const result = validate<MoveMoneyRecorded>("MoveMoneyRecorded", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveMoneyRecorded", result.errors);
  }
  return result.data;
}

export function isMoveOfferRecorded(value: unknown): value is MoveOfferRecorded {
  return validate<MoveOfferRecorded>("MoveOfferRecorded", value).valid;
}

export function parseMoveOfferRecorded(value: unknown): MoveOfferRecorded {
  const result = validate<MoveOfferRecorded>("MoveOfferRecorded", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveOfferRecorded", result.errors);
  }
  return result.data;
}

export function isMovePlanSelected(value: unknown): value is MovePlanSelected {
  return validate<MovePlanSelected>("MovePlanSelected", value).valid;
}

export function parseMovePlanSelected(value: unknown): MovePlanSelected {
  const result = validate<MovePlanSelected>("MovePlanSelected", value);
  if (!result.valid) {
    throw new SchemaValidationError("MovePlanSelected", result.errors);
  }
  return result.data;
}

export function isMovePreferences(value: unknown): value is MovePreferences {
  return validate<MovePreferences>("MovePreferences", value).valid;
}

export function parseMovePreferences(value: unknown): MovePreferences {
  const result = validate<MovePreferences>("MovePreferences", value);
  if (!result.valid) {
    throw new SchemaValidationError("MovePreferences", result.errors);
  }
  return result.data;
}

export function isMoverCheckInput(value: unknown): value is MoverCheckInput {
  return validate<MoverCheckInput>("MoverCheckInput", value).valid;
}

export function parseMoverCheckInput(value: unknown): MoverCheckInput {
  const result = validate<MoverCheckInput>("MoverCheckInput", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoverCheckInput", result.errors);
  }
  return result.data;
}

export function isMoverCheckPlan(value: unknown): value is MoverCheckPlan {
  return validate<MoverCheckPlan>("MoverCheckPlan", value).valid;
}

export function parseMoverCheckPlan(value: unknown): MoverCheckPlan {
  const result = validate<MoverCheckPlan>("MoverCheckPlan", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoverCheckPlan", result.errors);
  }
  return result.data;
}

export function isMoverCheckRecorded(value: unknown): value is MoverCheckRecorded {
  return validate<MoverCheckRecorded>("MoverCheckRecorded", value).valid;
}

export function parseMoverCheckRecorded(value: unknown): MoverCheckRecorded {
  const result = validate<MoverCheckRecorded>("MoverCheckRecorded", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoverCheckRecorded", result.errors);
  }
  return result.data;
}

export function isMoverCheckResponse(value: unknown): value is MoverCheckResponse {
  return validate<MoverCheckResponse>("MoverCheckResponse", value).valid;
}

export function parseMoverCheckResponse(value: unknown): MoverCheckResponse {
  const result = validate<MoverCheckResponse>("MoverCheckResponse", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoverCheckResponse", result.errors);
  }
  return result.data;
}

export function isMoveReleaseContactRecorded(value: unknown): value is MoveReleaseContactRecorded {
  return validate<MoveReleaseContactRecorded>("MoveReleaseContactRecorded", value).valid;
}

export function parseMoveReleaseContactRecorded(value: unknown): MoveReleaseContactRecorded {
  const result = validate<MoveReleaseContactRecorded>("MoveReleaseContactRecorded", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveReleaseContactRecorded", result.errors);
  }
  return result.data;
}

export function isMoveReleaseRecorded(value: unknown): value is MoveReleaseRecorded {
  return validate<MoveReleaseRecorded>("MoveReleaseRecorded", value).valid;
}

export function parseMoveReleaseRecorded(value: unknown): MoveReleaseRecorded {
  const result = validate<MoveReleaseRecorded>("MoveReleaseRecorded", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveReleaseRecorded", result.errors);
  }
  return result.data;
}

export function isMoveRentalRecorded(value: unknown): value is MoveRentalRecorded {
  return validate<MoveRentalRecorded>("MoveRentalRecorded", value).valid;
}

export function parseMoveRentalRecorded(value: unknown): MoveRentalRecorded {
  const result = validate<MoveRentalRecorded>("MoveRentalRecorded", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveRentalRecorded", result.errors);
  }
  return result.data;
}

export function isMoveRequirementsSet(value: unknown): value is MoveRequirementsSet {
  return validate<MoveRequirementsSet>("MoveRequirementsSet", value).valid;
}

export function parseMoveRequirementsSet(value: unknown): MoveRequirementsSet {
  const result = validate<MoveRequirementsSet>("MoveRequirementsSet", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveRequirementsSet", result.errors);
  }
  return result.data;
}

export function isMoveReservationRecorded(value: unknown): value is MoveReservationRecorded {
  return validate<MoveReservationRecorded>("MoveReservationRecorded", value).valid;
}

export function parseMoveReservationRecorded(value: unknown): MoveReservationRecorded {
  const result = validate<MoveReservationRecorded>("MoveReservationRecorded", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveReservationRecorded", result.errors);
  }
  return result.data;
}

export function isMoverFlag(value: unknown): value is MoverFlag {
  return validate<MoverFlag>("MoverFlag", value).valid;
}

export function parseMoverFlag(value: unknown): MoverFlag {
  const result = validate<MoverFlag>("MoverFlag", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoverFlag", result.errors);
  }
  return result.data;
}

export function isMoverFlagCode(value: unknown): value is MoverFlagCode {
  return validate<MoverFlagCode>("MoverFlagCode", value).valid;
}

export function parseMoverFlagCode(value: unknown): MoverFlagCode {
  const result = validate<MoverFlagCode>("MoverFlagCode", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoverFlagCode", result.errors);
  }
  return result.data;
}

export function isMoverLeadChecked(value: unknown): value is MoverLeadChecked {
  return validate<MoverLeadChecked>("MoverLeadChecked", value).valid;
}

export function parseMoverLeadChecked(value: unknown): MoverLeadChecked {
  const result = validate<MoverLeadChecked>("MoverLeadChecked", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoverLeadChecked", result.errors);
  }
  return result.data;
}

export function isMoverLeadLinked(value: unknown): value is MoverLeadLinked {
  return validate<MoverLeadLinked>("MoverLeadLinked", value).valid;
}

export function parseMoverLeadLinked(value: unknown): MoverLeadLinked {
  const result = validate<MoverLeadLinked>("MoverLeadLinked", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoverLeadLinked", result.errors);
  }
  return result.data;
}

export function isMoverLeadRecorded(value: unknown): value is MoverLeadRecorded {
  return validate<MoverLeadRecorded>("MoverLeadRecorded", value).valid;
}

export function parseMoverLeadRecorded(value: unknown): MoverLeadRecorded {
  const result = validate<MoverLeadRecorded>("MoverLeadRecorded", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoverLeadRecorded", result.errors);
  }
  return result.data;
}

export function isMoverLeadUpdate(value: unknown): value is MoverLeadUpdate {
  return validate<MoverLeadUpdate>("MoverLeadUpdate", value).valid;
}

export function parseMoverLeadUpdate(value: unknown): MoverLeadUpdate {
  const result = validate<MoverLeadUpdate>("MoverLeadUpdate", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoverLeadUpdate", result.errors);
  }
  return result.data;
}

export function isMoverProfile(value: unknown): value is MoverProfile {
  return validate<MoverProfile>("MoverProfile", value).valid;
}

export function parseMoverProfile(value: unknown): MoverProfile {
  const result = validate<MoverProfile>("MoverProfile", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoverProfile", result.errors);
  }
  return result.data;
}

export function isMoverRecord(value: unknown): value is MoverRecord {
  return validate<MoverRecord>("MoverRecord", value).valid;
}

export function parseMoverRecord(value: unknown): MoverRecord {
  const result = validate<MoverRecord>("MoverRecord", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoverRecord", result.errors);
  }
  return result.data;
}

export function isMoverStepRequest(value: unknown): value is MoverStepRequest {
  return validate<MoverStepRequest>("MoverStepRequest", value).valid;
}

export function parseMoverStepRequest(value: unknown): MoverStepRequest {
  const result = validate<MoverStepRequest>("MoverStepRequest", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoverStepRequest", result.errors);
  }
  return result.data;
}

export function isMoverStepResult(value: unknown): value is MoverStepResult {
  return validate<MoverStepResult>("MoverStepResult", value).valid;
}

export function parseMoverStepResult(value: unknown): MoverStepResult {
  const result = validate<MoverStepResult>("MoverStepResult", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoverStepResult", result.errors);
  }
  return result.data;
}

export function isMoverStepTool(value: unknown): value is MoverStepTool {
  return validate<MoverStepTool>("MoverStepTool", value).valid;
}

export function parseMoverStepTool(value: unknown): MoverStepTool {
  const result = validate<MoverStepTool>("MoverStepTool", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoverStepTool", result.errors);
  }
  return result.data;
}

export function isMoveScopeRecorded(value: unknown): value is MoveScopeRecorded {
  return validate<MoveScopeRecorded>("MoveScopeRecorded", value).valid;
}

export function parseMoveScopeRecorded(value: unknown): MoveScopeRecorded {
  const result = validate<MoveScopeRecorded>("MoveScopeRecorded", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveScopeRecorded", result.errors);
  }
  return result.data;
}

export function isMoveSeparateRecorded(value: unknown): value is MoveSeparateRecorded {
  return validate<MoveSeparateRecorded>("MoveSeparateRecorded", value).valid;
}

export function parseMoveSeparateRecorded(value: unknown): MoveSeparateRecorded {
  const result = validate<MoveSeparateRecorded>("MoveSeparateRecorded", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveSeparateRecorded", result.errors);
  }
  return result.data;
}

export function isMoveShiftRecorded(value: unknown): value is MoveShiftRecorded {
  return validate<MoveShiftRecorded>("MoveShiftRecorded", value).valid;
}

export function parseMoveShiftRecorded(value: unknown): MoveShiftRecorded {
  const result = validate<MoveShiftRecorded>("MoveShiftRecorded", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveShiftRecorded", result.errors);
  }
  return result.data;
}

export function isMoveStageChanged(value: unknown): value is MoveStageChanged {
  return validate<MoveStageChanged>("MoveStageChanged", value).valid;
}

export function parseMoveStageChanged(value: unknown): MoveStageChanged {
  const result = validate<MoveStageChanged>("MoveStageChanged", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveStageChanged", result.errors);
  }
  return result.data;
}

export function isMoveTagsRecorded(value: unknown): value is MoveTagsRecorded {
  return validate<MoveTagsRecorded>("MoveTagsRecorded", value).valid;
}

export function parseMoveTagsRecorded(value: unknown): MoveTagsRecorded {
  const result = validate<MoveTagsRecorded>("MoveTagsRecorded", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveTagsRecorded", result.errors);
  }
  return result.data;
}

export function isMoveTaskChanged(value: unknown): value is MoveTaskChanged {
  return validate<MoveTaskChanged>("MoveTaskChanged", value).valid;
}

export function parseMoveTaskChanged(value: unknown): MoveTaskChanged {
  const result = validate<MoveTaskChanged>("MoveTaskChanged", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveTaskChanged", result.errors);
  }
  return result.data;
}

export function isMoveTerms(value: unknown): value is MoveTerms {
  return validate<MoveTerms>("MoveTerms", value).valid;
}

export function parseMoveTerms(value: unknown): MoveTerms {
  const result = validate<MoveTerms>("MoveTerms", value);
  if (!result.valid) {
    throw new SchemaValidationError("MoveTerms", result.errors);
  }
  return result.data;
}

export function isMovingService(value: unknown): value is MovingService {
  return validate<MovingService>("MovingService", value).valid;
}

export function parseMovingService(value: unknown): MovingService {
  const result = validate<MovingService>("MovingService", value);
  if (!result.valid) {
    throw new SchemaValidationError("MovingService", result.errors);
  }
  return result.data;
}

export function isObservationRecorded(value: unknown): value is ObservationRecorded {
  return validate<ObservationRecorded>("ObservationRecorded", value).valid;
}

export function parseObservationRecorded(value: unknown): ObservationRecorded {
  const result = validate<ObservationRecorded>("ObservationRecorded", value);
  if (!result.valid) {
    throw new SchemaValidationError("ObservationRecorded", result.errors);
  }
  return result.data;
}

export function isOfferPieceCount(value: unknown): value is OfferPieceCount {
  return validate<OfferPieceCount>("OfferPieceCount", value).valid;
}

export function parseOfferPieceCount(value: unknown): OfferPieceCount {
  const result = validate<OfferPieceCount>("OfferPieceCount", value);
  if (!result.valid) {
    throw new SchemaValidationError("OfferPieceCount", result.errors);
  }
  return result.data;
}

export function isOfferServiceTerm(value: unknown): value is OfferServiceTerm {
  return validate<OfferServiceTerm>("OfferServiceTerm", value).valid;
}

export function parseOfferServiceTerm(value: unknown): OfferServiceTerm {
  const result = validate<OfferServiceTerm>("OfferServiceTerm", value);
  if (!result.valid) {
    throw new SchemaValidationError("OfferServiceTerm", result.errors);
  }
  return result.data;
}

export function isPackingAskUserAction(value: unknown): value is PackingAskUserAction {
  return validate<PackingAskUserAction>("PackingAskUserAction", value).valid;
}

export function parsePackingAskUserAction(value: unknown): PackingAskUserAction {
  const result = validate<PackingAskUserAction>("PackingAskUserAction", value);
  if (!result.valid) {
    throw new SchemaValidationError("PackingAskUserAction", result.errors);
  }
  return result.data;
}

export function isPackingCheck(value: unknown): value is PackingCheck {
  return validate<PackingCheck>("PackingCheck", value).valid;
}

export function parsePackingCheck(value: unknown): PackingCheck {
  const result = validate<PackingCheck>("PackingCheck", value);
  if (!result.valid) {
    throw new SchemaValidationError("PackingCheck", result.errors);
  }
  return result.data;
}

export function isPackingGuidanceImage(value: unknown): value is PackingGuidanceImage {
  return validate<PackingGuidanceImage>("PackingGuidanceImage", value).valid;
}

export function parsePackingGuidanceImage(value: unknown): PackingGuidanceImage {
  const result = validate<PackingGuidanceImage>("PackingGuidanceImage", value);
  if (!result.valid) {
    throw new SchemaValidationError("PackingGuidanceImage", result.errors);
  }
  return result.data;
}

export function isPackingGuidanceInput(value: unknown): value is PackingGuidanceInput {
  return validate<PackingGuidanceInput>("PackingGuidanceInput", value).valid;
}

export function parsePackingGuidanceInput(value: unknown): PackingGuidanceInput {
  const result = validate<PackingGuidanceInput>("PackingGuidanceInput", value);
  if (!result.valid) {
    throw new SchemaValidationError("PackingGuidanceInput", result.errors);
  }
  return result.data;
}

export function isPackingGuidanceItem(value: unknown): value is PackingGuidanceItem {
  return validate<PackingGuidanceItem>("PackingGuidanceItem", value).valid;
}

export function parsePackingGuidanceItem(value: unknown): PackingGuidanceItem {
  const result = validate<PackingGuidanceItem>("PackingGuidanceItem", value);
  if (!result.valid) {
    throw new SchemaValidationError("PackingGuidanceItem", result.errors);
  }
  return result.data;
}

export function isPackingGuidanceOutput(value: unknown): value is PackingGuidanceOutput {
  return validate<PackingGuidanceOutput>("PackingGuidanceOutput", value).valid;
}

export function parsePackingGuidanceOutput(value: unknown): PackingGuidanceOutput {
  const result = validate<PackingGuidanceOutput>("PackingGuidanceOutput", value);
  if (!result.valid) {
    throw new SchemaValidationError("PackingGuidanceOutput", result.errors);
  }
  return result.data;
}

export function isPackingGuidanceResponse(value: unknown): value is PackingGuidanceResponse {
  return validate<PackingGuidanceResponse>("PackingGuidanceResponse", value).valid;
}

export function parsePackingGuidanceResponse(value: unknown): PackingGuidanceResponse {
  const result = validate<PackingGuidanceResponse>("PackingGuidanceResponse", value);
  if (!result.valid) {
    throw new SchemaValidationError("PackingGuidanceResponse", result.errors);
  }
  return result.data;
}

export function isPackingInventoryItem(value: unknown): value is PackingInventoryItem {
  return validate<PackingInventoryItem>("PackingInventoryItem", value).valid;
}

export function parsePackingInventoryItem(value: unknown): PackingInventoryItem {
  const result = validate<PackingInventoryItem>("PackingInventoryItem", value);
  if (!result.valid) {
    throw new SchemaValidationError("PackingInventoryItem", result.errors);
  }
  return result.data;
}

export function isPackingMaterialsAction(value: unknown): value is PackingMaterialsAction {
  return validate<PackingMaterialsAction>("PackingMaterialsAction", value).valid;
}

export function parsePackingMaterialsAction(value: unknown): PackingMaterialsAction {
  const result = validate<PackingMaterialsAction>("PackingMaterialsAction", value);
  if (!result.valid) {
    throw new SchemaValidationError("PackingMaterialsAction", result.errors);
  }
  return result.data;
}

export function isPackingNoteAction(value: unknown): value is PackingNoteAction {
  return validate<PackingNoteAction>("PackingNoteAction", value).valid;
}

export function parsePackingNoteAction(value: unknown): PackingNoteAction {
  const result = validate<PackingNoteAction>("PackingNoteAction", value);
  if (!result.valid) {
    throw new SchemaValidationError("PackingNoteAction", result.errors);
  }
  return result.data;
}

export function isPackingPlan(value: unknown): value is PackingPlan {
  return validate<PackingPlan>("PackingPlan", value).valid;
}

export function parsePackingPlan(value: unknown): PackingPlan {
  const result = validate<PackingPlan>("PackingPlan", value);
  if (!result.valid) {
    throw new SchemaValidationError("PackingPlan", result.errors);
  }
  return result.data;
}

export function isPackingRoomGroup(value: unknown): value is PackingRoomGroup {
  return validate<PackingRoomGroup>("PackingRoomGroup", value).valid;
}

export function parsePackingRoomGroup(value: unknown): PackingRoomGroup {
  const result = validate<PackingRoomGroup>("PackingRoomGroup", value);
  if (!result.valid) {
    throw new SchemaValidationError("PackingRoomGroup", result.errors);
  }
  return result.data;
}

export function isPackingVerificationReport(value: unknown): value is PackingVerificationReport {
  return validate<PackingVerificationReport>("PackingVerificationReport", value).valid;
}

export function parsePackingVerificationReport(value: unknown): PackingVerificationReport {
  const result = validate<PackingVerificationReport>("PackingVerificationReport", value);
  if (!result.valid) {
    throw new SchemaValidationError("PackingVerificationReport", result.errors);
  }
  return result.data;
}

export function isPaymentWay(value: unknown): value is PaymentWay {
  return validate<PaymentWay>("PaymentWay", value).valid;
}

export function parsePaymentWay(value: unknown): PaymentWay {
  const result = validate<PaymentWay>("PaymentWay", value);
  if (!result.valid) {
    throw new SchemaValidationError("PaymentWay", result.errors);
  }
  return result.data;
}

export function isPieceTally(value: unknown): value is PieceTally {
  return validate<PieceTally>("PieceTally", value).valid;
}

export function parsePieceTally(value: unknown): PieceTally {
  const result = validate<PieceTally>("PieceTally", value);
  if (!result.valid) {
    throw new SchemaValidationError("PieceTally", result.errors);
  }
  return result.data;
}

export function isPlanBoxAction(value: unknown): value is PlanBoxAction {
  return validate<PlanBoxAction>("PlanBoxAction", value).valid;
}

export function parsePlanBoxAction(value: unknown): PlanBoxAction {
  const result = validate<PlanBoxAction>("PlanBoxAction", value);
  if (!result.valid) {
    throw new SchemaValidationError("PlanBoxAction", result.errors);
  }
  return result.data;
}

export function isPlanPackingInput(value: unknown): value is PlanPackingInput {
  return validate<PlanPackingInput>("PlanPackingInput", value).valid;
}

export function parsePlanPackingInput(value: unknown): PlanPackingInput {
  const result = validate<PlanPackingInput>("PlanPackingInput", value);
  if (!result.valid) {
    throw new SchemaValidationError("PlanPackingInput", result.errors);
  }
  return result.data;
}

export function isPlanPackingResponse(value: unknown): value is PlanPackingResponse {
  return validate<PlanPackingResponse>("PlanPackingResponse", value).valid;
}

export function parsePlanPackingResponse(value: unknown): PlanPackingResponse {
  const result = validate<PlanPackingResponse>("PlanPackingResponse", value);
  if (!result.valid) {
    throw new SchemaValidationError("PlanPackingResponse", result.errors);
  }
  return result.data;
}

export function isProvenance(value: unknown): value is Provenance {
  return validate<Provenance>("Provenance", value).valid;
}

export function parseProvenance(value: unknown): Provenance {
  const result = validate<Provenance>("Provenance", value);
  if (!result.valid) {
    throw new SchemaValidationError("Provenance", result.errors);
  }
  return result.data;
}

export function isQuantityRange(value: unknown): value is QuantityRange {
  return validate<QuantityRange>("QuantityRange", value).valid;
}

export function parseQuantityRange(value: unknown): QuantityRange {
  const result = validate<QuantityRange>("QuantityRange", value);
  if (!result.valid) {
    throw new SchemaValidationError("QuantityRange", result.errors);
  }
  return result.data;
}

export function isQuoteAnalysis(value: unknown): value is QuoteAnalysis {
  return validate<QuoteAnalysis>("QuoteAnalysis", value).valid;
}

export function parseQuoteAnalysis(value: unknown): QuoteAnalysis {
  const result = validate<QuoteAnalysis>("QuoteAnalysis", value);
  if (!result.valid) {
    throw new SchemaValidationError("QuoteAnalysis", result.errors);
  }
  return result.data;
}

export function isQuoteAnalysisCheckNote(value: unknown): value is QuoteAnalysisCheckNote {
  return validate<QuoteAnalysisCheckNote>("QuoteAnalysisCheckNote", value).valid;
}

export function parseQuoteAnalysisCheckNote(value: unknown): QuoteAnalysisCheckNote {
  const result = validate<QuoteAnalysisCheckNote>("QuoteAnalysisCheckNote", value);
  if (!result.valid) {
    throw new SchemaValidationError("QuoteAnalysisCheckNote", result.errors);
  }
  return result.data;
}

export function isQuoteAnalysisCostRange(value: unknown): value is QuoteAnalysisCostRange {
  return validate<QuoteAnalysisCostRange>("QuoteAnalysisCostRange", value).valid;
}

export function parseQuoteAnalysisCostRange(value: unknown): QuoteAnalysisCostRange {
  const result = validate<QuoteAnalysisCostRange>("QuoteAnalysisCostRange", value);
  if (!result.valid) {
    throw new SchemaValidationError("QuoteAnalysisCostRange", result.errors);
  }
  return result.data;
}

export function isQuoteAnalysisExtraItem(value: unknown): value is QuoteAnalysisExtraItem {
  return validate<QuoteAnalysisExtraItem>("QuoteAnalysisExtraItem", value).valid;
}

export function parseQuoteAnalysisExtraItem(value: unknown): QuoteAnalysisExtraItem {
  const result = validate<QuoteAnalysisExtraItem>("QuoteAnalysisExtraItem", value);
  if (!result.valid) {
    throw new SchemaValidationError("QuoteAnalysisExtraItem", result.errors);
  }
  return result.data;
}

export function isQuoteAnalysisFlag(value: unknown): value is QuoteAnalysisFlag {
  return validate<QuoteAnalysisFlag>("QuoteAnalysisFlag", value).valid;
}

export function parseQuoteAnalysisFlag(value: unknown): QuoteAnalysisFlag {
  const result = validate<QuoteAnalysisFlag>("QuoteAnalysisFlag", value);
  if (!result.valid) {
    throw new SchemaValidationError("QuoteAnalysisFlag", result.errors);
  }
  return result.data;
}

export function isQuoteAnalysisInventoryComparison(value: unknown): value is QuoteAnalysisInventoryComparison {
  return validate<QuoteAnalysisInventoryComparison>("QuoteAnalysisInventoryComparison", value).valid;
}

export function parseQuoteAnalysisInventoryComparison(value: unknown): QuoteAnalysisInventoryComparison {
  const result = validate<QuoteAnalysisInventoryComparison>("QuoteAnalysisInventoryComparison", value);
  if (!result.valid) {
    throw new SchemaValidationError("QuoteAnalysisInventoryComparison", result.errors);
  }
  return result.data;
}

export function isQuoteAnalysisInventoryCount(value: unknown): value is QuoteAnalysisInventoryCount {
  return validate<QuoteAnalysisInventoryCount>("QuoteAnalysisInventoryCount", value).valid;
}

export function parseQuoteAnalysisInventoryCount(value: unknown): QuoteAnalysisInventoryCount {
  const result = validate<QuoteAnalysisInventoryCount>("QuoteAnalysisInventoryCount", value);
  if (!result.valid) {
    throw new SchemaValidationError("QuoteAnalysisInventoryCount", result.errors);
  }
  return result.data;
}

export function isQuoteAnalysisRiskRule(value: unknown): value is QuoteAnalysisRiskRule {
  return validate<QuoteAnalysisRiskRule>("QuoteAnalysisRiskRule", value).valid;
}

export function parseQuoteAnalysisRiskRule(value: unknown): QuoteAnalysisRiskRule {
  const result = validate<QuoteAnalysisRiskRule>("QuoteAnalysisRiskRule", value);
  if (!result.valid) {
    throw new SchemaValidationError("QuoteAnalysisRiskRule", result.errors);
  }
  return result.data;
}

export function isQuoteAnalyzed(value: unknown): value is QuoteAnalyzed {
  return validate<QuoteAnalyzed>("QuoteAnalyzed", value).valid;
}

export function parseQuoteAnalyzed(value: unknown): QuoteAnalyzed {
  const result = validate<QuoteAnalyzed>("QuoteAnalyzed", value);
  if (!result.valid) {
    throw new SchemaValidationError("QuoteAnalyzed", result.errors);
  }
  return result.data;
}

export function isQuoteBasis(value: unknown): value is QuoteBasis {
  return validate<QuoteBasis>("QuoteBasis", value).valid;
}

export function parseQuoteBasis(value: unknown): QuoteBasis {
  const result = validate<QuoteBasis>("QuoteBasis", value);
  if (!result.valid) {
    throw new SchemaValidationError("QuoteBasis", result.errors);
  }
  return result.data;
}

export function isQuoteExtracted(value: unknown): value is QuoteExtracted {
  return validate<QuoteExtracted>("QuoteExtracted", value).valid;
}

export function parseQuoteExtracted(value: unknown): QuoteExtracted {
  const result = validate<QuoteExtracted>("QuoteExtracted", value);
  if (!result.valid) {
    throw new SchemaValidationError("QuoteExtracted", result.errors);
  }
  return result.data;
}

export function isQuoteExtraction(value: unknown): value is QuoteExtraction {
  return validate<QuoteExtraction>("QuoteExtraction", value).valid;
}

export function parseQuoteExtraction(value: unknown): QuoteExtraction {
  const result = validate<QuoteExtraction>("QuoteExtraction", value);
  if (!result.valid) {
    throw new SchemaValidationError("QuoteExtraction", result.errors);
  }
  return result.data;
}

export function isQuoteFactConfirmed(value: unknown): value is QuoteFactConfirmed {
  return validate<QuoteFactConfirmed>("QuoteFactConfirmed", value).valid;
}

export function parseQuoteFactConfirmed(value: unknown): QuoteFactConfirmed {
  const result = validate<QuoteFactConfirmed>("QuoteFactConfirmed", value);
  if (!result.valid) {
    throw new SchemaValidationError("QuoteFactConfirmed", result.errors);
  }
  return result.data;
}

export function isQuoteFactCorrected(value: unknown): value is QuoteFactCorrected {
  return validate<QuoteFactCorrected>("QuoteFactCorrected", value).valid;
}

export function parseQuoteFactCorrected(value: unknown): QuoteFactCorrected {
  const result = validate<QuoteFactCorrected>("QuoteFactCorrected", value);
  if (!result.valid) {
    throw new SchemaValidationError("QuoteFactCorrected", result.errors);
  }
  return result.data;
}

export function isQuoteFigureReviewed(value: unknown): value is QuoteFigureReviewed {
  return validate<QuoteFigureReviewed>("QuoteFigureReviewed", value).valid;
}

export function parseQuoteFigureReviewed(value: unknown): QuoteFigureReviewed {
  const result = validate<QuoteFigureReviewed>("QuoteFigureReviewed", value);
  if (!result.valid) {
    throw new SchemaValidationError("QuoteFigureReviewed", result.errors);
  }
  return result.data;
}

export function isQuoteInventoryItem(value: unknown): value is QuoteInventoryItem {
  return validate<QuoteInventoryItem>("QuoteInventoryItem", value).valid;
}

export function parseQuoteInventoryItem(value: unknown): QuoteInventoryItem {
  const result = validate<QuoteInventoryItem>("QuoteInventoryItem", value);
  if (!result.valid) {
    throw new SchemaValidationError("QuoteInventoryItem", result.errors);
  }
  return result.data;
}

export function isQuoteLineItem(value: unknown): value is QuoteLineItem {
  return validate<QuoteLineItem>("QuoteLineItem", value).valid;
}

export function parseQuoteLineItem(value: unknown): QuoteLineItem {
  const result = validate<QuoteLineItem>("QuoteLineItem", value);
  if (!result.valid) {
    throw new SchemaValidationError("QuoteLineItem", result.errors);
  }
  return result.data;
}

export function isQuoteScheduleReviewed(value: unknown): value is QuoteScheduleReviewed {
  return validate<QuoteScheduleReviewed>("QuoteScheduleReviewed", value).valid;
}

export function parseQuoteScheduleReviewed(value: unknown): QuoteScheduleReviewed {
  const result = validate<QuoteScheduleReviewed>("QuoteScheduleReviewed", value);
  if (!result.valid) {
    throw new SchemaValidationError("QuoteScheduleReviewed", result.errors);
  }
  return result.data;
}

export function isQuoteService(value: unknown): value is QuoteService {
  return validate<QuoteService>("QuoteService", value).valid;
}

export function parseQuoteService(value: unknown): QuoteService {
  const result = validate<QuoteService>("QuoteService", value);
  if (!result.valid) {
    throw new SchemaValidationError("QuoteService", result.errors);
  }
  return result.data;
}

export function isQuoteStopDecision(value: unknown): value is QuoteStopDecision {
  return validate<QuoteStopDecision>("QuoteStopDecision", value).valid;
}

export function parseQuoteStopDecision(value: unknown): QuoteStopDecision {
  const result = validate<QuoteStopDecision>("QuoteStopDecision", value);
  if (!result.valid) {
    throw new SchemaValidationError("QuoteStopDecision", result.errors);
  }
  return result.data;
}

export function isQuoteType(value: unknown): value is QuoteType {
  return validate<QuoteType>("QuoteType", value).valid;
}

export function parseQuoteType(value: unknown): QuoteType {
  const result = validate<QuoteType>("QuoteType", value);
  if (!result.valid) {
    throw new SchemaValidationError("QuoteType", result.errors);
  }
  return result.data;
}

export function isQuoteVendor(value: unknown): value is QuoteVendor {
  return validate<QuoteVendor>("QuoteVendor", value).valid;
}

export function parseQuoteVendor(value: unknown): QuoteVendor {
  const result = validate<QuoteVendor>("QuoteVendor", value);
  if (!result.valid) {
    throw new SchemaValidationError("QuoteVendor", result.errors);
  }
  return result.data;
}

export function isReleaseContact(value: unknown): value is ReleaseContact {
  return validate<ReleaseContact>("ReleaseContact", value).valid;
}

export function parseReleaseContact(value: unknown): ReleaseContact {
  const result = validate<ReleaseContact>("ReleaseContact", value);
  if (!result.valid) {
    throw new SchemaValidationError("ReleaseContact", result.errors);
  }
  return result.data;
}

export function isReleaseReport(value: unknown): value is ReleaseReport {
  return validate<ReleaseReport>("ReleaseReport", value).valid;
}

export function parseReleaseReport(value: unknown): ReleaseReport {
  const result = validate<ReleaseReport>("ReleaseReport", value);
  if (!result.valid) {
    throw new SchemaValidationError("ReleaseReport", result.errors);
  }
  return result.data;
}

export function isRentalArea(value: unknown): value is RentalArea {
  return validate<RentalArea>("RentalArea", value).valid;
}

export function parseRentalArea(value: unknown): RentalArea {
  const result = validate<RentalArea>("RentalArea", value);
  if (!result.valid) {
    throw new SchemaValidationError("RentalArea", result.errors);
  }
  return result.data;
}

export function isRentalConcern(value: unknown): value is RentalConcern {
  return validate<RentalConcern>("RentalConcern", value).valid;
}

export function parseRentalConcern(value: unknown): RentalConcern {
  const result = validate<RentalConcern>("RentalConcern", value);
  if (!result.valid) {
    throw new SchemaValidationError("RentalConcern", result.errors);
  }
  return result.data;
}

export function isRentalReservationExtraction(value: unknown): value is RentalReservationExtraction {
  return validate<RentalReservationExtraction>("RentalReservationExtraction", value).valid;
}

export function parseRentalReservationExtraction(value: unknown): RentalReservationExtraction {
  const result = validate<RentalReservationExtraction>("RentalReservationExtraction", value);
  if (!result.valid) {
    throw new SchemaValidationError("RentalReservationExtraction", result.errors);
  }
  return result.data;
}

export function isRentalWalk(value: unknown): value is RentalWalk {
  return validate<RentalWalk>("RentalWalk", value).valid;
}

export function parseRentalWalk(value: unknown): RentalWalk {
  const result = validate<RentalWalk>("RentalWalk", value);
  if (!result.valid) {
    throw new SchemaValidationError("RentalWalk", result.errors);
  }
  return result.data;
}

export function isReservationTerms(value: unknown): value is ReservationTerms {
  return validate<ReservationTerms>("ReservationTerms", value).valid;
}

export function parseReservationTerms(value: unknown): ReservationTerms {
  const result = validate<ReservationTerms>("ReservationTerms", value);
  if (!result.valid) {
    throw new SchemaValidationError("ReservationTerms", result.errors);
  }
  return result.data;
}

export function isRoomAdded(value: unknown): value is RoomAdded {
  return validate<RoomAdded>("RoomAdded", value).valid;
}

export function parseRoomAdded(value: unknown): RoomAdded {
  const result = validate<RoomAdded>("RoomAdded", value);
  if (!result.valid) {
    throw new SchemaValidationError("RoomAdded", result.errors);
  }
  return result.data;
}

export function isRoomKind(value: unknown): value is RoomKind {
  return validate<RoomKind>("RoomKind", value).valid;
}

export function parseRoomKind(value: unknown): RoomKind {
  const result = validate<RoomKind>("RoomKind", value);
  if (!result.valid) {
    throw new SchemaValidationError("RoomKind", result.errors);
  }
  return result.data;
}

export function isRoomPlanDimensions(value: unknown): value is RoomPlanDimensions {
  return validate<RoomPlanDimensions>("RoomPlanDimensions", value).valid;
}

export function parseRoomPlanDimensions(value: unknown): RoomPlanDimensions {
  const result = validate<RoomPlanDimensions>("RoomPlanDimensions", value);
  if (!result.valid) {
    throw new SchemaValidationError("RoomPlanDimensions", result.errors);
  }
  return result.data;
}

export function isRoomPlanObject(value: unknown): value is RoomPlanObject {
  return validate<RoomPlanObject>("RoomPlanObject", value).valid;
}

export function parseRoomPlanObject(value: unknown): RoomPlanObject {
  const result = validate<RoomPlanObject>("RoomPlanObject", value);
  if (!result.valid) {
    throw new SchemaValidationError("RoomPlanObject", result.errors);
  }
  return result.data;
}

export function isRoomPlanSummary(value: unknown): value is RoomPlanSummary {
  return validate<RoomPlanSummary>("RoomPlanSummary", value).valid;
}

export function parseRoomPlanSummary(value: unknown): RoomPlanSummary {
  const result = validate<RoomPlanSummary>("RoomPlanSummary", value);
  if (!result.valid) {
    throw new SchemaValidationError("RoomPlanSummary", result.errors);
  }
  return result.data;
}

export function isRoomPlanSurface(value: unknown): value is RoomPlanSurface {
  return validate<RoomPlanSurface>("RoomPlanSurface", value).valid;
}

export function parseRoomPlanSurface(value: unknown): RoomPlanSurface {
  const result = validate<RoomPlanSurface>("RoomPlanSurface", value);
  if (!result.valid) {
    throw new SchemaValidationError("RoomPlanSurface", result.errors);
  }
  return result.data;
}

export function isSeattleBook(value: unknown): value is SeattleBook {
  return validate<SeattleBook>("SeattleBook", value).valid;
}

export function parseSeattleBook(value: unknown): SeattleBook {
  const result = validate<SeattleBook>("SeattleBook", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleBook", result.errors);
  }
  return result.data;
}

export function isSeattleBooking(value: unknown): value is SeattleBooking {
  return validate<SeattleBooking>("SeattleBooking", value).valid;
}

export function parseSeattleBooking(value: unknown): SeattleBooking {
  const result = validate<SeattleBooking>("SeattleBooking", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleBooking", result.errors);
  }
  return result.data;
}

export function isSeattleCall(value: unknown): value is SeattleCall {
  return validate<SeattleCall>("SeattleCall", value).valid;
}

export function parseSeattleCall(value: unknown): SeattleCall {
  const result = validate<SeattleCall>("SeattleCall", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleCall", result.errors);
  }
  return result.data;
}

export function isSeattleCharge(value: unknown): value is SeattleCharge {
  return validate<SeattleCharge>("SeattleCharge", value).valid;
}

export function parseSeattleCharge(value: unknown): SeattleCharge {
  const result = validate<SeattleCharge>("SeattleCharge", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleCharge", result.errors);
  }
  return result.data;
}

export function isSeattleCheck(value: unknown): value is SeattleCheck {
  return validate<SeattleCheck>("SeattleCheck", value).valid;
}

export function parseSeattleCheck(value: unknown): SeattleCheck {
  const result = validate<SeattleCheck>("SeattleCheck", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleCheck", result.errors);
  }
  return result.data;
}

export function isSeattleChoices(value: unknown): value is SeattleChoices {
  return validate<SeattleChoices>("SeattleChoices", value).valid;
}

export function parseSeattleChoices(value: unknown): SeattleChoices {
  const result = validate<SeattleChoices>("SeattleChoices", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleChoices", result.errors);
  }
  return result.data;
}

export function isSeattleContact(value: unknown): value is SeattleContact {
  return validate<SeattleContact>("SeattleContact", value).valid;
}

export function parseSeattleContact(value: unknown): SeattleContact {
  const result = validate<SeattleContact>("SeattleContact", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleContact", result.errors);
  }
  return result.data;
}

export function isSeattleCost(value: unknown): value is SeattleCost {
  return validate<SeattleCost>("SeattleCost", value).valid;
}

export function parseSeattleCost(value: unknown): SeattleCost {
  const result = validate<SeattleCost>("SeattleCost", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleCost", result.errors);
  }
  return result.data;
}

export function isSeattleCount(value: unknown): value is SeattleCount {
  return validate<SeattleCount>("SeattleCount", value).valid;
}

export function parseSeattleCount(value: unknown): SeattleCount {
  const result = validate<SeattleCount>("SeattleCount", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleCount", result.errors);
  }
  return result.data;
}

export function isSeattleDecisionFile(value: unknown): value is SeattleDecisionFile {
  return validate<SeattleDecisionFile>("SeattleDecisionFile", value).valid;
}

export function parseSeattleDecisionFile(value: unknown): SeattleDecisionFile {
  const result = validate<SeattleDecisionFile>("SeattleDecisionFile", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleDecisionFile", result.errors);
  }
  return result.data;
}

export function isSeattleDeliveryReports(value: unknown): value is SeattleDeliveryReports {
  return validate<SeattleDeliveryReports>("SeattleDeliveryReports", value).valid;
}

export function parseSeattleDeliveryReports(value: unknown): SeattleDeliveryReports {
  const result = validate<SeattleDeliveryReports>("SeattleDeliveryReports", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleDeliveryReports", result.errors);
  }
  return result.data;
}

export function isSeattleGroup(value: unknown): value is SeattleGroup {
  return validate<SeattleGroup>("SeattleGroup", value).valid;
}

export function parseSeattleGroup(value: unknown): SeattleGroup {
  const result = validate<SeattleGroup>("SeattleGroup", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleGroup", result.errors);
  }
  return result.data;
}

export function isSeattleGuide(value: unknown): value is SeattleGuide {
  return validate<SeattleGuide>("SeattleGuide", value).valid;
}

export function parseSeattleGuide(value: unknown): SeattleGuide {
  const result = validate<SeattleGuide>("SeattleGuide", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleGuide", result.errors);
  }
  return result.data;
}

export function isSeattleJournal(value: unknown): value is SeattleJournal {
  return validate<SeattleJournal>("SeattleJournal", value).valid;
}

export function parseSeattleJournal(value: unknown): SeattleJournal {
  const result = validate<SeattleJournal>("SeattleJournal", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleJournal", result.errors);
  }
  return result.data;
}

export function isSeattleLead(value: unknown): value is SeattleLead {
  return validate<SeattleLead>("SeattleLead", value).valid;
}

export function parseSeattleLead(value: unknown): SeattleLead {
  const result = validate<SeattleLead>("SeattleLead", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleLead", result.errors);
  }
  return result.data;
}

export function isSeattleMailFile(value: unknown): value is SeattleMailFile {
  return validate<SeattleMailFile>("SeattleMailFile", value).valid;
}

export function parseSeattleMailFile(value: unknown): SeattleMailFile {
  const result = validate<SeattleMailFile>("SeattleMailFile", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleMailFile", result.errors);
  }
  return result.data;
}

export function isSeattleMeasurement(value: unknown): value is SeattleMeasurement {
  return validate<SeattleMeasurement>("SeattleMeasurement", value).valid;
}

export function parseSeattleMeasurement(value: unknown): SeattleMeasurement {
  const result = validate<SeattleMeasurement>("SeattleMeasurement", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleMeasurement", result.errors);
  }
  return result.data;
}

export function isSeattleNeeds(value: unknown): value is SeattleNeeds {
  return validate<SeattleNeeds>("SeattleNeeds", value).valid;
}

export function parseSeattleNeeds(value: unknown): SeattleNeeds {
  const result = validate<SeattleNeeds>("SeattleNeeds", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleNeeds", result.errors);
  }
  return result.data;
}

export function isSeattleObservation(value: unknown): value is SeattleObservation {
  return validate<SeattleObservation>("SeattleObservation", value).valid;
}

export function parseSeattleObservation(value: unknown): SeattleObservation {
  const result = validate<SeattleObservation>("SeattleObservation", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleObservation", result.errors);
  }
  return result.data;
}

export function isSeattleOffer(value: unknown): value is SeattleOffer {
  return validate<SeattleOffer>("SeattleOffer", value).valid;
}

export function parseSeattleOffer(value: unknown): SeattleOffer {
  const result = validate<SeattleOffer>("SeattleOffer", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleOffer", result.errors);
  }
  return result.data;
}

export function isSeattleOutcome(value: unknown): value is SeattleOutcome {
  return validate<SeattleOutcome>("SeattleOutcome", value).valid;
}

export function parseSeattleOutcome(value: unknown): SeattleOutcome {
  const result = validate<SeattleOutcome>("SeattleOutcome", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleOutcome", result.errors);
  }
  return result.data;
}

export function isSeattlePiece(value: unknown): value is SeattlePiece {
  return validate<SeattlePiece>("SeattlePiece", value).valid;
}

export function parseSeattlePiece(value: unknown): SeattlePiece {
  const result = validate<SeattlePiece>("SeattlePiece", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattlePiece", result.errors);
  }
  return result.data;
}

export function isSeattlePlacement(value: unknown): value is SeattlePlacement {
  return validate<SeattlePlacement>("SeattlePlacement", value).valid;
}

export function parseSeattlePlacement(value: unknown): SeattlePlacement {
  const result = validate<SeattlePlacement>("SeattlePlacement", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattlePlacement", result.errors);
  }
  return result.data;
}

export function isSeattlePlanner(value: unknown): value is SeattlePlanner {
  return validate<SeattlePlanner>("SeattlePlanner", value).valid;
}

export function parseSeattlePlanner(value: unknown): SeattlePlanner {
  const result = validate<SeattlePlanner>("SeattlePlanner", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattlePlanner", result.errors);
  }
  return result.data;
}

export function isSeattlePlanning(value: unknown): value is SeattlePlanning {
  return validate<SeattlePlanning>("SeattlePlanning", value).valid;
}

export function parseSeattlePlanning(value: unknown): SeattlePlanning {
  const result = validate<SeattlePlanning>("SeattlePlanning", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattlePlanning", result.errors);
  }
  return result.data;
}

export function isSeattlePriorDate(value: unknown): value is SeattlePriorDate {
  return validate<SeattlePriorDate>("SeattlePriorDate", value).valid;
}

export function parseSeattlePriorDate(value: unknown): SeattlePriorDate {
  const result = validate<SeattlePriorDate>("SeattlePriorDate", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattlePriorDate", result.errors);
  }
  return result.data;
}

export function isSeattleProfile(value: unknown): value is SeattleProfile {
  return validate<SeattleProfile>("SeattleProfile", value).valid;
}

export function parseSeattleProfile(value: unknown): SeattleProfile {
  const result = validate<SeattleProfile>("SeattleProfile", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleProfile", result.errors);
  }
  return result.data;
}

export function isSeattleProtectedCopy(value: unknown): value is SeattleProtectedCopy {
  return validate<SeattleProtectedCopy>("SeattleProtectedCopy", value).valid;
}

export function parseSeattleProtectedCopy(value: unknown): SeattleProtectedCopy {
  const result = validate<SeattleProtectedCopy>("SeattleProtectedCopy", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleProtectedCopy", result.errors);
  }
  return result.data;
}

export function isSeattleProtectedList(value: unknown): value is SeattleProtectedList {
  return validate<SeattleProtectedList>("SeattleProtectedList", value).valid;
}

export function parseSeattleProtectedList(value: unknown): SeattleProtectedList {
  const result = validate<SeattleProtectedList>("SeattleProtectedList", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleProtectedList", result.errors);
  }
  return result.data;
}

export function isSeattleRelease(value: unknown): value is SeattleRelease {
  return validate<SeattleRelease>("SeattleRelease", value).valid;
}

export function parseSeattleRelease(value: unknown): SeattleRelease {
  const result = validate<SeattleRelease>("SeattleRelease", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleRelease", result.errors);
  }
  return result.data;
}

export function isSeattleReleaseContact(value: unknown): value is SeattleReleaseContact {
  return validate<SeattleReleaseContact>("SeattleReleaseContact", value).valid;
}

export function parseSeattleReleaseContact(value: unknown): SeattleReleaseContact {
  const result = validate<SeattleReleaseContact>("SeattleReleaseContact", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleReleaseContact", result.errors);
  }
  return result.data;
}

export function isSeattleReleaseFile(value: unknown): value is SeattleReleaseFile {
  return validate<SeattleReleaseFile>("SeattleReleaseFile", value).valid;
}

export function parseSeattleReleaseFile(value: unknown): SeattleReleaseFile {
  const result = validate<SeattleReleaseFile>("SeattleReleaseFile", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleReleaseFile", result.errors);
  }
  return result.data;
}

export function isSeattleRental(value: unknown): value is SeattleRental {
  return validate<SeattleRental>("SeattleRental", value).valid;
}

export function parseSeattleRental(value: unknown): SeattleRental {
  const result = validate<SeattleRental>("SeattleRental", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleRental", result.errors);
  }
  return result.data;
}

export function isSeattleRentalFile(value: unknown): value is SeattleRentalFile {
  return validate<SeattleRentalFile>("SeattleRentalFile", value).valid;
}

export function parseSeattleRentalFile(value: unknown): SeattleRentalFile {
  const result = validate<SeattleRentalFile>("SeattleRentalFile", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleRentalFile", result.errors);
  }
  return result.data;
}

export function isSeattleReservation(value: unknown): value is SeattleReservation {
  return validate<SeattleReservation>("SeattleReservation", value).valid;
}

export function parseSeattleReservation(value: unknown): SeattleReservation {
  const result = validate<SeattleReservation>("SeattleReservation", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleReservation", result.errors);
  }
  return result.data;
}

export function isSeattleScope(value: unknown): value is SeattleScope {
  return validate<SeattleScope>("SeattleScope", value).valid;
}

export function parseSeattleScope(value: unknown): SeattleScope {
  const result = validate<SeattleScope>("SeattleScope", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleScope", result.errors);
  }
  return result.data;
}

export function isSeattleSeparate(value: unknown): value is SeattleSeparate {
  return validate<SeattleSeparate>("SeattleSeparate", value).valid;
}

export function parseSeattleSeparate(value: unknown): SeattleSeparate {
  const result = validate<SeattleSeparate>("SeattleSeparate", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleSeparate", result.errors);
  }
  return result.data;
}

export function isSeattleSeparateFile(value: unknown): value is SeattleSeparateFile {
  return validate<SeattleSeparateFile>("SeattleSeparateFile", value).valid;
}

export function parseSeattleSeparateFile(value: unknown): SeattleSeparateFile {
  const result = validate<SeattleSeparateFile>("SeattleSeparateFile", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleSeparateFile", result.errors);
  }
  return result.data;
}

export function isSeattleServiceFile(value: unknown): value is SeattleServiceFile {
  return validate<SeattleServiceFile>("SeattleServiceFile", value).valid;
}

export function parseSeattleServiceFile(value: unknown): SeattleServiceFile {
  const result = validate<SeattleServiceFile>("SeattleServiceFile", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleServiceFile", result.errors);
  }
  return result.data;
}

export function isSeattleShift(value: unknown): value is SeattleShift {
  return validate<SeattleShift>("SeattleShift", value).valid;
}

export function parseSeattleShift(value: unknown): SeattleShift {
  const result = validate<SeattleShift>("SeattleShift", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleShift", result.errors);
  }
  return result.data;
}

export function isSeattleShiftFile(value: unknown): value is SeattleShiftFile {
  return validate<SeattleShiftFile>("SeattleShiftFile", value).valid;
}

export function parseSeattleShiftFile(value: unknown): SeattleShiftFile {
  const result = validate<SeattleShiftFile>("SeattleShiftFile", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleShiftFile", result.errors);
  }
  return result.data;
}

export function isSeattleSize(value: unknown): value is SeattleSize {
  return validate<SeattleSize>("SeattleSize", value).valid;
}

export function parseSeattleSize(value: unknown): SeattleSize {
  const result = validate<SeattleSize>("SeattleSize", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleSize", result.errors);
  }
  return result.data;
}

export function isSeattleStickers(value: unknown): value is SeattleStickers {
  return validate<SeattleStickers>("SeattleStickers", value).valid;
}

export function parseSeattleStickers(value: unknown): SeattleStickers {
  const result = validate<SeattleStickers>("SeattleStickers", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleStickers", result.errors);
  }
  return result.data;
}

export function isSeattleValue(value: unknown): value is SeattleValue {
  return validate<SeattleValue>("SeattleValue", value).valid;
}

export function parseSeattleValue(value: unknown): SeattleValue {
  const result = validate<SeattleValue>("SeattleValue", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleValue", result.errors);
  }
  return result.data;
}

export function isSeattleWorksheets(value: unknown): value is SeattleWorksheets {
  return validate<SeattleWorksheets>("SeattleWorksheets", value).valid;
}

export function parseSeattleWorksheets(value: unknown): SeattleWorksheets {
  const result = validate<SeattleWorksheets>("SeattleWorksheets", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeattleWorksheets", result.errors);
  }
  return result.data;
}

export function isSeparateChoice(value: unknown): value is SeparateChoice {
  return validate<SeparateChoice>("SeparateChoice", value).valid;
}

export function parseSeparateChoice(value: unknown): SeparateChoice {
  const result = validate<SeparateChoice>("SeparateChoice", value);
  if (!result.valid) {
    throw new SchemaValidationError("SeparateChoice", result.errors);
  }
  return result.data;
}

export function isSourcedDateWindow(value: unknown): value is SourcedDateWindow {
  return validate<SourcedDateWindow>("SourcedDateWindow", value).valid;
}

export function parseSourcedDateWindow(value: unknown): SourcedDateWindow {
  const result = validate<SourcedDateWindow>("SourcedDateWindow", value);
  if (!result.valid) {
    throw new SchemaValidationError("SourcedDateWindow", result.errors);
  }
  return result.data;
}

export function isSourcedMoney(value: unknown): value is SourcedMoney {
  return validate<SourcedMoney>("SourcedMoney", value).valid;
}

export function parseSourcedMoney(value: unknown): SourcedMoney {
  const result = validate<SourcedMoney>("SourcedMoney", value);
  if (!result.valid) {
    throw new SchemaValidationError("SourcedMoney", result.errors);
  }
  return result.data;
}

export function isSourcedNumber(value: unknown): value is SourcedNumber {
  return validate<SourcedNumber>("SourcedNumber", value).valid;
}

export function parseSourcedNumber(value: unknown): SourcedNumber {
  const result = validate<SourcedNumber>("SourcedNumber", value);
  if (!result.valid) {
    throw new SchemaValidationError("SourcedNumber", result.errors);
  }
  return result.data;
}

export function isSourcedQuoteBasis(value: unknown): value is SourcedQuoteBasis {
  return validate<SourcedQuoteBasis>("SourcedQuoteBasis", value).valid;
}

export function parseSourcedQuoteBasis(value: unknown): SourcedQuoteBasis {
  const result = validate<SourcedQuoteBasis>("SourcedQuoteBasis", value);
  if (!result.valid) {
    throw new SchemaValidationError("SourcedQuoteBasis", result.errors);
  }
  return result.data;
}

export function isSourcedQuoteType(value: unknown): value is SourcedQuoteType {
  return validate<SourcedQuoteType>("SourcedQuoteType", value).valid;
}

export function parseSourcedQuoteType(value: unknown): SourcedQuoteType {
  const result = validate<SourcedQuoteType>("SourcedQuoteType", value);
  if (!result.valid) {
    throw new SchemaValidationError("SourcedQuoteType", result.errors);
  }
  return result.data;
}

export function isSourcedReservationKind(value: unknown): value is SourcedReservationKind {
  return validate<SourcedReservationKind>("SourcedReservationKind", value).valid;
}

export function parseSourcedReservationKind(value: unknown): SourcedReservationKind {
  const result = validate<SourcedReservationKind>("SourcedReservationKind", value);
  if (!result.valid) {
    throw new SchemaValidationError("SourcedReservationKind", result.errors);
  }
  return result.data;
}

export function isSourcedText(value: unknown): value is SourcedText {
  return validate<SourcedText>("SourcedText", value).valid;
}

export function parseSourcedText(value: unknown): SourcedText {
  const result = validate<SourcedText>("SourcedText", value);
  if (!result.valid) {
    throw new SchemaValidationError("SourcedText", result.errors);
  }
  return result.data;
}

export function isSourcedValuationType(value: unknown): value is SourcedValuationType {
  return validate<SourcedValuationType>("SourcedValuationType", value).valid;
}

export function parseSourcedValuationType(value: unknown): SourcedValuationType {
  const result = validate<SourcedValuationType>("SourcedValuationType", value);
  if (!result.valid) {
    throw new SchemaValidationError("SourcedValuationType", result.errors);
  }
  return result.data;
}

export function isSourcedVendorRole(value: unknown): value is SourcedVendorRole {
  return validate<SourcedVendorRole>("SourcedVendorRole", value).valid;
}

export function parseSourcedVendorRole(value: unknown): SourcedVendorRole {
  const result = validate<SourcedVendorRole>("SourcedVendorRole", value);
  if (!result.valid) {
    throw new SchemaValidationError("SourcedVendorRole", result.errors);
  }
  return result.data;
}

export function isSourceLocator(value: unknown): value is SourceLocator {
  return validate<SourceLocator>("SourceLocator", value).valid;
}

export function parseSourceLocator(value: unknown): SourceLocator {
  const result = validate<SourceLocator>("SourceLocator", value);
  if (!result.valid) {
    throw new SchemaValidationError("SourceLocator", result.errors);
  }
  return result.data;
}

export function isSourceRef(value: unknown): value is SourceRef {
  return validate<SourceRef>("SourceRef", value).valid;
}

export function parseSourceRef(value: unknown): SourceRef {
  const result = validate<SourceRef>("SourceRef", value);
  if (!result.valid) {
    throw new SchemaValidationError("SourceRef", result.errors);
  }
  return result.data;
}

export function isSpan(value: unknown): value is Span {
  return validate<Span>("Span", value).valid;
}

export function parseSpan(value: unknown): Span {
  const result = validate<Span>("Span", value);
  if (!result.valid) {
    throw new SchemaValidationError("Span", result.errors);
  }
  return result.data;
}

export function isStreamType(value: unknown): value is StreamType {
  return validate<StreamType>("StreamType", value).valid;
}

export function parseStreamType(value: unknown): StreamType {
  const result = validate<StreamType>("StreamType", value);
  if (!result.valid) {
    throw new SchemaValidationError("StreamType", result.errors);
  }
  return result.data;
}

export function isSubjectDeleted(value: unknown): value is SubjectDeleted {
  return validate<SubjectDeleted>("SubjectDeleted", value).valid;
}

export function parseSubjectDeleted(value: unknown): SubjectDeleted {
  const result = validate<SubjectDeleted>("SubjectDeleted", value);
  if (!result.valid) {
    throw new SchemaValidationError("SubjectDeleted", result.errors);
  }
  return result.data;
}

export function isTaskRunRecorded(value: unknown): value is TaskRunRecorded {
  return validate<TaskRunRecorded>("TaskRunRecorded", value).valid;
}

export function parseTaskRunRecorded(value: unknown): TaskRunRecorded {
  const result = validate<TaskRunRecorded>("TaskRunRecorded", value);
  if (!result.valid) {
    throw new SchemaValidationError("TaskRunRecorded", result.errors);
  }
  return result.data;
}

export function isTryCheckInput(value: unknown): value is TryCheckInput {
  return validate<TryCheckInput>("TryCheckInput", value).valid;
}

export function parseTryCheckInput(value: unknown): TryCheckInput {
  const result = validate<TryCheckInput>("TryCheckInput", value);
  if (!result.valid) {
    throw new SchemaValidationError("TryCheckInput", result.errors);
  }
  return result.data;
}

export function isTryPaper(value: unknown): value is TryPaper {
  return validate<TryPaper>("TryPaper", value).valid;
}

export function parseTryPaper(value: unknown): TryPaper {
  const result = validate<TryPaper>("TryPaper", value);
  if (!result.valid) {
    throw new SchemaValidationError("TryPaper", result.errors);
  }
  return result.data;
}

export function isTryPaperId(value: unknown): value is TryPaperId {
  return validate<TryPaperId>("TryPaperId", value).valid;
}

export function parseTryPaperId(value: unknown): TryPaperId {
  const result = validate<TryPaperId>("TryPaperId", value);
  if (!result.valid) {
    throw new SchemaValidationError("TryPaperId", result.errors);
  }
  return result.data;
}

export function isTryPapersResponse(value: unknown): value is TryPapersResponse {
  return validate<TryPapersResponse>("TryPapersResponse", value).valid;
}

export function parseTryPapersResponse(value: unknown): TryPapersResponse {
  const result = validate<TryPapersResponse>("TryPapersResponse", value);
  if (!result.valid) {
    throw new SchemaValidationError("TryPapersResponse", result.errors);
  }
  return result.data;
}

export function isValuationType(value: unknown): value is ValuationType {
  return validate<ValuationType>("ValuationType", value).valid;
}

export function parseValuationType(value: unknown): ValuationType {
  const result = validate<ValuationType>("ValuationType", value);
  if (!result.valid) {
    throw new SchemaValidationError("ValuationType", result.errors);
  }
  return result.data;
}

export function isVendorRegistration(value: unknown): value is VendorRegistration {
  return validate<VendorRegistration>("VendorRegistration", value).valid;
}

export function parseVendorRegistration(value: unknown): VendorRegistration {
  const result = validate<VendorRegistration>("VendorRegistration", value);
  if (!result.valid) {
    throw new SchemaValidationError("VendorRegistration", result.errors);
  }
  return result.data;
}

export function isVendorRegistrationAuthority(value: unknown): value is VendorRegistrationAuthority {
  return validate<VendorRegistrationAuthority>("VendorRegistrationAuthority", value).valid;
}

export function parseVendorRegistrationAuthority(value: unknown): VendorRegistrationAuthority {
  const result = validate<VendorRegistrationAuthority>("VendorRegistrationAuthority", value);
  if (!result.valid) {
    throw new SchemaValidationError("VendorRegistrationAuthority", result.errors);
  }
  return result.data;
}

export function isVendorRole(value: unknown): value is VendorRole {
  return validate<VendorRole>("VendorRole", value).valid;
}

export function parseVendorRole(value: unknown): VendorRole {
  const result = validate<VendorRole>("VendorRole", value);
  if (!result.valid) {
    throw new SchemaValidationError("VendorRole", result.errors);
  }
  return result.data;
}

export function isVendorVerified(value: unknown): value is VendorVerified {
  return validate<VendorVerified>("VendorVerified", value).valid;
}

export function parseVendorVerified(value: unknown): VendorVerified {
  const result = validate<VendorVerified>("VendorVerified", value);
  if (!result.valid) {
    throw new SchemaValidationError("VendorVerified", result.errors);
  }
  return result.data;
}

export function isVerificationReport(value: unknown): value is VerificationReport {
  return validate<VerificationReport>("VerificationReport", value).valid;
}

export function parseVerificationReport(value: unknown): VerificationReport {
  const result = validate<VerificationReport>("VerificationReport", value);
  if (!result.valid) {
    throw new SchemaValidationError("VerificationReport", result.errors);
  }
  return result.data;
}

export function isVolumeRange(value: unknown): value is VolumeRange {
  return validate<VolumeRange>("VolumeRange", value).valid;
}

export function parseVolumeRange(value: unknown): VolumeRange {
  const result = validate<VolumeRange>("VolumeRange", value);
  if (!result.valid) {
    throw new SchemaValidationError("VolumeRange", result.errors);
  }
  return result.data;
}

export function isWalkthroughAction(value: unknown): value is WalkthroughAction {
  return validate<WalkthroughAction>("WalkthroughAction", value).valid;
}

export function parseWalkthroughAction(value: unknown): WalkthroughAction {
  const result = validate<WalkthroughAction>("WalkthroughAction", value);
  if (!result.valid) {
    throw new SchemaValidationError("WalkthroughAction", result.errors);
  }
  return result.data;
}

export function isWalkthroughAnswer(value: unknown): value is WalkthroughAnswer {
  return validate<WalkthroughAnswer>("WalkthroughAnswer", value).valid;
}

export function parseWalkthroughAnswer(value: unknown): WalkthroughAnswer {
  const result = validate<WalkthroughAnswer>("WalkthroughAnswer", value);
  if (!result.valid) {
    throw new SchemaValidationError("WalkthroughAnswer", result.errors);
  }
  return result.data;
}

export function isWalkthroughAskUserAction(value: unknown): value is WalkthroughAskUserAction {
  return validate<WalkthroughAskUserAction>("WalkthroughAskUserAction", value).valid;
}

export function parseWalkthroughAskUserAction(value: unknown): WalkthroughAskUserAction {
  const result = validate<WalkthroughAskUserAction>("WalkthroughAskUserAction", value);
  if (!result.valid) {
    throw new SchemaValidationError("WalkthroughAskUserAction", result.errors);
  }
  return result.data;
}

export function isWalkthroughCheck(value: unknown): value is WalkthroughCheck {
  return validate<WalkthroughCheck>("WalkthroughCheck", value).valid;
}

export function parseWalkthroughCheck(value: unknown): WalkthroughCheck {
  const result = validate<WalkthroughCheck>("WalkthroughCheck", value);
  if (!result.valid) {
    throw new SchemaValidationError("WalkthroughCheck", result.errors);
  }
  return result.data;
}

export function isWalkthroughFrame(value: unknown): value is WalkthroughFrame {
  return validate<WalkthroughFrame>("WalkthroughFrame", value).valid;
}

export function parseWalkthroughFrame(value: unknown): WalkthroughFrame {
  const result = validate<WalkthroughFrame>("WalkthroughFrame", value);
  if (!result.valid) {
    throw new SchemaValidationError("WalkthroughFrame", result.errors);
  }
  return result.data;
}

export function isWalkthroughGuidanceKind(value: unknown): value is WalkthroughGuidanceKind {
  return validate<WalkthroughGuidanceKind>("WalkthroughGuidanceKind", value).valid;
}

export function parseWalkthroughGuidanceKind(value: unknown): WalkthroughGuidanceKind {
  const result = validate<WalkthroughGuidanceKind>("WalkthroughGuidanceKind", value);
  if (!result.valid) {
    throw new SchemaValidationError("WalkthroughGuidanceKind", result.errors);
  }
  return result.data;
}

export function isWalkthroughGuidanceRecord(value: unknown): value is WalkthroughGuidanceRecord {
  return validate<WalkthroughGuidanceRecord>("WalkthroughGuidanceRecord", value).valid;
}

export function parseWalkthroughGuidanceRecord(value: unknown): WalkthroughGuidanceRecord {
  const result = validate<WalkthroughGuidanceRecord>("WalkthroughGuidanceRecord", value);
  if (!result.valid) {
    throw new SchemaValidationError("WalkthroughGuidanceRecord", result.errors);
  }
  return result.data;
}

export function isWalkthroughGuideAction(value: unknown): value is WalkthroughGuideAction {
  return validate<WalkthroughGuideAction>("WalkthroughGuideAction", value).valid;
}

export function parseWalkthroughGuideAction(value: unknown): WalkthroughGuideAction {
  const result = validate<WalkthroughGuideAction>("WalkthroughGuideAction", value);
  if (!result.valid) {
    throw new SchemaValidationError("WalkthroughGuideAction", result.errors);
  }
  return result.data;
}

export function isWalkthroughKnownItem(value: unknown): value is WalkthroughKnownItem {
  return validate<WalkthroughKnownItem>("WalkthroughKnownItem", value).valid;
}

export function parseWalkthroughKnownItem(value: unknown): WalkthroughKnownItem {
  const result = validate<WalkthroughKnownItem>("WalkthroughKnownItem", value);
  if (!result.valid) {
    throw new SchemaValidationError("WalkthroughKnownItem", result.errors);
  }
  return result.data;
}

export function isWalkthroughNoteAction(value: unknown): value is WalkthroughNoteAction {
  return validate<WalkthroughNoteAction>("WalkthroughNoteAction", value).valid;
}

export function parseWalkthroughNoteAction(value: unknown): WalkthroughNoteAction {
  const result = validate<WalkthroughNoteAction>("WalkthroughNoteAction", value);
  if (!result.valid) {
    throw new SchemaValidationError("WalkthroughNoteAction", result.errors);
  }
  return result.data;
}

export function isWalkthroughProposeItemAction(value: unknown): value is WalkthroughProposeItemAction {
  return validate<WalkthroughProposeItemAction>("WalkthroughProposeItemAction", value).valid;
}

export function parseWalkthroughProposeItemAction(value: unknown): WalkthroughProposeItemAction {
  const result = validate<WalkthroughProposeItemAction>("WalkthroughProposeItemAction", value);
  if (!result.valid) {
    throw new SchemaValidationError("WalkthroughProposeItemAction", result.errors);
  }
  return result.data;
}

export function isWalkthroughRoomStatusAction(value: unknown): value is WalkthroughRoomStatusAction {
  return validate<WalkthroughRoomStatusAction>("WalkthroughRoomStatusAction", value).valid;
}

export function parseWalkthroughRoomStatusAction(value: unknown): WalkthroughRoomStatusAction {
  const result = validate<WalkthroughRoomStatusAction>("WalkthroughRoomStatusAction", value);
  if (!result.valid) {
    throw new SchemaValidationError("WalkthroughRoomStatusAction", result.errors);
  }
  return result.data;
}

export function isWalkthroughStepInput(value: unknown): value is WalkthroughStepInput {
  return validate<WalkthroughStepInput>("WalkthroughStepInput", value).valid;
}

export function parseWalkthroughStepInput(value: unknown): WalkthroughStepInput {
  const result = validate<WalkthroughStepInput>("WalkthroughStepInput", value);
  if (!result.valid) {
    throw new SchemaValidationError("WalkthroughStepInput", result.errors);
  }
  return result.data;
}

export function isWalkthroughStepOutput(value: unknown): value is WalkthroughStepOutput {
  return validate<WalkthroughStepOutput>("WalkthroughStepOutput", value).valid;
}

export function parseWalkthroughStepOutput(value: unknown): WalkthroughStepOutput {
  const result = validate<WalkthroughStepOutput>("WalkthroughStepOutput", value);
  if (!result.valid) {
    throw new SchemaValidationError("WalkthroughStepOutput", result.errors);
  }
  return result.data;
}

export function isWalkthroughStepResponse(value: unknown): value is WalkthroughStepResponse {
  return validate<WalkthroughStepResponse>("WalkthroughStepResponse", value).valid;
}

export function parseWalkthroughStepResponse(value: unknown): WalkthroughStepResponse {
  const result = validate<WalkthroughStepResponse>("WalkthroughStepResponse", value);
  if (!result.valid) {
    throw new SchemaValidationError("WalkthroughStepResponse", result.errors);
  }
  return result.data;
}

export function isWalkthroughVerificationReport(value: unknown): value is WalkthroughVerificationReport {
  return validate<WalkthroughVerificationReport>("WalkthroughVerificationReport", value).valid;
}

export function parseWalkthroughVerificationReport(value: unknown): WalkthroughVerificationReport {
  const result = validate<WalkthroughVerificationReport>("WalkthroughVerificationReport", value);
  if (!result.valid) {
    throw new SchemaValidationError("WalkthroughVerificationReport", result.errors);
  }
  return result.data;
}

export function isWeightRange(value: unknown): value is WeightRange {
  return validate<WeightRange>("WeightRange", value).valid;
}

export function parseWeightRange(value: unknown): WeightRange {
  const result = validate<WeightRange>("WeightRange", value);
  if (!result.valid) {
    throw new SchemaValidationError("WeightRange", result.errors);
  }
  return result.data;
}
