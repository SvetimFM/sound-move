// GENERATED FILE - do not edit.
// Source: schemas/common/DateWindow.schema.json

import type { DateWindowFlexibility } from "./DateWindowFlexibility";

/** A range of calendar dates a move might happen in, with how firm that range is. Used wherever a date is estimated rather than fixed. */
export interface DateWindow {
  /** The earliest date the window allows, in the home's local timezone. */
  earliestOn: string;
  /** The latest date the window allows, in the home's local timezone. Equal to `earliestOn` when the date is fixed. */
  latestOn: string;
  /** How firm the window is. `exact` means the date cannot move, `flexible` means it can shift within or beyond the window, and `unknown` means flexibility has not been recorded yet. */
  flexibility: DateWindowFlexibility;
}
