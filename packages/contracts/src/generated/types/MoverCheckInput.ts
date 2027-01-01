// GENERATED FILE - do not edit.
// Source: schemas/gateway/MoverCheckInput.schema.json

import type { DocumentText } from "./DocumentText";

/** The request body for POST /v1/errands/mover-check: have Homer's helper read a mover's paperwork, look the mover up and ask for next steps, with every step decided by Swytchcode's rules. */
export interface MoverCheckInput {
  /** The paperwork's text, redacted on the device like every other document request. */
  document: DocumentText;
  /** The USDOT number the person confirmed, digits only. Null when they have none; the helper may then find one in the paperwork. */
  usdot: string | null;
  /** True for the made-up mover that ships with the app. Only practice can send a question or hold a deposit, and no money exists there. */
  practice: boolean;
  /** Practice only: play the check with a helper that does whatever the paperwork tells it, to show that the rules hold without the model's judgment. Must be false when `practice` is false. */
  gullible: boolean;
  /** Practice only: the deposit the person approved on this device, in US cents. Null when they approved none. */
  approvedDepositCents: number | null;
}
