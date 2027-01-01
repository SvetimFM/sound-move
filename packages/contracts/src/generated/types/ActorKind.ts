// GENERATED FILE - do not edit.
// Source: schemas/common/Actor.schema.json

/** The category of actor. `user` is a household member, `ai` is a model-driven pipeline, `system` is deterministic code acting on its own (for example a scheduled job), and `counterparty` is an external party such as a mover. */
export type ActorKind = "user" | "ai" | "system" | "counterparty";

export const ActorKindValues = ["user", "ai", "system", "counterparty"] as const;
