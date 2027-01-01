// GENERATED FILE - do not edit.
// Source: schemas/common/Provenance.schema.json

import type { Extractor } from "./Extractor";
import type { SourceRef } from "./SourceRef";

/** The audit trail for one committed fact: where it came from and what produced it, plus an optional confidence. Every event's `provenance` array holds at least one of these, and every projector must be able to show a user "why do we believe this?" by following it back to its source. */
export interface Provenance {
  /** The origin of the fact: its kind, instance id and location within it. */
  source: SourceRef;
  /** What produced the fact from its source: a model task, a deterministic rule, or a human. */
  extractor: Extractor;
  /** How confident the extractor is that the fact is correct, from 0 (no confidence) to 1 (certain). Null for human input and for deterministic rules, which do not produce a confidence score. */
  confidence: number | null;
}
