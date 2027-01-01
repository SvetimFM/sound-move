// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughGuidanceKind.schema.json

/** The kind of thing a walkthrough_step `guide` action is asking the user to do: zoom in on something, open a closed container, look inside/under/behind something, step back for a wider view, pan the camera, improve lighting, hold still, or something else described only in words. Shared between WalkthroughGuidanceRecord (the session's history of prompts already given) and the `guide` action itself, so a prompt and its outcome always speak the same vocabulary. */
export type WalkthroughGuidanceKind = "zoom_in" | "open" | "look_inside" | "look_under" | "look_behind" | "step_back" | "pan" | "better_light" | "hold_still" | "other";

export const WalkthroughGuidanceKindValues = ["zoom_in", "open", "look_inside", "look_under", "look_behind", "step_back", "pan", "better_light", "hold_still", "other"] as const;
