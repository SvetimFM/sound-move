// GENERATED FILE - do not edit.
// Source: schemas/ai/QuoteInventoryItem.schema.json

import type { Span } from "./Span";

/** One item (or counted group of identical items) listed on a moving quote's inventory (docs/glossary.md: Item; US moving terms: Inventory (mover's)). */
export interface QuoteInventoryItem {
  /** The item or item group as written or lightly cleaned up from the document (for example "Sofa" or "Boxes - books"). */
  description: string;
  /** How many of this item the document lists. Null when the document does not give a count (for example a single named item with no stated quantity). */
  quantity: number | null;
  /** Where this item was found in the source document. Null when no specific supporting quote is available. */
  span: Span | null;
}
