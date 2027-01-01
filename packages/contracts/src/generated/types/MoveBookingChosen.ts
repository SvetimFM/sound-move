// GENERATED FILE - do not edit.
// Source: schemas/events/MoveBookingChosen.schema.json

/** Human resolution of conflicting changes to a date. Earlier entries stay in the timeline history. */
export interface MoveBookingChosen {
  /** Event discriminator. */
  type: "move.booking_chosen";
  /** The move this record belongs to. */
  moveId: string;
  /** Active booking the household selected. */
  keepId: string;
  /** Exactly the competing versions shown at review, including the selected booking. */
  choices: (string)[];
}
