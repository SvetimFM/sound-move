// GENERATED FILE - do not edit.
// Source: schemas/events/MoverLeadChecked.schema.json

import type { MoverLeadCheckedCargo } from "./MoverLeadCheckedCargo";
import type { MoverLeadCheckedComplaints } from "./MoverLeadCheckedComplaints";
import type { MoverLeadCheckedIdentity } from "./MoverLeadCheckedIdentity";
import type { MoverLeadCheckedMethod } from "./MoverLeadCheckedMethod";
import type { MoverLeadCheckedPhone } from "./MoverLeadCheckedPhone";
import type { MoverLeadCheckedRoute } from "./MoverLeadCheckedRoute";
import type { MoverLeadCheckedService } from "./MoverLeadCheckedService";

/** A review limited to the prospect, the recorded profile and a particular route. No office confirmation of an offer or payee. */
export interface MoverLeadChecked {
  /** Event discriminator. */
  type: "mover.lead_checked";
  /** The move this record belongs to. */
  moveId: string;
  /** Original prospect entry. */
  leadId: string;
  /** Exact company details reviewed. */
  profileId: string;
  /** The current versions shown for this choice. Concurrent changes remain separate until reviewed together. */
  previousIds: (string)[];
  /** Route in effect during this review. */
  route: MoverLeadCheckedRoute;
  /** Time of the external result or resident's check. */
  checkedAt: string;
  /** Personal review of the relevant sources, or the summary of a public registration lookup. */
  method: MoverLeadCheckedMethod;
  /** Comparison of public business names and identifiers. */
  identity: MoverLeadCheckedIdentity;
  /** A cargo or general authority listing requires separate confirmation of the specific household goods service. */
  service: MoverLeadCheckedService;
  /** Household goods in the federal cargo list, separate from service authority. */
  cargo: MoverLeadCheckedCargo;
  /** Ephemeral comparison of business numbers, without the numbers. */
  phone: MoverLeadCheckedPhone;
  /** Resident's follow-up on complaint history. */
  complaints: MoverLeadCheckedComplaints;
  /** Explicit review of the competing and earlier concerns against an independent source. */
  addressesConcerns: boolean;
}
