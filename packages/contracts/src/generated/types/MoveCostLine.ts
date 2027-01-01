// GENERATED FILE - do not edit.
// Source: schemas/common/MoveCostLine.schema.json

import type { Money } from "./Money";
import type { MoveCostCategory } from "./MoveCostCategory";
import type { MoveCostLineBasis } from "./MoveCostLineBasis";
import type { MoveCostLinePart } from "./MoveCostLinePart";

/** One resident-entered rate calculation. Quantities are whole units. Fields that do not apply to the selected method must be null. */
export interface MoveCostLine {
  /** Cost area to which this entry belongs. */
  category: MoveCostCategory;
  /** Stage the charge covers. */
  part: MoveCostLinePart;
  /** Unit used by the written rate. One time entry describes a single shift. Crew and worker time use whole minutes or round up. Their quarter variants round to the nearest 15 minutes. A daily allowance in a pooled mileage package does not reset a per-day cap. */
  basis: MoveCostLineBasis;
  /** Single or lower USD price per unit. */
  rateLow: Money;
  /** Upper USD price per unit. Equal to the lower price for an exact rate. */
  rateHigh: Money;
  /** Workers at an individual hourly rate, items rented per billed period, or billed days for a pooled daily allowance. */
  count: number | null;
  /** Lower work minutes, billed days or months, or actual total miles driven. */
  low: number | null;
  /** Upper work minutes, billed days or months, or actual total miles driven. */
  high: number | null;
  /** Additional billed travel minutes for this shift. Zero if included. */
  travelLow: number | null;
  /** Upper additional travel minutes for this shift. */
  travelHigh: number | null;
  /** Minimum chargeable minutes for this shift. Zero for no minimum. */
  minimum: number | null;
  /** Minutes per increment on combined work and travel, followed by the minimum. One for minute billing. Both quarter variants require 15. */
  increment: number | null;
  /** Miles included for the entire rental or per day under a pooled allowance. */
  allowance: number | null;
  /** Lower expected miles per US gallon. */
  mpgLow: number | null;
  /** Upper expected miles per US gallon. */
  mpgHigh: number | null;
}
