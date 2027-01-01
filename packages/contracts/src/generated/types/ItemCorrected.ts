// GENERATED FILE - do not edit.
// Source: schemas/events/ItemCorrected.schema.json

import type { ItemCorrectedField } from "./ItemCorrectedField";

/** The user edited one field of an item already committed by `item.added` (docs/briefs/phase-1c-inventory-review.md: "edit (label, category, quantity)"). Field-level, like `quote.fact_corrected`: one event per changed field, on the item's own stream. */
export interface ItemCorrected {
  /** Discriminator; always "item.corrected". */
  type: "item.corrected";
  /** The id of the item being corrected. */
  itemId: string;
  /** Which field was corrected. Fix round 1 item 1 adds disassemblyNotes: the review screen's edit sheet lets the user edit or clear an already-confirmed item's notes, same as any other field. */
  field: ItemCorrectedField;
  /** The corrected value, as display text (for example "3" for a quantity, or "furniture" for a category). Empty only for disassemblyNotes, meaning the user cleared it to no notes - every other field's value is always non-empty. */
  value: string;
  /** The value this replaces, as display text. Null if, for some reason, the prior value was not known at correction time. */
  previousValue: string | null;
}
