// GENERATED FILE - do not edit.
// Source: schemas/common/MoveCostSheet.schema.json

import type { MoveCostCategory } from "./MoveCostCategory";
import type { MoveCostLine } from "./MoveCostLine";
import type { MoveCostSheetMethod } from "./MoveCostSheetMethod";

/** A resident's separate working budget. No commitments, transfers or deposits are made by saving a worksheet. */
export interface MoveCostSheet {
  /** Short name for this option. No personal details. */
  title: string;
  /** How the household would move under this option. */
  method: MoveCostSheetMethod;
  /** One written price, when selected. The amount lives on the source. */
  offerId: string | null;
  /** Specific versions of active service reservations to include exactly once. */
  reservationIds: (string)[];
  /** Additional entered rates only. Do not repeat the prices already included in selected sources. */
  lines: (MoveCostLine)[];
  /** Cost areas the household explicitly reviewed, including bundled and inapplicable costs. */
  checked: (MoveCostCategory)[];
  /** Household checked that the work covers the move as planned, without duplicating a charge. */
  aligned: boolean;
}
