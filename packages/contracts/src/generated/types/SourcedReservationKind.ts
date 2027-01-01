// GENERATED FILE - do not edit.
// Source: schemas/ai/SourcedReservationKind.schema.json

import type { SourcedReservationKindValue } from "./SourcedReservationKindValue";
import type { Span } from "./Span";

/** Type of equipment or work, with a supporting source line when available. */
export interface SourcedReservationKind {
  /** One supported booking class. */
  value: SourcedReservationKindValue;
  /** Source associated with this service. */
  span: Span | null;
}
