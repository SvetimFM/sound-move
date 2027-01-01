// GENERATED FILE - do not edit.
// Source: schemas/common/Actor.schema.json

import type { ActorKind } from "./ActorKind";

/** Who caused a fact or event: a household member, the AI pipeline, the system itself, or an external counterparty such as a mover. */
export interface Actor {
  /** The category of actor. `user` is a household member, `ai` is a model-driven pipeline, `system` is deterministic code acting on its own (for example a scheduled job), and `counterparty` is an external party such as a mover. */
  kind: ActorKind;
  /** The actor's identifier when one exists: a user id for `user`, a run id for `ai`, or an email or name for `counterparty`. Null when the actor has no stable identifier (for example `system`). */
  id: string | null;
  /** A human-readable label for the actor, shown in history and provenance views (for example a member's name or a mover's company name). Null when no label is available. */
  displayName: string | null;
}
