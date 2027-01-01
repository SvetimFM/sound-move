// GENERATED FILE - do not edit.
// Source: schemas/ai/GuidanceWarningAction.schema.json

/** A short, important caution about this item - for example a hazard movers won't transport, or how to keep it safe ("Keep the TV upright", "Movers won't take propane tanks"). Plain words; never legal or insurance advice (CLAUDE.md invariant 9). */
export interface GuidanceWarningAction {
  /** Discriminator; always "warning". */
  type: "warning";
  /** The warning, in plain words. */
  text: string;
}
