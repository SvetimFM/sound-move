// GENERATED FILE - do not edit.
// Source: schemas/common/MoveCostLine.schema.json

/** Unit used by the written rate. One time entry describes a single shift. Crew and worker time use whole minutes or round up. Their quarter variants round to the nearest 15 minutes. A daily allowance in a pooled mileage package does not reset a per-day cap. */
export type MoveCostLineBasis = "fixed" | "crew_time" | "worker_time" | "crew_quarter" | "worker_quarter" | "day" | "month" | "mile" | "daily_miles" | "fuel";

export const MoveCostLineBasisValues = ["fixed", "crew_time", "worker_time", "crew_quarter", "worker_quarter", "day", "month", "mile", "daily_miles", "fuel"] as const;
