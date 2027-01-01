// GENERATED FILE - do not edit.
// Source: schemas/common/SeattlePiece.schema.json

import type { SeattlePieceDisposition } from "./SeattlePieceDisposition";
import type { SeattlePieceType } from "./SeattlePieceType";

/** One independently identified physical piece. A box description does not imply its contents were delivered. */
export interface SeattlePiece {
  /** Reference valid only inside this file. Never use as an event, stream, or household ID. */
  id: string;
  /** Time reported in the file, without server verification. */
  occurredAt: string;
  /** The box's short human number, shown on its label as "Box 14". */
  number: number;
  /** One loose item or a description of one box. */
  label: string;
  /** Room name supplied by the person moving. */
  room: string;
  /** How to identify this line during the move. */
  type: SeattlePieceType;
  /** Handle with care. */
  fragile: boolean;
  /** The user marked the piece as packed. */
  packed: boolean;
  /** Only items marked move travel with this shipment. */
  disposition: SeattlePieceDisposition;
}
