// GENERATED FILE - do not edit.
// Source: schemas/common/VendorRegistration.schema.json

import type { VendorRegistrationAuthority } from "./VendorRegistrationAuthority";
import type { VendorRegistrationOperatingStatus } from "./VendorRegistrationOperatingStatus";
import type { VendorRegistrationSource } from "./VendorRegistrationSource";

/** A mover's federal registration, looked up from FMCSA by USDOT or MC number (POST /v1/lookups/fmcsa; docs/glossary.md, US moving terms: FMCSA, USDOT number, MC number, Carrier, Broker). Lets Homer tell a carrier apart from a broker and flag an unauthorized or out-of-service mover, for the on-device risk rules that consume it. Public registration data, not user data - no model ever sees this. */
export interface VendorRegistration {
  /** Where this registration data came from: "fmcsa_qcmobile" is FMCSA's QCMobile API, and "fmcsa_open_data" is FMCSA's public tables on data.transportation.gov, which need no key. */
  source: VendorRegistrationSource;
  /** The carrier's USDOT number, as returned by FMCSA, digits only. */
  usdot: string;
  /** The carrier's legal registered name. */
  legalName: string;
  /** The carrier's alternative operating ("doing business as") name. Null when FMCSA has none on file. */
  dbaName: string | null;
  /** The carrier or broker's MC (motor carrier operating authority) numbers. Empty when FMCSA has none on file (for example an intrastate-only carrier with a USDOT number but no interstate operating authority). */
  mcNumbers: (string)[];
  /** Whether FMCSA currently allows this carrier to operate at all, independent of which specific authority kinds it holds. */
  allowedToOperate: boolean;
  /** A human-facing summary of `allowedToOperate` and the out-of-service flag together: "out_of_service" takes priority over "not_authorized" when both would otherwise apply, since an out-of-service order is the more specific and more urgent fact. */
  operatingStatus: VendorRegistrationOperatingStatus;
  /** This carrier or broker's status for each of the three FMCSA authority kinds, always exactly one entry per kind. */
  authorities: (VendorRegistrationAuthority)[];
  /** Whether household goods appear in the FMCSA cargo list. Null when cargo information is unavailable. Confirm authorization for household goods separately. */
  householdGoods: boolean | null;
  /** The date FMCSA issued an out-of-service order, when one is currently in effect. Null when the carrier is not out of service. */
  outOfServiceOn: string | null;
  /** FMCSA's safety rating for this carrier, as returned verbatim (for example "Satisfactory", "Conditional" or "Unsatisfactory"). Null when FMCSA has not rated this carrier. */
  safetyRating: string | null;
  /** When this lookup was performed. */
  checkedAt: string;
}
