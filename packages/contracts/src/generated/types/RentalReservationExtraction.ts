// GENERATED FILE - do not edit.
// Source: schemas/ai/RentalReservationExtraction.schema.json

import type { SourcedDateWindow } from "./SourcedDateWindow";
import type { SourcedMoney } from "./SourcedMoney";
import type { SourcedNumber } from "./SourcedNumber";
import type { SourcedReservationKind } from "./SourcedReservationKind";
import type { SourcedText } from "./SourcedText";

/** Review-only booking facts with page sources. Use a whole supporting line. No contact information, account numbers, street addresses or access details. */
export interface RentalReservationExtraction {
  /** Company providing the service. Null if missing or ambiguous. */
  vendor: SourcedText | null;
  /** Booked service or equipment type. Null if missing or ambiguous. */
  kind: SourcedReservationKind | null;
  /** Equipment size or service description as stated. Null if missing or ambiguous. */
  equipment: SourcedText | null;
  /** Pickup or job city name only. Omit the street, postal code and state. Null if missing or ambiguous. */
  fromCity: SourcedText | null;
  /** Return or destination city only. Omit the street, postal code and state. Null if missing or ambiguous. */
  toCity: SourcedText | null;
  /** Equipment pickup, empty container placement, or first job date. Null if missing or ambiguous. */
  startWindow: SourcedDateWindow | null;
  /** Return, collection or last job date. Null if missing or ambiguous. */
  endWindow: SourcedDateWindow | null;
  /** Complete product wording, including status or negation. Never infer a purchase or protection. Null if missing or ambiguous. */
  coverage: SourcedText | null;
  /** Booked labor hours. Do not multiply by crew size. Null if missing or ambiguous. */
  hours: SourcedNumber | null;
  /** Number of helpers. Null if missing or ambiguous. */
  workers: SourcedNumber | null;
  /** Explicit booking total in USD. Ignore hourly rates, deposits and amounts due now. Null if missing or ambiguous. */
  total: SourcedMoney | null;
}
