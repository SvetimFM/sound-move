// GENERATED FILE - do not edit.
// Source: schemas/common/SourceRef.schema.json

import type { SourceLocator } from "./SourceLocator";
import type { SourceRefKind } from "./SourceRefKind";

/** The origin of a fact: what kind of source it came from, which instance of that source, and where in it. Every Provenance carries one. */
export interface SourceRef {
  /** The category of source. `document` is an uploaded or forwarded file, `capture` is a photo, video frame or RoomPlan scan, `user_input` is something a member typed or chose, `external_api` is data fetched from a third-party service (for example FMCSA), and `derived` is a fact computed from other already-committed facts. */
  kind: SourceRefKind;
  /** The identifier of the source instance: a document id, capture id, external API call id, or the id of the derivation rule for `derived`. */
  id: string;
  /** Where inside the source the fact was found. Null when the source has no finer location than the id itself (for example a single-value user input). */
  locator: SourceLocator | null;
}
