/**
 * Validates every fixture under schemas/fixtures/ against the schema named by its directory:
 * every valid fixture must validate, and every invalid fixture must fail on the keyword the
 * fixture was built to exercise (schemas/README.md Workflow, docs/briefs/phase-0-workspace.md).
 */
import { readdirSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { validate } from "../src/ajv";

const fixturesRoot = join(
  dirname(fileURLToPath(import.meta.url)),
  "..",
  "..",
  "..",
  "schemas",
  "fixtures",
);

/** Which Ajv keyword each invalid fixture is expected to fail on. */
const expectedInvalidKeyword: Record<string, string> = {
  "MoverCheckInput/invalid/bad-usdot.json": "pattern",
  "MoverCheckPlan/invalid/extra-field.json": "additionalProperties",
  "MoverCheckResponse/invalid/no-steps.json": "required",
  "MoverFlag/invalid/no-span.json": "required",
  "MoverFlagCode/invalid/unknown.json": "enum",
  "MoverRecord/invalid/bad-role.json": "enum",
  "MoverStepRequest/invalid/negative.json": "minimum",
  "MoverStepResult/invalid/bad-status.json": "enum",
  "MoverStepTool/invalid/unknown.json": "enum",
  "PaymentWay/invalid/unknown.json": "enum",
  "TryCheckInput/invalid/large-deposit.json": "maximum",
  "MoveMailReviewed/invalid/missing-required.json": "required",
  "MoveMailReviewed/invalid/context.json": "pattern",
  "MoveMailReviewed/invalid/sender.json": "enum",
  "MoveMailReviewed/invalid/duplicate.json": "uniqueItems",
  "MoveMailReviewed/invalid/repeated.json": "uniqueItems",
  "MoveMailReviewed/invalid/private.json": "additionalProperties",
  "MailReviewStep/invalid/sender.json": "enum",
  "SeattleMailFile/invalid/missing-required.json": "required",
  "SeattleMailFile/invalid/empty.json": "minItems",
  "SeattleMailFile/invalid/older.json": "pattern",
  "SeattleMailFile/invalid/duplicate.json": "uniqueItems",
  "SeattleMailFile/invalid/sender.json": "enum",
  "SeattleMailFile/invalid/private.json": "additionalProperties",
  "SeparateChoice/invalid/carrier.json": "enum",
  "SeattleSeparate/invalid/missing-required.json": "required",
  "SeattleSeparate/invalid/incomplete.json": "minimum",
  "SeattleSeparate/invalid/handoff.json": "enum",
  "MoveSeparateRecorded/invalid/missing-required.json": "required",
  "MoveSeparateRecorded/invalid/room.json": "enum",
  "MoveSeparateRecorded/invalid/repeat.json": "uniqueItems",
  "MoveSeparateRecorded/invalid/overcount.json": "maximum",
  "MoveSeparateRecorded/invalid/extra.json": "additionalProperties",
  "SeattleSeparateFile/invalid/missing-required.json": "required",
  "SeattleSeparateFile/invalid/empty.json": "minItems",
  "SeattleSeparateFile/invalid/older.json": "pattern",
  "SeattleSeparateFile/invalid/bad-link.json": "format",
  "MoveRentalRecorded/invalid/photo.json": "additionalProperties",
  "RentalArea/invalid/overflow.json": "maxLength",
  "RentalArea/invalid/repeated.json": "uniqueItems",
  "RentalConcern/invalid/legal.json": "enum",
  "RentalWalk/invalid/combined.json": "enum",
  "RentalWalk/invalid/empty.json": "minItems",
  "RentalWalk/invalid/zero.json": "minimum",
  "SeattleRental/invalid/bad-id.json": "format",
  "SeattleRentalFile/invalid/empty.json": "minItems",
  "SeattleRentalFile/invalid/older.json": "pattern",
  "MoveRentalRecorded/invalid/missing-required.json": "required",
  "RentalArea/invalid/missing-required.json": "required",
  "RentalWalk/invalid/missing-required.json": "required",
  "SeattleRental/invalid/missing-required.json": "required",
  "SeattleRentalFile/invalid/missing-required.json": "required",
  "CrewStamp/invalid/missing-required.json": "required",
  "CrewBill/invalid/missing-required.json": "required",
  "CrewShift/invalid/missing-required.json": "required",
  "MoveShiftRecorded/invalid/missing-required.json": "required",
  "SeattleShift/invalid/missing-required.json": "required",
  "SeattleDeliveryReports/invalid/missing-required.json": "required",
  "SeattleServiceFile/invalid/missing-required.json": "required",
  "SeattleShiftFile/invalid/missing-required.json": "required",
  "CrewStamp/invalid/unknown-kind.json": "enum",
  "CrewBill/invalid/increment.json": "minimum",
  "CrewShift/invalid/no-marks.json": "minItems",
  "MoveShiftRecorded/invalid/duplicate-version.json": "uniqueItems",
  "SeattleShiftFile/invalid/no-logs.json": "minItems",
  "SeattleProtectedCopy/invalid/label.json": "pattern",
  "SeattleProtectedCopy/invalid/missing-required.json": "required",
  "SeattleProtectedCopy/invalid/parameters.json": "additionalProperties",
  "SeattleProtectedCopy/invalid/wrong-size.json": "minLength",
  "SeattleProtectedList/invalid/alphabet.json": "pattern",
  "SeattleProtectedList/invalid/missing.json": "required",
  "SeattleProtectedList/invalid/move.json": "pattern",
  "SeattleProtectedList/invalid/nonce.json": "minLength",
  "SeattleProtectedList/invalid/parameters.json": "additionalProperties",
  "SeattleProtectedList/invalid/salt.json": "minLength",
  "SeattleProtectedList/invalid/untagged.json": "minLength",
  "ReleaseReport/invalid/missing-required.json": "required",
  "ReleaseReport/invalid/unknown-situation.json": "enum",
  "ReleaseContact/invalid/missing-required.json": "required",
  "ReleaseContact/invalid/empty-detail.json": "minLength",
  "MoveReleaseRecorded/invalid/missing-required.json": "required",
  "MoveReleaseContactRecorded/invalid/missing-required.json": "required",
  "SeattleRelease/invalid/missing-required.json": "required",
  "SeattleReleaseContact/invalid/missing-required.json": "required",
  "SeattleReleaseFile/invalid/missing-required.json": "required",
  "SeattleReleaseFile/invalid/no-reports.json": "minItems",
  "SeattleBook/invalid/future.json": "pattern",
  "SeattleGuide/invalid/future.json": "pattern",
  "SeattleCall/invalid/missing-required.json": "required",
  "SeattleGuide/invalid/missing-required.json": "required",
  "SeattleMeasurement/invalid/missing-required.json": "required",
  "SeattleNeeds/invalid/missing-required.json": "required",
  "SeattlePlacement/invalid/missing-required.json": "required",
  "SeattlePriorDate/invalid/missing-required.json": "required",
  "SeattleReservation/invalid/missing-required.json": "required",
  "SeattleScope/invalid/missing-required.json": "required",
  "SeattleSize/invalid/missing-required.json": "required",
  "SeattleValue/invalid/missing-required.json": "required",
  "SeattleWorksheets/invalid/missing-required.json": "required",
  "SeattleBook/invalid/missing-required.json": "required",
  "SeattleBooking/invalid/missing-required.json": "required",
  "SeattleCharge/invalid/missing-required.json": "required",
  "SeattleCheck/invalid/missing-required.json": "required",
  "SeattleJournal/invalid/missing-required.json": "required",
  "SeattleObservation/invalid/missing-required.json": "required",
  "SeattleOffer/invalid/missing-required.json": "required",
  "SeattleOutcome/invalid/missing-required.json": "required",
  "SeattlePiece/invalid/missing-required.json": "required",
  "SeattleProfile/invalid/missing-required.json": "required",
  "MovingService/invalid/bad-enum.json": "enum",
  "BuildingAccess/invalid/missing-required.json": "required",
  "MoveRequirementsSet/invalid/missing-required.json": "required",
  "OfferPieceCount/invalid/missing-required.json": "required",
  "OfferServiceTerm/invalid/missing-required.json": "required",
  "MoveScopeRecorded/invalid/missing-required.json": "required",
  "MoveBookingChosen/invalid/missing-required.json": "required",
  "PieceTally/invalid/missing-required.json": "required",
  "MoveTagsRecorded/invalid/wrong-kind.json": "pattern",
  "MoveTagsRecorded/invalid/duplicate.json": "uniqueItems",
  "MoveTagsRecorded/invalid/missing-required.json": "required",
  "MoverProfile/invalid/missing-required.json": "required",
  "MoverLeadRecorded/invalid/missing-required.json": "required",
  "MoverLeadChecked/invalid/missing-required.json": "required",
  "MoverLeadUpdate/invalid/missing-required.json": "required",
  "MoverLeadLinked/invalid/missing-required.json": "required",
  "MoveHomeItemRecorded/invalid/interval-zero.json": "minimum",
  "MoveHomeItemRecorded/invalid/interval-large.json": "maximum",
  "MoveHomeServiceRecorded/invalid/duplicate.json": "uniqueItems",
  "MoveHomeServiceRecorded/invalid/kind.json": "enum",
  "MoveHomeServiceRecorded/invalid/missing-required.json": "required",
  "MoveCostCategory/invalid/bad-enum.json": "enum",
  "MoveCostLine/invalid/missing-required.json": "required",
  "MoveCostLine/invalid/time-rule.json": "enum",
  "MoveCostSheet/invalid/missing-required.json": "required",
  "MoveCostContext/invalid/missing-required.json": "required",
  "MoveCostPlanRecorded/invalid/missing-required.json": "required",
  "SeattleCost/invalid/missing-required.json": "required",
  "SeattleGroup/invalid/missing-required.json": "required",
  "SeattleCount/invalid/missing-required.json": "required",
  "SeattleStickers/invalid/missing-required.json": "required",
  "SeattleLead/invalid/missing-required.json": "required",
  "SeattleContact/invalid/missing-required.json": "required",
  "SeattlePlanning/invalid/missing-required.json": "required",
  "SeattlePlanner/invalid/missing-required.json": "required",
  "MoveErased/invalid/missing-required.json": "required",
  "MovePreferences/invalid/missing-required.json": "required",
  "SeattleChoices/invalid/missing-required.json": "required",
  "SeattleDecisionFile/invalid/missing-required.json": "required",
  "MoveTerms/invalid/missing-required.json": "required",
  "BoxContentsRecorded/invalid/missing-required.json": "required",
  "BoxPlannedItem/invalid/missing-required.json": "required",
  "BoxPackingQuestion/invalid/missing-required.json": "required",
  "BoxObservation/invalid/missing-required.json": "required",
  "BoxPackingStatus/invalid/missing-required.json": "required",
  "BoxContentsStepInput/invalid/missing-required.json": "required",
  "BoxContentsStepOutput/invalid/missing-required.json": "required",
  "BoxContentsReport/invalid/missing-required.json": "required",
  "BoxContentsStepResponse/invalid/missing-required.json": "required",
  "MoveOfferRecorded/invalid/missing-required.json": "required",
  "MovePlanSelected/invalid/missing-required.json": "required",
  "MoveMeasurementRecorded/invalid/missing-required.json": "required",
  "MoveHomeItemRecorded/invalid/missing-required.json": "required",
  "ReservationTerms/invalid/missing-required.json": "required",
  "MoveReservationRecorded/invalid/missing-required.json": "required",
  "CompanyInquiry/invalid/bad-enum.json": "enum",
  "MoverCheckRecorded/invalid/missing-required.json": "required",
  "MoverCheckRecorded/invalid/number-as-flag.json": "type",
  "MoveStageChanged/invalid/missing-required.json": "required",
  "MoveTaskChanged/invalid/missing-required.json": "required",
  "MoveBookingRecorded/invalid/missing-required.json": "required",
  "MoveMoneyRecorded/invalid/missing-required.json": "required",
  "MoveConditionRecorded/invalid/missing-required.json": "required",
  "MoveJournalRecorded/invalid/missing-required.json": "required",
  "MoveLossValueRecorded/invalid/missing-required.json": "required",
  "MoveIssueUpdated/invalid/missing-required.json": "required",
  "Actor/invalid/additional-property.json": "additionalProperties",
  "Actor/invalid/bad-enum.json": "enum",
  "Money/invalid/missing-required.json": "required",
  "Extractor/invalid/bad-uuid.json": "format",
  "DateWindow/invalid/bad-date.json": "format",
  "DateWindow/invalid/impossible-date.json": "format",
  "HomerEvent/invalid/unknown-discriminator.json": "oneOf",
  "EventEnvelope/invalid/empty-provenance.json": "minItems",
  "CustodyLink/invalid/short-digest.json": "pattern",
  "CustodyLink/invalid/bad-position.json": "minimum",
  "DocumentKind/invalid/bad-enum.json": "enum",
  "Span/invalid/missing-quote.json": "required",
  "GatewayAttemptOutcome/invalid/bad-enum.json": "enum",
  "QuoteExtraction/invalid/additional-property.json": "additionalProperties",
  "EventEnvelope/invalid/bad-hlc.json": "pattern",
  "CaptureIntent/invalid/bad-enum.json": "enum",
  "HouseholdCreated/invalid/missing-required.json": "required",
  "RoomKind/invalid/bad-enum.json": "enum",
  "CustodyPoint/invalid/bad-enum.json": "enum",
  "RoomAdded/invalid/missing-required.json": "required",
  "CaptureAdded/invalid/bad-sha256.json": "pattern",
  "CaptureDeleted/invalid/missing-required.json": "required",
  "SubjectDeleted/invalid/bad-enum.json": "enum",
  "ItemCategory/invalid/bad-enum.json": "enum",
  "InventoryFromCaptureImage/invalid/bad-pattern.json": "pattern",
  "InventoryFromCaptureInput/invalid/missing-required.json": "required",
  "InventoryCandidates/invalid/additional-property.json": "additionalProperties",
  // Security review L3: "untrusted text in photos" - quantity/volume/weight maximums, so
  // untrusted text visible in a photo can't inflate a candidate item's numbers unreasonably.
  "InventoryCandidateItem/invalid/quantity-too-high.json": "maximum",
  "VolumeRange/invalid/high-too-large.json": "maximum",
  "WeightRange/invalid/high-too-large.json": "maximum",
  // Security review fix round 2, item 3: DimensionRange.lowIn/highIn are now capped the same way.
  "DimensionRange/invalid/high-too-large.json": "maximum",
  // Phase 1b-iOS: quote flow events.
  "DocumentReceived/invalid/bad-sha256.json": "pattern",
  "DocumentClassified/invalid/confidence-too-high.json": "maximum",
  "QuoteExtracted/invalid/additional-property.json": "additionalProperties",
  "QuoteFactConfirmed/invalid/empty-fact-path.json": "minLength",
  "QuoteFactCorrected/invalid/missing-required.json": "required",
  "QuoteFigureReviewed/invalid/unknown-action.json": "enum",
  "QuoteStopDecision/invalid/no-operation.json": "required",
  "QuoteStopDecision/invalid/no-such-page.json": "minimum",
  "QuoteStopDecision/invalid/duplicate-basis.json": "uniqueItems",
  "QuoteScheduleReviewed/invalid/no-reading.json": "required",
  "QuoteScheduleReviewed/invalid/free-text.json": "additionalProperties",
  "TaskRunRecorded/invalid/empty-attempts.json": "minItems",
  // Phase 1d: FMCSA mover lookup.
  "FmcsaLookupInput/invalid/bad-pattern.json": "pattern",
  "VendorRegistration/invalid/bad-enum.json": "enum",
  // Phase 1c-review: inventory review events.
  "SourcedReservationKind/invalid/bad-value.json": "enum",
  "RentalReservationExtraction/invalid/bad-value.json": "required",
  "ExtractRentalReservationResponse/invalid/bad-value.json": "minItems",
  "ItemPackingSet/invalid/zero.json": "minimum",
  "ItemAdded/invalid/quantity-too-high.json": "maximum",
  "ItemCorrected/invalid/bad-enum.json": "enum",
  "ObservationRecorded/invalid/empty-item-ids.json": "minItems",
  // Phase 1d-wiring: quote analysis and vendor verification events.
  "QuoteAnalysisRiskRule/invalid/bad-enum.json": "enum",
  "QuoteAnalysisInventoryCount/invalid/bad-enum.json": "enum",
  "QuoteAnalysisCostRange/invalid/missing-required.json": "required",
  "QuoteAnalysisFlag/invalid/missing-required.json": "required",
  "QuoteAnalysisCheckNote/invalid/empty-fact-paths.json": "minItems",
  "QuoteAnalysis/invalid/additional-property.json": "additionalProperties",
  "VendorVerified/invalid/missing-required.json": "required",
  "QuoteAnalyzed/invalid/missing-required.json": "required",
  // Phase 2c: questions-to-send-this-mover events.
  "MessageDrafted/invalid/missing-required.json": "required",
  "MessageSent/invalid/missing-required.json": "required",
  // TestFlight brief: App Attest end to end (ADR-0008) - gateway auth request/response envelopes.
  "AuthChallengeResponse/invalid/missing-required.json": "required",
  "AuthChallengeResponse/invalid/bad-date-time.json": "format",
  "AuthAttestRequest/invalid/missing-required.json": "required",
  "AuthAttestRequest/invalid/additional-property.json": "additionalProperties",
  "AuthRefreshRequest/invalid/missing-required.json": "required",
  "AuthRefreshRequest/invalid/additional-property.json": "additionalProperties",
  "AuthCredentials/invalid/missing-required.json": "required",
  "AuthCredentials/invalid/bad-date-time.json": "format",
  // Correctness review (fix round 1, finding 1): machine-readable auth error codes.
  "AuthError/invalid/missing-required.json": "required",
  "AuthError/invalid/bad-code.json": "enum",
  "AuthErrorCode/invalid/bad-enum.json": "enum",
  // RoomPlan 1: structured RoomPlanSummary (docs/briefs/roomplan-1-capture-per-room.md).
  "RoomPlanObject/invalid/bad-category.json": "enum",
  "RoomPlanSummary/invalid/too-many-objects.json": "maxItems",
  // Security review fix round 1, M1: the control that keeps transforms and identifiers out of
  // what reaches the gateway (and the model) has its own negative test now - `additionalProperties:
  // false` on every RoomPlan schema is what actually enforces this, and these fixtures prove it
  // still does.
  "RoomPlanSurface/invalid/additional-property.json": "additionalProperties",
  "RoomPlanObject/invalid/additional-property.json": "additionalProperties",
  "RoomPlanDimensions/invalid/wall-height-too-large.json": "maximum",
  // Phase 2b: home size and item disposition ("Make everything fit").
  "AreaRange/invalid/high-too-large.json": "maximum",
  "ItemDisposition/invalid/bad-enum.json": "enum",
  "HomeSizeSet/invalid/bedrooms-too-high.json": "maximum",
  "HomeAddressSet/invalid/missing-required.json": "required",
  "ItemDispositionSet/invalid/bad-disposition.json": "enum",
  // Core 1 W1: walkthrough_step (docs/briefs/core-1-guided-walkthrough.md, ADR-0009).
  "WalkthroughGuidanceKind/invalid/bad-enum.json": "enum",
  "WalkthroughFrame/invalid/bad-pattern.json": "pattern",
  "WalkthroughKnownItem/invalid/quantity-too-high.json": "maximum",
  "WalkthroughGuidanceRecord/invalid/bad-enum.json": "enum",
  "WalkthroughStepInput/invalid/missing-required.json": "required",
  "WalkthroughProposeItemAction/invalid/quantity-too-high.json": "maximum",
  "WalkthroughAskUserAction/invalid/too-many-options.json": "maxItems",
  "WalkthroughRoomStatusAction/invalid/bad-enum.json": "enum",
  "WalkthroughAction/invalid/unknown-discriminator.json": "oneOf",
  "WalkthroughStepOutput/invalid/additional-property.json": "additionalProperties",
  // Fix round 1 (security review L1): ref/id fields are restricted to a safe character set, so
  // one can never smuggle a space-separated or symbol-laden secret value past the schema layer.
  "WalkthroughProposeItemAction/invalid/ref-bad-pattern.json": "pattern",
  "WalkthroughGuideAction/invalid/id-bad-pattern.json": "pattern",
  "WalkthroughAskUserAction/invalid/id-bad-pattern.json": "pattern",
  // Core 3: packing_guidance (self-packing guidance).
  "QuantityRange/invalid/high-too-large.json": "maximum",
  "DurationRange/invalid/high-too-large.json": "maximum",
  "PackingGuidanceImage/invalid/width-too-large.json": "maximum",
  "PackingGuidanceItem/invalid/missing-required.json": "required",
  "PackingGuidanceInput/invalid/additional-property.json": "additionalProperties",
  "GuidanceTechniqueAction/invalid/too-many-steps.json": "maxItems",
  "GuidanceMaterialsAction/invalid/missing-required.json": "required",
  "GuidanceTimeEstimateAction/invalid/missing-required.json": "required",
  "GuidanceWarningAction/invalid/text-too-long.json": "maxLength",
  "GuidanceAskUserAction/invalid/too-many-options.json": "maxItems",
  "GuidanceNoteAction/invalid/text-too-long.json": "maxLength",
  "GuidanceCard/invalid/unknown-discriminator.json": "oneOf",
  "PackingGuidanceOutput/invalid/empty-actions.json": "minItems",
  "PackingGuidanceResponse/invalid/additional-property.json": "additionalProperties",
  // Phase 2d-2: box subjects, labels, custody scans and the crew briefing card.
  "BoxCustodyPoint/invalid/bad-enum.json": "enum",
  "BoxAdded/invalid/number-too-high.json": "maximum",
  "BoxCorrected/invalid/bad-enum.json": "enum",
  "BoxCustodyRecorded/invalid/bad-enum.json": "enum",
  // Core 2a: plan_packing (docs/briefs/core-2-3-packing.md).
  "PlanBoxAction/invalid/bad-box-type.json": "enum",
  "PlanPackingInput/invalid/no-rooms.json": "minItems",
  "PackingPlan/invalid/missing-boxes.json": "required",
};

interface FixtureCase {
  type: string;
  relPath: string;
  data: unknown;
}

function collectFixtures(): { valid: FixtureCase[]; invalid: FixtureCase[] } {
  const valid: FixtureCase[] = [];
  const invalid: FixtureCase[] = [];
  for (const typeDir of readdirSync(fixturesRoot, { withFileTypes: true })) {
    if (!typeDir.isDirectory()) continue;
    const typePath = join(fixturesRoot, typeDir.name);
    for (const entry of readdirSync(typePath, { withFileTypes: true })) {
      if (entry.isFile() && entry.name.endsWith(".json")) {
        valid.push({
          type: typeDir.name,
          relPath: `${typeDir.name}/${entry.name}`,
          data: JSON.parse(readFileSync(join(typePath, entry.name), "utf8")),
        });
        continue;
      }
      if (entry.isDirectory() && entry.name === "invalid") {
        const invalidPath = join(typePath, "invalid");
        for (const invalidEntry of readdirSync(invalidPath, { withFileTypes: true })) {
          if (!invalidEntry.isFile() || !invalidEntry.name.endsWith(".json")) continue;
          invalid.push({
            type: typeDir.name,
            relPath: `${typeDir.name}/invalid/${invalidEntry.name}`,
            data: JSON.parse(readFileSync(join(invalidPath, invalidEntry.name), "utf8")),
          });
        }
      }
    }
  }
  return { valid, invalid };
}

const { valid, invalid } = collectFixtures();

describe("every valid fixture validates", () => {
  it.each(valid.map((f) => [f.relPath, f] as const))("%s", (_name, fixture) => {
    const result = validate(fixture.type, fixture.data);
    expect(result.valid).toBe(true);
  });
});

describe("every invalid fixture fails, on the expected keyword", () => {
  it.each(invalid.map((f) => [f.relPath, f] as const))("%s", (_name, fixture) => {
    const result = validate(fixture.type, fixture.data);
    expect(result.valid).toBe(false);
    if (result.valid) return;
    const expectedKeyword = expectedInvalidKeyword[fixture.relPath];
    expect(expectedKeyword, `no expected keyword registered for ${fixture.relPath}`).toBeDefined();
    expect(
      result.errors?.some((e) => e.keyword === expectedKeyword),
      JSON.stringify(result.errors),
    ).toBe(true);
  });
});

it("has every invalid fixture on disk registered with an expected keyword", () => {
  for (const fixture of invalid) {
    expect(expectedInvalidKeyword[fixture.relPath], fixture.relPath).toBeDefined();
  }
  expect(Object.keys(expectedInvalidKeyword)).toHaveLength(invalid.length);
});

it("covers all required violation kinds from schemas/README.md", () => {
  const keywordsCovered = new Set(Object.values(expectedInvalidKeyword));
  // additional property -> additionalProperties, missing required -> required,
  // bad enum -> enum, bad uuid / bad date -> format, unknown discriminator -> oneOf,
  // empty provenance -> minItems, bad hlc -> pattern, over a numeric cap -> maximum
  // (security review L3). Phase 1b-iOS adds an empty factPath -> minLength
  // (QuoteFactConfirmed/invalid/empty-fact-path.json). RoomPlan 1 adds too many objects ->
  // maxItems (RoomPlanSummary/invalid/too-many-objects.json). Core 3 adds a warning/note text
  // over its length cap -> maxLength (GuidanceWarningAction/invalid/text-too-long.json,
  // GuidanceNoteAction/invalid/text-too-long.json). A carrier tag repeated in one
  // assignment must fail uniqueItems (MoveTagsRecorded/invalid/duplicate.json).
  expect(keywordsCovered).toEqual(
    new Set([
      "additionalProperties",
      "required",
      "uniqueItems",
      "type", // Keep raw paperwork out of the carrier comparison flag.
      "enum",
      "format",
      "oneOf",
      "minItems",
      "maxItems",
      "pattern",
      "maximum",
      "minimum", // An inventory group must contain at least one piece.
      "minLength",
      "maxLength",
    ]),
  );
});
