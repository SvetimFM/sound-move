// GENERATED FILE - do not edit.
// Source: schemas/events/BoxAdded.schema.json

/** A labeled moving box was created (docs/briefs/phase-2d-diy-and-container-moves.md, part 2d-2 "Boxes as subjects"). Boxes get their own stream, keyed by boxId, like items and captures (docs/architecture/domain-model.md Streams) - a box can be deleted (subject.deleted) without touching any other event. Always actor `user`: a box is created directly, by hand or from a printed label, never proposed by a model. */
export interface BoxAdded {
  /** Discriminator; always "box.added". */
  type: "box.added";
  /** The id of the box that was added, and of its own event stream - this is the only content a printed label's QR code ever encodes. */
  boxId: string;
  /** The box's short human number, shown on its label as "Box 14". */
  number: number;
  /** The home this box belongs to. */
  homeId: string;
  /** The room this box is labeled for - by moving-day convention, the room it will be unpacked into, which is also where it's packed from for most DIY moves. */
  roomId: string;
  /** A short, human-written description of what's inside ("Books, picture frames"). Null when not yet described. */
  contentsSummary: string | null;
  /** True when this box should be flagged for careful handling. */
  fragile: boolean;
  /** Ids of any capture (photo) taken of this box's contents. Empty when none. */
  captureIds: (string)[];
  /** Ids of household items known to be packed in this box. Empty when not yet known. */
  itemIds: (string)[];
}
