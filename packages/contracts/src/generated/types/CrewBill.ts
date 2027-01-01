// GENERATED FILE - do not edit.
// Source: schemas/common/CrewBill.schema.json

import type { CrewBillBasis } from "./CrewBillBasis";
import type { CrewBillDrive } from "./CrewBillDrive";
import type { CrewBillRecording } from "./CrewBillRecording";
import type { CrewBillWait } from "./CrewBillWait";
import type { Money } from "./Money";

/** Partial written terms and base time charge as reported by the resident. No connection to the payment ledger. */
export interface CrewBill {
  /** How the written terms record time. */
  recording: CrewBillRecording;
  /** Only for explicit round-up. Other methods use no input here. */
  increment: number | null;
  /** Minimum in minutes. Enter zero explicitly for none. */
  minimum: number | null;
  /** Additional travel minutes beyond the log, zero if none, null if unclear. */
  outside: number | null;
  /** Whether the observed drive is included in this time rate. */
  drive: CrewBillDrive;
  /** Whether waiting is included in this time rate. */
  wait: CrewBillWait;
  /** The rate covers the whole crew, one worker or is unclear. */
  basis: CrewBillBasis;
  /** One written hourly price, when known. */
  rate: Money | null;
  /** Constant number of people at the stated per-person rate. */
  workers: number | null;
  /** Crew size changed during per-person work. */
  varies: boolean;
  /** Duration on the base time line of the bill. */
  chargedMinutes: number | null;
  /** Base time charge only, excluding separate fees, tips and credits. */
  chargedAmount: Money | null;
}
