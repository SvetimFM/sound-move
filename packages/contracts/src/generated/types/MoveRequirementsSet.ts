// GENERATED FILE - do not edit.
// Source: schemas/events/MoveRequirementsSet.schema.json

import type { BuildingAccess } from "./BuildingAccess";
import type { MovingService } from "./MovingService";

/** Access details and extra services to check against each offer. Replaces the previous review for this move. */
export interface MoveRequirementsSet {
  /** Event discriminator. */
  type: "move.requirements_set";
  /** The move this record belongs to. */
  moveId: string;
  /** Pickup property. */
  origin: BuildingAccess;
  /** Delivery property. */
  destination: BuildingAccess;
  /** Services selected explicitly, in addition to any inferred from access. */
  services: (MovingService)[];
}
