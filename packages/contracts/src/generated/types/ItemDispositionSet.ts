// GENERATED FILE - do not edit.
// Source: schemas/events/ItemDispositionSet.schema.json

import type { ItemDisposition } from "./ItemDisposition";

/** The user set (or changed) what will happen to an item for this move - move, sell, donate, storage or discard (docs/briefs/phase-2b-make-everything-fit.md "Make everything fit"). On the item's own stream, like `item.corrected`; items carry no moveId (docs/architecture/domain-model.md Streams: items outlive the move that recorded them), so this reflects the item's current disposition rather than one move's historical record of it. The default, before this event is ever written, is `undecided` (docs/glossary.md), which counts as `move` for every total. */
export interface ItemDispositionSet {
  /** Discriminator; always "item.disposition_set". */
  type: "item.disposition_set";
  /** The id of the item whose disposition was set. */
  itemId: string;
  /** What will happen to this item. */
  disposition: ItemDisposition;
}
