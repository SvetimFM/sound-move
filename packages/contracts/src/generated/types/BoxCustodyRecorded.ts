// GENERATED FILE - do not edit.
// Source: schemas/events/BoxCustodyRecorded.schema.json

import type { BoxCustodyPoint } from "./BoxCustodyPoint";
import type { BoxCustodyRecordedWho } from "./BoxCustodyRecordedWho";

/** A box reached one point in its custody chain - packed, loaded, unloaded, delivered or opened (docs/briefs/phase-2d-diy-and-container-moves.md part 2d-2 "Scanning"), recorded by scanning its label (or, in a batch scan, one of several scanned in a row) or by hand. Never carries location: this event (and every other box event) deliberately has no field for GPS or live position, so there is nothing here for the device to leak even by mistake (CLAUDE.md invariant 8, docs/architecture/privacy-and-security.md class E). On the box's own stream, like `box.corrected`. Recording the same custody point again (a box re-opened, or a mis-tap corrected by scanning again) overwrites that point's prior timestamp - custody state is "the latest time each point was reached," not an immutable history of every tap. */
export interface BoxCustodyRecorded {
  /** Discriminator; always "box.custody_recorded". */
  type: "box.custody_recorded";
  /** The id of the box whose custody was recorded. */
  boxId: string;
  /** Which point in the box's custody chain was reached. */
  custodyPoint: BoxCustodyPoint;
  /** When this custody point was reached, device time. */
  occurredAt: string;
  /** Who recorded this custody point: the household member themselves, or a hired crew member's scan. */
  who: BoxCustodyRecordedWho;
}
