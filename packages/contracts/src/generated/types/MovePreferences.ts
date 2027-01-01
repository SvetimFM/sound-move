// GENERATED FILE - do not edit.
// Source: schemas/common/MovePreferences.schema.json

import type { Money } from "./Money";

/** Optional resident constraints for comparing methods. Null answers mean unknown. These answers do not represent a booking or verification. */
export interface MovePreferences {
  /** A driver in the household or a trusted helper can handle the vehicle. */
  canDrive: boolean | null;
  /** The household has a suitable vehicle available for this load. */
  vehicle: boolean | null;
  /** The household can place a portable container at both addresses. */
  placement: boolean | null;
  /** The household wants paid loading and unloading assistance. */
  hiredLoading: boolean | null;
  /** The household needs specific pickup and delivery days. */
  firmDays: boolean | null;
  /** Spending limit in USD from the household. A zero limit is intentional. */
  budget: Money | null;
  /** Move-specific fingerprint for detecting a change of address. Never an address or access code. */
  sites: string;
}
