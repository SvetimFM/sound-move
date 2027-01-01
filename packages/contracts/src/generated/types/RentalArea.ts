// GENERATED FILE - do not edit.
// Source: schemas/common/RentalArea.schema.json

import type { RentalAreaCondition } from "./RentalAreaCondition";
import type { RentalAreaPart } from "./RentalAreaPart";
import type { RentalConcern } from "./RentalConcern";

/** One personally reported area in a room. Only a concern can have category labels. */
export interface RentalArea {
  /** Part of the room checked or identified as inaccessible or absent. */
  part: RentalAreaPart;
  /** What the resident could observe. Omission leaves an area unchecked. */
  condition: RentalAreaCondition;
  /** Specific concerns in this area. A person can report more than one. */
  concerns: (RentalConcern)[];
  /** Optional description of the concern or obstruction. Leave out access details and contacts. */
  detail: string | null;
  /** The resident reports keeping a separate photo. No media is attached. */
  hasPhoto: boolean;
}
