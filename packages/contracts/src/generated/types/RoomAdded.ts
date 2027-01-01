// GENERATED FILE - do not edit.
// Source: schemas/events/RoomAdded.schema.json

import type { RoomKind } from "./RoomKind";

/** A room was added to a home, so its captures (and later its inventory) have somewhere to belong. Rooms belong to the household stream, like homes (docs/architecture/domain-model.md Streams). */
export interface RoomAdded {
  /** Discriminator; always "room.added". */
  type: "room.added";
  /** The id of the home this room belongs to. */
  homeId: string;
  /** The id of the room that was added. */
  roomId: string;
  /** A display name for the room, chosen by the user (for example "Primary bedroom"). */
  name: string;
  /** What kind of room this is, chosen when the room is added. */
  kind: RoomKind;
}
