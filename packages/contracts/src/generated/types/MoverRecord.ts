// GENERATED FILE - do not edit.
// Source: schemas/gateway/MoverRecord.schema.json

import type { MoverRecordRole } from "./MoverRecordRole";

/** A mover's public federal record, read from FMCSA's open data through Swytchcode. */
export interface MoverRecord {
  /** USDOT number, digits only. */
  usdot: string;
  /** Registered legal name. */
  legalName: string;
  /** Other name it does business under. Null when none is on file. */
  dbaName: string | null;
  /** Whether the registration is active. */
  active: boolean;
  /** Whether the active authority is as a carrier, a broker or both. `none` means no active interstate authority was found. */
  role: MoverRecordRole;
  /** Whether it is authorized to carry household goods. Null when the record does not say. */
  householdGoods: boolean | null;
  /** Whether liability insurance is on file. Null when the record does not say. */
  insuranceOnFile: boolean | null;
  /** The office phone number on the federal record, digits only with no country code. The only number Homer suggests calling. */
  phone: string | null;
  /** City and state of the office on record. */
  city: string | null;
  /** Trucks and tractors reported. Null when not reported. */
  powerUnits: number | null;
  /** When the registration was first added. Null when unknown. */
  registeredOn: string | null;
  /** When this was looked up. */
  checkedAt: string;
}
