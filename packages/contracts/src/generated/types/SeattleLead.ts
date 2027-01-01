// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleLead.schema.json

import type { MoverProfile } from "./MoverProfile";

/** Business details only. This is a prospective provider and does not carry operating authority or identity verification. */
export interface SeattleLead {
  /** Unique identity within this portable file. */
  id: string;
  /** Household-reported time to millisecond precision. */
  occurredAt: string;
  /** Business profile as reported by the household. */
  profile: MoverProfile;
  /** Associated offers in this file. */
  offerIds: (string)[];
}
