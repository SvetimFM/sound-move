// GENERATED FILE - do not edit.
// Source: schemas/common/MoveTerms.schema.json

import type { DateWindow } from "./DateWindow";
import type { Money } from "./Money";
import type { QuoteType } from "./QuoteType";
import type { ValuationType } from "./ValuationType";
import type { VendorRole } from "./VendorRole";

/** Terms entered or explicitly confirmed by a person. Unknown amounts and dates are null. */
export interface MoveTerms {
  /** Name on the offer. */
  vendor: string;
  /** Role represented to the user. */
  role: VendorRole;
  /** The company expected to take custody. */
  carrier: string | null;
  /** Permit, USDOT or MC printed on the offer. */
  identifier: string | null;
  /** How the mover priced this offer. */
  quoteType: QuoteType;
  /** Written or represented total. */
  total: Money | null;
  /** Requested deposit, separate from payments. */
  deposit: Money | null;
  /** Pickup window. */
  pickup: DateWindow | null;
  /** Delivery window. */
  delivery: DateWindow | null;
  /** Stated loss and damage protection. */
  valuation: ValuationType;
  /** Last stated cancellation date. */
  cancellationOn: string | null;
  /** Notes about services, exclusions and cancellation. */
  terms: string | null;
  /** User has a written estimate. */
  written: boolean;
  /** The mover surveyed the belongings. */
  surveyed: boolean;
  /** Mover requires cash only. */
  cashOnly: boolean;
  /** User noticed blank fields in documents to sign. */
  blankFields: boolean;
}
