// GENERATED FILE - do not edit.
// Source: schemas/common/ReservationTerms.schema.json

import type { DateWindow } from "./DateWindow";
import type { Money } from "./Money";
import type { ReservationTermsKind } from "./ReservationTermsKind";

/** Terms of a transport, storage or labor booking. A missing field says nothing about who is covered or what it costs. */
export interface ReservationTerms {
  /** Company supplying the service. */
  vendor: string;
  /** Service type. */
  kind: ReservationTermsKind;
  /** Equipment size or service description. */
  equipment: string | null;
  /** Origin or service city only. */
  fromCity: string | null;
  /** Destination or return city only. */
  toCity: string | null;
  /** Pickup, delivery of an empty container or first day of work. */
  startWindow: DateWindow | null;
  /** Equipment return, container collection or last day of work. */
  endWindow: DateWindow | null;
  /** Product names and relevant wording on the reservation. No coverage is assumed. */
  coverage: string | null;
  /** Booked labor hours. */
  hours: number | null;
  /** Number of workers booked. */
  workers: number | null;
  /** Total stated in the booking. */
  total: Money | null;
}
