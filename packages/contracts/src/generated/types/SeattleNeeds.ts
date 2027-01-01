// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleNeeds.schema.json

import type { BuildingAccess } from "./BuildingAccess";
import type { MovingService } from "./MovingService";

/** Current household access and service needs for this route. */
export interface SeattleNeeds {
  /** Reference valid only inside this file. Never use as an event, stream, or household ID. */
  id: string;
  /** Time reported in the file, without server verification. */
  occurredAt: string;
  /** Pickup property. */
  origin: BuildingAccess;
  /** Delivery property. */
  destination: BuildingAccess;
  /** Services selected explicitly, in addition to any inferred from access. */
  services: (MovingService)[];
}
