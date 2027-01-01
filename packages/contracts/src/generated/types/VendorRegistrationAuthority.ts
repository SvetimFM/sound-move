// GENERATED FILE - do not edit.
// Source: schemas/common/VendorRegistrationAuthority.schema.json

import type { VendorRegistrationAuthorityKind } from "./VendorRegistrationAuthorityKind";
import type { VendorRegistrationAuthorityStatus } from "./VendorRegistrationAuthorityStatus";

/** One kind of FMCSA operating authority a carrier or broker may hold, and its current status (docs/glossary.md, US moving terms: Carrier, Broker). A VendorRegistration always lists exactly one entry per kind, so the app can always find a given kind directly instead of searching for its absence. */
export interface VendorRegistrationAuthority {
  /** `carrier_common` and `carrier_contract` are the two forms of for-hire motor carrier authority; `broker` is household-goods broker authority. A mover needs carrier_common or carrier_contract authority to transport goods itself, or broker authority to arrange the move through another carrier (docs/glossary.md: Carrier, Broker). */
  kind: VendorRegistrationAuthorityKind;
  /** `active` means currently authorized. `inactive` means revoked, suspended, or otherwise no longer in effect. `pending` means an application is in progress. `none` means FMCSA has no record of this authority kind for this carrier at all. `unknown` means FMCSA returned a status value this client doesn't recognize - the upstream vocabulary for this field is not fully documented (packages/fmcsa/src/mapping.ts's module note), so an unrecognized value is reported as unknown rather than guessed at as `none` (fix round 1, correctness item 1). */
  status: VendorRegistrationAuthorityStatus;
}
