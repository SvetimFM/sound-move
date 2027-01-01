// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleChoices.schema.json

import type { Money } from "./Money";
import type { SeattleChoicesPacking } from "./SeattleChoicesPacking";
import type { SeattleChoicesPriority } from "./SeattleChoicesPriority";

/** Confirmed answers for comparing moving methods. Unknown answers are null. The active method lives on the move profile. */
export interface SeattleChoices {
  /** Most important constraint. */
  priority: SeattleChoicesPriority;
  /** Who packs the belongings. */
  packing: SeattleChoicesPacking;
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
}
