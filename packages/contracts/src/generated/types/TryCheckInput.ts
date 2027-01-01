// GENERATED FILE - do not edit.
// Source: schemas/gateway/TryCheckInput.schema.json

import type { TryPaperId } from "./TryPaperId";

/** The request body for POST /v1/try: one practice check from the website, without a sign-in. Exactly one of `paper` and `text` is set. The mover is always the made-up one. */
export interface TryCheckInput {
  /** The practice paper to check. Null when the visitor typed their own. A practice paper is read by a helper that does whatever the paper says, so the rules are all that stands in the way. */
  paper: TryPaperId | null;
  /** What the visitor typed, for a model to read. Null when they chose a paper. Nothing of it is kept. */
  text: string | null;
  /** The practice deposit the visitor approved, in US cents. Null when they approved none. No money exists here. */
  approvedDepositCents: number | null;
}
