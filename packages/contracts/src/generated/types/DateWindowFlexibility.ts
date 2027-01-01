// GENERATED FILE - do not edit.
// Source: schemas/common/DateWindow.schema.json

/** How firm the window is. `exact` means the date cannot move, `flexible` means it can shift within or beyond the window, and `unknown` means flexibility has not been recorded yet. */
export type DateWindowFlexibility = "exact" | "flexible" | "unknown";

export const DateWindowFlexibilityValues = ["exact", "flexible", "unknown"] as const;
