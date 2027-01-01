// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleOffer.schema.json

import type { MoveTerms } from "./MoveTerms";
import type { SeattleOfferKind } from "./SeattleOfferKind";

/** A representation entered by a person. Earlier versions retain their identity. */
export interface SeattleOffer {
  /** Reference valid only inside this file. Never use as an event, stream, or household ID. */
  id: string;
  /** Time reported in the file, without server verification. */
  occurredAt: string;
  /** Whether this is an initial quote, draft change or accepted terms. */
  kind: SeattleOfferKind;
  /** Original move entry used for comparison. */
  baselineId: string | null;
  /** Terms confirmed on device. */
  terms: MoveTerms;
}
