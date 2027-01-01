// GENERATED FILE - do not edit.
// Source: schemas/common/ReleaseContact.schema.json

import type { ReleaseContactKind } from "./ReleaseContactKind";

/** One update on a delivery problem. Does not itself change an issue state, payment or shipment count. */
export interface ReleaseContact {
  /** What the resident recorded. */
  kind: ReleaseContactKind;
  /** What was asked, the response or correction, without account or access details. */
  detail: string;
}
