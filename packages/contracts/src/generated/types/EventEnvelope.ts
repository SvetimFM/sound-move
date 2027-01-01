// GENERATED FILE - do not edit.
// Source: schemas/events/EventEnvelope.schema.json

import type { Actor } from "./Actor";
import type { CustodyLink } from "./CustodyLink";
import type { HomerEvent } from "./HomerEvent";
import type { Provenance } from "./Provenance";
import type { StreamType } from "./StreamType";

/** The record every event is stored as in the ledger: identity, which stream and version it belongs to, its position, payload, provenance and timing. See docs/architecture/domain-model.md for the full field-by-field rationale. */
export interface EventEnvelope {
  /** The event's id, derived deterministically from the causing command's id and this event's index within it, so retrying a command cannot double-append. */
  id: string;
  /** The household this event belongs to. The tenant boundary: every row-level security policy keys on it. */
  householdId: string;
  /** Which kind of aggregate this event's stream is. */
  streamType: StreamType;
  /** The id of the specific stream instance (for example a moveId when `streamType` is "move"). */
  streamId: string;
  /** Hybrid logical clock timestamp from the writing device: milliseconds since epoch (zero-padded to 15 digits), a colon, then a zero-padded 5-digit logical counter, so plain string comparison sorts the same as (time, counter). Events are ordered by (hlc, deviceId, id); see docs/architecture/domain-model.md. */
  hlc: string;
  /** The device that wrote this event. */
  deviceId: string;
  /** The event payload. */
  event: HomerEvent;
  /** The version of the payload schema `event` was written against. Older versions are upcast on read; see docs/architecture/domain-model.md Versioning. */
  schemaVersion: number;
  /** Who or what caused this event. */
  actor: Actor;
  /** The audit trail for this event's facts. Never empty: every committed fact traces back to at least one source and extractor. */
  provenance: (Provenance)[];
  /** The id of the Proposal this event was committed from, when it was AI-sourced. Null when the event was committed directly (for example a user action or a system job) rather than through the proposal/commit-policy path. */
  proposalId: string | null;
  /** The id of the command or event that directly caused this one, for tracing a chronology back one step at a time. */
  causationId: string;
  /** The id of the user flow or job this event belongs to, shared by every event that resulted from the same originating action. */
  correlationId: string;
  /** When this event happened in the world. For offline move-day captures this is device time, which can be earlier than `recordedAt`. */
  occurredAt: string;
  /** When the server committed this event, using the server's own clock. Null before the event is committed. */
  recordedAt: string | null;
  /** Optional continuity check created only when a native custody record is first saved. Older and imported records can be unlinked. */
  custodyLink: CustodyLink | null;
}
