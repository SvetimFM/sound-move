// GENERATED FILE - do not edit.
// Source: schemas/common/OfferServiceTerm.schema.json

import type { Money } from "./Money";
import type { MovingService } from "./MovingService";
import type { OfferServiceTermTreatment } from "./OfferServiceTermTreatment";

/** How one service appears in a specific offer. The amounts describe a separate charge for the whole service if stated. */
export interface OfferServiceTerm {
  /** Which charge or access detail. */
  service: MovingService;
  /** Whether it is included, priced separately, excluded or unclear. */
  treatment: OfferServiceTermTreatment;
  /** Low end of a stated separate charge. A flat price has equal endpoints. */
  low: Money | null;
  /** High end of the stated charge. No assumptions about unstated costs. */
  high: Money | null;
}
