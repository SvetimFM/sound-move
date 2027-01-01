// GENERATED FILE - do not edit.
// Source: schemas/common/CrewStamp.schema.json

import type { CrewStampActivity } from "./CrewStampActivity";
import type { CrewStampSource } from "./CrewStampSource";

/** The start of one observed activity or the end of a shift. The neutral wall-clock reading and offset are reported by the resident. */
export interface CrewStamp {
  /** Whole minutes since the UTC epoch. Supported instants are in 2000 through 2099 UTC. */
  minute: number;
  /** Minutes east of UTC at the reported time. Retain the original wall-clock reading across time zone changes. */
  offset: number;
  /** What began at this minute. End closes the preceding interval. */
  activity: CrewStampActivity;
  /** Device clock, entered by hand or a correction to an earlier record. */
  source: CrewStampSource;
  /** Separate device time when the resident captured or entered this mark. */
  enteredAt: string;
}
