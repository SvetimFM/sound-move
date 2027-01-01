// GENERATED FILE - do not edit.
// Source: schemas/ai/MoverFlag.schema.json

import type { MoverFlagCode } from "./MoverFlagCode";
import type { Span } from "./Span";

/** One flagged passage in the paperwork, with the passage itself. */
export interface MoverFlag {
  /** What kind of passage this is. */
  code: MoverFlagCode;
  /** The exact passage in the paperwork that this flag rests on. A flag whose passage is not in the document is dropped by code. */
  span: Span;
}
