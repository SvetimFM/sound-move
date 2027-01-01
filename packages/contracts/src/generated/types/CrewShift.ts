// GENERATED FILE - do not edit.
// Source: schemas/common/CrewShift.schema.json

import type { CrewBill } from "./CrewBill";
import type { CrewShiftPart } from "./CrewShiftPart";
import type { CrewStamp } from "./CrewStamp";

/** An independent, editable time log. Replaced and removed marks remain available for private review. */
export interface CrewShift {
  /** Part of the job this log covers. */
  part: CrewShiftPart;
  /** The reviewed, non-proposed offer version, when chosen. */
  offerId: string | null;
  /** One chronological list of starts and an optional finish. */
  marks: (CrewStamp)[];
  /** Prior readings kept in correction order. */
  retired: (CrewStamp)[];
  /** Only terms and figures the resident entered. */
  bill: CrewBill;
}
